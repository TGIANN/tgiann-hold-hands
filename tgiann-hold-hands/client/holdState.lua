-- While the local player holds out or holds a hand (or a partner who walked apart may take it again): the keys that
-- work now at the bottom right (tgiann-lib key hints: the cancel key lets go or lowers the hand, the menu key; the menu
-- key also while nothing is held when the admin panel says so, never in a vehicle or dead), the
-- local state other scripts can read, `LocalPlayer.state.holdingHands` (set on this client only, not sent over the
-- network), and hands up and pointing of tgiann-emotes blocked meanwhile. Nothing shows in a vehicle.

local STATE <const> = "holdingHands"
-- the state goes false this long after the last hand is let go or lowered: the cancel key is also the hands up key of
-- tgiann-emotes, and the same press must not raise the hands
local RELEASE_GRACE_MS <const> = 400

-- the key hint set of this script (tgiann-lib SetKeyHints / OpenKeyHintList)
HAND_HINTS = "hands"

HoldState = {}

---@type string|nil the rows on screen, to send them again only when they change
local shownSig = nil
local clearing = false

---Blocks the tgiann-emotes moves that need the arms (hands up, pointing) while a hand is held or held out
---@param holding boolean
local function blockEmotes(holding)
    if GetResourceState("tgiann-emotes") ~= "started" then return end
    exports["tgiann-emotes"]:SetEmoteState("canHandsUp", not holding)
    exports["tgiann-emotes"]:SetEmoteState("canPointing", not holding)
end

---@param id string
---@param key string
---@return string
local function glyph(id, key)
    return tgiLib.GetKeybindGlyph(KeybindName(id, key), key) --[[@as string]]
end

---True while the local player holds a hand, holds one out or may take a partner's hand again
---@return boolean
local function isBusy()
    return Links:inBond() or Links:myOffer() ~= nil
end

---The keys that work now
---@return table[] rows
---@return string sig
local function hintRows()
    local keys = config.hands.keys
    local rows, parts = {}, {}
    local menuOpen = HandMenu.isOpen()
    if keys.release and isBusy() then
        local text = t(Links:inBond() and "KEYHELP_RELEASE" or "KEYHELP_LOWER")
        local g = glyph("hands_release", keys.release)
        rows[#rows + 1] = { keys = { g }, label = text }
        parts[#parts + 1] = g .. text
    end
    if keys.menu then
        local g = glyph("hands_menu", keys.menu)
        rows[#rows + 1] = { keys = { g }, label = t("KEYHELP_MENU"), hint = not menuOpen and t("KEYHELP_HOLD") or nil, active = menuOpen }
        parts[#parts + 1] = g .. tostring(menuOpen)
    end
    return rows, table.concat(parts, "|")
end

local function hideHints()
    if not shownSig then return end
    shownSig = nil
    tgiLibExports:SetKeyHints(HAND_HINTS, false)
end

---Called whenever the lists change, a few times a second while anything is held or offered, and when the menu opens
---or closes
function HoldState.update()
    local busy = isBusy()
    if (cache.vehicle or IsPauseMenuActive()) and HandMenu.isOpen() then HandMenu.close() end
    local show = busy or HandMenu.isOpen() or (config.hands.menuHintAlways and not ClientState.dead)
    if show and not cache.vehicle then
        local rows, sig = hintRows()
        if sig ~= shownSig then
            shownSig = sig
            tgiLibExports:SetKeyHints(HAND_HINTS, rows)
        end
    else
        hideHints()
    end

    if busy then
        if not LocalPlayer.state[STATE] then
            LocalPlayer.state:set(STATE, true, false)
            blockEmotes(true)
        end
        return
    end

    if not LocalPlayer.state[STATE] or clearing then return end
    clearing = true
    SetTimeout(RELEASE_GRACE_MS, function()
        clearing = false
        if isBusy() then return end
        LocalPlayer.state:set(STATE, false, false)
        blockEmotes(false)
    end)
end

-- nothing calls update while no hand is held: show or hide the menu key on the changes that decide it (next tick, when
-- the cache and the settings hold the new value)
local function refresh() SetTimeout(0, HoldState.update) end
lib.onCache("vehicle", refresh)
AddEventHandler("tgiLib:playerdead", refresh)
AdminPanel.OnReady(refresh)
AdminPanel.OnChange("settings", nil, refresh)

-- the emote script restarted while a hand is held: its blocks are gone, give them again
AddEventHandler("onClientResourceStart", function(resource)
    if resource ~= "tgiann-emotes" or not LocalPlayer.state[STATE] then return end
    -- (no state check: the resource may not read "started" yet in its own start event)
    pcall(function()
        exports["tgiann-emotes"]:SetEmoteState("canHandsUp", false)
        exports["tgiann-emotes"]:SetEmoteState("canPointing", false)
    end)
end)

AddEventHandler("onResourceStop", function(resource)
    if resource ~= cache.resource then return end
    if LocalPlayer.state[STATE] then LocalPlayer.state:set(STATE, false, false) end
end)
