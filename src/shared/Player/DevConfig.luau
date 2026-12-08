local DevConfig = {
    -- Only these accounts see the dev panel, and the server ignores dev requests from anyone else
    USER_IDS = {
        74246257, -- Snoothe3rd
        1638688996, -- awesome1234_alt2
        7461671429, -- ballMantiny
    },

    GOLD_GRANT = 100000,
    -- Most gold one gift can send
    MAX_GIFT_GOLD = 1000000,
}

function DevConfig.IsDev(player)
    return table.find(DevConfig.USER_IDS, player.UserId) ~= nil
end

return DevConfig
