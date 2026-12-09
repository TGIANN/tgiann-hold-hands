-- Pure geometry of holding hands (no natives, so it runs in tests). Every point is a vector3.
-- The hand targets are built from the two shoulders, which the arm IK never moves; aiming each hand at the other
-- hand would chase a target the IK itself keeps moving.
-- Every length below is for a freemode ped of normal size. A ped drawn bigger or smaller (its entity matrix scaled by
-- another script) has its body lengths times its size: the functions take that size, vector2(across, up) = the length
-- of the matrix's forward and up axes (a ped scale script may widen a ped more than it makes it taller); nil = normal.

HandsGrip = {}

local sqrt <const> = math.sqrt
local min <const> = math.min
local max <const> = math.max
local abs <const> = math.abs

local NORMAL <const> = vector2(1.0, 1.0)

-- the hands never hang closer than this below the shoulders (arms stretched out to the side)
local MIN_DROP <const> = 0.08

---@param v vector3
---@return number
local function flatLength(v)
    return sqrt(v.x * v.x + v.y * v.y)
end

---Unit vector of v on the ground plane; zero when v is (nearly) vertical
---@param v vector3
---@return vector3
local function flatUnit(v)
    local len = flatLength(v)
    if len < 0.0001 then return vector3(0.0, 0.0, 0.0) end
    return vector3(v.x / len, v.y / len, 0.0)
end

-- a hand target never sits further than this from its shoulder: the arm is 0.533 from the shoulder joint to the wrist
-- (mp_m and mp_f), and a target past it locks the arm straight and the game's IK flips the elbow from frame to frame
-- (the hands bobbed)
local MAX_REACH <const> = 0.52
-- a hand crosses at most this far towards the other side of the body
local MIN_SIDE <const> = -0.06
-- a hand hanging beside the hip stays this far out of its shoulder joint (the joint is about 0.2 m from the body's
-- middle, the hip about 0.17): further in, the hand and the arm went into the own body (skin to
-- skin 3-6 mm at 0.52 m apart before, 25-50 mm now). Only a hand
-- CLEAR_AHEAD in front of the shoulder, clear of the thigh, may come in as far as MIN_SIDE
local SIDE_CLEAR <const> = 0.05
local CLEAR_AHEAD <const> = { from = 0.08, to = 0.2 }
-- a hand reaching forward (one walking in front leads the other by the hand) may come this much further across, in
-- front of the belly: the arm makes an L instead of stopping at the side. Not side by side: there
-- the hand crossing in front of the own body read as wrong
local FORWARD_ACROSS <const> = 0.2
-- a hand that comes across the body stays this far in front of the shoulder, clear of the belly (it went into the
-- body; the belly is about 0.17 m in front of the shoulder joint)
local ACROSS_AHEAD <const> = 0.28
-- a hand goes at most this far behind the shoulder (one that holds someone walking a step behind hangs back with the
-- arm nearly straight)
local MIN_AHEAD <const> = -0.3

---A hand target moved to where the arm reaches it without twisting the shoulder: on the hand's own side of the body,
---not behind the shoulder, within arm's length. Height is kept (only the length clamp scales it).
---@param shoulder vector3
---@param forward vector3 the ped's forward vector
---@param side number 1 for the right hand, -1 for the left
---@param target vector3
---@param sideBySide? boolean the hand stays on its own side of the body (no FORWARD_ACROSS), clear of the hip
---@param size? vector2 the ped's size: the limits are worked out at normal size
---@return vector3
function HandsGrip.clampReach(shoulder, forward, side, target, sideBySide, size)
    size = size or NORMAL
    local f = flatUnit(forward)
    -- right of a forward (x, y) on the ground plane is (y, -x)
    local rx, ry = f.y, -f.x
    local v = target - shoulder
    local ahead0, lateral0 = (v.x * f.x + v.y * f.y) / size.x, (v.x * rx + v.y * ry) * side / size.x
    local ahead = max(ahead0, MIN_AHEAD)
    local lateral
    if sideBySide then
        local inward = min(max((ahead - CLEAR_AHEAD.from) / (CLEAR_AHEAD.to - CLEAR_AHEAD.from), 0.0), 1.0)
        lateral = max(lateral0, SIDE_CLEAR + (MIN_SIDE - SIDE_CLEAR) * inward)
    else
        lateral = max(lateral0, MIN_SIDE - FORWARD_ACROSS * min(max((ahead - 0.1) / 0.3, 0.0), 1.0))
    end
    if lateral < MIN_SIDE then ahead = max(ahead, ACROSS_AHEAD) end
    local up = v.z / size.y
    if ahead ~= ahead0 or lateral ~= lateral0 then
        -- a hand held back at the limit keeps the arm's length: it swings down instead of the elbow folding (one
        -- walking away ahead bent the arm at the elbow)
        local reach = min(sqrt(ahead0 * ahead0 + lateral0 * lateral0 + up * up), MAX_REACH)
        local rest = reach * reach - ahead * ahead - lateral * lateral
        if rest > 0.0 and up <= 0.0 then up = -sqrt(rest) end
    end
    local len = sqrt(ahead * ahead + lateral * lateral + up * up)
    if len > MAX_REACH then
        local k = MAX_REACH / len
        ahead, lateral, up = ahead * k, lateral * k, up * k
    end
    lateral = lateral * side
    return shoulder + vector3((f.x * ahead + rx * lateral) * size.x, (f.y * ahead + ry * lateral) * size.x, up * size.y)
