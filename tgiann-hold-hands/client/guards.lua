-- Hands let go on their own: in a vehicle, falling, ragdoll, swimming, climbing, dead, a weapon in the hand, a
-- partner gone. Either side lets go, so nobody stays tied to a player who never does.
-- Walking apart is softer: a held hand lets go when the two hands (their bones, wrist to wrist) are further apart than
-- `apart`, or side by side when the two arms' targets no longer meet (the hands would hang apart in the air), and the
-- server keeps the pair for `rejoinWindow` seconds. Within that time, the hands facing each other closer than `rejoin`
-- for `rejoinDelay` ms take hold again, whichever way the two look (the other pair of hands when the partner changed
-- sides). A bone read gives the hand where its clip holds it, before the arm IK, so the bone gap grows with the real
-- distance but cannot show the arms not reaching; the arm targets can.

local UNARMED <const> = joaat("WEAPON_UNARMED")
-- a partner who is not streamed in this long is let go
local MISSING_MS <const> = 3000
-- the partner stays out of reach this long before the hand lets go (one slow tick of the positions is not enough)
local APART_MS <const> = 300
-- weapons held in both hands
---@type table<integer, true>
local TWO_HANDED <const> = {
    [joaat("GROUP_RIFLE")] = true,
    [joaat("GROUP_SHOTGUN")] = true,
    [joaat("GROUP_MG")] = true,
    [joaat("GROUP_SNIPER")] = true,
    [joaat("GROUP_HEAVY")] = true,
}
-- while one of the two walks along with the other (client/follow.lua) the pair lets go only this much further than
-- `apart`: the one walking along starts and stops a step late, and goes round the outside of a turn (0.8 let go there)
local FOLLOW_SLACK <const> = 1.0
-- taking hands again wants the partner at least this far to my side: one almost in front or behind is on the right
-- of one client and the left of the other, and the two took and let go of the hands over and over
local REJOIN_SIDE <const> = 0.3
-- side by side, a hand lets go once the two arms' targets are further apart than the clips hold the hands plus
-- TARGET_GAP, plus TARGET_SLACK while walking along starts, stops or turns (Follow.loose: the one walking along is a
-- step late)
local TARGET_GAP <const> = 0.06
local TARGET_SLACK <const> = 0.09
-- arm in arm lets go once the point on the giver's forearm is further than this from the taker's shoulder (the clip
-- holds it 0.30 away at SIDE_GAP; the arm is 0.53 long), plus TARGET_SLACK while walking along is a step late
local ARM_REACH <const> = 0.5

Guards = {}

