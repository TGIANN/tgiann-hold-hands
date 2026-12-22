-- The arm that holds a hand side by side plays a clip of our own (stream/tgiann_hold_hands.ycd: hold_r, hold_l,
-- hold_lr), so the shoulder, elbow and wrist hang the way a real held arm does; the arm IK (render.lua) only closes
-- the last few centimetres between the two hands. Only the arm bones are keyed: the walk keeps the body and the free
-- arm. Played on the local ped only, the task reaches the other clients by itself.
-- A held out hand plays offer_r / offer_l / offer_lr (palm up; the IK alone
-- looked bad) while no hand is held; a
-- hand held out next to a held one stays on the IK (one upper body clip at a time).
-- hold_r and hold_l are not loops: their timeline is where the partner stands, from SCRUB.behind (the partner a step
-- behind) to SCRUB.ahead, so the arm and wrist turn with the partner. Every client holds them still and sets the time
-- itself for the peds it draws (scrub).

ArmPose = {}

local DICT <const> = "tgiann_hold_hands"
-- loop + upper body + secondary
local FLAG <const> = 49
local BLEND <const> = 3.0

-- the partner's distance ahead of me (metres) at the start and the end of hold_r / hold_l (the clips are keyed over this range)
local SCRUB <const> = { behind = -0.5, ahead = 0.5 }
-- a phase follows the partner this fast (share of the way per 1/60 s), so a step does not snap the arm
local SCRUB_FOLLOW <const> = 0.2
local CLIP_OF <const> = { [Hand.RIGHT] = "hold_r", [Hand.LEFT] = "hold_l" }
-- (an arm held out shows the giver's arm in arm clip)
local OFFER_CLIP <const> = {
    [Offer.RIGHT] = "offer_r",
    [Offer.LEFT] = "offer_l",
    [Offer.BOTH] = "offer_lr",
    [Offer.ARM_RIGHT] = "arm_give_r",
    [Offer.ARM_LEFT] = "arm_give_l",
}
-- arm in arm: the giver crooks the arm across the belly, the taker's hand lies on its forearm
local ARM_CLIP <const> = {
    [ArmRole.GIVE] = { [Hand.RIGHT] = "arm_give_r", [Hand.LEFT] = "arm_give_l" },
    [ArmRole.TAKE] = { [Hand.RIGHT] = "arm_take_r", [Hand.LEFT] = "arm_take_l" },
}
-- every clip of the dict
local ALL_CLIPS <const> = { "hold_r", "hold_l", "hold_lr", "hold_ff_a", "hold_ff_b", "offer_r", "offer_l", "offer_lr", "arm_give_l", "arm_give_r", "arm_take_l", "arm_take_r" }

---@type string|nil the clip playing now
local playing = nil
---@type table<integer, number> ped -> phase set last frame
local phases = {}

---The clip the local player's held hands want: side by side (a right hand holds a left one and the other way), or
---face to face (both hands with one partner: the lower server id holds the other's hands, hold_ff_a, the other is
---held, hold_ff_b; the same rule as a link's a end in render.lua). Not the same hand on both
---@return string|nil
local function wanted()
    if cache.vehicle then return nil end
    local r, l = Links:mySlot(Hand.RIGHT), Links:mySlot(Hand.LEFT)
    local face = Links:facePartner()
    if face then
        if not r or not l or r.h ~= Hand.LEFT or l.h ~= Hand.RIGHT then return nil end
        return cache.serverId < face and "hold_ff_a" or "hold_ff_b"
    end
    -- (a partner looking away from me: the hand shows as let go, render.lua)
    local right = r ~= nil and r.h == Hand.LEFT and not TurnedAway[r.s]
    local left = l ~= nil and l.h == Hand.RIGHT and not TurnedAway[l.s]
    -- arm in arm wins over a hand held on the other side (one upper body clip at a time: that hand stays on the IK)
    if right and r.m then return ARM_CLIP[r.m][Hand.RIGHT] end
    if left and l.m then return ARM_CLIP[l.m][Hand.LEFT] end
    if right and left then return "hold_lr" end
    if right then return "hold_r" end
    if left then return "hold_l" end
    local offer = not r and not l and Links:myOffer()
    return offer and OFFER_CLIP[offer] or nil
end

---@param clip string|nil
local function play(clip)
    local ped = cache.ped
    if playing and playing ~= clip then
        StopAnimTask(ped, DICT, playing, BLEND)
    end
    playing = clip
    if not clip then return end
    -- an older resource without the streamed dict: the arm stays on the IK alone
    if not DoesAnimDictExist(DICT) then return end
    lib.playAnim(ped, DICT, clip, BLEND, BLEND, -1, FLAG)
end

---Every slow tick while something is held: the clip follows the held hands, and comes back when something else
---(a ragdoll, another anim) stopped it
function ArmPose.update()
    for ped in pairs(phases) do
        if not DoesEntityExist(ped) then phases[ped] = nil end
    end
    local clip = wanted()
    if clip ~= playing then return play(clip) end
    if clip and DoesAnimDictExist(DICT) and not IsEntityPlayingAnim(cache.ped, DICT, clip, 3) and not IsPedRagdoll(cache.ped) then play(clip) end
end

function ArmPose.stop()
    play(nil)
    table.wipe(phases)
end

---Every frame, for a ped of a side by side pair near the camera: holds its hold_r / hold_l still at the time that
---matches where its partner stands (hold_lr, both hands, stays as it is)
---@param ped integer
---@param hand Hand the hand it holds with
---@param partner integer
---@param f vector3 the ped's forward vector, one metre long
---@param width number the ped's size.x (PedSize): the timeline is in metres at normal size
function ArmPose.scrub(ped, hand, partner, f, width)
    local clip = CLIP_OF[hand]
    if not IsEntityPlayingAnim(ped, DICT, clip, 3) then
        phases[ped] = nil
        return
    end
    local to = GetEntityCoords(partner) - GetEntityCoords(ped)
    local ahead = (to.x * f.x + to.y * f.y) / width
    -- (just under 1: the end of a looped clip may wrap to its start)
    local target = math.min(math.max((ahead - SCRUB.behind) / (SCRUB.ahead - SCRUB.behind), 0.0), 0.999)
    local last = phases[ped]
    -- the same share per 1/60 s at any frame rate
    local phase = last and last + (target - last) * (1.0 - (1.0 - SCRUB_FOLLOW) ^ (GetFrameTime() * 60.0)) or target
    phases[ped] = phase
    SetEntityAnimSpeed(ped, DICT, clip, 0.0)
    SetEntityAnimCurrentTime(ped, DICT, clip, phase)
end

-- a restart of the resource loses `playing` while the task keeps looping on the ped: every clip is stopped
AddEventHandler("onResourceStop", function(resource)
    if resource ~= cache.resource then return end
    for i = 1, #ALL_CLIPS do
        local clip = ALL_CLIPS[i]
        if IsEntityPlayingAnim(cache.ped, DICT, clip, 3) then StopAnimTask(cache.ped, DICT, clip, BLEND) end
    end
end)

---The ped holds this hand out with the offer clip (then the arm IK leaves it alone); false until the clip reaches
---a remote ped, or without the streamed dict
---@param ped integer
---@param offer Offer
---@return boolean
function ArmPose.offering(ped, offer)
    local clip = OFFER_CLIP[offer]
    return clip ~= nil and IsEntityPlayingAnim(ped, DICT, clip, 3)
end

---The streamed dict is there (the clips play; without it the arm IK does the whole job)
---@return boolean
function ArmPose.hasDict()
    return DoesAnimDictExist(DICT)
end

---The ped holds that arm crooked (the giver's arm in arm clip shows on it)
---@param ped integer
---@param hand Hand
---@return boolean
function ArmPose.giving(ped, hand)
    return IsEntityPlayingAnim(ped, DICT, ARM_CLIP[ArmRole.GIVE][hand], 3)
end
