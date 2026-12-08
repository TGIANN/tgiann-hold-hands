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