end

-- Side by side (a right hand holding a left one): where the left wrist sits from the right one in the pair's heading.
-- The hold of the holding hands pose put on the freemode arms: LEFT_FROM_RIGHT
-- comes from that fit, like the clips (change them together);
-- SIDE_ARM and SIDE_FORWARD were tuned in game after it
local LEFT_FROM_RIGHT <const> = { right = 0.1078, ahead = -0.0379, up = 0.0237 }
local PAIR_LENGTH <const> = sqrt(LEFT_FROM_RIGHT.right ^ 2 + LEFT_FROM_RIGHT.ahead ^ 2 + LEFT_FROM_RIGHT.up ^ 2)
-- each arm reaches this far from its shoulder to the grip (an arm is about 0.533 m to the wrist): both elbows bend the
-- same little, also when one of the two walks a step ahead
local SIDE_ARM <const> = 0.515
-- the grip sits this far forward of the line between the two shoulders. SIDE_ARM / SIDE_FORWARD: the arms hang loose,
-- about 30 degrees at the elbow (the first fit, 0.461 / 0.096, bent them 60 with the hands lifted)
local SIDE_FORWARD <const> = 0.05
-- one walking a step ahead (AHEAD_FULL or more): the arms reach AHEAD_ARM, nearly straight (bent elbows looked wrong
-- reaching forward); under MAX_REACH, so the elbow never locks
local AHEAD_ARM <const> = 0.518
local AHEAD_FULL <const> = 0.4
-- two standing close: per metre the shoulders lack for both hands to hang clear beside the hips (SIDE_CLEAR), the grip
-- goes this much further forward, in front of the thighs (a hand went into a body)
local CLOSE_FORWARD <const> = 1.5
local CLOSE_WIDTH <const> = 2.0 * SIDE_CLEAR + abs(LEFT_FROM_RIGHT.right)
-- the shoulder joints stand this far above the feet at normal size (measured 1.41 right, 1.45 left; a ped scale
-- script keeps the feet on the ground, so it is this times the height)
local SHOULDER_HEIGHT <const> = 1.43

