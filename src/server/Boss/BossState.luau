-- Saves a boss's side of a fight left midway in a solo Expedition, as plain tables. Pieces get new ids when the board is
-- set up again, so they're saved by their old one and looked up in newIds (old id -> new id)
local BossState = {}

-- The solo King isn't one of the pieces
local KING = "King"

function BossState.Copy(source, target, fields)
    for _, field in ipairs(fields) do
        target[field] = source[field]
    end

    return target
end

function BossState.GetUnitId(unit)
    return unit.Id or KING
end

function BossState.FindUnit(match, savedId, newIds)
    if savedId == KING then return match.King end

    return match.Pieces[newIds[savedId]]
end

function BossState.MapIds(ids, newIds)
    local mapped = {}

    for _, id in ipairs(ids) do
        table.insert(mapped, newIds[id])
    end

    return mapped
end

return BossState
