-- Walking along: side by side, the local player, standing and pressing no movement key, walks along
-- with a partner whose ped walks or runs on this client (IsPedWalking / IsPedRunning; no key signal, no speed
-- threshold). The local ped walks by simulated player input (SimulatePlayerInputGait every frame, as Rockstar's scripts
-- walk the player), so it starts at once like a player pressing W; any movement key gives it back at once. The one
-- walking along tells that partner (tgiann-hold-hands:follow, to that partner only), so two players never walk along
-- with each other. Face to face nobody walks along. While one walks along, the pair lets go only further apart
-- (Follow.loose, client/guards.lua); hands that let go while walking along (a sharp turn) stay walked along while the
-- two may take hands again, and take hold again by themselves once side by side (client/guards.lua checkPending). The
-- numbers below were tuned in game.

local MOVE_X <const> = 30
local MOVE_Y <const> = 31
local KEY_DOWN <const> = 0.15
-- movement keys read raw while walking along (the simulated input may show up in the controls): W A S D and arrows
local RAW_MOVE_KEYS <const> = { 0x57, 0x41, 0x53, 0x44, 0x25, 0x26, 0x27, 0x28 }

-- Starting. Not for a hand held under SETTLE_MS (the taker still steps over; a hand taken again starts at once), not
-- within QUIET_MS after the partner stopped walking along with me or I let go of my own keys (the partner's ped is
-- seen ~0.5 s late: one who just stopped still walks on the other screen), not within RESTART_MS of my own stop
local QUIET_MS <const> = 1500
local RESTART_MS <const> = 300
-- not more than START_AHEAD ahead of the spot beside the partner (it would walk off in front of them)
local START_AHEAD <const> = 0.1
-- a hand let go while walking along (or the loop stopping in between, the server clears the hand before the pending
-- one arrives): walking along goes on with the same partner when it was within RESUME_MS, while the two may take hands
-- again, up to PENDING_REACH between the peds (in their mean width, PairDistance)
local RESUME_MS <const> = 1000
local PENDING_REACH <const> = 2.5

-- Where to walk: SIDE_GAP from the partner, at their side; while they turn (TURNING degrees a second or more) in the
-- direction I am from them, turned SWING of the way round to their side (in a sharp turn their side swings round at
-- once; making straight for it went wide of the held hand). Swinging on a straight walk too let the spot slide behind
-- them as I fell back: I walked in their path. TRAIL behind them;
-- the heading aims STEER_AHEAD further on along their facing
local SWING <const> = 0.35
local TURNING <const> = 30.0
local TRAIL <const> = 0.2
local STEER_AHEAD <const> = 0.8

-- Pace. `behind`: how far that spot is ahead of me along the partner's facing; `soon`: the same LOOK_S later (my speed
-- against the partner's, theirs smoothed over SMOOTH_S: a remote ped's speed jumps 1.3-2.3 m/s at a steady walk).
-- At a walk the walk itself is sped up or slowed down, RATE_PER_M per metre of `soon`, RATE_MIN to RATE_MAX
-- (SetPedMoveRateOverride, starting at RATE_MAX). Further than BEHIND from the spot (and behind it): one pace faster
-- until `soon` is under RUN_DONE (a ped takes over a second to slow from a run). More than AHEAD ahead of it: no input
-- (the ped slows to a stand) until within SETTLED
local LOOK_S <const> = 0.8
local SMOOTH_S <const> = 0.25
local RATE_PER_M <const> = 0.5
local RATE_MIN <const> = 0.65
local RATE_MAX <const> = 1.3
local BEHIND <const> = 1.1
local RUN_DONE <const> = 0.6
local AHEAD <const> = 1.0
local SETTLED <const> = 0.3
-- the rate and heading move to their new value over EASE_S (set fresh each frame the walk swayed); a heading change
-- bigger than TURN_FAST degrees turns that many times faster (a sharp turn is followed at once)
local EASE_S <const> = 0.5
local TURN_FAST <const> = 15.0
-- in a turn the rate starts from the turn itself: walking round the partner's arc at SIDE_GAP on the outside is
-- 1 + SIDE_GAP * turn rate / speed times their way (that much less on the inside), up to TURN_RATE_MAX. Catching up by
-- `soon` alone left the outside one 0.5-0.65 m behind all through a steady turn and the hands let go . Their turn rate is smoothed over SMOOTH_S;
-- below MIN_TURN_SPEED (turning on the spot) it is not used
local TURN_RATE_MAX <const> = 1.6
local MIN_TURN_SPEED <const> = 0.5
-- In a turn nobody walks behind: TRAIL goes to nothing by a turn of TURNING degrees a second, and the rate moves over
-- TURN_EASE_S, not EASE_S. A sharp turn the walk
-- cannot keep up with lets go and takes hold again side by side (see the top); running it went wide
-- the heading aims STEER_AHEAD past the spot, less the faster the partner turns: down to STEER_MIN of it at STEER_TURN
-- degrees a second (aiming 0.8 m on along their new facing took a sharp turn wide)
local STEER_TURN <const> = 90.0
local STEER_MIN <const> = 0.25
local TURN_EASE_S <const> = 0.15
-- move blend ratios: walk, run, sprint
local WALK <const> = 1.0
local RUN <const> = 2.0
local SPRINT <const> = 3.0
-- each frame's simulated input lasts this long (a dropped frame does not stop the ped)
local GAIT_MS <const> = 250

