-- Every pair of held hands and every held out hand this client draws, from the players' statebags (a pair only when
-- both ends agree). The lists are rebuilt once per tick when something changes; ped handles and the lists near the
-- camera are refreshed by resolve() a few times a second.

local GetGameTimer = GetGameTimer
local GetEntityCoords = GetEntityCoords
local GetFinalRenderedCamCoord = GetFinalRenderedCamCoord
local DoesEntityExist = DoesEntityExist
local mathType = math.type

-- pairs and offers further than this from the camera are not aimed
local DRAW_RANGE <const> = 60.0

---@class HandLinkSet : OxClass
---@field players table<integer, table<BagKey, any>> server id -> statebag values
---@field offerAt table<integer, integer> server id -> when its offer started here
---@field links HandLink[]
---@field offers HandOffer[]
---@field nearLinks HandLink[] links near the camera (aimed every frame)
---@field nearOffers HandOffer[] offers near the camera
---@field onChange? fun(active: boolean)
---@field onResolve? fun()
---@field pending boolean a rebuild is waiting for the next tick
---@field reported boolean the last active state given to onChange
---@field rejoins table<integer, integer> partner server id -> game time until the two may take hands again
---@field rejoinLength table<integer, integer> partner server id -> length of that window (ms)
HandLinkSet = Class("HandLinkSet")

function HandLinkSet:constructor()
    self.players = {}
    self.offerAt = {}
    self.links = {}
    self.offers = {}
    self.nearLinks = {}
    self.nearOffers = {}
    self.pending = false
    self.reported = false
    self.rejoins = {}
    self.rejoinLength = {}
end

---@param v any
---@return boolean
local function isInt(v)
    return mathType(v) == "integer"
end

---A statebag value in the shape the server writes, nil otherwise. A client can write its own player bag on a
---server without statebag protection: one bad value must not reach the lists.
---@param key BagKey
---@param value any
---@return any
local function clean(key, value)
    if key == BagKey.OFFER then return IS_OFFER[value] and value or nil end
    if type(value) ~= "table" or not isInt(value.s) or not IS_HAND[value.h] then return nil end
    if value.m ~= nil and value.m ~= ArmRole.GIVE and value.m ~= ArmRole.TAKE then return nil end
    return value
end

