-- While the local player holds a hand: no sprinting or jumping unless the admin panel allows it. A player who stands
-- still walks along with a partner who walks (client/follow.lua); a partner who gets too far lets go
-- (client/guards.lua).

local SPRINT <const> = 21
local JUMP <const> = 22

Movement = {}

---@param s HandsSettings
function Movement.frame(s)
    if not Links:hasServerLinks() then return end
    if not s.sprint then DisableControlAction(0, SPRINT, true) end
    if not s.jump then DisableControlAction(0, JUMP, true) end
end