---Wrist to wrist: my hand and theirs (hand bones) across, and the step between the two's feet up or down. Not the
---wrists' own height: a bone read gives the hand where the clip holds it, before the IK brings the two together, and
---one drawn taller holds it higher (by more than `apart` with one twice the other's height)
---@param me integer
---@param myHand Hand
---@param ped integer
---@param theirHand Hand
---@return number
local function handGap(me, myHand, ped, theirHand)
    local across = (BoneAt(me, HAND_BONE[myHand]) - BoneAt(ped, HAND_BONE[theirHand])).xy
    local step = PedFrame(me).base.z - PedFrame(ped).base.z
    return math.sqrt(across.x * across.x + across.y * across.y + step * step)
end

---Side by side: the gap between my hand's and their hand's arm targets (HandsGrip.sideGap). Worked out from the end
---with the lower server id, as render.lua draws the pair (sideTargets fits A's arm first), so both clients agree
---@param me integer
---@param myHand Hand
---@param ped integer
---@param sid integer the partner
---@param theirHand Hand
---@return number
local function targetGap(me, myHand, ped, sid, theirHand)
    local a, ha, b, hb = me, myHand, ped, theirHand
    if sid < cache.serverId then a, ha, b, hb = ped, theirHand, me, myHand end
    return HandsGrip.sideGap(BoneAt(a, SHOULDER_BONE[ha]), PedForward(a), HAND_SIDE[ha], BoneAt(b, SHOULDER_BONE[hb]),
        PedForward(b), HAND_SIDE[hb], PedSize(a), PedSize(b))
end

---Arm in arm: from the taker's shoulder to the point on the giver's forearm its hand goes to
---@param me integer
---@param myHand Hand
---@param ped integer the partner
---@param theirHand Hand
---@param role ArmRole mine
---@return number # in the taker's size: metres at normal size
local function armReach(me, myHand, ped, theirHand, role)
    local giver, gh, taker, th = me, myHand, ped, theirHand
    if role == ArmRole.TAKE then giver, gh, taker, th = ped, theirHand, me, myHand end
    return HandsGrip.normalLength(ArmContact(giver, gh) - BoneAt(taker, SHOULDER_BONE[th]), PedSize(taker))
end

---@type table<Hand, integer> my hand -> when its partner went missing
local missingSince = {}
---@type table<Hand, integer> my hand -> since when its partner is out of reach
local apartSince = {}
---@type table<Hand, { sid: integer, at: integer, m?: ArmRole }> my hand -> its partner, since when it holds them, arm in arm
local heldSince = {}
---@type table<integer, integer> partner server id -> since when the two are close enough to take hands again
local closeSince = {}
---@type table<integer, { mine: Hand, theirs: Hand }> partner server id -> the hands that would take hold now
local facing = {}

---@param hand Hand
---@param ped integer
---@param now integer
---@return boolean true when the partner is gone for good
local function partnerGone(hand, ped, now)
    if ped ~= 0 then
        missingSince[hand] = nil
        return false
    end
    local since = missingSince[hand]
    if not since then
        missingSince[hand] = now
        return false
    end
    return now - since > MISSING_MS
end

---The partner of each held hand still in reach; one out of reach for APART_MS lets go (rejoin may take it again)
---@param s HandsSettings
---@param me integer
---@param now integer
local function checkHeld(s, me, now)
    for hand in pairs(HAND_BAG) do
        local slot = Links:mySlot(hand)
        local since = heldSince[hand]
        -- (switching between a hand and arm in arm settles again: the partner's clip arrives late)
        if slot and (not since or since.sid ~= slot.s or since.m ~= slot.m) then
            since = { sid = slot.s, at = now, m = slot.m }
            heldSince[hand] = since
        end
        local ped = slot and PedOfServerId(slot.s) or 0
        if not slot or not since then
            missingSince[hand], apartSince[hand], heldSince[hand] = nil, nil, nil
        elseif partnerGone(hand, ped, now) then
            Actions.release(hand)
        elseif slot.m and ped ~= 0 and (IsEntityAttachedToEntity(me, ped) or IsEntityAttachedToEntity(ped, me)) then
            -- arm in arm, one walked along attached to the other (client/follow.lua): they cannot come apart
            apartSince[hand] = nil
        elseif ped ~= 0 and now - since.at >= SETTLE_MS then
            local gap = handGap(me, hand, ped, slot.h)
            local loose = Follow.loose(slot.s)
            -- (the slack for one walking along a step late stays in metres: walking speed does not change with size)
            local size = PairWidth(me, ped)
            local limit = s.apart * size + (loose and FOLLOW_SLACK or 0.0)
            -- (as render.lua: two facing each other with one hand left of a face to face hold are not side by side)
            local sideBySide = Links:facePartner() ~= slot.s and not TurnedAway[slot.s] and HandsGrip.sameWay(PedForward(me), PedForward(ped))
            local reach, held
            if slot.m and not TurnedAway[slot.s] then
                -- arm in arm: the wrists are not side by side, the taker's hand must reach the giver's forearm
                reach = armReach(me, hand, ped, slot.h, slot.m)
                held = gap <= limit and reach <= ARM_REACH + (loose and TARGET_SLACK or 0.0)
            else
                reach = sideBySide and targetGap(me, hand, ped, slot.s, slot.h) or 0.0
                held = gap <= limit and reach <= TARGET_GAP * size + (loose and TARGET_SLACK or 0.0)
            end
            if held then
                apartSince[hand] = nil
            elseif not apartSince[hand] then
                apartSince[hand] = now
            elseif now - apartSince[hand] >= APART_MS then
                apartSince[hand] = nil
                Actions.apart(hand)
            end
        end
    end
end

---Partners who walked apart: close again side by side for rejoinDelay, the hands facing each other take hold
---@param s HandsSettings
---@param me integer
---@param now integer
local function checkPending(s, me, now)
    local pending = Links:myPending()
    local seen = {}
    local pos, fwd = GetEntityCoords(me), PedForward(me)
    for i = 1, #pending do
        local sid = pending[i]
        seen[sid] = true
        local ped = PedOfServerId(sid)
        local close = false
        local mine, theirs
        if ped ~= 0 then
            -- the hand of mine facing them takes their other hand (a right hand always holds a left one) once the two
            -- hands are close, whichever way the two look (the one walking along turns round once the partner walks)
            local theirPos = GetEntityCoords(ped)
            local to = theirPos - pos
            local size = PairWidth(me, ped)
            mine = HandsGrip.sideOf(pos, fwd, theirPos)
            theirs = OTHER_HAND[mine]
            close = not Links:mySlot(mine) and not Links:holds(sid, theirs)
                and handGap(me, mine, ped, theirs) <= s.rejoin * size
                and math.abs(to.x * fwd.y - to.y * fwd.x) >= REJOIN_SIDE * size
        end
        facing[sid] = mine and { mine = mine, theirs = theirs } or nil
        if not close then
            -- a take cut short: the window starts again (the ring would else run out while the two were close)
            if closeSince[sid] then Actions.near(sid) end
            closeSince[sid] = nil
        elseif not closeSince[sid] then
            closeSince[sid] = now
            Actions.near(sid)
        elseif now - closeSince[sid] >= s.rejoinDelay then
            closeSince[sid] = nil
            Actions.rejoin(sid, mine --[[@as Hand]], theirs --[[@as Hand]])
        end
    end
    for sid in pairs(closeSince) do
        if not seen[sid] then closeSince[sid] = nil end
    end
    for sid in pairs(facing) do
        if not seen[sid] then facing[sid] = nil end
    end
end

---What the rejoin rings show: per waiting partner the two hands that would take hold, and since when the two are
---close (nil while they are not)
---@return table<integer, { mine: Hand, theirs: Hand }> facing
---@return table<integer, integer> closeSince
function Guards.rejoinState()
    return facing, closeSince
end

---@param s HandsSettings
function Guards.tick(s)
    local me = cache.ped
    local offer = Links:myOffer()
    if not offer and not Links:inBond() then
        -- nothing held: a hand taken again later starts fresh (settle time, missing and apart timers)
        table.wipe(heldSince)
        table.wipe(missingSince)
        table.wipe(apartSince)
        table.wipe(closeSince)
        table.wipe(facing)
        return
    end

    if not Actions.canHold() or IsPedInAnyVehicle(me, true) or GetVehiclePedIsTryingToEnter(me) ~= 0 or IsPedCuffed(me) then
        Actions.release("all")
        Actions.lowerOffer()
        return
    end

    local now = GetGameTimer()
    if offer and s.offerTimeout > 0 and now - Links:myOfferAt() > s.offerTimeout * 1000 then Actions.lowerOffer() end

    if s.releaseOnWeapon then
        local weapon = GetSelectedPedWeapon(me)
        if weapon ~= UNARMED then
            Actions.release(Hand.RIGHT)
            if TWO_HANDED[GetWeapontypeGroup(weapon)] then Actions.release(Hand.LEFT) end
            if offer then Actions.lowerOffer() end
        end
    end

    checkHeld(s, me, now)
    checkPending(s, me, now)
end