---@param a any
---@param b any
---@return boolean
local function same(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return a.s == b.s and a.h == b.h and a.m == b.m
end

---@param sid integer
---@param key BagKey
---@param value any
function HandLinkSet:setBag(sid, key, value)
    local raw = value
    value = clean(key, value)
    if config.debug and raw and value == nil then DebugPrint("ignored statebag value", sid, key, json.encode(raw)) end
    local bags = self.players[sid]
    if same(bags and bags[key], value) then return end
    if not bags then
        bags = {}
        self.players[sid] = bags
    end
    if key == BagKey.OFFER and value then self.offerAt[sid] = GetGameTimer() end
    bags[key] = value
    if not next(bags) then
        self.players[sid] = nil
        self.offerAt[sid] = nil
    end
    self:_schedule()
end

---@param sid integer
function HandLinkSet:dropPlayer(sid)
    local hadRejoin = self.rejoins[sid] ~= nil
    self.rejoins[sid], self.rejoinLength[sid] = nil, nil
    if not self.players[sid] then
        if hadRejoin then self:_schedule() end
        return
    end
    self.players[sid] = nil
    self.offerAt[sid] = nil
    self:_schedule()
end

---@return table<BagKey, any>|nil
function HandLinkSet:myBags()
    return self.players[cache.serverId]
end

---What the local player holds out (server state)
---@return Offer|nil
function HandLinkSet:myOffer()
    local bags = self:myBags()
    return bags and bags[BagKey.OFFER] or nil
end

---When the local player's offer started on this client
---@return integer
function HandLinkSet:myOfferAt()
    return self.offerAt[cache.serverId] or 0
end

---The server slot of the local player's hand
---@param hand Hand
---@return HandSlotBag|nil
function HandLinkSet:mySlot(hand)
    local bags = self:myBags()
    return bags and bags[HAND_BAG[hand]] or nil
end

---The partner who holds both hands of the local player (face to face), nil otherwise
---@return integer|nil
function HandLinkSet:facePartner()
    local r, l = self:mySlot(Hand.RIGHT), self:mySlot(Hand.LEFT)
    return r and l and r.s == l.s and r.s or nil
end

---True while a player's own statebag says that hand holds another one
---@param sid integer
---@param hand Hand
---@return boolean
function HandLinkSet:holds(sid, hand)
    local bags = self.players[sid]
    return bags ~= nil and bags[HAND_BAG[hand]] ~= nil
end

---True while the local player holds a hand through the server
---@return boolean
function HandLinkSet:hasServerLinks()
    return self:mySlot(Hand.LEFT) ~= nil or self:mySlot(Hand.RIGHT) ~= nil
end

---The server says a partner who walked apart may take hands again for `ms` (false: no longer)
---@param sid integer
---@param ms integer|false
function HandLinkSet:setRejoin(sid, ms)
    if ms then
        local untilAt = GetGameTimer() + ms
        self.rejoins[sid] = untilAt
        self.rejoinLength[sid] = ms
        -- the window ends on this client's clock: the guards stop when nothing else is left
        SetTimeout(ms + 50, function()
            if self.rejoins[sid] ~= untilAt then return end
            self.rejoins[sid], self.rejoinLength[sid] = nil, nil
            self:_schedule()
        end)
    else
        if not self.rejoins[sid] then return end
        self.rejoins[sid], self.rejoinLength[sid] = nil, nil
    end
    self:_schedule()
end

---Server ids of the partners whose hands let go when they walked apart and are taken again when they come close
---@return integer[]
function HandLinkSet:myPending()
    local now, list = GetGameTimer(), {}
    for sid, untilAt in pairs(self.rejoins) do
        if untilAt > now then list[#list + 1] = sid end
    end
    return list
end

---True while the local player and sid may take hands again
---@param sid integer
---@return boolean
function HandLinkSet:pendingWith(sid)
    local untilAt = self.rejoins[sid]
    return untilAt ~= nil and untilAt > GetGameTimer()
end

---True while the local player holds a hand or a pair of theirs may take hands again
---@return boolean
function HandLinkSet:inBond()
    return self:hasServerLinks() or next(self.rejoins) ~= nil
end

---True while there is something to draw, or the local player holds or offers a hand (the guards must keep
---running even when the partner is out of scope)
---@return boolean
function HandLinkSet:active()
    return #self.links > 0 or #self.offers > 0 or self:inBond() or self:myOffer() ~= nil
end

---@param ped integer
---@param cam vector3
---@return boolean
local function isNear(ped, cam)
    return ped ~= 0 and DoesEntityExist(ped) and #(GetEntityCoords(ped) - cam) <= DRAW_RANGE
end

---Refreshes ped handles of players and the lists near the camera
function HandLinkSet:resolve()
    local cam = GetFinalRenderedCamCoord()
    local nearLinks, nearOffers = self.nearLinks, self.nearOffers
    table.wipe(nearLinks)
    table.wipe(nearOffers)
    for i = 1, #self.links do
        local link = self.links[i]
        link.a.ped = PedOfServerId(link.a.sid)
        link.b.ped = PedOfServerId(link.b.sid)
        if isNear(link.a.ped, cam) then nearLinks[#nearLinks + 1] = link end
    end
    for i = 1, #self.offers do
        local offer = self.offers[i]
        offer.ped = PedOfServerId(offer.sid)
        if isNear(offer.ped, cam) then nearOffers[#nearOffers + 1] = offer end
    end

    if self.onResolve then self.onResolve() end
end

---@private
function HandLinkSet:_schedule()
    if self.pending then return end
    self.pending = true
    SetTimeout(0, function()
        self.pending = false
        self:_rebuild()
    end)
end

---@private
function HandLinkSet:_rebuild()
    local links, offers = {}, {}
    for sid, bags in pairs(self.players) do
        for hand, key in pairs(HAND_BAG) do
            local slot = bags[key]
            -- each pair once, from its end with the lower id (then the lower hand)
            if slot and (sid < slot.s or (sid == slot.s and hand < slot.h)) then
                local partner = self.players[slot.s]
                local back = partner and partner[HAND_BAG[slot.h]]
                if back and back.s == sid and back.h == hand then
                    local other = bags[HAND_BAG[OTHER_HAND[hand]]]
                    -- arm in arm only when both ends' bags agree (the two writes may land frames apart)
                    local role = slot.m and back.m and back.m ~= slot.m and slot.m or nil
                    -- (the peds are filled in by resolve() below)
                    local a = { sid = sid, ped = 0, hand = hand }
                    local b = { sid = slot.s, ped = 0, hand = slot.h }
                    links[#links + 1] = {
                        id = ("%d%s:%d%s"):format(sid, hand, slot.s, slot.h),
                        faceToFace = other ~= nil and other.s == slot.s,
                        a = a,
                        b = b,
                        armGiver = role == ArmRole.GIVE and a or role == ArmRole.TAKE and b or nil,
                        armTaker = role == ArmRole.GIVE and b or role == ArmRole.TAKE and a or nil,
                    }
                end
            end
        end
        local offer = bags[BagKey.OFFER]
        if offer then
            offers[#offers + 1] = { sid = sid, ped = 0, offer = offer }
        end
    end

    self.links = links
    self.offers = offers
    self:resolve()
    -- compared with what was last reported: active() also reads the own statebags, which change before this runs
    local isActive = self:active()
    if self.onChange and isActive ~= self.reported then
        self.reported = isActive
        self.onChange(isActive)
    end
end

Links = HandLinkSet:new()
