---@meta

---@class HandsIkSettings
---@field flags integer SET_IK_TARGET flags
---@field blendIn integer ms
---@field blendOut integer ms

---@class HandsKeys
---@field take string
---@field release string
---@field menu string

--- The runtime settings (config.hands), built from the admin panel record
---@class HandsSettings
---@field take number how close a held out hand can be taken, metres
---@field apart number held hands further apart than this (wrist to wrist) let go, metres
---@field rejoin number hands of a pair that let go this close (wrist to wrist) are taken again, metres
---@field sprint boolean sprinting allowed while holding hands
---@field jump boolean jumping allowed while holding hands
---@field releaseOnWeapon boolean
---@field offerTimeout integer seconds, 0 = never
---@field rejoinWindow integer seconds a pair that walked apart can take hands again, 0 = never
---@field rejoinDelay integer ms the two stay close before the hands are taken again
---@field armInArm boolean an arm can be held out and taken (arm in arm), and a pair holding hands can switch to it
---@field ik HandsIkSettings
---@field keys HandsKeys
---@field menuHintAlways boolean the menu key shows at the bottom right also while no hand is held or held out
---@field commands string[]|false

--- The settings record as saved in data/settings.json
---@class HandsSettingsRecord
---@field distances { take: number, apart: number, rejoin: number }
---@field movement { sprint: boolean, jump: boolean }
---@field release { weapon: boolean, offerTimeout: integer, rejoinWindow: integer, rejoinDelay: integer }
---@field features { arm: boolean }
---@field ik HandsIkSettings
---@field keys HandsKeys
---@field hints { menu: "always"|"holding" }
---@field commands { active: boolean, names: string[] }

--- One held hand as the server writes it into a player statebag (hhL / hhR)
---@class HandSlotBag
---@field s integer partner server id
---@field h Hand partner's hand
---@field m? ArmRole arm in arm: this end gives the arm or takes it

--- One end of a pair
---@class HandEnd
---@field sid integer server id of the player
---@field ped integer ped handle (resolved every slow tick for players, 0 when not streamed)
---@field hand Hand

--- A pair of held hands the client draws
---@class HandLink
---@field id string
---@field a HandEnd
---@field b HandEnd
---@field faceToFace? boolean both hands of one end hold the same partner
---@field armGiver? HandEnd arm in arm: the end that gives the arm
---@field armTaker? HandEnd arm in arm: the end whose hand lies on the giver's forearm

--- A held out hand the client draws (and may offer a prompt for)
---@class HandOffer
---@field sid integer
---@field ped integer
---@field offer Offer
