tgiLibExports = exports["tgiann-lib"]
config = tgiLibExports:getConfig()

-- Distances, keys, commands and the arm IK are set in game in the admin panel
-- (players with the ace "command.handsadmin", group.admin by default). The panel saves to data/settings.json and
-- every change reaches the players at once.
config.adminCommand = "handsadmin"

---@type table<string, table<string, string>>
config.langs = {}

-- Debug mode: prints link changes to the consoles and draws the grip points over the hands
---@type boolean
config.debug = false
