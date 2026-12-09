tgiLib.VersionCheck("tgiann-lib", CORE_VERSION)

-- extra room over the take distance: the server sees ped positions a little late
local TAKE_SLACK <const> = 1.0

-- what a taker holds with: one hand, or both
---@type table<string, true>
local TAKE_HANDS <const> = { [Offer.LEFT] = true, [Offer.RIGHT] = true, [Offer.BOTH] = true }

-- face to face: my left hand takes their right one and my right hand their left one
local BOTH_PAIRS <const> = { { Hand.LEFT, Hand.RIGHT }, { Hand.RIGHT, Hand.LEFT } }

---Writes false only over the keys that hold something (every write goes to every client in the player's scope)
---@param src integer
local function clearBags(src)
    local state = Player(src).state
    for _, key in pairs(BagKey) do
        if state[key] then state:set(key, false, true) end
    end
end

---A player id sent by a client: another player than the sender, nil otherwise
---@param src integer
---@param value any
---@return integer|nil
local function otherPlayer(src, value)
    local target = math.tointeger(tonumber(value))
    if target and target ~= src then return target end
end

---A player's size: the size tgiann-ped-scale's server set (its export). The player state bag is one the client can
---write: tgiann-ped-scale's own bag is read only while a version without the export runs (it writes a forged value
---back a tick later), never with tgiann-ped-scale stopped; another scale script's bag (config) is read as it is,
---within PedScaleOf's limits
---@param src integer
---@param exported boolean tgiann-ped-scale answers GetPlayerScale
---@return vector2
local function sizeOf(src, exported)
    if exported then return PedScaleOf(exports["tgiann-ped-scale"]:GetPlayerScale(src)) end
    if PED_SCALE_BAG == PED_SCALE_DEFAULT_BAG and not IsResourceStarted("tgiann-ped-scale") then return PedScaleOf(nil) end
    return PedScaleOf(Player(src).state[PED_SCALE_BAG])
end

---Two players' feet are within `distance` of each other: the distance is for two of normal size, times their mean width
---(a ped scale script draws players bigger or smaller, the clients measure the same way), plus TAKE_SLACK. A ped's
---origin stands as high over its feet as the ped is tall (also while it walks, as the server sees it)
---@param a integer
---@param b integer
---@param distance number
---@return boolean
local function within(a, b, distance)
    local pa, pb = GetPlayerPed(tostring(a)), GetPlayerPed(tostring(b))
    if pa == 0 or pb == 0 then return false end
    local exported = HasExport("tgiann-ped-scale", "GetPlayerScale")
    local sa, sb = sizeOf(a, exported), sizeOf(b, exported)
    local feet = (GetEntityCoords(pa) - vector3(0.0, 0.0, sa.y)) - (GetEntityCoords(pb) - vector3(0.0, 0.0, sb.y))
    return #feet <= distance * (sa.x + sb.x) * 0.5 + TAKE_SLACK
end

---The player's ped can hold a hand: in the world, alive and out of a vehicle (the client checks more, this stops a
---modified one)
---@param src integer
---@return boolean
local function free(src)
    local ped = GetPlayerPed(tostring(src))
    return ped ~= 0 and GetEntityHealth(ped) > 0 and GetVehiclePedIsIn(ped, false) == 0
end

---@param a integer
---@param b integer
---@return boolean
local function sameBucket(a, b)
    return GetPlayerRoutingBucket(tostring(a)) == GetPlayerRoutingBucket(tostring(b))
end

-- Walking along (client/follow.lua), pair-only data, so a targeted event and no statebag: a player walks along with
-- a partner (their server id) or stopped (false); only that partner hears it, so they do not walk along with the
-- player in turn. A value is never dropped: a change inside FOLLOW_GAP of the last one goes out at the end of it (the
-- latest only), a repeat of what went out last is ignored.
local FOLLOW_GAP <const> = 100

---@type table<integer, { sent: integer|false, want: integer|false, at: integer, timer: boolean }>
local follows = {}

---@param src integer
local function flushFollow(src)
    local st = follows[src]
    if not st or st.want == st.sent then return end
    local old = st.sent
    st.sent, st.at = st.want, GetGameTimer()
    if old then TriggerClientEvent("tgiann-hold-hands:follow", old, src, false) end
    if st.want then TriggerClientEvent("tgiann-hold-hands:follow", st.want, src, true) end
end

---@param src integer
---@param partner integer
---@return boolean
local function holdsHandOf(src, partner)
    for hand in pairs(IS_HAND) do
        local slot = Hands:slot(src, hand)
        if slot and slot.partner == partner then return true end
    end
    return false
end

RegisterNetEvent("tgiann-hold-hands:follow", function(target)
    local src = source
    if target ~= false then
        target = otherPlayer(src, target)
        -- (or waiting to take hands again: the one walking along goes on through a let go, client/follow.lua)
        if not target or not (holdsHandOf(src, target) or Hands:pendingWith(src, target)) then return end
    end
    local st = follows[src]
    if not st then
        st = { sent = false, want = false, at = 0, timer = false }
        follows[src] = st
    end
    st.want = target
    if st.timer then return end
    local wait = st.at + FOLLOW_GAP - GetGameTimer()
    if wait <= 0 then return flushFollow(src) end
    st.timer = true
    SetTimeout(wait, function()
        st.timer = false
        if follows[src] == st then flushFollow(src) end
    end)
end)