---The grip point side by side: a little forward of the two shoulders, SIDE_ARM from both of them (each times its ped's
---height; the arm clips are authored from the same maths), the lower of the two such points: halfway between two of
---the same size, as low as SIDE_ARM puts it under the middle of the two shoulders
---@param shoulderA vector3
---@param shoulderB vector3
---@param forwardA vector3
---@param forwardB vector3
---@param sizeA? vector2
---@param sizeB? vector2
---@return vector3
function HandsGrip.sidePoint(shoulderA, shoulderB, forwardA, forwardB, sizeA, sizeB)
    sizeA, sizeB = sizeA or NORMAL, sizeB or NORMAL
    local wide, high = (sizeA.x + sizeB.x) * 0.5, (sizeA.y + sizeB.y) * 0.5
    local across = shoulderB - shoulderA
    local u = flatUnit(across)
    local nx, ny = -u.y, u.x
    if nx * (forwardA.x + forwardB.x) + ny * (forwardA.y + forwardB.y) < 0.0 then nx, ny = -nx, -ny end
    local flat = flatLength(across)
    local f = flatUnit(forwardA + forwardB)
    local along = abs(across.x * f.x + across.y * f.y)
    local width = abs(across.x * f.y - across.y * f.x)
    local arm = SIDE_ARM + (AHEAD_ARM - SIDE_ARM) * min(along / (AHEAD_FULL * wide), 1.0)
    local forward = SIDE_FORWARD * wide + max(CLOSE_WIDTH * wide - width, 0.0) * CLOSE_FORWARD
    -- the two arms in the upright plane through both shoulders (the step forward taken off), A at (0, 0) and B at
    -- (flat, dz), where the two circles cross: the lower crossing (two too far apart: MIN_DROP under the line between).
    -- dz is the height difference the two sizes make, not the bones' own: two walking bob out of step, and the grip
    -- then swung sideways with every step. The bones' own difference is spread along the way between the two after
    local ra2 = max((arm * sizeA.y) ^ 2 - forward * forward, 0.0)
    local rb2 = max((arm * sizeB.y) ^ 2 - forward * forward, 0.0)
    local dz = SHOULDER_HEIGHT * (sizeB.y - sizeA.y)
    local d2 = flat * flat + dz * dz
    local x, up = 0.0, -sqrt(ra2)
    if d2 > 0.00000001 then
        local d = sqrt(d2)
        local a = (ra2 - rb2 + d2) / (2.0 * d)
        local h = sqrt(max(ra2 - a * a, (MIN_DROP * high) ^ 2))
        local s, t = a / d, h / d
        x, up = flat * s + dz * t, dz * s - flat * t
    end
    local share = flat > 0.0001 and x / flat or 0.5
    return vector3(shoulderA.x + u.x * x + nx * forward, shoulderA.y + u.y * x + ny * forward,
        shoulderA.z + up + (across.z - dz) * share)
end

---The two wrist targets side by side: the grip point moved where both arms reach it (each clamp pulls it toward one
---shoulder; a few rounds settle between them), then the two wrists set around it the way the clips hold them
---@param point vector3 the grip point (sidePoint)
---@param shoulderA vector3
---@param forwardA vector3
---@param sideA number 1 when A holds with the right hand
---@param shoulderB vector3
---@param forwardB vector3
---@param sideB number
---@param sizeA? vector2
---@param sizeB? vector2
---@return vector3 targetA
---@return vector3 targetB
function HandsGrip.sideTargets(point, shoulderA, forwardA, sideA, shoulderB, forwardB, sideB, sizeA, sizeB)
    sizeA, sizeB = sizeA or NORMAL, sizeB or NORMAL
    local p = point
    for _ = 1, 3 do
        p = HandsGrip.clampReach(shoulderA, forwardA, sideA, p, true, sizeA)
        p = HandsGrip.clampReach(shoulderB, forwardB, sideB, p, true, sizeB)
    end
    -- the pair's mean heading, so neither one's turn alone twists the hands round each other
    local sum = vector3(forwardA.x + forwardB.x, forwardA.y + forwardB.y, 0.0)
    local f = flatLength(sum) > 0.5 and flatUnit(sum) or flatUnit(sideA > 0 and forwardA or forwardB)
    local o = LEFT_FROM_RIGHT
    local mean = (sizeA + sizeB) * 0.5
    local half = vector3((f.y * o.right + f.x * o.ahead) * mean.x, (-f.x * o.right + f.y * o.ahead) * mean.x, o.up * mean.y) * 0.5
    local right, left = p - half, p + half
    local ta, tb = right, left
    if sideA < 0 then ta, tb = left, right end
    return HandsGrip.clampReach(shoulderA, forwardA, sideA, ta, true, sizeA),
        HandsGrip.clampReach(shoulderB, forwardB, sideB, tb, true, sizeB)
end

