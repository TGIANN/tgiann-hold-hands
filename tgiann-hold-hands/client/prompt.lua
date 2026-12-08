-- "Take hand" over the closest held out hand in reach, while the local player has a free hand for it. The hand is
-- picked a few times a second (tick, with the customer hook), only the text is drawn every frame.

local GetEntityCoords = GetEntityCoords
local GetPedBoneCoords = GetPedBoneCoords
local DoesEntityExist = DoesEntityExist

---@class HandPromptTarget
---@field offer HandOffer
---@field mine Offer my hand, or BOTH
---@field theirs Offer their hand, or BOTH

Prompt = {}

-- the key label is read again at most this often (the player may rebind it in the GTA settings)
local LABEL_MS <const> = 1000
local label = { key = "", text = "", at = 0 }

---@param key string
---@param now integer
---@return string
local function keyLabel(key, now)
    if label.key ~= key or now - label.at > LABEL_MS then
        label.key, label.text, label.at = key, KeyLabel("hands_take", key), now
    end
    return label.text
end

---@type HandPromptTarget|nil
Prompt.current = nil

-- reused on every pick
---@type HandPromptTarget
local target = { offer = nil --[[@as HandOffer]], mine = Offer.RIGHT, theirs = Offer.RIGHT }
local row = { "", "" }
local drawData = { row }

function Prompt.reset()
    Prompt.current = nil
end

---Which of my hands takes which of theirs, nil when I have no free hand for it. Walking side by side, a right hand
---holds a left one: the taker takes with the other hand and steps beside the one who held it out (StepToHold).
---@param offer HandOffer
---@return Offer|nil mine
---@return Offer|nil theirs
function Prompt.pickHands(offer)
    local leftFree, rightFree = not Links:mySlot(Hand.LEFT), not Links:mySlot(Hand.RIGHT)

    local theirs = offer.offer
    if theirs == Offer.BOTH then
        if leftFree and rightFree then return Offer.BOTH, Offer.BOTH end
        -- one free hand: it takes the hand of theirs it pairs with side by side
        if leftFree then return Hand.LEFT, Hand.RIGHT end
        if rightFree then return Hand.RIGHT, Hand.LEFT end
        return nil, nil
    end

    -- a right hand always holds a left one : the same hand on both would face the two the opposite way; an
    -- arm is taken with the hand facing it
    local mine = OTHER_HAND[OFFER_HAND[theirs]]
    if (mine == Hand.LEFT and leftFree) or (mine == Hand.RIGHT and rightFree) then return mine, theirs end
    return nil, nil
end

---Picks the closest held out hand in reach (after every change of the lists and every 250 ms)
---@param s HandsSettings
function Prompt.tick(s)
    Prompt.current = nil
    local offers = Links.nearOffers
    if #offers == 0 or not Actions.canHold() then return end

    local me = cache.ped
    local myPos = GetEntityCoords(me)
    local best, bestDist = nil, s.take
    for i = 1, #offers do
        local offer = offers[i]
        if offer.ped ~= me and offer.ped ~= 0 and DoesEntityExist(offer.ped) then
            local d = #(GetEntityCoords(offer.ped) - myPos)
            if d <= bestDist then
                best, bestDist = offer, d
            end
        end
    end
    if not best then return end

    local mine, theirs = Prompt.pickHands(best)
    if not mine or not theirs then return end
    target.offer, target.mine, target.theirs = best, mine, theirs
    Prompt.current = target
end

---@param s HandsSettings
---@param now integer
function Prompt.frame(s, now)
    local current = Prompt.current
    if not current then return end
    local best, mine, theirs = current.offer, current.mine, current.theirs
    if best.ped == 0 or not DoesEntityExist(best.ped) then return end

    local hand = OFFER_HAND[theirs] or Hand.RIGHT
    local at = GetPedBoneCoords(best.ped, HAND_BONE[hand], 0.0, 0.0, 0.0)
    if theirs == Offer.BOTH then at = (at + GetPedBoneCoords(best.ped, HAND_BONE[Hand.LEFT], 0.0, 0.0, 0.0)) * 0.5 end
    row[1] = keyLabel(s.keys.take, now)
    row[2] = mine == Offer.BOTH and t("PROMPT_TAKE_BOTH") or ARM_OFFERS[theirs] and t("PROMPT_TAKE_ARM") or t("PROMPT_TAKE")
    tgiLibExports:uiDrawText3D(vector3(at.x, at.y, at.z + 0.12), drawData, "take")
end