RegisterNetEvent("tgiann-hold-hands:offer", function(offer)
    local src = source
    if offer == false then return Hands:setOffer(src, nil) end
    if not IS_OFFER[offer] then return end
    -- an arm is held out with both hands free (client/menu.lua)
    if ARM_OFFERS[offer] and (not config.hands.armInArm or Hands:slot(src, Hand.LEFT) or Hands:slot(src, Hand.RIGHT)) then return end
    if not HandsCooldowns:ready(src, "offer", 250) then return end

    if offer == Offer.BOTH then
        if Hands:slot(src, Hand.LEFT) or Hands:slot(src, Hand.RIGHT) then return end
    elseif Hands:slot(src, OFFER_HAND[offer]) then
        return
    end

    Hands:setOffer(src, offer)
end)

lib.callback.register("tgiann-hold-hands:take", function(src, target, theirHand, myHand)
    target = otherPlayer(src, target)
    if not HandsCooldowns:ready(src, "take", 400) then return { ok = false } end
    if not target or not GetPlayerName(tostring(target)) then return { ok = false } end
    if not IS_OFFER[theirHand] or not TAKE_HANDS[myHand] then return { ok = false } end
    if (theirHand == Offer.BOTH) ~= (myHand == Offer.BOTH) then return { ok = false } end
    -- a right hand always holds a left one (an arm too: the hand facing it goes on it)
    if myHand ~= Offer.BOTH and myHand == OFFER_HAND[theirHand] then return { ok = false } end

    local offer = Hands:offerOf(target)
    -- an arm is taken only as it is held out, and arm in arm comes from the offer, never from the taker
    local arm = ARM_OFFERS[theirHand] == true
    if arm and (offer ~= theirHand or not config.hands.armInArm) then return { ok = false, err = LinkError.NOT_OFFERED } end
    if not offer or (offer ~= theirHand and offer ~= Offer.BOTH) then return { ok = false, err = LinkError.NOT_OFFERED } end

    local pairsToLink = theirHand == Offer.BOTH and BOTH_PAIRS or { { myHand, OFFER_HAND[theirHand] } }
    for _, p in ipairs(pairsToLink) do
        if Hands:slot(src, p[1]) or Hands:slot(target, p[2]) then return { ok = false, err = LinkError.HAND_BUSY } end
    end

    if not free(src) or not free(target) then return { ok = false } end
    if not sameBucket(src, target) or not within(src, target, config.hands.take) then
        return { ok = false, err = LinkError.TOO_FAR }
    end

    for _, p in ipairs(pairsToLink) do
        Hands:link(src, p[1], target, p[2], arm and target or nil)
    end
    return { ok = true }
end)

-- the two walked apart (or one went round to the other side): the hands let go, and come back when they get close
RegisterNetEvent("tgiann-hold-hands:apart", function(hand)
    local src = source
    if not IS_HAND[hand] then return end
    if not HandsCooldowns:ready(src, "apart:" .. hand, 700) then return end
    Hands:suspend(src, hand, config.hands.rejoinWindow * 1000)
end)

-- a pair waiting to take hands came close (or the take was cut short): its window starts again from the full length,
-- so a take that started does not run out of time. Only near each other: one far away cannot keep
-- a window open
RegisterNetEvent("tgiann-hold-hands:near", function(target)
    local src = source
    target = otherPlayer(src, target)
    if not target then return end
    if not HandsCooldowns:ready(src, "near", 300) then return end
    if not Hands:pendingWith(src, target) then return end
    if not within(src, target, config.hands.rejoin) then return end
    Hands:refresh(src, target, config.hands.rejoinWindow * 1000)
end)

-- a pair that walked apart came close again side by side: the hands facing each other take hold
RegisterNetEvent("tgiann-hold-hands:rejoin", function(target, myHand, theirHand)
    local src = source
    target = otherPlayer(src, target)
    if not target or not IS_HAND[myHand] or not IS_HAND[theirHand] or myHand == theirHand then return end
    if not HandsCooldowns:ready(src, "rejoin", 300) then return end
    if not Hands:pendingWith(src, target) then return end
    if Hands:slot(src, myHand) or Hands:slot(target, theirHand) then return end
    if not sameBucket(src, target) then return end
    if not free(src) or not free(target) then return end
    if not within(src, target, config.hands.rejoin) then return end
    -- (read before link: taking hold forgets the pending pair)
    local arm = Hands:pendingArm(src, target)
    Hands:link(src, myHand, target, theirHand, config.hands.armInArm and arm or nil)
end)

-- a pair holding hands side by side goes arm in arm (src takes the partner's arm) or back to holding hands
RegisterNetEvent("tgiann-hold-hands:arm", function(hand, on)
    local src = source
    if not IS_HAND[hand] or type(on) ~= "boolean" then return end
    if on and not config.hands.armInArm then return end
    if not HandsCooldowns:ready(src, "arm", 500) then return end
    local slot = Hands:slot(src, hand)
    if not slot then return end
    -- both hands of one partner (face to face) stay hands
    local other = Hands:slot(src, OTHER_HAND[hand])
    if other and other.partner == slot.partner then return end
    Hands:setArm(src, hand, on)
end)

RegisterNetEvent("tgiann-hold-hands:release", function(hand)
    local src = source
    if hand == "all" then return Hands:releaseAll(src) end
    if not IS_HAND[hand] then return end
    local slot = Hands:slot(src, hand)
    if not slot then return end
    Hands:unlink(src, hand)
    -- let go on purpose: the pair does not take hands again on its own
    Hands:forget(src, slot.partner)
end)

AddEventHandler("playerDropped", function()
    local src = source
    Hands:drop(src)
    HandsCooldowns:forget(src)
    follows[src] = nil
end)

-- statebags outlive a restart of the resource: start from empty hands
local function clearAll()
    for _, id in ipairs(GetPlayers()) do clearBags(tonumber(id) --[[@as integer]]) end
end

AddEventHandler("onResourceStart", function(resource)
    if resource == cache.resource then clearAll() end
end)

AddEventHandler("onResourceStop", function(resource)
    if resource == cache.resource then clearAll() end
end)
