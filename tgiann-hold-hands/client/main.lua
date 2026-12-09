ClientState = {
    dead = false, -- from tgiann-lib's tgiLib:playerdead event (never poll IsEntityDead)
}

-- the player's death state from tgiann-lib (also fired with false on revive)
AddEventHandler("tgiLib:playerdead", function(dead)
    ClientState.dead = dead and true or false
end)

---Arm in arm: where the taker's hand goes on the giver's forearm
---@param giver integer ped
---@param hand Hand the giver's arm
---@return vector3
function ArmContact(giver, hand)
    return HandsGrip.armContact(BoneAt(giver, FOREARM_BONE[hand]), BoneAt(giver, HAND_BONE[hand]), PedForward(giver),
        HAND_SIDE[hand], PedSize(giver))
end

local NORMAL <const> = vector2(1.0, 1.0)

---@type table<integer, vector2> server id -> size, read from the bag once and then kept by its change handler
local sizes = {}

---A player left: their size is read again if the id comes back
---@param sid integer
function ForgetPedSize(sid)
    sizes[sid] = nil
end

---@diagnostic disable-next-line: param-type-mismatch
AddStateBagChangeHandler(PED_SCALE_BAG, nil, function(bagName, _, value)
    local sid = tonumber(bagName:match("^player:(%d+)$"))
    if sid then sizes[sid] = PedScaleOf(value) end
end)

-- each ped's PedFrame, read once a frame
---@type table<integer, PedFrame>
local frames = {}

---The size a player's ped scale script gives it, vector2(1.0, 1.0) for normal: x = across (forward and right), y = the
---height. From the ped scale bag, not the entity matrix: while the ped moves, the game rebuilds its matrix at normal
---size every frame before the scale script draws it smaller or bigger, so a matrix read gives either size by script
---order. Not always the size it is drawn at (PedSize)
---@param ped integer
---@return vector2
function PedScale(ped)
    if not IsPedAPlayer(ped) then return NORMAL end
    local sid = GetPlayerServerId(NetworkGetPlayerIndexFromPed(ped))
    local size = sizes[sid]
    if not size then
        size = PedScaleOf(Player(sid).state[PED_SCALE_BAG])
        sizes[sid] = size
    end
    return size
end

