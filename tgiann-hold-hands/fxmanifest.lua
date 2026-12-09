fx_version "cerulean"
games { "gta5", "gta5enhanced" }
lua54 "yes"
use_experimental_fxv2_oal "yes"
version "1.1.0"

dependencies {
    "/onesync",
    "ox_lib",
    "tgiann-lib",
}

-- the whole script is open source (GPL-3.0): the Portal copy stays readable like the GitHub one
escrow_ignore {
    "*.lua",
    "**/*.lua",
}

files {
    -- the admin panel is drawn by tgiann-lib (admin lib); clients read this, then get only what changed since start
    "data/settings.json",
}

-- Shared files one by one: the enums and t() load before the schema
shared_scripts {
    "@ox_lib/init.lua",
    "@tgiann-lib/init.lua",
    "@tgiann-lib/lib/resources.lua",
    "configs/config.lua",
    "languages/*.lua",
    "shared/enum.lua",
    "shared/main.lua",
    "@tgiann-lib/adminPanel/init.lua",
    "shared/adminSchema.lua",
    "shared/data.lua",
    "shared/grip.lua",
    "shared/keybinds.lua",
    "shared/type.lua",
}

client_scripts {
    -- reports the clips this script plays on the player ped (bodycam recordings)
    "@tgiann-lib/client/animHook.lua",
    "client/classes/*.lua",
    "client/*.lua",
}

server_scripts {
    "server/classes/*.lua",
    "server/*.lua",
}
