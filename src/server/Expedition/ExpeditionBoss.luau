local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local BossRoster = require(ServerScriptService.Boss.BossRoster)

-- An Act's boss: the same fight as Boss Rush (his own army, the 10x10 board, the party's scaling), grown for the Act
-- like the region's other enemies
local ExpeditionBoss = {}

function ExpeditionBoss.new(run, count)
    local scale = BossConfig.GetScale(count)
    local module = BossRoster[BossConfig.GetNameByClass(ExpeditionRules.GetRegion(run).BossClass)]
    local act = run.Act

    local function StatsFor(pieceType)
        local damage = PieceConfig.Damage[pieceType] or 0
        local actDamage = damage + ExpeditionRules.GetEnemyDamageBonus(pieceType, act)

        return {
            MaxHealth = BossConfig.Scale(ExpeditionRules.GetEnemyHealth(pieceType, act), scale),
            DamageBonus = BossConfig.Scale(actDamage, scale) - damage,
        }
    end

    local rules = module.new(scale)
    rules.StatsFor = StatsFor

    local enemies = module.GetEnemies(scale, count)

    for _, enemy in ipairs(enemies) do
        local stats = StatsFor(enemy.Type)
        enemy.MaxHealth = stats.MaxHealth

        if enemy.Type ~= "King" then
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
