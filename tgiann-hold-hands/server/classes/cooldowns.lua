-- A cooldown per action and player (actions that reach other players)

---@class HandsCooldownMap : OxClass
---@field last table<string, table<integer, integer>> action -> player -> game timer it was last allowed
HandsCooldownMap = Class("HandsCooldownMap")

function HandsCooldownMap:constructor()
    self.last = {}
end

---False while the player must still wait before doing this action again
---@param src integer
---@param action string
---@param ms integer
---@return boolean
function HandsCooldownMap:ready(src, action, ms)
    local list = self.last[action]
    if not list then
        list = {}
        self.last[action] = list
    end
    local now = GetGameTimer()
    if list[src] and now - list[src] < ms then return false end
    list[src] = now
    return true
end

---@param src integer
function HandsCooldownMap:forget(src)
    for _, list in pairs(self.last) do list[src] = nil end
end

HandsCooldowns = HandsCooldownMap:new()
