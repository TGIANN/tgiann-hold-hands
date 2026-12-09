-- What the local player can do: hold a hand out, take one, let go, walk arm in arm. Every pair goes through the
-- server.

-- a hand held out with no one near goes out on this side
local DEFAULT_HAND <const> = Hand.RIGHT
-- how far the closest person decides which hand is held out
local SIDE_LOOKUP_RANGE <const> = 3.0

-- face to face (both hands): this far in front (the face to face clips are made at 0.45: the pair stands close,
-- at 0.75 the arms did not reach)
local FACE_GAP <const> = 0.45
-- the step beside never takes longer than this
local STEP_MS <const> = 2000

Actions = {}

---The taker walks to its place next to the one who held the hand out and turns to the same direction (one hand), or
---in front of them facing them (both hands)
---@param ped integer the taker
---@param partner integer the one who held the hand out
---@param theirs Offer the hand held out (the taker always holds it with the other hand)
local function stepToHold(ped, partner, theirs)
    -- the step over replaces walking along (its own task)
    Follow.stop()
    local heading = GetEntityHeading(partner)
    local spot
    if theirs == Offer.BOTH then
        spot = StandPoint(partner) + PedForward(partner) * (FACE_GAP * PairWidth(ped, partner))
        heading = (heading + 180.0) % 360.0
    else
        local side = OFFER_HAND[theirs] == Hand.RIGHT and 1.0 or -1.0
        spot = Beside(partner, side * SideGap(ped, partner))
    end
    TaskGoStraightToCoord(ped, spot.x, spot.y, spot.z, 1.0, STEP_MS, heading, 0.1)
end

---@type table<string, integer> what -> when it was last sent (a guard can ask every tick until the bag changes)
local lastSent = {}

---@param what string
---@param ms integer
---@return boolean
local function throttle(what, ms)
    local now = GetGameTimer()
    if lastSent[what] and now - lastSent[what] < ms then return false end
    lastSent[what] = now
    return true
end

---True when the local player may hold hands right now
---@return boolean
function Actions.canHold()
    local ped = cache.ped
    -- (tgiann-emotes hands up sets the handsup state)
    if ClientState.dead or cache.vehicle or LocalPlayer.state.handsup then return false end
    -- attached by another script to something drawn at another size (a carry, a seat): the ped is drawn at that size
    if PedSize(ped) ~= PedScale(ped) and GetEntityAttachedTo(ped) ~= Follow.lockedTo() then return false end
    return not (IsPedRagdoll(ped) or IsPedFalling(ped) or IsPedSwimming(ped) or IsPedClimbing(ped))
end

---The hand to hold out when none was named: the free one, or the one facing the closest person
---@return Offer|nil
local function autoOffer()
    local leftFree, rightFree = not Links:mySlot(Hand.LEFT), not Links:mySlot(Hand.RIGHT)
    if leftFree and not rightFree then return Offer.LEFT end
    if rightFree and not leftFree then return Offer.RIGHT end
    if not leftFree then return nil end
    local me = cache.ped
    local pos = GetEntityCoords(me)
    local _, person, at = lib.getClosestPlayer(pos, SIDE_LOOKUP_RANGE, false)
    if not person then return DEFAULT_HAND end
    return HandsGrip.sideOf(pos, PedForward(me), at)
end

---Holds a hand out (or lowers it when the same one is already out)
---@param offer? Offer nil = pick one
function Actions.toggleOffer(offer)
    local current = Links:myOffer()
    if current and (not offer or offer == current) then return Actions.lowerOffer() end
    if not Actions.canHold() then return Notify("CANNOT_NOW", "error") end

    offer = offer or autoOffer()
    if not offer then return Notify("HANDS_FULL", "error") end
    if offer == Offer.BOTH then
        if Links:hasServerLinks() then return Notify("HANDS_FULL", "error") end
    elseif Links:mySlot(offer --[[@as Hand]]) then
        return Notify("HAND_BUSY_MINE", "error")
    end

    TriggerServerEvent("tgiann-hold-hands:offer", offer)
end

---Holds an arm out for arm in arm (the free one facing the closest person), or lowers the arm already out
function Actions.offerArm()
    local current = Links:myOffer()
    if current and ARM_OFFERS[current] then return Actions.lowerOffer() end
    if not config.hands.armInArm then return end
    if not Actions.canHold() or Links:hasServerLinks() then return Notify("CANNOT_NOW", "error") end
    local hand = autoOffer()
    if not hand then return Notify("HANDS_FULL", "error") end
    TriggerServerEvent("tgiann-hold-hands:offer", ARM_OFFER[hand])
end

function Actions.lowerOffer()
    if not Links:myOffer() then return end
    if not throttle("lower", 500) then return end
    TriggerServerEvent("tgiann-hold-hands:offer", false)
end

---Takes the hand the prompt shows
function Actions.take()
    local target = Prompt.current
    if not target or cache.vehicle then return end
    if not Actions.canHold() then return Notify("CANNOT_NOW", "error") end
    local offer = target.offer

    local mine, theirs, partner = target.mine, target.theirs, offer.ped
    -- (nil also when sent again within 500 ms)
    local result = lib.callback.await("tgiann-hold-hands:take", 500, offer.sid, theirs, mine)
    if not result then return end
    if not result.ok then
        if result.err then Notify(result.err, "error") end
        return
    end
    if DoesEntityExist(partner) then stepToHold(cache.ped, partner, theirs) end
end

---Lets go of one hand, or of every hand
---@param hand Hand|"all"
function Actions.release(hand)
    if hand == "all" then
        if not Links:inBond() then return end
    elseif not Links:mySlot(hand) then
        return
    end
    if not throttle("release:" .. hand, 700) then return end
    TriggerServerEvent("tgiann-hold-hands:release", hand)
end

---The partner of my hand walked apart or went round to my other side: the hands let go, and are taken again when
---the two come close side by side
---@param hand Hand
function Actions.apart(hand)
    if not throttle("apart:" .. hand, 700) then return end
    TriggerServerEvent("tgiann-hold-hands:apart", hand)
end

---The pair came close, or the take was cut short: the server starts its window again
---@param sid integer
function Actions.near(sid)
    if not throttle("near:" .. sid, 300) then return end
    TriggerServerEvent("tgiann-hold-hands:near", sid)
end

---Takes the hand of a partner who walked apart again
---@param sid integer
---@param mine Hand
---@param theirs Hand
function Actions.rejoin(sid, mine, theirs)
    if not throttle("rejoin:" .. sid, 600) then return end
    TriggerServerEvent("tgiann-hold-hands:rejoin", sid, mine, theirs)
end

---Arm in arm with the partner of my hand (I take their arm), or back to holding hands
---@param hand Hand
---@param on boolean
function Actions.armMode(hand, on)
    local slot = Links:mySlot(hand)
    if not slot or (slot.m ~= nil) == on then return end
    if on and not config.hands.armInArm then return end
    if not throttle("arm:" .. hand, 500) then return end
    TriggerServerEvent("tgiann-hold-hands:arm", hand, on)
end
