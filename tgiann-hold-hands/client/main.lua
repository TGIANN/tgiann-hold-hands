ClientState = {
    dead = false, -- from tgiann-lib's tgiLib:playerdead event (never poll IsEntityDead)
}

-- the player's death state from tgiann-lib (also fired with false on revive)
AddEventHandler("tgiLib:playerdead", function(dead)
    ClientState.dead = dead and true or false
end)

---Arm in arm: where the taker's hand goes on the giver's forearm
---@param giver integer ped
---@param hand Hand the giver's arm
---@return vector3
function ArmContact(giver, hand)
    return HandsGrip.armContact(GetPedBoneCoords(giver, FOREARM_BONE[hand], 0.0, 0.0, 0.0),
        GetPedBoneCoords(giver, HAND_BONE[hand], 0.0, 0.0, 0.0), GetEntityForwardVector(giver), HAND_SIDE[hand])
end

---The ped of a player on this client, 0 when the player is not in scope (GetPlayerPed(-1) would be the local ped)
---@param sid integer
---@return integer
function PedOfServerId(sid)
    if sid == cache.serverId then return cache.ped end
    local player = GetPlayerFromServerId(sid)
    if player == -1 then return 0 end
    local ped = GetPlayerPed(player)
    return DoesEntityExist(ped) and ped or 0
end
