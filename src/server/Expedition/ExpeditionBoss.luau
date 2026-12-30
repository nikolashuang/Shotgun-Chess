local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local BossRoster = require(ServerScriptService.Boss.BossRoster)

-- An Act's boss: the same fight as Boss Rush (his own army, the 10x10 board, the party's scaling), with his and his
-- army's health and damage grown for the Act
local ExpeditionBoss = {}

function ExpeditionBoss.new(run, count)
    local scale = BossConfig.GetScale(count)
    local module = BossRoster[BossConfig.GetNameByClass(ExpeditionRules.GetRegion(run).BossClass)]
    local healthScale, damageScale = ExpeditionRules.GetBossScales(run.Act)

    local function StatsFor(pieceType)
        return BossConfig.GetPieceStats(pieceType, scale * healthScale, scale * damageScale)
    end

    local rules = module.new(scale)
    rules.StatsFor = StatsFor
    rules.ActScale = damageScale

    local enemies = module.GetEnemies(scale, count)

    for _, enemy in ipairs(enemies) do
        if enemy.Type == "King" then
            enemy.MaxHealth = BossConfig.Scale(enemy.MaxHealth, healthScale)
        else
            local stats = StatsFor(enemy.Type)
            enemy.MaxHealth = stats.MaxHealth
            enemy.DamageBonus = stats.DamageBonus
        end
    end

    local tiles = {}

    for index = 1, count do
        table.insert(tiles, {BoardConfig.KING_START_COLUMN + BossConfig.KING_OFFSETS[index], BoardConfig.KING_START_ROW})
    end

    return {Rules = rules, Enemies = enemies, KingTiles = tiles, StatsFor = StatsFor, Rating = BossConfig.AI_RATING[run.Mode]}
end

return ExpeditionBoss
