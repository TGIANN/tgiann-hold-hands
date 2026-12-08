CORE_VERSION = "4.115.3"

---@enum Hand
Hand = {
    LEFT = "l",
    RIGHT = "r",
}

---@type table<Hand, true>
IS_HAND = {
    [Hand.LEFT] = true,
    [Hand.RIGHT] = true,
}

---What a player holds out: one hand, both (face to face) or one arm (arm in arm)
---@enum Offer
Offer = {
    LEFT = "l",
    RIGHT = "r",
    BOTH = "b",
    ARM_LEFT = "al",
    ARM_RIGHT = "ar",
}

---The hand of an offer (both hands: none)
---@type table<Offer, Hand>
OFFER_HAND = {
    [Offer.LEFT] = Hand.LEFT,
    [Offer.RIGHT] = Hand.RIGHT,
    [Offer.ARM_LEFT] = Hand.LEFT,
    [Offer.ARM_RIGHT] = Hand.RIGHT,
}

---The arm held out on a side
---@type table<Hand, Offer>
ARM_OFFER = {
    [Hand.LEFT] = Offer.ARM_LEFT,
    [Hand.RIGHT] = Offer.ARM_RIGHT,
}

---@type table<Offer, true>
IS_OFFER = {}
for _, offer in pairs(Offer) do IS_OFFER[offer] = true end

---@type table<Offer, true>
ARM_OFFERS = {
    [Offer.ARM_LEFT] = true,
    [Offer.ARM_RIGHT] = true,
}

---Arm in arm, per end of a pair: the one who gives the arm (crooked across the belly) or the one who takes it (the
---hand on the giver's forearm)
---@enum ArmRole
ArmRole = {
    GIVE = "g",
    TAKE = "t",
}

---Player statebag keys (written by the server only)
---@enum BagKey
BagKey = {
    LEFT = "hhL",
    RIGHT = "hhR",
    OFFER = "hhO",
}

---@type table<Hand, BagKey>
HAND_BAG = {
    [Hand.LEFT] = BagKey.LEFT,
    [Hand.RIGHT] = BagKey.RIGHT,
}

---@type table<Hand, Hand>
OTHER_HAND = {
    [Hand.LEFT] = Hand.RIGHT,
    [Hand.RIGHT] = Hand.LEFT,
}

---@type table<Hand, integer> SKEL_L_UpperArm / SKEL_R_UpperArm
SHOULDER_BONE = {
    [Hand.LEFT] = 45509,
    [Hand.RIGHT] = 40269,
}

---@type table<Hand, integer>
HAND_BONE = {
    [Hand.LEFT] = 18905,
    [Hand.RIGHT] = 57005,
}

---@type table<Hand, integer> SKEL_L_Forearm / SKEL_R_Forearm (the elbow end of the forearm)
FOREARM_BONE = {
    [Hand.LEFT] = 61163,
    [Hand.RIGHT] = 28252,
}

-- arm in arm: the taker's wrist lies `t` of the way along the giver's forearm from the elbow, moved `right` / `ahead` /
-- `up` in the giver's frame (for the giver's left arm; the right arm mirrors `right`). Measured on the pose the
-- clips are made from; the taker's clip puts the wrist there at SIDE_GAP
ARM_CONTACT = { t = 0.275, right = 0.062, ahead = -0.026, up = 0.027 }

---Which side of the body a hand is on: right +1, left -1
---@type table<Hand, number>
HAND_SIDE = {
    [Hand.LEFT] = -1.0,
    [Hand.RIGHT] = 1.0,
}

-- side by side, one stands this far to the side of the other (a taker steps there, the one walking along keeps there)
SIDE_GAP = 0.6
-- a hand just taken is not let go nor walked along with for this long (ms): the taker still steps over (StepToHold)
SETTLE_MS = 2500

---Partners of the local player held by one hand who look away from them now (client/render.lua sets it every frame):
---the hold is not shown, the arm clip stops, the arm-target let go is not checked; the link itself stays
---@type table<integer, true>
TurnedAway = {}

---@enum LinkError
LinkError = {
    NOT_OFFERED = "ERR_NOT_OFFERED",
    HAND_BUSY = "ERR_HAND_BUSY",
    TOO_FAR = "ERR_TOO_FAR",
}
