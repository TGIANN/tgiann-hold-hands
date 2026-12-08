-- Key binds whose keys come from the admin panel. FiveM cannot remove a key mapping, so a changed key turns the old
-- bind off and registers a new one named after the key: its default key applies to every player (one who set that
-- bind to another key in the GTA settings keeps it). The old bind is gone after the next restart.
if lib.context ~= "client" then return end

---@type table<string, CKeybind> id -> the bind in use
local binds = {}
---@type table<string, CKeybind> bind name -> bind (going back to a key turns its old bind on again)
local created = {}
---@type fun()[]
local binders = {}

---Name of a bind as FiveM knows it (for the key label of a prompt)
---@param id string
---@param key string
---@return string
function KeybindName(id, key)
    return ("%s_%s"):format(id, key)
end

---@param id string stable part of the bind name ("hands_offer")
---@param key string|false|nil the key (input mapper id, "H"); nil / false = no bind
---@param props { description: string, onPressed?: fun(), onReleased?: fun() }
function SetKeybind(id, key, props)
    local name = key and KeybindName(id, key) or nil
    local current = binds[id]
    if current and current.name == name then return end
    if current then current:disable(true) end
    binds[id] = nil
    if not name then return end

    local bind = created[name]
    if bind then
        bind:disable(false)
    else
        bind = lib.addKeybind({ name = name, description = props.description, defaultKey = key, onPressed = props.onPressed, onReleased = props.onReleased })
        created[name] = bind
    end
    binds[id] = bind
end

---The key a player sees for a bind (their own GTA settings key when they changed it)
---@param id string
---@param key string
---@return string
function KeyLabel(id, key)
    return tgiLib.GetKeybindLabel(KeybindName(id, key), key)
end

---A feature's binds: set once the settings are loaded and again after every settings edit.
---@param fn fun()
function OnKeybinds(fn)
    binders[#binders + 1] = fn
end

local function bindAll()
    for _, fn in ipairs(binders) do fn() end
end

AdminPanel.OnReady(bindAll)
AdminPanel.OnChange("settings", nil, bindAll)
