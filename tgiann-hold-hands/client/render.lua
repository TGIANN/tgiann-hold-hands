-- Draws every pair and every held out hand with arm IK, each frame, while there is something to draw. IK is local to
-- each client: every client that sees a pair aims both arms itself, so nothing about the arms goes over the network.

local GetPedBoneCoords = GetPedBoneCoords
local GetEntityForwardVector = GetEntityForwardVector
local GetOffsetFromEntityInWorldCoords = GetOffsetFromEntityInWorldCoords
local GetEntityCoords = GetEntityCoords
local DoesEntityExist = DoesEntityExist
local SetIkTarget = SetIkTarget
local GetGameTimer = GetGameTimer
local DrawLine = DrawLine
local sin = math.sin
local min = math.min
local max = math.max
local grip = HandsGrip

---@type table<Hand, integer>
local IK_ARM <const> = { [Hand.LEFT] = 3, [Hand.RIGHT] = 4 }
-- upper arm bones: the shoulder joint stays where it is while the arm IK bends the arm
---@type table<Hand, integer>
local SHOULDER <const> = SHOULDER_BONE
---@type table<Hand, number>
local SIDE <const> = HAND_SIDE

-- held by one hand, the two show the hold only while they look less than BACK_DEG apart, and stop once more than
-- AWAY_DEG apart: a taker stepping over from in front, or one who stopped ahead and steps back, turned round with the
-- arm reaching back
local AWAY <const> = math.cos(math.rad(70.0))
local BACK <const> = math.cos(math.rad(40.0))
---@type table<string, true> link id -> the two look away from each other
local away = {}

---@param ped integer
---@param hand Hand
---@param target vector3
---@param ik HandsIkSettings
local function aimArm(ped, hand, target, ik)
    SetIkTarget(ped, IK_ARM[hand], 0, -1, target.x, target.y, target.z, ik.flags, ik.blendIn, ik.blendOut)
end

---@param from vector3
---@param to vector3
---@param r integer
---@param g integer
---@param b integer
local function debugLine(from, to, r, g, b)
    DrawLine(from.x, from.y, from.z, to.x, to.y, to.z, r, g, b, 255)
end

---@param at vector3
---@param r integer
---@param g integer
---@param b integer
local function debugPoint(at, r, g, b)
    DrawMarker(28, at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.015, 0.015, 0.015, r, g, b, 200, false, false, 2, false, nil, nil, false)
end

---Arm in arm: the giver's clip holds the arm crooked, the taker's hand goes on its forearm. Only once the clip shows
---on the giver: on a remote ped it arrives late, and the forearm swings with the walk until then
---@param link HandLink
---@param s HandsSettings
local function drawArm(link, s)
    local giver, taker = link.armGiver, link.armTaker
    if not giver or not taker or not ArmPose.giving(giver.ped, giver.hand) then return end
    local target = ArmContact(giver.ped, giver.hand)
    aimArm(taker.ped, taker.hand, target, s.ik)
    if config.debug then debugPoint(target, 255, 159, 54) end
end