-- Arm in arm: the taker's hand
-- has about 0.2 m of slack on the giver's forearm, less than the two see each other late. The one walked along is
-- attached to the partner's ped instead (every client then draws the two together), easing over LOCK_EASE_S from where
-- it stood to SIDE_GAP at their side, facing their way. Its legs walk in place by the same simulated input at the
-- partner's gait (the ped's own locomotion: a played walk clip slid and swayed against the partner's pace); its sprint,
-- jump and move controls do nothing, but a movement key read raw still frees the one walked along (it agreed to hold a
-- hand, the arm may have been the partner's choice). The lock is only made, and kept, while nothing stands between the partner and the spot beside them
-- (LOCK_ROOM past it for the body) and there is ground under it (client/place.lua); a partner that moves more than
-- LOCK_JUMP in one frame (a teleport) leaves the one walked along where it was. Only two of the same size lock: a ped
-- attached to one another script draws bigger or smaller is drawn at the parent's size, whatever its own
local LOCK_EASE_MS <const> = 400
local LOCK_KEYS <const> = { 21, 22, 30, 31, 32, 33, 34, 35 } -- sprint, jump, move
local LOCK_ROOM <const> = 0.35
local LOCK_JUMP <const> = 2.0
local MOTION_IDLE <const> = joaat("MotionState_Idle")

-- Stopping. The partner's ped stood (neither walking nor running) STOP_MS: stop at once, wherever I am (a walking
-- partner read not walking for ~200 ms once). Stopped further than STEP_BACK off the spot beside them: one step back to
-- it, at most STEP_BACK_MS (the step turns the ped round first, so a usual stop half a metre ahead stays put)
local STOP_MS <const> = 350
local STEP_BACK <const> = 0.7
local STEP_BACK_MS <const> = 1500

-- how often (ms) the one standing looks whether to walk along, and the one walking along checks it still may
local LOOK_MS <const> = 50
-- the one who walks lets go only further apart this long after the keys go down (until the partner's follow signal
-- arrives), and both sides this long after walking along stopped (the one walking along stops a step late)
local LEAD_LOOSE_MS <const> = 1500
local STOP_LOOSE_MS <const> = 1500

---@type Hand[]
local HANDS <const> = { Hand.RIGHT, Hand.LEFT }

Follow = {}

---@class FollowState
---@field sid integer the partner's server id
---@field hand Hand my hand that holds them
---@field ped integer the partner's ped
---@field side number SideGap metres to their right (+) or left (-)
---@field mode "keep"|"hurry"|"wait"
---@field partnerSpeed number smoothed, along their facing
---@field partnerTurn number their turn rate, degrees a second (left +), smoothed
---@field partnerHeading? number their heading last frame
---@field rate number the move rate now (eased)
---@field heading? number the heading now (eased)
---@field stillSince? integer since when the partner's ped stands
---@field lock? FollowLock arm in arm: attached to the partner
---@field lockTryAt? integer arm in arm: when the lock was last tried

