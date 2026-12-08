-- Who holds whose hand, who holds a hand out, and which pairs let go when they walked apart and may take hands again
-- for a while. The server's own tables decide every check; the player statebags (hhL, hhR, hhO) only tell the clients
-- what to draw and are written from here alone. A pair that may take hands again is told only to its two players
-- (`tgiann-hold-hands:pending`), each counts the time down on its own clock.

-- a link must be this old before walking apart lets it go: the taker walks to the partner's side first, and a late
-- `apart` must not break a link that was just taken again
local MIN_LINK_AGE <const> = 2000
-- a player keeps at most this many partners who may take hands again
local MAX_PENDING <const> = 8

---@class HandPairState
---@field since integer server time the pair took hands
---@field arm? integer arm in arm: server id of the end that gives the arm

---@class HandSlot
---@field partner integer
---@field hand Hand partner's hand
---@field pair HandPairState shared by both ends

---@class HandGraph : OxClass
---@field slots table<integer, table<Hand, HandSlot>>
---@field offers table<integer, Offer>
---@field pending table<integer, table<integer, integer>> src -> partner -> server time the pair may take hands until
---@field armPending table<string, integer> pair key -> the arm giver of a pair that walked apart arm in arm
HandGraph = Class("HandGraph")

function HandGraph:constructor()
    self.slots = {}
    self.offers = {}
    self.pending = {}
    self.armPending = {}
end

---@param a integer
---@param b integer
---@return string
local function pairKey(a, b)
    return a < b and ("%d:%d"):format(a, b) or ("%d:%d"):format(b, a)
end

---@param src integer
---@param hand Hand
---@return HandSlot|nil
function HandGraph:slot(src, hand)
    local slots = self.slots[src]
    return slots and slots[hand]
end

---@param src integer
---@return Offer|nil
function HandGraph:offerOf(src)
    return self.offers[src]
end

---@param src integer
---@param offer Offer|nil
function HandGraph:setOffer(src, offer)
    if self.offers[src] == offer then return end
    self.offers[src] = offer
    Player(src).state:set(BagKey.OFFER, offer or false, true)
end

---The offer left after a hand of it was taken
---@param offer Offer|nil
---@param hand Hand
---@return Offer|nil
local function offerWithout(offer, hand)
    -- (an arm is held out with both hands free: any hand taken lowers it)
    if offer and ARM_OFFERS[offer] then return nil end
    if offer == Offer.BOTH then return OTHER_HAND[hand] --[[@as Offer]] end
    if offer and OFFER_HAND[offer] == hand then return nil end
    return offer
end

---Joins hand ha of a with hand hb of b (both must be free)
---@param a integer
---@param ha Hand
---@param b integer
---@param hb Hand
---@param arm? integer arm in arm: the end (a or b) that gives the arm
function HandGraph:link(a, ha, b, hb, arm)
    -- one arm pair per player: an arm given or taken on the other side keeps this one a pair of hands
    if arm and (self:_armOn(a, OTHER_HAND[ha]) or self:_armOn(b, OTHER_HAND[hb])) then arm = nil end
    local pair = { since = GetGameTimer(), arm = arm }
    self.slots[a] = self.slots[a] or {}
    self.slots[b] = self.slots[b] or {}
    self.slots[a][ha] = { partner = b, hand = hb, pair = pair }
    self.slots[b][hb] = { partner = a, hand = ha, pair = pair }
    -- the second hand of one partner (face to face): arm in arm turns back into holding hands (both hands held face
    -- to face is never arm in arm)
    local first = self.slots[a][OTHER_HAND[ha]]
    if first and first.partner == b then
        pair.arm = nil
        local firstPair = first.pair
        if firstPair.arm then
            firstPair.arm = nil
            self:_push(a, OTHER_HAND[ha])
            self:_push(b, first.hand)
        end
    end
    self:_push(a, ha)
    self:_push(b, hb)
    self:setOffer(a, offerWithout(self.offers[a], ha))
    self:setOffer(b, offerWithout(self.offers[b], hb))
    self:_setPending(a, b, nil)
    DebugPrint("link", a, ha, "<->", b, hb)
end

---Lets go of hand `hand` of src (both ends of the pair)
---@param src integer
---@param hand Hand
---@param dropped? boolean src left the server (no statebag write for src)
function HandGraph:unlink(src, hand, dropped)
    local slot = self:slot(src, hand)
    if not slot then return end
    self.slots[src][hand] = nil
    local partnerSlots = self.slots[slot.partner]
    if partnerSlots then partnerSlots[slot.hand] = nil end
    if not dropped then self:_push(src, hand) end
    self:_push(slot.partner, slot.hand)
    DebugPrint("unlink", src, hand, "<->", slot.partner, slot.hand)
end

---Lets go of the hands of a pair that walked apart; they take hands again on their own when they come close within
---`window` ms (rejoin)
---@param src integer
---@param hand Hand
---@param window integer ms, 0 = just let go
function HandGraph:suspend(src, hand, window)
    local slot = self:slot(src, hand)
    if not slot then return end
    local now = GetGameTimer()
    if now - slot.pair.since < MIN_LINK_AGE then return end
    local partner = slot.partner
    local arm = slot.pair.arm
    self:unlink(src, hand)
    if window <= 0 then return end
    self:_prune(src, now)
    self:_prune(partner, now)
    if self:_count(src) >= MAX_PENDING or self:_count(partner) >= MAX_PENDING then return end
    self:_setPending(src, partner, now + window)
    -- (taken again arm in arm, not as a hand: a sharp turn lets go and takes hold again)
    self.armPending[pairKey(src, partner)] = arm
