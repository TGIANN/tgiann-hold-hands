-- Whether the local ped may be attached next to a partner (walking arm in arm, client/follow.lua): taking a hand checks
-- no line of sight, so without these a walk arm in arm took a ped through a wall, a door or bars, or over a ledge.
Place = {}

local SIGHT_FLAGS <const> = 1 | 2 | 16 -- map, vehicles, objects
-- a ped origin stands about 1.0 above the ground
local GROUND_MAX <const> = 1.4

---Nothing of the map, a vehicle or an object between the two ped origins. Synchronous: it runs inside the frame loop,
---where waiting for the result would skip the arm IK frames
---@param from vector3
---@param to vector3
---@return boolean
function Place.clear(from, to)
    ---@diagnostic disable-next-line: ox/raycast
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, SIGHT_FLAGS, cache.ped, 4)
    local status, hit = GetShapeTestResult(handle)
    -- (a test that did not finish counts as blocked)
    -- hit is a boolean: the manifest sets use_experimental_fxv2_oal (0 / 1 without it)
    return status == 2 and not hit
end

---Ground under a ped origin at `spot`, at standing height
---@param spot vector3
---@return boolean
function Place.ground(spot)
    local found, ground = GetGroundZFor_3dCoord(spot.x, spot.y, spot.z + 0.5, false)
    return found and spot.z >= ground and spot.z - ground <= GROUND_MAX
end