---How far apart the two arms' targets are side by side beyond the way the clips hold the hands (metres): the arms
---reach these targets, so this is the gap seen between the hands once neither arm reaches the other (a bone read
---gives the hand before the arm IK and cannot show it)
---@return number
function HandsGrip.sideGap(shoulderA, forwardA, sideA, shoulderB, forwardB, sideB, sizeA, sizeB)
    sizeA, sizeB = sizeA or NORMAL, sizeB or NORMAL
    local ta, tb = HandsGrip.sideTargets(HandsGrip.sidePoint(shoulderA, shoulderB, forwardA, forwardB, sizeA, sizeB),
        shoulderA, forwardA, sideA, shoulderB, forwardB, sideB, sizeA, sizeB)
    return max(#(ta - tb) - PAIR_LENGTH * (sizeA.x + sizeB.x) * 0.5, 0.0)
end

-- Face to face, both hands (a pose pair fitted at 0.45 m apart, like the
-- clips hold_ff_a / hold_ff_b). A is the end that reaches and holds the
-- other's hands from outside (link.a, the lower server id), B is held. Keyed by A's hand, in A's frame: the grip point
-- from the middle of the pair's two shoulders, and B's wrist from A's
local FACE_POINT <const> = { [Hand.RIGHT] = { right = 0.0694, ahead = -0.0045, up = -0.4306 }, [Hand.LEFT] = { right = -0.0667, ahead = -0.0658, up = -0.4396 } }
local FACE_PAIR <const> = { [Hand.RIGHT] = { right = 0.0685, ahead = 0.1194, up = 0.0434 }, [Hand.LEFT] = { right = -0.0220, ahead = 0.1689, up = 0.0831 } }

---The two wrist targets of one pair of a face to face hold
---@param shoulderA vector3 the shoulder of A's holding hand
---@param shoulderB vector3
---@param forwardA vector3
---@param handA Hand
---@param size? vector2 the mean size of the two
---@return vector3 targetA
---@return vector3 targetB
function HandsGrip.faceTargets(shoulderA, shoulderB, forwardA, handA, size)
    size = size or NORMAL
    local f = flatUnit(forwardA)
    local rx, ry = f.y, -f.x
    local function inA(o)
        return vector3((rx * o.right + f.x * o.ahead) * size.x, (ry * o.right + f.y * o.ahead) * size.x, o.up * size.y)
    end
    local p = (shoulderA + shoulderB) * 0.5 + inA(FACE_POINT[handA])
    local half = inA(FACE_PAIR[handA]) * 0.5
    return p - half, p + half
end

-- two holding one hand each are drawn side by side (arm clips, sideTargets, the arm-target let go) while they look
-- less than 90 degrees apart
local SAME_WAY <const> = 0.0

---True while two holding hands look about the same way (side by side)
---@param forwardA vector3
---@param forwardB vector3
---@return boolean
function HandsGrip.sameWay(forwardA, forwardB)
    return forwardA.x * forwardB.x + forwardA.y * forwardB.y >= SAME_WAY
end

---Which of my hands faces a point: the right one when the point is on my right side
---@param selfPos vector3
---@param forward vector3
---@param point vector3
---@return Hand
function HandsGrip.sideOf(selfPos, forward, point)
    local to = point - selfPos
    -- right of a forward (x, y) on the ground plane is (y, -x)
    local right = to.x * forward.y - to.y * forward.x
    return right >= 0.0 and Hand.RIGHT or Hand.LEFT
end

---A length as it would be at normal size: across divided by the ped's size.x, up by its size.y
---@param v vector3
---@param size vector2
---@return number
function HandsGrip.normalLength(v, size)
    local x, y, z = v.x / size.x, v.y / size.x, v.z / size.y
    return sqrt(x * x + y * y + z * z)
end

---Arm in arm: where the taker's wrist goes on the giver's forearm (ARM_CONTACT)
---@param elbow vector3 the giver's forearm bone
---@param wrist vector3 the giver's hand bone
---@param forward vector3 the giver's forward vector
---@param side number the giver's arm: right +1, left -1
---@param size? vector2 the giver's size
---@return vector3
function HandsGrip.armContact(elbow, wrist, forward, side, size)
    size = size or NORMAL
    local c = ARM_CONTACT
    local f = flatUnit(forward)
    local right = vector3(f.y, -f.x, 0.0)
    return elbow + (wrist - elbow) * c.t + (right * (c.right * -side) + f * c.ahead) * size.x + vector3(0.0, 0.0, c.up * size.y)
end
