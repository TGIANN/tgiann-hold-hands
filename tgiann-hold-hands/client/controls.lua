-- Keys and the player command. Both come from the admin panel and are registered again when they change
-- (FiveM cannot remove a command: a renamed or turned off one does nothing until the next restart).

-- The menu key does both: a short press holds the hand out (or lowers it), holding it opens the hand menu (menu.lua).
-- Nothing works in a vehicle.

OnKeybinds(function()
    -- the keys are bound again (panel edit): a menu held open with the old key would never get its key up
    HandMenu.close()
    local keys = config.hands.keys
    SetKeybind("hands_take", keys.take, {
        description = t("KEYBIND_TAKE"),
        onPressed = Actions.take,
    })
    SetKeybind("hands_release", keys.release, {
        description = t("KEYBIND_RELEASE"),
        onPressed = function()
            if cache.vehicle then return end
            if Links:myOffer() then Actions.lowerOffer() end
            if Links:inBond() then Actions.release("all") end
        end,
    })
    SetKeybind("hands_menu", keys.menu, {
        description = t("KEYBIND_MENU"),
        onPressed = HandMenu.pressed,
        onReleased = HandMenu.released,
    })
end)

---@type table<string, Hand>
local HAND_WORDS <const> = { left = Hand.LEFT, right = Hand.RIGHT }

---@type table<string, fun(args: string[])>
local ACTIONS <const> = {
    [""] = function() Actions.toggleOffer() end,
    left = function() Actions.toggleOffer(Offer.LEFT) end,
    right = function() Actions.toggleOffer(Offer.RIGHT) end,
    both = function() Actions.toggleOffer(Offer.BOTH) end,
    arm = function() Actions.offerArm() end,
    release = function(args) Actions.release(HAND_WORDS[(args[2] or ""):lower()] or "all") end,
}

---@type table<string, true>
local registered = {}
---@type table<string, true>
local current = {}

---@param name string
---@param args string[]
local function onCommand(name, args)
    if not current[name] or cache.vehicle then return end
    local action = ACTIONS[(args[1] or ""):lower()]
    if not action then return Notify("COMMAND_UNKNOWN", "error", nil, name) end
    action(args)
end

local function registerCommands()
    local wanted = {}
    for _, name in ipairs(config.hands.commands or {}) do wanted[name] = true end
    for name in pairs(current) do
        if not wanted[name] then TriggerEvent("chat:removeSuggestion", "/" .. name) end
    end
    current = wanted

    for name in pairs(wanted) do
        if not registered[name] then
            registered[name] = true
            RegisterCommand(name, function(_, args) onCommand(name, args) end, false)
        end
        TriggerEvent("chat:addSuggestion", "/" .. name, t("COMMAND_HAND_HELP"), {
            { name = "action", help = t("COMMAND_HAND_ACTION") },
            { name = "hand", help = t("COMMAND_HAND_RELEASE") },
        })
    end
end

AdminPanel.OnReady(registerCommands)
AdminPanel.OnChange("settings", nil, registerCommands)
