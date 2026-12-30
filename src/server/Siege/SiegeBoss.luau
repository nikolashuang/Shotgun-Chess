local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local BossRoster = require(ServerScriptService.Boss.BossRoster)

-- A boss wave's boss: the Boss Events one, run from inside SiegeRules (rules.Boss while he's alive). He hunts Kings he
-- can walk to; otherwise he breaks through the walls and hits the base's doors
local SiegeBoss = {}

-- What the match asks its Rules for; answered by the boss while he's alive
local HOOKS = {"OnPieceHit", "OnPieceDamaged", "BreakClone", "OnUnitMoved", "OnUnitPushed", "InterceptPath", "GetTrapAt", "OnSync"}
-- Going round another piece is only worth it when it isn't longer
local PIECE_COST = 1.1

local function GetKey(column, row)
    return column * 100 + row
end

--ARRIVING--

-- The boss for a King's class and his own army, grown like the wave: {Type, Column, Row, Class, MaxHealth, DamageBonus,
-- NoGun}, him first, on their 10x10 tiles. Growth from the waves is left to the caller, except for what he calls in later
function SiegeBoss.Create(className, wave, players)
    local module = BossRoster[BossConfig.GetNameByClass(className)]
    local scale = BossConfig.GetScale(players)
    local boss = module.new(scale)

    -- Only the Hunter has them: no Hunting Grounds in Siege
    boss.hasBushes = false

    boss.StatsFor = function(pieceType)
        local steps = SiegeConfig.GetScaleSteps(wave)
        local stats = BossConfig.GetPieceStats(pieceType, scale)

        stats.MaxHealth = SiegeConfig.Grow(stats.MaxHealth, steps, SiegeConfig.SCALE_HEALTH, SiegeConfig.SCALE_HEALTH_CAP)
        stats.DamageBonus += SiegeConfig.SCALE_DAMAGE * steps

        return stats
    end

    return boss, module.GetEnemies(scale, players)
end

-- Called once his King stands on the board
function SiegeBoss.Begin(rules, match, boss)
    rules.Boss = boss
    rules.Souls = boss.Souls

    for _, hook in ipairs(HOOKS) do
        if boss[hook] then
            rules[hook] = function(_, ...)
                return boss[hook](boss, ...)
            end
        end
    end

    rules.IsKingAlive = function()
        return boss:IsKingAlive()
    end

    -- His first turn is the coming enemy turn, or the next one when he arrives during it
    boss.TurnOffset = match.Phase == "PlayerTurn" and match.Turn - 1 or match.Turn
    boss:Setup(match)
end

-- He's dead (or cleared away): nothing of his stays behind but his army
function SiegeBoss.End(rules, match)
    local boss = rules.Boss
    if not boss then return end

    if boss.OnPieceKilled then
        boss:OnPieceKilled(match, boss.King)
    end

    rules:ClearBossSouls(match)
    rules.Boss, rules.Souls, rules.IsKingAlive, rules.hasGrasped, rules.CastTime = nil, nil, nil, nil, nil

    for _, hook in ipairs(HOOKS) do
        rules[hook] = nil
    end

    match:SendTerrain()
end

--FINDING HIS WAY--

-- What stepping onto a tile costs him, or nil when he can't
local function GetStepCost(rules, match, column, row, strike, canBreak)
    if rules:IsDoor(column, row) or match:IsWall(column, row) or match:GetWhiteKingAt(column, row) then return nil end

    local piece = match:GetPieceAt(column, row)
    if not piece then return 1 end
    if not piece.isStructure then return PIECE_COST end

    return canBreak and 1 + math.ceil(piece.Health / strike) or nil
end

-- The cheapest way, a King's step at a time, to a tile isGoal(column, row) accepts: {Cost, Steps, Step = the first
-- {Column, Row}, nil when he's there already}, or nil when there's none
local function FindPath(rules, match, king, strike, canBreak, isGoal)
    local start = {Column = king.Column, Row = king.Row, Cost = 0, Steps = 0, Step = nil}
    local open = {[GetKey(king.Column, king.Row)] = start}
    local closed = {}

    while true do
        local node, nodeKey = nil, nil

        for key, other in pairs(open) do
            if not node or other.Cost < node.Cost or (other.Cost == node.Cost and key < nodeKey) then
                node, nodeKey = other, key
            end
        end

        if not node then return nil end
        if isGoal(node.Column, node.Row) then return node end

        open[nodeKey] = nil
        closed[nodeKey] = true

        for column = node.Column - 1, node.Column + 1 do
            for row = node.Row - 1, node.Row + 1 do
                local key = GetKey(column, row)
                if closed[key] or not BoardRules.IsOnBoard(column, row) then continue end

                local stepCost = GetStepCost(rules, match, column, row, strike, canBreak)
                if not stepCost then continue end

                local cost = node.Cost + stepCost

                if not open[key] or cost < open[key].Cost then
                    open[key] = {Column = column, Row = row, Cost = cost, Steps = node.Steps + 1, Step = node.Step or {Column = column, Row = row}}
                end
            end
        end
    end
