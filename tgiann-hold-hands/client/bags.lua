-- Player statebags written by the server (held hands and held out hands) feed the pairs this client draws.

---@param bagName string
---@return integer|nil
local function serverIdOf(bagName)
    return tonumber(bagName:match("^player:(%d+)$"))
end

for _, key in pairs(BagKey) do
    AddStateBagChangeHandler(key, nil, function(bagName, _, value)
        local sid = serverIdOf(bagName)
        if not sid then return end
        Links:setBag(sid, key, value)
    end)
end

-- a partner who walked apart may take hands again for `ms` (false: no longer); only the two players hear it
RegisterNetEvent("tgiann-hold-hands:pending", function(sid, ms)
    if type(source) ~= "number" then return end
    sid = math.tointeger(sid)
    if not sid or (ms ~= false and not math.tointeger(ms)) then return end
    Links:setRejoin(sid, ms --[[@as integer|false]])
end)

RegisterNetEvent("onPlayerDropped", function(sid)
    if type(source) ~= "number" then return end
    Links:dropPlayer(sid)
    ForgetPedSize(sid)
end)

-- players who already held hands when this client (or the resource) started
CreateThread(function()
    for _, player in ipairs(GetActivePlayers()) do
        local sid = GetPlayerServerId(player)
        local state = Player(sid).state
        for _, key in pairs(BagKey) do
            local value = state[key]
            if value then Links:setBag(sid, key, value) end
        end
    end
end)