---@class FollowLock
---@field from vector3 offset from the partner when the lock was made
---@field rot number my heading from theirs then (degrees)
---@field at integer when it was made
---@field settled boolean at SIDE_GAP beside them, facing their way
---@field ped integer my ped attached
---@field last vector3 my world position last frame (a teleport of the partner puts me back there)
---@field partnerAt vector3 the partner's position last frame

---@type FollowState|nil
local following = nil
local stoppedAt = 0
---@type table<integer, integer> partner server id -> since when this client sees the local player holding them
local heldSince = {}
---@type table<integer, integer> partner server id -> when they last stopped walking along with me
local quietFrom = {}
---@type table<integer, true> partner server id -> walks along with the local player (their signal)
local followsMe = {}
---@type table<integer, integer> partner server id -> when they were last seen waiting to be taken again (no hand of
---mine held out); the hand counts as taken again for PENDING_MS after (the pending clear and the new hand may arrive in
---different ticks)
local pendingAt = {}
local PENDING_MS <const> = 1000
-- the local player's own movement keys (this client only): down since, last up
---@type { downAt: integer|nil, upAt: integer }
local keys = { downAt = nil, upAt = 0 }
local nextLook = 0

---@return boolean
local function pressing()
    return math.abs(GetControlNormal(0, MOVE_X)) > KEY_DOWN or math.abs(GetControlNormal(0, MOVE_Y)) > KEY_DOWN
end

---@return boolean
local function pressingRaw()
    if IsNuiFocused() then return false end
    for i = 1, #RAW_MOVE_KEYS do
        if IsRawKeyDown(RAW_MOVE_KEYS[i]) then return true end
    end
    return false
end

---@param ped integer
---@return boolean
local function moving(ped)
    return IsPedWalking(ped) or IsPedRunning(ped) or IsPedSprinting(ped)
end

---A partner walking whom I may walk along with: not one attached to me (arm in arm), whose legs walk with mine
---@param ped integer
---@return boolean
local function leads(ped)
    return moving(ped) and GetEntityAttachedTo(ped) ~= cache.ped
end

---@param ped integer
---@return boolean
local function running(ped)
    return IsPedRunning(ped) or IsPedSprinting(ped)
end

---The hands held side by side (a partner holding both my hands is face to face)
---@return HandSlotBag|nil right, HandSlotBag|nil left
local function sideSlots()
    if Links:facePartner() then return nil, nil end
    return Links:mySlot(Hand.RIGHT), Links:mySlot(Hand.LEFT)
end

---@param r HandSlotBag|nil
---@param l HandSlotBag|nil
---@param hand Hand
---@return HandSlotBag|nil
local function slotOf(r, l, hand)
    if hand == Hand.RIGHT then return r end
    return l
end

---Signed difference of two headings, -180..180
---@param a number
---@param b number
---@return number
local function headingDiff(a, b)
    return (a - b + 540.0) % 360.0 - 180.0
end

---The local ped walks on its own again (simulated input off, move rate back)
local function releaseGait()
    ResetPlayerInputGait(cache.playerId)
    SetPedMoveRateOverride(cache.ped, 1.0)
end

---@type { sid: integer, hand: Hand, side: number, at: integer }|nil the partner of the last walk along, and when it stopped
local lastLead = nil

---The partner's ped does something the lock must not ride along with
---@param ped integer
---@return boolean
local function partnerBusy(ped)
    return IsPedInAnyVehicle(ped, true) or IsPedRagdoll(ped) or IsPedFalling(ped) or IsPedClimbing(ped) or IsPedJumping(ped)
        or IsPedSwimming(ped) or IsEntityDead(ped) or IsEntityAttached(ped)
end

