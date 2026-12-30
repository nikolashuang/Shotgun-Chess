-- Artifact rarities, used by Expeditions and Siege's Minsky. Each has its own config with a RARITY_ORDER (lowest first)
-- and Rarities: name -> {MinPrice, Weight}
local ArtifactRarity = {}

-- The highest rarity whose MinPrice the price reaches
function ArtifactRarity.Get(price, config)
    local rarity = nil

    for _, tier in ipairs(config.RARITY_ORDER) do
        if price >= config.Rarities[tier].MinPrice then
            rarity = tier
        end
    end

    return rarity
end

-- Takes one artifact out of pools (rarity -> names): the rarity by weight, then any artifact in it. A rarity with none
-- left is skipped, and the others keep their odds against each other. nil once every pool is empty
function ArtifactRarity.Take(pools, config, random)
    local total = 0

    for _, rarity in ipairs(config.RARITY_ORDER) do
        if #pools[rarity] > 0 then
            total += config.Rarities[rarity].Weight
        end
    end

    local roll = random:NextNumber() * total
    local picked = nil

    for _, tier in ipairs(config.RARITY_ORDER) do
        if #pools[tier] > 0 and (not picked or roll >= 0) then
            picked = tier
            roll -= config.Rarities[tier].Weight
        end
    end

    return picked and table.remove(pools[picked], random:NextInteger(1, #pools[picked]))
end

return ArtifactRarity
