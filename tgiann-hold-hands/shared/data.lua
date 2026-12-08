-- The settings record of the admin panel (data/settings.json) turned into the runtime table the rest of the script
-- reads, on load and after every edit. Floats are made here once: natives read a Lua integer as raw bits.

---@param record HandsSettingsRecord
---@return HandsSettings
local function build(record)
    local d, m, r, ik, commands = record.distances, record.movement, record.release, record.ik, record.commands
    return {
        take = d.take + 0.0,
        apart = d.apart + 0.0,
        rejoin = d.rejoin + 0.0,
        sprint = m.sprint == true,
        jump = m.jump == true,
        releaseOnWeapon = r.weapon == true,
        offerTimeout = math.tointeger(r.offerTimeout) or 0,
        rejoinWindow = math.tointeger(r.rejoinWindow) or 0,
        rejoinDelay = math.tointeger(r.rejoinDelay) or 0,
        armInArm = record.features.arm == true,
        ik = {
            flags = math.tointeger(ik.flags) or 1,
            blendIn = math.tointeger(ik.blendIn) or 250,
            blendOut = math.tointeger(ik.blendOut) or 300,
        },
        keys = record.keys,
        menuHintAlways = record.hints.menu ~= "holding",
        commands = commands.active and commands.names or false,
    }
end

---@type HandsSettings
config.hands = build(HandsDefaults)

AdminPanel.OnApply("settings", function(_, record)
    config.hands = build(record or HandsDefaults)
end)
