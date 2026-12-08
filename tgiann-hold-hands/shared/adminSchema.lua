-- Admin panel of the script (tgiann-lib admin lib). `files` is the data model the server checks every edit against,
-- `tabs` is what the panel shows. Labels and hints are language keys (languages/*.lua). Opened with /<config.adminCommand>.

local BOOL = { type = "bool" }
-- a keyboard key of a key bind (input mapper KEYBOARD id: "H", "PAGEUP"); picked from a list in the panel
local KEY = { type = "name", max = 24, pattern = "^[%w_]+$", err = "ADMIN_ERR_KEY" }
local COMMANDS = { type = "names", max = 32, pattern = "^[^%s/]+$", err = "ADMIN_ERR_COMMAND" }

---@param fields table
---@param extra? table
---@return table
local function obj(fields, extra)
    local spec = { type = "object", fields = fields }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return spec
end

-- metres: the panel limits, the checks and the rings of the world tool (client/adminPanel.lua)
---@type table<"take"|"apart"|"rejoin", { min: number, max: number }>
HandsDistanceRange = {
    take = { min = 0.8, max = 3.0 },
    apart = { min = 0.3, max = 1.2 },
    rejoin = { min = 0.2, max = 1.0 },
}

---@type HandsSettingsRecord
HandsDefaults = {
    distances = { take = 1.6, apart = 0.6, rejoin = 0.55 },
    movement = { sprint = false, jump = false },
    release = { weapon = true, offerTimeout = 30, rejoinWindow = 6, rejoinDelay = 400 },
    features = { arm = true },
    ik = { flags = 1, blendIn = 250, blendOut = 300 },
    keys = { take = "E", release = "X", menu = "K" },
    -- when the menu key shows at the bottom right: "always" or "holding" (only while a hand is held or held out)
    hints = { menu = "always" },
    commands = { active = true, names = { "hand" } },
}

AdminPanel.Define({
    version = 1,
    title = "ADMIN_TITLE",
    icon = "hand-holding",
    command = config.adminCommand,
    commandHelp = "COMMAND_ADMIN",
    files = {
        settings = {
            path = "data/settings.json",
            sync = "all",
            kind = "settings",
            defaults = HandsDefaults,
            sections = {
                distances = obj({
                    take = { type = "number", min = HandsDistanceRange.take.min, max = HandsDistanceRange.take.max },
                    apart = { type = "number", min = HandsDistanceRange.apart.min, max = HandsDistanceRange.apart.max },
                    rejoin = { type = "number", min = HandsDistanceRange.rejoin.min, max = HandsDistanceRange.rejoin.max },
                }, { lte = { { "rejoin", "apart", "ADMIN_ERR_REJOIN" } } }),
                movement = obj({
                    sprint = BOOL,
                    jump = BOOL,
                }),
                release = obj({
                    weapon = BOOL,
                    offerTimeout = { type = "number", min = 0, max = 600, integer = true },
                    rejoinWindow = { type = "number", min = 0, max = 30, integer = true },
                    rejoinDelay = { type = "number", min = 0, max = 2000, integer = true },
                }),
                features = obj({ arm = BOOL }),
                ik = obj({
                    flags = { type = "number", min = 0, max = 127, integer = true },
                    blendIn = { type = "number", min = 0, max = 2000, integer = true },
                    blendOut = { type = "number", min = 0, max = 2000, integer = true },
                }),
                keys = obj({ take = KEY, release = KEY, menu = KEY }),
                hints = obj({ menu = { type = "enum", values = { "always", "holding" } } }),
                commands = obj({ active = BOOL, names = COMMANDS }),
            },
        },
    },
    tabs = {
        {
            id = "settings",
            file = "settings",
            icon = "gear",
            label = "ADMIN_TAB_SETTINGS",
            desc = "ADMIN_TAB_SETTINGS_DESC",
            cards = {
                { icon = "ruler", title = "ADMIN_DISTANCES", desc = "ADMIN_DISTANCES_DESC", fields = {
                    { widget = "worldEdit", path = "distances", tool = "distances", button = "ADMIN_DISTANCES_EDIT", label = "ADMIN_DISTANCES_TOOL", hint = "ADMIN_DISTANCES_TOOL_HINT" },
                    { widget = "number", path = "distances.take", min = HandsDistanceRange.take.min, max = HandsDistanceRange.take.max, step = 0.1, decimals = 1, unit = "m", label = "ADMIN_TAKE", hint = "ADMIN_TAKE_HINT", advanced = true },
                    { widget = "number", path = "distances.apart", min = HandsDistanceRange.apart.min, max = HandsDistanceRange.apart.max, step = 0.05, decimals = 2, unit = "m", label = "ADMIN_APART", hint = "ADMIN_APART_HINT", advanced = true },
                    { widget = "number", path = "distances.rejoin", min = HandsDistanceRange.rejoin.min, max = HandsDistanceRange.rejoin.max, step = 0.05, decimals = 2, unit = "m", label = "ADMIN_REJOIN", hint = "ADMIN_REJOIN_HINT", advanced = true },
                } },
                { icon = "person-walking", title = "ADMIN_MOVEMENT", desc = "ADMIN_MOVEMENT_DESC", fields = {
                    { widget = "switch", path = "movement.sprint", label = "ADMIN_SPRINT", hint = "ADMIN_SPRINT_HINT" },
                    { widget = "switch", path = "movement.jump", label = "ADMIN_JUMP", hint = "ADMIN_JUMP_HINT" },
                } },
                { icon = "hand", title = "ADMIN_RELEASE", desc = "ADMIN_RELEASE_DESC", fields = {
                    { widget = "switch", path = "release.weapon", label = "ADMIN_RELEASE_WEAPON", hint = "ADMIN_RELEASE_WEAPON_HINT" },
                    { widget = "number", path = "release.offerTimeout", min = 0, max = 600, step = 5, integer = true, unit = "s", label = "ADMIN_OFFER_TIMEOUT", hint = "ADMIN_OFFER_TIMEOUT_HINT" },
                    { widget = "number", path = "release.rejoinWindow", min = 0, max = 30, step = 1, integer = true, unit = "s", label = "ADMIN_REJOIN_WINDOW", hint = "ADMIN_REJOIN_WINDOW_HINT" },
                    { widget = "number", path = "release.rejoinDelay", min = 0, max = 2000, step = 50, integer = true, unit = "ms", label = "ADMIN_REJOIN_DELAY", hint = "ADMIN_REJOIN_DELAY_HINT", advanced = true },
                } },
                { icon = "people-arrows", title = "ADMIN_FEATURES", desc = "ADMIN_FEATURES_DESC", fields = {
                    { widget = "switch", path = "features.arm", label = "ADMIN_ARM", hint = "ADMIN_ARM_HINT" },
                } },
                { icon = "hand-holding", title = "ADMIN_IK", desc = "ADMIN_IK_DESC", fields = {
                    { widget = "number", path = "ik.flags", min = 0, max = 127, step = 1, integer = true, label = "ADMIN_IK_FLAGS", hint = "ADMIN_IK_FLAGS_HINT", advanced = true },
                    { widget = "number", path = "ik.blendIn", min = 0, max = 2000, step = 50, integer = true, unit = "ms", label = "ADMIN_IK_BLEND_IN", hint = "ADMIN_IK_BLEND_IN_HINT", advanced = true },
                    { widget = "number", path = "ik.blendOut", min = 0, max = 2000, step = 50, integer = true, unit = "ms", label = "ADMIN_IK_BLEND_OUT", hint = "ADMIN_IK_BLEND_OUT_HINT", advanced = true },
                } },
                { icon = "keyboard", title = "ADMIN_KEYS", desc = "ADMIN_KEYS_DESC", fields = {
                    { widget = "select", source = "keys", path = "keys.take", label = "ADMIN_KEY_TAKE", hint = "ADMIN_KEY_TAKE_HINT" },
                    { widget = "select", source = "keys", path = "keys.release", label = "ADMIN_KEY_RELEASE", hint = "ADMIN_KEY_RELEASE_HINT" },
                    { widget = "select", source = "keys", path = "keys.menu", label = "ADMIN_KEY_MENU", hint = "ADMIN_KEY_MENU_HINT" },
                    { widget = "select", path = "hints.menu", label = "ADMIN_MENU_HINT", hint = "ADMIN_MENU_HINT_HINT", options = {
                        { value = "always", label = "ADMIN_MENU_HINT_ALWAYS" },
                        { value = "holding", label = "ADMIN_MENU_HINT_HOLDING" },
                    } },
                } },
                { icon = "terminal", title = "ADMIN_COMMANDS", desc = "ADMIN_COMMANDS_DESC", fields = {
                    { widget = "switch", path = "commands.active", label = "ADMIN_COMMAND_ON", hint = "ADMIN_COMMAND_ON_HINT" },
                    { widget = "tags", path = "commands.names", max = 10, mono = true, placeholder = "ADMIN_PH_COMMAND", label = "ADMIN_COMMAND_NAMES", hint = "ADMIN_COMMAND_NAMES_HINT", showIf = { path = "commands.active" } },
                } },
            },
        },
    },
})
