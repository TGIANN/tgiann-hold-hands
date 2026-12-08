-- Admin panel world tool: the three distances as rings around the admin.

local Tools = AdminPanel.Tools

AdminPanel.OnWorldEdit("distances", function(data)
    local value = data.value or HandsDefaults.distances
    local range = HandsDistanceRange
    local result = Tools.EditRings(GetEntityCoords(cache.ped), GetEntityHeading(cache.ped), {
        { key = "take", label = t("ADMIN_TAKE"), min = range.take.min, max = range.take.max, color = { 54, 159, 255 } },
        { key = "rejoin", label = t("ADMIN_REJOIN"), min = range.rejoin.min, max = range.rejoin.max, color = { 54, 255, 159 } },
        { key = "apart", label = t("ADMIN_APART"), min = range.apart.min, max = range.apart.max, color = { 255, 90, 90 } },
    }, { take = value.take, rejoin = value.rejoin, apart = value.apart }, {
        onChange = function(v, key)
            if key == "rejoin" and v.rejoin > v.apart then v.apart = v.rejoin end
            if key == "apart" and v.apart < v.rejoin then v.rejoin = v.apart end
        end,
    })
    if not result then return nil end
    return { take = Tools.Round(result.take, 1), rejoin = Tools.Round(result.rejoin, 2), apart = Tools.Round(result.apart, 2) }
end)