---@param link HandLink
---@param s HandsSettings
local function drawLink(link, s)
    local pa, pb = link.a.ped, link.b.ped
    if pa == 0 or pb == 0 or not DoesEntityExist(pa) or not DoesEntityExist(pb) then return end
    local ha, hb = link.a.hand, link.b.hand
    local fa, fb = GetEntityForwardVector(pa), GetEntityForwardVector(pb)

    if not link.faceToFace then
        local dot = fa.x * fb.x + fa.y * fb.y
        local turned = dot < (away[link.id] and BACK or AWAY)
        away[link.id] = turned or nil
        local partner = link.a.sid == cache.serverId and link.b.sid or link.b.sid == cache.serverId and link.a.sid or nil
        if partner then TurnedAway[partner] = turned or nil end
        if turned then return end
    end
    if link.armGiver then return drawArm(link, s) end
    local sa = GetPedBoneCoords(pa, SHOULDER[ha], 0.0, 0.0, 0.0)
    local sb = GetPedBoneCoords(pb, SHOULDER[hb], 0.0, 0.0, 0.0)

    local ta, tb
    if link.faceToFace then
        -- the face to face clips (hold_ff_a / hold_ff_b): a is the one who holds the other's hands
        ta, tb = grip.faceTargets(sa, sb, fa, ha)
        ta = grip.clampReach(sa, fa, SIDE[ha], ta)
        tb = grip.clampReach(sb, fb, SIDE[hb], tb)
    else
        -- side by side (a one hand hold reaches here only while the two look less than AWAY_DEG apart). The clip is
        -- pinned also while the IK waits, or it plays through its timeline; both wrists are IK targets set the way the
        -- clips hold them, neither is read back from a bone (a bone read gives the hand before the IK)
        ArmPose.scrub(pa, ha, pb, fa)
        ArmPose.scrub(pb, hb, pa, fb)
        ta, tb = grip.sideTargets(grip.sidePoint(sa, sb, fa, fb), sa, fa, SIDE[ha], sb, fb, SIDE[hb])
    end
    aimArm(pa, ha, ta, s.ik)
    aimArm(pb, hb, tb, s.ik)

    if config.debug then
        -- the two IK targets: the wrists should sit on these
        debugPoint(ta, 54, 255, 159)
        debugPoint(tb, 54, 159, 255)
        debugLine(sa, ta, 54, 255, 159)
        debugLine(sb, tb, 54, 159, 255)
        debugLine(ta, GetPedBoneCoords(pa, HAND_BONE[ha], 0.0, 0.0, 0.0), 255, 90, 90)
        debugLine(tb, GetPedBoneCoords(pb, HAND_BONE[hb], 0.0, 0.0, 0.0), 255, 90, 90)
    end
end

---Where a held out hand goes: out to the side and a little ahead (one hand), or both ahead (face to face)
---@param ped integer
---@param hand Hand
---@param both boolean
---@param now integer
---@return vector3
local function offerTarget(ped, hand, both, now)
    local shoulder = GetPedBoneCoords(ped, SHOULDER[hand], 0.0, 0.0, 0.0)
    local side = SIDE[hand]
    -- a slow small sway, so a held out hand looks alive
    local sway = sin(now / 700.0 + side) * 0.012
    if both then
        local base = GetOffsetFromEntityInWorldCoords(ped, side * 0.17, 0.42, 0.0)
        return vector3(base.x, base.y, shoulder.z - 0.3 + sway)
    end
    local base = GetOffsetFromEntityInWorldCoords(ped, side * 0.4, 0.26, 0.0)
    return vector3(base.x, base.y, shoulder.z - 0.38 + sway)
end

---@param ped integer
---@param hand Hand
---@param both boolean
---@param now integer
---@param s HandsSettings
local function offerArm(ped, hand, both, now, s)
    local target = offerTarget(ped, hand, both, now)
    aimArm(ped, hand, target, s.ik)
    if config.debug then debugLine(GetPedBoneCoords(ped, SHOULDER[hand], 0.0, 0.0, 0.0), target, 255, 220, 60) end
end

---@param offer HandOffer
---@param now integer
---@param s HandsSettings
local function drawOffer(offer, now, s)
    local ped = offer.ped
    if ped == 0 or not DoesEntityExist(ped) then return end
    -- a hand that already holds another one keeps its pair (the statebags may arrive a frame apart)
    local rightBusy, leftBusy = Links:holds(offer.sid, Hand.RIGHT), Links:holds(offer.sid, Hand.LEFT)
    -- the offer clip holds the hand out by itself (client/armPose.lua); with no hand held it is on its way: the IK
    -- meanwhile showed the old pose first and then the clip
    if ArmPose.offering(ped, offer.offer) or (ArmPose.hasDict() and not rightBusy and not leftBusy) then return end
    local both = offer.offer == Offer.BOTH
    if not rightBusy and (both or offer.offer == Offer.RIGHT) then offerArm(ped, Hand.RIGHT, both, now, s) end
    if not leftBusy and (both or offer.offer == Offer.LEFT) then offerArm(ped, Hand.LEFT, both, now, s) end
end

-- rejoin rings show for partners within this distance
local RING_RANGE <const> = 6.0
local DONE_MS <const> = 400
---@type table<integer, integer> partner server id -> when its rejoin rings were last drawn
local ringsShown = {}
---@type { sid: integer, mine: Hand, theirs: Hand, at: integer }|nil the pulse of the hands just taken again
local pulse = nil