end

---The arm giver of a pair that walked apart arm in arm, nil for a pair of hands
---@param src integer
---@param partner integer
---@return integer|nil
function HandGraph:pendingArm(src, partner)
    return self.armPending[pairKey(src, partner)]
end

---@private
---@param src integer
---@param hand Hand
---@return boolean
function HandGraph:_armOn(src, hand)
    local slot = self:slot(src, hand)
    return slot ~= nil and slot.pair.arm ~= nil
end

---Arm in arm on or off for the pair of src's hand: on, src takes the partner's arm.
---@param src integer
---@param hand Hand
---@param on boolean
---@return boolean changed
function HandGraph:setArm(src, hand, on)
    local slot = self:slot(src, hand)
    if not slot then return false end
    local pair = slot.pair
    local arm = on and slot.partner or nil
    if pair.arm == arm then return false end
    -- one arm pair per player (client/armPose.lua plays one arm clip)
    if on and (self:_armOn(src, OTHER_HAND[hand]) or self:_armOn(slot.partner, OTHER_HAND[slot.hand])) then return false end
    pair.arm = arm
    self:_push(src, hand)
    self:_push(slot.partner, slot.hand)
    DebugPrint("arm", src, hand, on)
    return true
end

---True while src and partner may take hands again
---@param src integer
---@param partner integer
---@return boolean
function HandGraph:pendingWith(src, partner)
    local mine = self.pending[src]
    local untilAt = mine and mine[partner]
    return untilAt ~= nil and untilAt > GetGameTimer()
end

---Starts a pair's window again from its full length (the two came close and the take did not finish)
---@param src integer
---@param partner integer
---@param window integer ms
function HandGraph:refresh(src, partner, window)
    if not self:pendingWith(src, partner) then return end
    self:_setPending(src, partner, GetGameTimer() + window)
end

---src and partner may no longer take hands again (one of them let go on purpose)
---@param src integer
---@param partner integer
function HandGraph:forget(src, partner)
    self:_setPending(src, partner, nil)
end

---Lets go of every hand, and of every pair that may take hands again
---@param src integer
function HandGraph:releaseAll(src)
    self:unlink(src, Hand.LEFT)
    self:unlink(src, Hand.RIGHT)
    self:_dropPending(src, false)
end

---src left: every pair ends, nothing is written to src's statebag
---@param src integer
function HandGraph:drop(src)
    self:unlink(src, Hand.LEFT, true)
    self:unlink(src, Hand.RIGHT, true)
    self:_dropPending(src, true)
    self.slots[src] = nil
    self.offers[src] = nil
end

---@private
---@param src integer
---@return integer
function HandGraph:_count(src)
    local n = 0
    for _ in pairs(self.pending[src] or {}) do
        n += 1
    end
    return n
end

---Forgets the expired pairs of src (the clients already forgot them on their own clock)
---@private
---@param src integer
---@param now integer
function HandGraph:_prune(src, now)
    local mine = self.pending[src]
    if not mine then return end
    for partner, untilAt in pairs(mine) do
        if untilAt <= now then
            mine[partner] = nil
            self.armPending[pairKey(src, partner)] = nil
            local theirs = self.pending[partner]
            if theirs then
                theirs[src] = nil
                if not next(theirs) then self.pending[partner] = nil end
            end
        end
    end
    if not next(mine) then self.pending[src] = nil end
end

---@private
---@param a integer
---@param b integer
---@param untilAt integer|nil nil forgets the pair
function HandGraph:_setPending(a, b, untilAt)
    local mine = self.pending[a]
    if (mine and mine[b]) == untilAt then return end
    local now = GetGameTimer()
    for _, ends in ipairs({ { a, b }, { b, a } }) do
        local src, partner = ends[1], ends[2]
        local list = self.pending[src]
        local had = list ~= nil and list[partner] ~= nil and list[partner] > now
        if untilAt then
            list = list or {}
            self.pending[src] = list
            list[partner] = untilAt
            TriggerClientEvent("tgiann-hold-hands:pending", src, partner, untilAt - now)
        elseif list then
            list[partner] = nil
            self.armPending[pairKey(src, partner)] = nil
            if not next(list) then self.pending[src] = nil end
            if had then TriggerClientEvent("tgiann-hold-hands:pending", src, partner, false) end
        end
    end
end

---@private
---@param src integer
---@param dropped boolean src left the server (nothing is sent to src)
function HandGraph:_dropPending(src, dropped)
    local mine = self.pending[src]
    if not mine then return end
    local now = GetGameTimer()
    self.pending[src] = nil
    for partner, untilAt in pairs(mine) do
        self.armPending[pairKey(src, partner)] = nil
        local theirs = self.pending[partner]
        if theirs then
            theirs[src] = nil
            if not next(theirs) then self.pending[partner] = nil end
        end
        if untilAt > now then
            TriggerClientEvent("tgiann-hold-hands:pending", partner, src, false)
            if not dropped then TriggerClientEvent("tgiann-hold-hands:pending", src, partner, false) end
        end
    end
end

---@private
---@param src integer
---@param hand Hand
function HandGraph:_push(src, hand)
    local slot = self:slot(src, hand)
    local value = false
    if slot then
        local pair = slot.pair
        local role = pair.arm and (pair.arm == src and ArmRole.GIVE or ArmRole.TAKE) or nil
        value = { s = slot.partner, h = slot.hand, m = role }
    end
    Player(src).state:set(HAND_BAG[hand], value, true)
end

Hands = HandGraph:new()
