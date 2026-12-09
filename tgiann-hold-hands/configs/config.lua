tgiLibExports = exports["tgiann-lib"]
config = tgiLibExports:getConfig()

-- Distances, keys, commands and the arm IK are set in game in the admin panel
-- (players with the ace "command.handsadmin", group.admin by default). The panel saves to data/settings.json and
-- every change reaches the players at once.
config.adminCommand = "handsadmin"

---@type table<string, table<string, string>>
config.langs = {}

-- The player state bag a ped scale script writes each player's size to, as { height, weight } (tgiann-ped-scale:
-- its config.stateName). Players drawn bigger or smaller then hold hands where their hands really are
---@type string
config.pedScaleState = "tgiann:pedScale:weightHeight"

-- Debug mode: prints link changes to the consoles and draws the grip points over the hands
---@type boolean
config.debug = false