---Rings on the two hands that take hold again: running down the time left while the two are apart, filling while
---they stay close (rejoinDelay) (tgiann-lib UiDrawProgress3D)
---@param s HandsSettings
---@param now integer
local function drawRejoinRings(s, now)
    local facing, closeSince = Guards.rejoinState()
    local me = cache.ped
    local myPos = GetEntityCoords(me)
    for sid, untilAt in pairs(Links.rejoins) do
        local hands = facing[sid]
        local ped = hands and PedOfServerId(sid) or 0
        if ped ~= 0 and untilAt > now and #(GetEntityCoords(ped) - myPos) < RING_RANGE then
            local since = closeSince[sid]
            local data
            if since then
                data = { progress = min((now - since) / max(s.rejoinDelay, 1), 1.0), mode = "fill" }
            else
                data = { progress = (untilAt - now) / max(Links.rejoinLength[sid] or 1, 1), mode = "wait", size = 2.4 }
            end
            ringsShown[sid] = now
            tgiLibExports:UiDrawProgress3D(GetPedBoneCoords(me, HAND_BONE[hands.mine], 0.0, 0.0, 0.0), data, "rejoin_me_" .. sid)
            tgiLibExports:UiDrawProgress3D(GetPedBoneCoords(ped, HAND_BONE[hands.theirs], 0.0, 0.0, 0.0), data, "rejoin_them_" .. sid)
        end
    end
end

---A short pulse on the two hands a rejoin took: the server ends the waiting pair when it links them, so a pair whose
---rings were showing and that now holds hands with me pulses, on both players' screens
---@param now integer
local function drawJoinPulse(now)
    for sid, shownAt in pairs(ringsShown) do
        if not Links.rejoins[sid] then
            ringsShown[sid] = nil
            for hand in pairs(HAND_BAG) do
                local slot = Links:mySlot(hand)
                if slot and slot.s == sid and now - shownAt < 1000 then
                    pulse = { sid = sid, mine = hand, theirs = slot.h, at = now }
                end
            end
        end
    end
    if not pulse then return end
    if now - pulse.at >= DONE_MS then
        pulse = nil
        return
    end
    local ped = PedOfServerId(pulse.sid)
    if ped == 0 then return end
    local data = { progress = 1.0, mode = "done" }
    tgiLibExports:UiDrawProgress3D(GetPedBoneCoords(cache.ped, HAND_BONE[pulse.mine], 0.0, 0.0, 0.0), data, "rejoin_me_" .. pulse.sid)
    tgiLibExports:UiDrawProgress3D(GetPedBoneCoords(ped, HAND_BONE[pulse.theirs], 0.0, 0.0, 0.0), data, "rejoin_them_" .. pulse.sid)
end

local running = false
local slowTick = nil
-- a stop and a start within one frame must not leave the old loop running next to the new one
local loopGen = 0

---@param gen integer
local function frameLoop(gen)
    while running and gen == loopGen do
        local links, offers = Links.nearLinks, Links.nearOffers
        if #links == 0 and #offers == 0 and not Links:hasServerLinks() and not Prompt.current and not next(Links.rejoins) and not Follow.active() then
            -- everything is far away (or only the guards have work): the lists near the camera refresh every 250 ms
            Wait(250)
        else
            local now = GetGameTimer()
            local s = config.hands
            for i = 1, #links do drawLink(links[i], s) end
            for i = 1, #offers do drawOffer(offers[i], now, s) end
            Movement.frame(s)
            Follow.frame()
            Prompt.frame(s, now)
            if next(Links.rejoins) then drawRejoinRings(s, now) end
            drawJoinPulse(now)
            Wait(0)
        end
    end
end

---@param active boolean
local function setRunning(active)
    if active == running then return end
    running = active
    if active then
        slowTick = SetInterval(function()
            Links:resolve()
            Guards.tick(config.hands)
            Follow.tick()
        end, 250)
        -- (Links:resolve updates the clip from now on, through onResolve)
        ArmPose.update()
        loopGen += 1
        local gen = loopGen
        CreateThread(function() frameLoop(gen) end)
        return
    end
    if slowTick then ClearInterval(slowTick) end
    slowTick = nil
    ArmPose.stop()
    Follow.reset()
    table.wipe(away)
    table.wipe(TurnedAway)
    table.wipe(ringsShown)
    pulse = nil
    Prompt.reset()
end

Links.onChange = setRunning
Links.onResolve = function()
    -- (the clip starts with the held or held out hand, not on the next slow tick)
    if running then ArmPose.update() end
    Prompt.tick(config.hands)
    HoldState.update()
end