---How big a ped is drawn, vector2(1.0, 1.0) for normal (x across, y the height): its PedScale, or while attached to
---an entity (a vehicle seat, another ped, another script's carry) its parent's size: the game builds an attached
---ped's matrix from the parent's after the scale script writes it
---@param ped integer
---@return vector2
function PedSize(ped)
    local now, at = GetFrameCount(), ped
    for _ = 1, 4 do
        -- (read once a frame through PedFrame on the per-frame paths)
        local fr = frames[at]
        if fr and fr.frame == now then return fr.size end
        local parent = GetEntityAttachedTo(at)
        if parent == 0 then return PedScale(at) end
        if not IsEntityAPed(parent) then return NORMAL end
        at = parent
    end
    -- two attached to each other (both started walking along at once, client/follow.lua lets go of one)
    return PedScale(ped)
end

---@class PedFrame
---@field f vector3 facing, one metre long
---@field r vector3 to the right, one metre long
---@field u vector3 up, one metre long
---@field pos vector3 the matrix's origin as read
---@field base vector3 the point the ped is drawn bigger or smaller around: its origin one size lower (on its feet)
---@field size vector2 PedSize
---@field rebuilt boolean the game rebuilt the matrix at normal size this frame (the ped moves): its bone reads and its
---arm IK are at normal size around base, and the ped is drawn `size` times that around base
---@field ikAtBase boolean its arm IK works at normal size around base: rebuilt, or scaled itself and attached (arm in
---arm: the scale script still writes its matrix, which is not drawn but moves the IK; its bones read at the drawn size)
---@field frame integer

local prunedAt = 0

---The unit offsets of a bone, read along `axis`: the size the game's bone cache is at along that axis
---@param ped integer
---@param axis vector3 one metre long
---@return number
local function cacheScale(ped, axis)
    local bone = SHOULDER_BONE[Hand.RIGHT]
    local at = GetPedBoneCoords(ped, bone, 0.0, 0.0, 0.0)
    local a = GetPedBoneCoords(ped, bone, 1.0, 0.0, 0.0) - at
    local b = GetPedBoneCoords(ped, bone, 0.0, 1.0, 0.0) - at
    local c = GetPedBoneCoords(ped, bone, 0.0, 0.0, 1.0) - at
    local da = a.x * axis.x + a.y * axis.y + a.z * axis.z
    local db = b.x * axis.x + b.y * axis.y + b.z * axis.z
    local dc = c.x * axis.x + c.y * axis.y + c.z * axis.z
    return math.sqrt(da * da + db * db + dc * dc)
end

---A ped's frame this frame (read once a frame)
---@param ped integer
---@return PedFrame
function PedFrame(ped)
    local now = GetFrameCount()
    local cached = frames[ped]
    if cached and cached.frame == now then return cached end
    if now - prunedAt > 600 then
        -- peds gone for a while (out of scope, re-streamed under a new handle)
        prunedAt = now
        for handle, old in pairs(frames) do
            if now - old.frame > 300 then frames[handle] = nil end
        end
        cached = frames[ped]
    end
    local f, r, u, pos = GetEntityMatrix(ped)
    local size = PedSize(ped)
    local rebuilt = false
    if size ~= NORMAL then
        -- the bone cache is at the drawn size while the ped stands, at 1.0 while it moves; measured along the axis
        -- the size changes most (height, or the width when only the weight differs)
        local useUp = math.abs(size.y - 1.0) >= math.abs(size.x - 1.0)
        local axis, drawn = useUp and u / #u or f / #f, useUp and size.y or size.x
        local k = cacheScale(ped, axis)
        rebuilt = math.abs(k - 1.0) < math.abs(k - drawn)
    end
    local frame = cached or {}
    frame.f, frame.r, frame.u, frame.pos = f / #f, r / #r, u / #u, pos
    frame.base = pos - u
    frame.size, frame.rebuilt, frame.frame = size, rebuilt, now
    frame.ikAtBase = rebuilt or (size ~= NORMAL and PedScale(ped) ~= NORMAL and IsEntityAttached(ped))
    frames[ped] = frame
    return frame
end

---Where a bone is drawn: GetPedBoneCoords, moved to the drawn size while the ped moves (PedFrame.rebuilt)
---@param ped integer
---@param bone integer
---@return vector3
function BoneAt(ped, bone)
    local at = GetPedBoneCoords(ped, bone, 0.0, 0.0, 0.0)
    local fr = PedFrame(ped)
    if not fr.rebuilt then return at end
    local f, r, u, size = fr.f, fr.r, fr.u, fr.size
    local d = at - fr.base
    return fr.base + f * ((d.x * f.x + d.y * f.y + d.z * f.z) * size.x) + r * ((d.x * r.x + d.y * r.y + d.z * r.z) * size.x)
        + u * ((d.x * u.x + d.y * u.y + d.z * u.z) * size.y)
end

---The point to give the arm IK so the hand is drawn at `target`. Standing, the IK takes the target's offset from the
---ped into its frame through the scaled matrix and the skeleton is drawn scaled once more: the offset is divided by
---the size squared. Moving, the IK works at normal size around base: the offset from base is divided by the size once.
---Attached and scaled itself (arm in arm, the same size as the parent), its IK too works around base; a normal ped
---attached to a bigger or smaller one is as standing, one scaled and attached to a normal ped or object is at normal size
---(Actions.canHold lets go of both)
---@param ped integer
---@param target vector3
---@return vector3
function IkTarget(ped, target)
    local fr = PedFrame(ped)
    local size = fr.size
    if size == NORMAL then return target end
    local f, r, u = fr.f, fr.r, fr.u
    local from, sx, sy = fr.pos, size.x * size.x, size.y * size.y
    if fr.ikAtBase then from, sx, sy = fr.base, size.x, size.y end
    local d = target - from
    return from + f * ((d.x * f.x + d.y * f.y + d.z * f.z) / sx) + r * ((d.x * r.x + d.y * r.y + d.z * r.z) / sx)
        + u * ((d.x * u.x + d.y * u.y + d.z * u.z) / sy)
end

---The mean width of two peds (1.0 for two of normal size): distances between a pair are for normal size, times this
---@param a integer
---@param b integer
---@return number
function PairWidth(a, b)
    return (PedSize(a).x + PedSize(b).x) * 0.5
end

---Side by side, how far apart two peds' centres stand: SIDE_GAP at normal size, times the two's mean width
---@param a integer
---@param b integer
---@return number
function SideGap(a, b)
    return SIDE_GAP * PairWidth(a, b)
end

---A ped's feet: its origin one matrix up axis lower (an origin stands as high over the feet as the ped is drawn tall;
---right whichever matrix the read gives while it moves)
---@param ped integer
---@return vector3
function PedFeet(ped)
    local fr = frames[ped]
    if fr and fr.frame == GetFrameCount() then return fr.base end
    local _, _, u, pos = GetEntityMatrix(ped)
    return pos - u
end

---How far apart two peds stand, feet to feet, in their mean width (metres for two of normal size)
---@param a integer
---@param b integer
---@return number
function PairDistance(a, b)
    return #(PedFeet(a) - PedFeet(b)) / PairWidth(a, b)
end

---Where the origin of a normal size ped stands over this ped's feet: 1.0 up (a ped drawn bigger or smaller has its
---own origin as high as it is tall, and while it moves the matrix read gives either height by script order)
---@param ped integer
---@return vector3
function StandPoint(ped)
    local fr = PedFrame(ped)
    return fr.base + fr.u
end

---The point `side` metres to a ped's right (left when negative), at a normal ped origin's height over its feet (Place
---checks the ground and the line of sight from there). Not GetOffsetFromEntityInWorldCoords: its offset grows with a
---ped another script draws bigger or smaller
---@param ped integer
---@param side number
---@return vector3
function Beside(ped, side)
    return StandPoint(ped) + PedFrame(ped).r * side
end

---The way a ped faces, one metre long (GetEntityForwardVector is as long as a scaled ped is wide)
---@param ped integer
---@return vector3
function PedForward(ped)
    local f = GetEntityForwardVector(ped)
    return f / #f
end

---The ped of a player on this client, 0 when the player is not in scope (GetPlayerPed(-1) would be the local ped)
---@param sid integer
---@return integer
function PedOfServerId(sid)
    if sid == cache.serverId then return cache.ped end
    local player = GetPlayerFromServerId(sid)
    if player == -1 then return 0 end
    local ped = GetPlayerPed(player)
    return DoesEntityExist(ped) and ped or 0
end
