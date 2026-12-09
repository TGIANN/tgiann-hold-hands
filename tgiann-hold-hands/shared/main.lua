local function createLangMetatable(lang)
    if not config.langs[lang] then lang = next(config.langs) end
    config.lang = lang
    return setmetatable(config.langs[config.lang], {
        __index = function(object, k)
            local value = rawget(object, k)
            if value == nil then
                local text = ("[%s] %s"):format(k, "Missing translation")
                rawset(object, k, text)
                return text
            end
            return value
        end
    })
end

local LANG = createLangMetatable(config.lang)

if lib.context == "client" then
    RegisterNetEvent("tgiann:changeLanguage")
    ---@param lang string
    AddEventHandler("tgiann:changeLanguage", function(lang)
        LANG = createLangMetatable(lang)
    end)
end

---@param msg string
---@param ... any
---@return string
function t(msg, ...)
    local langText = LANG[msg]
    if ... then langText = langText:format(...) end
    return langText
end

-- the player state bag a ped scale script writes the player's size to (a config.lua kept from an older version has none)
PED_SCALE_DEFAULT_BAG = "tgiann:pedScale:weightHeight"
PED_SCALE_BAG = config.pedScaleState or PED_SCALE_DEFAULT_BAG

local NORMAL_SIZE <const> = vector2(1.0, 1.0)

---A player's size from the ped scale bag: x = across (height × weight), y = the height; 1.0 when there is none or it is
---not a size, kept within what a ped scale script draws. A player can write their own bag (tgiann-ped-scale writes its
---own value back a tick later): within these limits it can stretch the take and rejoin distances of its pairs
---@param value any
---@return vector2
function PedScaleOf(value)
    if type(value) ~= "table" then return NORMAL_SIZE end
    local height, weight = tonumber(value.height) or 1.0, tonumber(value.weight) or 1.0
    if height ~= height or weight ~= weight then return NORMAL_SIZE end
    height, weight = math.min(math.max(height, 0.3), 2.0), math.min(math.max(weight, 0.5), 1.5)
    return vector2(height * weight, height)
end

---@param ... any
function DebugPrint(...)
    if not config.debug then return end
    print("^3[hold-hands]^7", ...)
end

if lib.context == "client" then
    ---@param key string
    ---@param msgType? "primary"|"success"|"error"
    ---@param time? integer
    ---@param ... any
    function Notify(key, msgType, time, ...)
        tgiLib.notif(t(key, ...), msgType or "primary", time)
    end
end