---Nothing between the partner and the spot beside them (and a body's room past it), my way there clear, ground under it
---@param f FollowState
---@return boolean
local function roomBeside(f)
    local from = StandPoint(f.ped)
    local spot = Beside(f.ped, f.side)
    local room = LOCK_ROOM * PedSize(cache.ped).x
    local past = Beside(f.ped, f.side + (f.side > 0.0 and room or -room))
    if not Place.clear(from, past) or not Place.ground(spot) then return false end
    return f.lock ~= nil or Place.clear(StandPoint(cache.ped), spot)
end

---Arm in arm: attach to the partner from where the local ped stands now (the offset eases in, driveLocked); false when
---it may not be (busy, the two drawn at different sizes, no room beside them, either ped already attached to something)
---@param f FollowState
---@return boolean
local function lock(f)
    local ped = cache.ped
    if partnerBusy(f.ped) or IsEntityAttached(ped) or PedScale(ped) ~= PedScale(f.ped) or not roomBeside(f) then return false end
    local me = GetEntityCoords(ped)
    local rot = headingDiff(GetEntityHeading(ped), GetEntityHeading(f.ped))
    f.lock = { from = GetOffsetFromEntityGivenWorldCoords(f.ped, me.x, me.y, me.z), rot = rot, at = GetGameTimer(), settled = false, ped = ped, last = me, partnerAt = GetEntityCoords(f.ped) }
    releaseGait()
    return true
end

---@param f FollowState
---@param back? vector3 put the ped back here (the partner jumped away)
---@param ends? boolean walking along ends here (not a switch to the hand mid walk)
local function unlock(f, back, ends)
    local l = f.lock
    if not l then return end
    f.lock = nil
    -- the walk resumes from fresh readings (the locked frames did not keep them)
    f.partnerHeading, f.heading, f.partnerTurn = nil, nil, 0.0
    -- (only the attachment the lock made: not one another script made since)
    if DoesEntityExist(l.ped) and GetEntityAttachedTo(l.ped) == f.ped then
        -- the walk ends with the partner standing: the legs stop at once (input stops only ~100 ms before the stop
        -- lets go, so the walk's stop steps would carry the ped on once it is free)
        if ends and not moving(f.ped) then ForcePedMotionState(l.ped, MOTION_IDLE, false, 0, false) end
        DetachEntity(l.ped, true, false)
    end
    if back then SetEntityCoordsNoOffset(l.ped, back.x, back.y, back.z, false, false, false) end
end

---Arm in arm, every frame while walked along: the offset eases to the spot beside the partner, the gait follows theirs
---@param f FollowState
---@param now integer
local function driveLocked(f, now)
    local l = f.lock --[[@as FollowLock]]
    local partnerAt = GetEntityCoords(f.ped)
    if #(partnerAt - l.partnerAt) > LOCK_JUMP then return Follow.stop(false, l.last) end
    l.partnerAt = partnerAt
    if partnerBusy(f.ped) then
        -- both attached to each other (walking along started on both at once): the higher server id lets go
        if IsEntityAttachedToEntity(f.ped, cache.ped) and cache.serverId < f.sid then return end
        return Follow.stop()
    end
    -- my ped made anew, or another script detached it: lock again from where it stands
    if cache.ped ~= l.ped or (l.settled and not IsEntityAttachedToEntity(cache.ped, f.ped)) then
        f.lock = nil
        if not lock(f) then return Follow.stop() end
        l = f.lock --[[@as FollowLock]]
    end
    for i = 1, #LOCK_KEYS do DisableControlAction(0, LOCK_KEYS[i], true) end
    if not l.settled then
        local t = math.min((now - l.at) / LOCK_EASE_MS, 1.0)
        t = t * t * (3.0 - 2.0 * t)
        -- (an attach offset grows with a partner another script draws bigger or smaller)
        local off = l.from + (vector3(f.side / PedSize(f.ped).x, 0.0, 0.0) - l.from) * t
        -- to the partner's entity, not a bone: bone 0 is the root the walk turns and rolls every step, and at this
        -- distance it swung the ped 0.25 m back and forth, 0.15 m up and down and 10 degrees round
        AttachEntityToEntity(cache.ped, f.ped, -1, off.x, off.y, off.z, 0.0, 0.0, l.rot * (1.0 - t), false, false, false, false, 2, true)
        if t >= 1.0 then l.settled = true end
    end
    l.last = GetEntityCoords(cache.ped)
    -- the legs walk in place at the partner's gait, the way the ped faces (the attachment turns it); a partner that
    -- stands gets no input (GAIT_MS outlasts the ~200 ms a remote walking ped reads standing at times)
    local ped = f.ped
    local pace = IsPedSprinting(ped) and SPRINT or (IsPedRunning(ped) and RUN) or (IsPedWalking(ped) and WALK) or nil
    if pace then SimulatePlayerInputGait(cache.playerId, pace, GAIT_MS, GetEntityHeading(cache.ped), false, false) end
end

---Walking along may go on with this hand: still held by the partner, or let go while the two may take hands again and
---not too far apart
---@param f FollowState
---@param slot HandSlotBag|nil my slot of f.hand
---@return boolean
local function handOn(f, slot)
    if slot then return slot.s == f.sid end
    return Links:pendingWith(f.sid) and PairDistance(f.ped, cache.ped) <= PENDING_REACH
end

---Ends walking along (the ped and its arm clip are left as they are)
---@param letGo? boolean the hand let go (or the loops stopped): walking along may go on with this partner (resumed)
---@param back? vector3 arm in arm: put the ped back here as it is let go (the partner jumped away)
function Follow.stop(letGo, back)
    local f = following
    if not f then return end
    following = nil
    unlock(f, back, true)
    stoppedAt = GetGameTimer()
    -- (not after my own key, a stop of the partner, a step to another hand: those stay stopped)
    lastLead = letGo and { sid = f.sid, hand = f.hand, side = f.side, at = stoppedAt } or nil
    releaseGait()
    TriggerServerEvent("tgiann-hold-hands:follow", false)
end

---True while this pair lets go only further apart: one of the two walks along with the other, or the local player
---just started walking (the partner's follow signal is on its way)
---@param sid integer the partner
---@return boolean
function Follow.loose(sid)
    -- walking along: every partner held side by side (in a chain the one behind me catches up too)
    if following then return true end
    local now = GetGameTimer()
    if keys.downAt and now - keys.downAt < LEAD_LOOSE_MS then return true end
    if now - stoppedAt < STOP_LOOSE_MS or now - (quietFrom[sid] or 0) < STOP_LOOSE_MS then return true end
    return followsMe[sid] == true
end

---Walking along: the frame loop keeps running
---@return boolean
function Follow.active()
    return following ~= nil
end

---The partner's ped the local ped is attached to arm in arm, 0 when not locked
---@return integer
function Follow.lockedTo()
    return following ~= nil and following.lock ~= nil and following.ped or 0
end

---May the local player be walked along now (nothing else holds the ped)
---@return boolean
local function free()
    local ped = cache.ped
    local on = GetEntityAttachedTo(ped)
    return not cache.vehicle and Actions.canHold() and not IsPedCuffed(ped) and not IsPedUsingAnyScenario(ped)
        and not lib.progressActive()
        and (on == 0 or (following ~= nil and following.lock ~= nil and on == following.ped))
end

---The partner to walk along with: held side by side for a while (whichever way I look: I turn as I walk), their ped
---walking or running on this client, not walking along with me, no stop just before, not ahead of the spot beside them
---@param now integer
---@return { sid: integer, hand: Hand, ped: integer, side: number }|nil
local function leader(now)
    local r, l = sideSlots()
    if not r and not l then return nil end
    if now - stoppedAt < RESTART_MS or now - keys.upAt < QUIET_MS then return nil end
    local myPos = GetEntityCoords(cache.ped)
    for _, hand in ipairs(HANDS) do
        local slot = slotOf(r, l, hand)
        local ped = slot and PedOfServerId(slot.s) or 0
        if slot and ped ~= 0 and leads(ped) and not followsMe[slot.s]
            and now - (heldSince[slot.s] or now) >= SETTLE_MS and now - (quietFrom[slot.s] or 0) >= QUIET_MS then
            -- I hold their slot.h hand: I am on that side of them
            local side = HAND_SIDE[slot.h] * SideGap(cache.ped, ped)
            local spot, fwd = Beside(ped, side), PedForward(ped)
            if (spot.x - myPos.x) * fwd.x + (spot.y - myPos.y) * fwd.y >= -START_AHEAD then
                return { sid = slot.s, hand = hand, ped = ped, side = side }
            end
        end
    end
    return nil
end

---The partner of a walk along that stopped under RESUME_MS ago as the hand let go or the loops stopped (the server's
---"waiting" and "no longer waiting" each land apart from the hand): on with them while still walking, whatever my ped
---does. Held again (on either hand of mine: the hand facing them takes hold) or still waiting to be
---@param now integer
---@return { sid: integer, hand: Hand, ped: integer, side: number }|nil
local function resumed(now)
    local last = lastLead
    if not last or now - last.at >= RESUME_MS or followsMe[last.sid] then return nil end
    local ped = PedOfServerId(last.sid)
    if ped == 0 or not leads(ped) or PairDistance(ped, cache.ped) > PENDING_REACH then return nil end
    local r, l = sideSlots()
    if r and r.s == last.sid then return { sid = last.sid, hand = Hand.RIGHT, ped = ped, side = HAND_SIDE[r.h] * SideGap(cache.ped, ped) } end
    if l and l.s == last.sid then return { sid = last.sid, hand = Hand.LEFT, ped = ped, side = HAND_SIDE[l.h] * SideGap(cache.ped, ped) } end
    if Links:mySlot(last.hand) or not Links:pendingWith(last.sid) then return nil end
    return { sid = last.sid, hand = last.hand, ped = ped, side = last.side }
end

---Standing: the partner walks, walk along
---@param now integer
local function tryStart(now)
    if pressing() then return end
    local lead = resumed(now) or (not moving(cache.ped) and leader(now) or nil)
    if not lead or not free() then return end
    following = { sid = lead.sid, hand = lead.hand, ped = lead.ped, side = lead.side, mode = "keep", partnerSpeed = 0.0, partnerTurn = 0.0, rate = RATE_MAX }
    lastLead = nil
    TriggerServerEvent("tgiann-hold-hands:follow", lead.sid)
end

---Walking along, every frame: steer at the spot beside the partner, at their pace (see Pace above)
---@param now integer
local function drive(now)
    local f = following --[[@as FollowState]]
    if not DoesEntityExist(f.ped) then return Follow.stop() end
    -- arm in arm with the partner walked along: attached to them (a switch to the hand mid walk lets go of the lock)
    local slot = Links:mySlot(f.hand)
    if slot and slot.m and slot.s == f.sid then
        -- (no room beside them: walked along as a held hand would be, the guards let go once too far; tried again
        -- every LOOK_MS, each try casts rays)
        if not f.lock and now - (f.lockTryAt or 0) >= LOOK_MS then
            f.lockTryAt = now
            lock(f)
        end
        if f.lock then return driveLocked(f, now) end
    else
        unlock(f)
    end
    local me = GetEntityCoords(cache.ped)
    local fwd = PedForward(f.ped)
    local pos = GetEntityCoords(f.ped)
    local vp, vm = GetEntityVelocity(f.ped), GetEntityVelocity(cache.ped)
    local dt = GetFrameTime()
    local smooth = math.min(dt / SMOOTH_S, 1.0)
    -- only the partner's speed is smoothed; mine is read as it is, so a run is let go in time
    f.partnerSpeed = f.partnerSpeed + (vp.x * fwd.x + vp.y * fwd.y - f.partnerSpeed) * smooth
    local theirHeading = GetEntityHeading(f.ped)
    if f.partnerHeading and dt > 0.0 then
        local turned = headingDiff(theirHeading, f.partnerHeading)
        f.partnerTurn = f.partnerTurn + (turned / dt - f.partnerTurn) * smooth
    end
    f.partnerHeading = theirHeading
    local turn = math.abs(f.partnerTurn)
    -- my arc against theirs (a heading turning up is a left turn; f.side > 0: I walk on their right, outside of it)
    local arc = 1.0
    if f.partnerSpeed > MIN_TURN_SPEED then arc = 1.0 + f.side * math.rad(f.partnerTurn) / f.partnerSpeed end
    -- their side (right of a facing (x, y) is (y, -x)) and the way I am from them
    local sideDir = vector2(fwd.y, -fwd.x) * (f.side > 0.0 and 1.0 or -1.0)
    local cur = me.xy - pos.xy
    cur = #cur > 0.05 and cur / #cur or sideDir
    local straight = math.max(1.0 - turn / TURNING, 0.0)
    local dir = cur + (sideDir - cur) * (SWING + (1.0 - SWING) * straight)
    dir = #dir > 0.05 and dir / #dir or sideDir
    local trail = TRAIL * straight
    local apart = math.abs(f.side)
    local spot = vector3(pos.x + dir.x * apart - fwd.x * trail, pos.y + dir.y * apart - fwd.y * trail, pos.z)
    local behind = (spot.x - me.x) * fwd.x + (spot.y - me.y) * fwd.y
    local soon = behind + (f.partnerSpeed - (vm.x * fwd.x + vm.y * fwd.y)) * LOOK_S
    -- running goes by the whole way to the spot (a turn puts it ahead and to the side at once), not only along
    local gap = #(spot.xy - me.xy)
    if behind > 0.0 and gap > BEHIND then
        f.mode = "hurry"
    elseif behind < -AHEAD then
        f.mode = "wait"
    elseif (f.mode == "hurry" and soon < RUN_DONE) or (f.mode == "wait" and behind > -SETTLED) then
        f.mode = "keep"
    end
    local base = running(f.ped) and RUN or WALK
    local pace = base
    if f.mode == "hurry" then
        pace = base == RUN and SPRINT or RUN
    elseif f.mode == "wait" then
        pace = 0.0
    end
    -- the partner reads standing: no input at once (the stop itself waits STOP_MS for a false read)
    if f.stillSince then pace = 0.0 end
    local ease = math.min(dt / (turn > TURNING and TURN_EASE_S or EASE_S), 1.0)
    local target = 1.0
    if f.mode == "keep" then
        -- room to catch up above the arc as on a straight walk (RATE_MAX - 1), up to TURN_RATE_MAX
        local cap = math.min(TURN_RATE_MAX, math.max(RATE_MAX, arc + RATE_MAX - 1.0))
        target = math.max(RATE_MIN, math.min(cap, arc + soon * RATE_PER_M))
    end
    f.rate = f.rate + (target - f.rate) * ease
    SetPedMoveRateOverride(cache.ped, f.rate)
    if pace > 0.0 then
        local steer = STEER_AHEAD * math.max(1.0 - turn / STEER_TURN, STEER_MIN)
        local want = GetHeadingFromVector_2d(spot.x + fwd.x * steer - me.x, spot.y + fwd.y * steer - me.y)
        local heading = f.heading or GetEntityHeading(cache.ped)
        local diff = headingDiff(want, heading)
        heading = (heading + diff * math.min(ease * math.max(math.abs(diff) / TURN_FAST, 1.0), 1.0)) % 360.0
        f.heading = heading
        SimulatePlayerInputGait(cache.playerId, pace, GAIT_MS, heading, false, false)
    else
        ResetPlayerInputGait(cache.playerId)
    end
end

---Walking along, every LOOK_MS: still allowed, stop once the partner stood
---@param now integer
local function check(now)
    local f = following --[[@as FollowState]]
    local slot = Links:mySlot(f.hand)
    local other = Links:mySlot(OTHER_HAND[f.hand])
    -- the hand let go for good (released, or too far while it may take hold again), both hands now held face to face,
    -- the partner gone, the ped busy
    if not handOn(f, slot) then return Follow.stop(true) end
    if (other and other.s == f.sid) or PedOfServerId(f.sid) ~= f.ped or not free() then
        return Follow.stop()
    end
    if f.lock then
        if PedScale(cache.ped) ~= PedScale(f.ped) or not roomBeside(f) then return Follow.stop() end
    end
    -- both walking along with each other (their signals crossed on the way): the higher server id stops
    if followsMe[f.sid] and cache.serverId > f.sid then return Follow.stop() end
    if moving(f.ped) then
        f.stillSince = nil
        return
    end
    f.stillSince = f.stillSince or now
    if now - f.stillSince < STOP_MS then return end
    Follow.stop()
    local spot = Beside(f.ped, f.side)
    local off = #(spot.xy - GetEntityCoords(cache.ped).xy)
    if off > STEP_BACK then
        TaskGoStraightToCoord(cache.ped, spot.x, spot.y, spot.z, 1.0, STEP_BACK_MS, GetEntityHeading(f.ped), 0.1)
    end
end

---The local player's own movement keys while holding side by side (this client only)
---@param now integer
---@param held boolean
local function trackKeys(now, held)
    if held and not following and not cache.vehicle and pressing() then
        keys.downAt = keys.downAt or now
    elseif keys.downAt then
        keys.downAt, keys.upAt = nil, now
    end
end

---Every frame while something is held: a movement key gives the ped back at once; the one walking along is walked;
---every LOOK_MS the one standing looks whether to walk along and the one walking along checks it still may
function Follow.frame()
    local now = GetGameTimer()
    if following and pressingRaw() then Follow.stop() end
    local r, l = sideSlots()
    trackKeys(now, r ~= nil or l ~= nil)
    if now >= nextLook then
        nextLook = now + LOOK_MS
        if following then check(now) else tryStart(now) end
    end
    if following then drive(now) end
end

---Every slow tick while something is held
function Follow.tick()
    local now = GetGameTimer()
    -- the hand walked along by was let go (whatever the frame loop does): stop here too
    if following then
        if not handOn(following, Links:mySlot(following.hand)) then Follow.stop(true) end
    end
    local seen = {}
    for _, hand in ipairs(HANDS) do
        local slot = Links:mySlot(hand)
        if slot then
            seen[slot.s] = true
            -- a hand taken again after walking apart: nobody steps over, walking along may start at once
            heldSince[slot.s] = heldSince[slot.s] or (now - (pendingAt[slot.s] or -PENDING_MS) < PENDING_MS and now - SETTLE_MS or now)
        end
    end
    for sid in pairs(heldSince) do
        if not seen[sid] then heldSince[sid], quietFrom[sid] = nil, nil end
    end
    -- (a partner whose hand let go walks along on while the two may take hands again)
    for sid in pairs(followsMe) do
        if not seen[sid] and not Links:pendingWith(sid) then followsMe[sid] = nil end
    end
    -- waiting to be taken again; not while a hand of mine is held out: a pending partner may take that one, stepping
    -- over (a normal take, settle time)
    if Links:myOffer() then
        table.wipe(pendingAt)
    else
        local pending = Links:myPending()
        for i = 1, #pending do pendingAt[pending[i]] = now end
        for sid, at in pairs(pendingAt) do
            if now - at >= PENDING_MS then pendingAt[sid] = nil end
        end
    end
end

---Nothing held any more (the loops stop): stop walking along, forget every partner. pendingAt stays (it runs out on
---its own): on a hand taken again the server's "no longer waiting" lands before the new hand, the loops stop for that
---moment, and wiping it here made every hand taken again wait SETTLE_MS
function Follow.reset()
    Follow.stop(true)
    keys.downAt = nil
    table.wipe(followsMe)
    table.wipe(heldSince)
    table.wipe(quietFrom)
end

-- a partner started (true) or stopped (false) walking along with the local player
RegisterNetEvent("tgiann-hold-hands:follow", function(sid, on)
    if type(source) ~= "number" then return end
    sid = math.tointeger(sid)
    if not sid or type(on) ~= "boolean" then return end
    if not on and followsMe[sid] then quietFrom[sid] = GetGameTimer() end
    followsMe[sid] = on or nil
end)

AddEventHandler("onResourceStop", function(resource)
    if resource ~= cache.resource or not following then return end
    unlock(following, nil, true)
    releaseGait()
end)