end

-- To the nearest King he can walk to. isDirect means nothing makes him go round, so he hunts like in a Boss Event.
-- With none in reach (behind the walls, or down in the supply room), to the doors through whatever wall is weakest
local function GetRoute(rules, match, boss, strike)
    local king = boss.King
    local best = nil

    for _, side in ipairs(match:GetStandingSides()) do
        local target = side.King
        if rules:GetKing(side).isInRoom or match:IsKingHidden(target) then continue end

        local path = FindPath(rules, match, king, strike, false, function(column, row)
            return BoardRules.GetDistance(column, row, target.Column, target.Row) <= 1
        end)

        if path and (not best or path.Cost < best.Cost) then
            local distance = BoardRules.GetDistance(king.Column, king.Row, target.Column, target.Row)
            best = path
            best.isDirect = path.Steps <= math.max(distance - 1, 0)
        end
    end

    if best then return best end

    local route = FindPath(rules, match, king, strike, true, function(column, row)
        return SiegeBoss.GetDoorBeside(rules, column, row) ~= nil
    end)

    if route then
        route.isToBase = true
    end

    return route
end

function SiegeBoss.GetDoorBeside(rules, column, row)
    for doorColumn = math.max(column - 1, 1), math.min(column + 1, BoardConfig.SIZE) do
        for doorRow = math.max(row - 1, 1), math.min(row + 1, BoardConfig.SIZE) do
            if rules:IsDoor(doorColumn, doorRow) then return {Column = doorColumn, Row = doorRow} end
        end
    end

    return nil
end

--HIS TURN--

-- A barrier or summon in his way, hit like any enemy piece would
local function StrikeAt(rules, match, king, target, strike)
    if match:RollHit(target.Column, target.Row) then
        match:HurtWhite(target, strike)
    end

    match:SendAttack(king, target, false)

    if target.isStructure then
        rules:OnBarrierAttacked(match, target, king)
    end
end

local function March(rules, match, boss, route, strike)
    local king = boss.King

    if not route.Step then
        local door = route.isToBase and SiegeBoss.GetDoorBeside(rules, king.Column, king.Row)

        if door then
            rules:AttackBase(match, king, door.Column, door.Row, strike)
        end

        return
    end

    local blocker = match:GetPieceAt(route.Step.Column, route.Step.Row)

    if blocker and blocker.Team == "White" then
        StrikeAt(rules, match, king, blocker, strike)
    elseif not blocker and not match:IsMoveBlocked(king) then
        boss:StepTo(route.Step.Column, route.Step.Row)
    end
end

-- His Boss Event turn, with his feet held when a wall is in the way; then, if he hasn't moved and isn't winding up an
-- attack, a step (or a hit) on the way there
function SiegeBoss.TakeTurn(rules, match)
    local boss = rules.Boss
    local king = boss.King
    local strike = boss:Scale(SiegeConfig.BOSS_STRIKE)
    local route = GetRoute(rules, match, boss, strike)
    local column, row = king.Column, king.Row

    king.isHeld = not (route and route.isDirect) or nil
    boss:OnEnemyTurn(match)
    king.isHeld = nil
    rules.hasGrasped = boss.hasGrasped
    rules.CastTime = boss.CastTime

    -- A trap can finish him on the way
    if rules.Boss ~= boss or king:IsStunned() or not match:HasStandingKing() then return end

    -- The enemy AI would march him on the base with the wave
    king.isResting = true

    local hasMoved = king.Column ~= column or king.Row ~= row
    if hasMoved or boss.hasGrasped or boss:IsWindingUp() then return end

    -- The board may have changed under him
    route = GetRoute(rules, match, boss, strike)
    if not route or (route.isDirect and boss.MovesItself) then return end

    March(rules, match, boss, route, strike)
end

return SiegeBoss
