-- The hand menu: holding the menu key opens every action that fits right now above the key at the bottom right
-- (tgiann-lib key hints), the mouse wheel picks one and letting go of the key runs it. A short press holds the hand
-- out (or lowers it).

-- the key held this long opens the menu
local HOLD_AFTER <const> = 250

HandMenu = {}

---@type string[]|nil the actions of the open menu
local values = nil
---@type integer|nil
local pressedAt = nil
---@type string|nil the action picked last time: the menu opens on it
local lastValue = nil

---@return KeyHintItem[] items
---@return string[] values
local function entries()
    local items, out = {}, {}
    ---@param chosen? boolean a check in front: the way that hand holds now
    local function add(group, label, value, chosen)
        items[#items + 1] = { label = t(label), group = t(group), chosen = chosen }
        out[#out + 1] = value
    end

    local offer = Links:myOffer()
    local r, l = Links:mySlot(Hand.RIGHT), Links:mySlot(Hand.LEFT)
    local rightHeld, leftHeld = r ~= nil, l ~= nil
    local holding = leftHeld or rightHeld

    if offer then
        add("MENU_GROUP_HAND", "MENU_LOWER", "lower")
    else
        if not rightHeld then add("MENU_GROUP_HAND", "MENU_OFFER_RIGHT", "offer:r") end
        if not leftHeld then add("MENU_GROUP_HAND", "MENU_OFFER_LEFT", "offer:l") end
        if not holding then add("MENU_GROUP_HAND", "MENU_OFFER_BOTH", "offer:b") end
        -- (an arm is held out with both hands free: one upper body clip at a time, a held hand keeps its own)
        if config.hands.armInArm and not holding then add("MENU_GROUP_HAND", "MENU_OFFER_ARM", "offer:arm") end
    end

    -- side by side, under each held hand: holding hands or arm in arm, the way it holds now checked (picking it does
    -- nothing). Face to face (both hands of one partner) has no other way.
    if holding and Links:facePartner() == nil then
        for _, hand in ipairs({ Hand.RIGHT, Hand.LEFT }) do
            local slot = hand == Hand.RIGHT and r or l
            if slot then
                local group = hand == Hand.RIGHT and "MENU_GROUP_RIGHT" or "MENU_GROUP_LEFT"
                add(group, "MENU_MODE_HAND", "hand:" .. hand, slot.m == nil)
                if config.hands.armInArm or slot.m then add(group, "MENU_MODE_ARM", "arm:" .. hand, slot.m ~= nil) end
            end
        end
    end
    if holding or Links:inBond() then
        if leftHeld then add("MENU_GROUP_RELEASE", "MENU_RELEASE_LEFT", "release:l") end
        if rightHeld then add("MENU_GROUP_RELEASE", "MENU_RELEASE_RIGHT", "release:r") end
        add("MENU_GROUP_RELEASE", "MENU_RELEASE_ALL", "release:all")
    end
    return items, out
end

---@param value string
local function run(value)
    local kind, arg = value:match("^(%w+):?(%w*)$")
    if kind == "lower" then return Actions.lowerOffer() end
    if kind == "offer" and arg == "arm" then return Actions.offerArm() end
    if kind == "offer" then return Actions.toggleOffer(arg --[[@as Offer]]) end
    if kind == "arm" or kind == "hand" then return Actions.armMode(arg --[[@as Hand]], kind == "arm") end
    if kind == "release" then return Actions.release(arg --[[@as Hand|"all"]]) end
end

---True while the menu is open
---@return boolean
function HandMenu.isOpen()
    return values ~= nil
end

local function open()
    local items, out = entries()
    if #items == 0 then return end
    values = out
    HoldState.update()
    local index = 1
    for i = 1, #out do
        if out[i] == lastValue then
            index = i
            break
        end
    end
    tgiLibExports:OpenKeyHintList(HAND_HINTS, items, index)
end

---The menu key went down
function HandMenu.pressed()
    if cache.vehicle then return end
    local at = GetGameTimer()
    pressedAt = at
    SetTimeout(HOLD_AFTER, function()
        if pressedAt == at and not values and not cache.vehicle then open() end
    end)
end

---The menu key came up: runs the picked action, or a short press holds the hand out / lowers it
function HandMenu.released()
    if not pressedAt then return end
    pressedAt = nil
    if values then
        local list = values
        values = nil
        local index = tgiLibExports:CloseKeyHintList(HAND_HINTS)
        HoldState.update()
        local value = list[index or 0]
        if value then
            lastValue = value
            run(value)
        end
        return
    end
    if cache.vehicle then return end
    Actions.toggleOffer()
end

---Closes the menu without running anything (the player got into a vehicle)
function HandMenu.close()
    pressedAt = nil
    if not values then return end
    values = nil
    tgiLibExports:CloseKeyHintList(HAND_HINTS)
    HoldState.update()
end
