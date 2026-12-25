local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local AIBoard = require(ServerScriptService.AI.AIBoard)
local BossState = require(script.Parent.BossState)
local MonarchBoss = require(script.Parent.MonarchBoss)

local Config = BossConfig.Reaper
local Points = ExpeditionConfig.Enemies.Points
local SAVED_FIELDS = {"SoulPoints", "Attack", "AssimilateReadyTurn", "GraspReadyTurn", "AttackReadyTurn", "CleaveReadyTurn"}

-- Reaper starts with a full army and feeds on what dies. Souls and the damage he deals to Kings fill his
-- Soul Bar, which he spends on an undead army (Resurrection) or his own health (Soul Consumption). His scythe
-- attacks are marked a turn ahead. Runs as the match's Rules
local ReaperBoss = {}
ReaperBoss.__index = ReaperBoss

-- Shared with the Monarch boss
ReaperBoss.Scale = MonarchBoss.Scale
ReaperBoss.SendScale = MonarchBoss.SendScale
ReaperBoss.GetPieceStats = MonarchBoss.GetPieceStats
ReaperBoss.StepTo = MonarchBoss.StepTo
ReaperBoss.IsKingAlive = MonarchBoss.IsKingAlive
ReaperBoss.Announce = MonarchBoss.Announce
ReaperBoss.GetAllies = MonarchBoss.GetAllies
ReaperBoss.GetArmyPoints = MonarchBoss.GetArmyPoints
ReaperBoss.StrikeTile = MonarchBoss.StrikeTile

-- scale grows with the party (BossConfig.GetScale), playerCount brings its extra pieces
function ReaperBoss.GetEnemies(scale, playerCount)
    local enemies = {
        {
            Type = "King",
            Column = Config.TILE[1],
            Row = Config.TILE[2],
            Class = Config.Class,
            MaxHealth = BossConfig.Scale(Config.HEALTH, scale),
            DamageBonus = 0,
            -- A scythe, not a shotgun: the enemy AI never plans a shot for him
            NoGun = true,
        },
    }

    local groups = {Config.StartingArmy}

    for index = 1, playerCount - 1 do
        table.insert(groups, Config.ExtraArmy[index])
    end

    for _, group in ipairs(groups) do
        for _, entry in ipairs(group) do
            local enemy = BossConfig.GetPieceStats(entry[1], scale)
            enemy.Type, enemy.Column, enemy.Row = entry[1], entry[2], entry[3]
            table.insert(enemies, enemy)
        end
    end

    return enemies
end

function ReaperBoss.new(scale)
    local self = setmetatable({}, ReaperBoss)

    self.Match = nil
    self.King = nil
    self.PlayerScale = scale

    -- Souls on the board he can take, filled by the match (MatchClass:DropSoul)
    self.Souls = {}
    self.SoulPoints = Config.SoulBar.START

    -- The attack he's winding up: {Name, Damage, Tiles = {{Column, Row}}, Aim = the {Column, Row} a Slash points at}
    self.Attack = nil

    self.AssimilateReadyTurn = 1
    self.GraspReadyTurn = 1
    self.AttackReadyTurn = 1
    self.CleaveReadyTurn = 1

    -- The match holds the other enemies back while Death's Grasp plays
    self.hasGrasped = false

    return self
end

function ReaperBoss:Setup(match)
    self.Match = match

    -- He plays by these rules, not the class abilities of an enemy King with a shotgun
    match.Boss = nil

    for _, piece in pairs(match.Pieces) do
        if piece.Team == "Black" and piece.Type == "King" then
            self.King = piece
        end
    end

    self:SendScale()
    self:SendSoulBar()
end

function ReaperBoss:SaveState()
    local souls = {}

    for _, soul in pairs(self.Souls) do
        table.insert(souls, soul)
    end

    return BossState.Copy(self, {Souls = souls}, SAVED_FIELDS)
end

function ReaperBoss:RestoreState(saved)
    local match = self.Match
    BossState.Copy(saved, self, SAVED_FIELDS)

    for _, soul in ipairs(saved.Souls) do
        match.NextSoulId = math.max(match.NextSoulId, soul.Id + 1)
        match:PlaceSoul(soul)
    end

    self:SendSoulBar()
end

function ReaperBoss:IsWindingUp()
    return self.Attack ~= nil
end

-- tiles is a list of {Column, Row}
function ReaperBoss:SendEffect(kind, tiles)
    local king = self.King
    self.Match:SendAll("ReaperFx", {Kind = kind, KingId = king.Id, Column = king.Column, Row = king.Row, Tiles = tiles})
end

--SOUL BAR--

-- The bar grows with the party too, since more dies and more is raised
function ReaperBoss:GetMaxSouls()
    return self:Scale(Config.SoulBar.MAX)
end

function ReaperBoss:SendSoulBar()
    self.Match:SendAll("SoulBarChanged", self.King.Id, self.SoulPoints, self:GetMaxSouls())
end

function ReaperBoss:GainSoulPoints(amount)
    if amount <= 0 then return end

    self.SoulPoints = math.min(self.SoulPoints + amount, self:GetMaxSouls())
    self:SendSoulBar()
end

function ReaperBoss:GetSoulRoom()
    return self:GetMaxSouls() - self.SoulPoints
end

-- A soul is worth its piece's points, an undead piece's half as much
local function GetSoulWorth(soul)
    local worth = Points[soul.Type] or 0

    return soul.isUndead and worth * Config.Undead.SOUL_SHARE or worth
end

function ReaperBoss:GetSoulsNear(column, row, exceptId)
    local near = {}

    for id, soul in pairs(self.Souls) do
        if id ~= exceptId and BoardRules.GetDistance(column, row, soul.Column, soul.Row) <= Config.Harvest.RANGE then
            table.insert(near, soul)
        end
    end

    -- Most valuable first
    table.sort(near, function(a, b)
        local worthA, worthB = GetSoulWorth(a), GetSoulWorth(b)
        if worthA ~= worthB then return worthA > worthB end

        return a.Id < b.Id
    end)

    return near
end

-- The soul he'd rather keep for his next Assimilate: the cheapest one near him that moves better than a Pawn
local function GetSpareSoul(souls)
    for index = #souls, 1, -1 do
        if not PieceRules.IsPawn(souls[index].Type) then return souls[index] end
    end

    return nil
end

-- Soul Harvesting: takes the most valuable souls near him until the bar is full. One is left for Assimilate when it's
-- about to be ready, unless that soul is what fills the bar
function ReaperBoss:Harvest()
    local match = self.Match
    local king = self.King
    local near = self:GetSoulsNear(king.Column, king.Row)
    local total = 0

    for _, soul in ipairs(near) do
        total += GetSoulWorth(soul)
    end

    local spare = match.Turn + 1 >= self.AssimilateReadyTurn and GetSpareSoul(near) or nil

    if spare and total >= self:GetSoulRoom() then
        spare = nil
    end

    local absorbed = {}
    local gained = 0

    for _, soul in ipairs(near) do
        if gained >= self:GetSoulRoom() then break end

        if soul ~= spare then
            gained += GetSoulWorth(soul)
            table.insert(absorbed, soul.Id)
        end
    end

    if #absorbed == 0 then return end

    match:TakeSouls(absorbed)
    match:SendAll("SoulsRemoved", absorbed, true, king.Column, king.Row)
    self:GainSoulPoints(gained)
end

-- A random tile as close to him as possible, but never right next to a player's King
function ReaperBoss:GetSpawnTile()
    local match = self.Match
    local king = self.King
    local sides = match:GetStandingSides()

    for distance = 1, BoardConfig.SIZE do
        local ring = {}

        for column = king.Column - distance, king.Column + distance do
            for row = king.Row - distance, king.Row + distance do
                local isRing = BoardRules.GetDistance(king.Column, king.Row, column, row) == distance
                local isFree = isRing and BoardRules.IsOnBoard(column, row) and not match:IsOccupied(column, row) and match:CanEnemySpawn(column, row)

                for _, side in ipairs(sides) do
                    if BoardRules.GetDistance(side.King.Column, side.King.Row, column, row) <= 1 then
                        isFree = false
                    end
                end

                if isFree then
                    table.insert(ring, {Column = column, Row = row})
                end
            end
        end

        if #ring > 0 then return ring[match.Random:NextInteger(1, #ring)] end
    end

    return nil
end

-- A random piece type the points left can buy, by weight, or nil
local function PickUndead(random, pointsLeft, counts)
    local options = {}
    local totalWeight = 0

    for _, option in ipairs(Config.Resurrection.POOL) do
        if Points[option.Type] <= pointsLeft and (counts[option.Type] or 0) < option.Max then
            table.insert(options, option)
            totalWeight += option.Weight
        end
    end

    local roll = random:NextNumber() * totalWeight

    for _, option in ipairs(options) do
        roll -= option.Weight
        if roll < 0 then return option.Type end
    end

    return nil
end

-- Resurrection: an army of undead around him, as many points as the board's limit leaves room for. They rise this
-- turn and act from the next. Returns the points raised
function ReaperBoss:Resurrect(budget)
    local match = self.Match
    local pointsLeft = budget
    local counts = {}
    local undeadIds = {}
    local risenTiles = {}

    while true do
        local pieceType = PickUndead(match.Random, pointsLeft, counts)
        local tile = pieceType and self:GetSpawnTile()
        if not tile then break end

        local stats = self:GetPieceStats(pieceType)
        stats.MaxHealth = math.round(stats.MaxHealth * Config.Undead.HEALTH_SHARE)

        local piece = match:AddPiece(pieceType, "Black", tile.Column, tile.Row, nil, nil, nil, stats)

        piece.isUndead = true
        -- Kept if a Pawn promotes
        piece.HealthShare = Config.Undead.HEALTH_SHARE
        piece.isResting = true

        counts[pieceType] = (counts[pieceType] or 0) + 1
        pointsLeft -= Points[pieceType]
        table.insert(undeadIds, piece.Id)
        table.insert(risenTiles, {tile.Column, tile.Row})
    end

    if #undeadIds == 0 then return 0 end

    match:SendAll("PiecesUndead", undeadIds)
    self:SendEffect("Resurrection", risenTiles)
    match:SendAll("AbilitySound", "Assimilate")
    self:Announce("Resurrection")

    return budget - pointsLeft
end

-- Soul Consumption: heals him with as much of the bar as his wounds can use, in whole points. Returns the souls used
function ReaperBoss:ConsumeSouls()
    local king = self.King
    local healPerSoul = Config.SoulConsumption.HEAL_PER_SOUL
    local heal = math.min(math.floor(self.SoulPoints * healPerSoul), king.MaxHealth - king.Health)

    self:SendEffect("Soul Consumption")
    king.Health = king.Health + heal
    self.Match:SendAll("PieceHealed", king.Id, king.Health)
    self.Match:SendAll("AbilitySound", "ReapersHigh")
    self:Announce("Soul Consumption")

    return heal / healPerSoul
end

-- From MIN_CAST souls: they go to his health when he's badly hurt and still has an army to hide behind, otherwise to as
-- many undead as they and the army limit allow. With no room for any he heals once he's missing what MIN_CAST would
-- give back, or keeps filling the bar. One cast a turn, and what he doesn't use stays in the bar
function ReaperBoss:SpendSoulBar()
    local minCast = self:Scale(Config.SoulBar.MIN_CAST)
    if self.SoulPoints < minCast then return end

    local king = self.King
    local consumption = Config.SoulConsumption
    local armyPoints = self:GetArmyPoints()
    local budget = math.min(self.SoulPoints, self:Scale(Config.ARMY_LIMIT) - armyPoints)
    local canResurrect = budget >= self:Scale(Config.Resurrection.MIN_POINTS)
    local isHurt = king.Health <= king.MaxHealth * consumption.LOW_HEALTH
    local spent = 0

    if isHurt and (armyPoints >= self:Scale(consumption.MIN_ARMY) or not canResurrect) then
        spent = self:ConsumeSouls()
    elseif canResurrect then
        spent = self:Resurrect(budget)
    elseif king.MaxHealth - king.Health >= minCast * consumption.HEAL_PER_SOUL then
        spent = self:ConsumeSouls()
    else
        return
    end

    self.SoulPoints -= spent
    self:SendSoulBar()
end

--MOVEMENT--

-- Death's Grasp: the Grave Knight's pull, on up to MAX_TARGETS Kings at once, nearest first
function ReaperBoss:Grasp()
    local match = self.Match
    local king = self.King
    local grasp = Config.Grasp

    -- He waits until he can attack, so a grab is always followed by an attack
    if match.Turn < self.GraspReadyTurn or not self:IsAttackReady() then return end

    local targets = {}

    for _, side in ipairs(match:GetStandingSides()) do
        local distance = BoardRules.GetDistance(king.Column, king.Row, side.King.Column, side.King.Row)

        local isInReach = distance > 1 and distance <= grasp.RANGE and match:CanEnemyReach(king.Column, king.Row, side.King.Column, side.King.Row)

        if isInReach and not match:IsKingHidden(side.King) then
            table.insert(targets, {Side = side, Distance = distance})
        end
    end

    table.sort(targets, function(a, b)
        return a.Distance < b.Distance
    end)

    for index = 1, math.min(grasp.MAX_TARGETS, #targets) do
        local side = targets[index].Side
        local target = side.King
        local column, row = match:GetGraspTile(king, side)

        if column ~= target.Column or row ~= target.Row then
            target:SetTile(column, row)
            match:SendAll("KingGrasped", {KnightId = king.Id, KingId = target.Id, Column = column, Row = row})
            match:OnUnitMoved(target)
            self.hasGrasped = true
        end
    end

    if self.hasGrasped then
        self.GraspReadyTurn = match.Turn + grasp.COOLDOWN + 1
        king.isResting = true
        self:Announce("Death's Grasp")
    end
end

function ReaperBoss:IsAttackReady()
    return self.Match.Turn >= self.AttackReadyTurn
end

-- How good a tile is to stand on: souls to harvest, a King in the scythe's reach (once he can attack again), and the
-- damage he could take there
function ReaperBoss:ScoreTile(context, column, row, exceptId)
    local harvest = 0

    for _, soul in ipairs(self:GetSoulsNear(column, row, exceptId)) do
        harvest += GetSoulWorth(soul)
    end

    local score = math.min(harvest, self:GetSoulRoom()) - AIBoard.GetDanger(context, column, row, self.King)
    if not self:IsAttackReady() then return score end

    for _, side in ipairs(self.Match:GetStandingSides()) do
        if BoardRules.GetDistance(column, row, side.King.Column, side.King.Row) <= Config.Cleave.RADIUS then
            return score + Config.Assimilate.ATTACK_VALUE
        end
    end

    return score
end

function ReaperBoss:MoveTo(column, row)
    local king = self.King

    king.Column = column
    king.Row = row
    king.isResting = true
    self.Match:SendAll("PieceMoved", king.Id, column, row)
    self.Match:OnUnitMoved(king)
end

function ReaperBoss:IsNearKing(column, row)
    for _, side in ipairs(self.Match:GetStandingSides()) do
        if BoardRules.GetDistance(column, row, side.King.Column, side.King.Row) <= Config.Cleave.RADIUS then return true end
    end

    return false
end

-- Every other tile he can walk to in STEPS king steps
function ReaperBoss:GetWalkTiles()
    local match = self.Match
    local start = {Column = self.King.Column, Row = self.King.Row}
    local seen = {[start.Column * 100 + start.Row] = true}
    local edge = {start}
    local tiles = {}

    for _ = 1, Config.Reposition.STEPS do
        local nextEdge = {}

        for _, tile in ipairs(edge) do
            for column = tile.Column - 1, tile.Column + 1 do
                for row = tile.Row - 1, tile.Row + 1 do
                    local key = column * 100 + row

                    if not seen[key] and BoardRules.IsOnBoard(column, row) and not match:IsOccupied(column, row)
                        and match:CanEnemyStand(start.Column, start.Row, column, row) then
                        seen[key] = true

                        local reached = {Column = column, Row = row}
                        table.insert(nextEdge, reached)
                        table.insert(tiles, reached)
                    end
                end
            end
        end

        edge = nextEdge
    end

    return tiles
end

-- Backs off to the best tile out of the scythe's reach of every King (any tile if there's none), so he comes at them
-- from somewhere new. Returns true if he moved, which is his whole turn
function ReaperBoss:Reposition()
    local match = self.Match

    if self:IsAttackReady() or match:IsMoveBlocked(self.King) then return false end
    if not self:IsNearKing(self.King.Column, self.King.Row) then return false end
    if match.Random:NextNumber() >= Config.Reposition.CHANCE then return false end

    local context = AIBoard.BuildContext(match)
    local best = nil

    for _, tile in ipairs(self:GetWalkTiles()) do
        local isClear = not self:IsNearKing(tile.Column, tile.Row)
        -- The random part only settles ties
        local score = self:ScoreTile(context, tile.Column, tile.Row) + match.Random:NextNumber() * 0.1

        if not best or (isClear and not best.isClear) or (isClear == best.isClear and score > best.Score) then
            best = {Column = tile.Column, Row = tile.Row, Score = score, isClear = isClear}
        end
    end

    if not best then return false end

    self:MoveTo(best.Column, best.Row)

    return true
end

-- Assimilate: uses up a soul to move like its piece when somewhere it reaches beats staying by enough. Returns true
-- if he moved
function ReaperBoss:Assimilate()
    local match = self.Match
    local king = self.King
    local assimilate = Config.Assimilate

    if match.Turn < self.AssimilateReadyTurn or next(self.Souls) == nil or match:IsMoveBlocked(king) then return false end

    local context = AIBoard.BuildContext(match)
    local stayScore = self:ScoreTile(context, king.Column, king.Row)
    local best = nil

    local function IsBlocked(column, row)
        return match:IsOccupied(column, row)
    end

    for id, soul in pairs(self.Souls) do
        -- Using up a soul he could have harvested from here costs its worth
        local isNear = BoardRules.GetDistance(king.Column, king.Row, soul.Column, soul.Row) <= Config.Harvest.RANGE
        local cost = isNear and GetSoulWorth(soul) or 0

        for _, move in pairs(PieceRules.GetMoves(soul.Type, "Black", king.Column, king.Row, IsBlocked)) do
            if not match:CanEnemyStand(king.Column, king.Row, move.Column, move.Row) then continue end

            local score = self:ScoreTile(context, move.Column, move.Row, id) - cost

            if not best or score > best.Score then
                best = {SoulId = id, Column = move.Column, Row = move.Row, Score = score}
            end
        end
    end

    if not best or best.Score - stayScore < assimilate.MIN_GAIN then return false end

    match:TakeSouls({best.SoulId})
    match:SendAll("SoulsRemoved", {best.SoulId})
    match:SendAll("AbilitySound", "Assimilate")

    self:SendEffect("Assimilate", {{king.Column, king.Row}, {best.Column, best.Row}})

    self:MoveTo(best.Column, best.Row)

    self.AssimilateReadyTurn = match.Turn + assimilate.COOLDOWN + 1
    self:Announce("Assimilate")

    return true
end

--SCYTHE--

-- The Double Barrel's whole spread toward a tile; a scythe isn't stopped by what it hits
function ReaperBoss:GetSlashTiles(column, row)
    local king = self.King
    local weapon = ShotgunRules.GetWeapon(Config.Slash.PATTERN)
    local _, tiles = ShotgunRules.GetFireResult(king.Column, king.Row, column - 0.5, row - 0.5, weapon, "Normal")

    return self.Match:GetReachableTiles(king.Column, king.Row, tiles or {})
end

function ReaperBoss:GetCleaveTiles()
    local king = self.King
    local radius = Config.Cleave.RADIUS
    local tiles = {}

    for column = king.Column - radius, king.Column + radius do
        for row = king.Row - radius, king.Row + radius do
            local isOwn = column == king.Column and row == king.Row

            if not isOwn and BoardRules.IsOnBoard(column, row) then
                table.insert(tiles, {Column = column, Row = row})
            end
        end
    end

    return self.Match:GetReachableTiles(king.Column, king.Row, tiles)
end

-- What the tiles would hit right now: Kings count for more than summons
function ReaperBoss:GetTargetValue(tiles)
    local match = self.Match
    local value = 0

    for _, tile in ipairs(tiles) do
        local side = match:GetWhiteKingAt(tile.Column, tile.Row)
        local piece = match:GetPieceAt(tile.Column, tile.Row)

        if side then
            value += match:IsKingHidden(side.King) and 0 or Config.KING_VALUE
        elseif piece and piece.Team == "White" then
            value += 1
        end
    end

    return value
end

-- Winds up whichever attack would hurt the most right now, and holds still until it lands next enemy turn
function ReaperBoss:AimAttack()
    if not self:IsAttackReady() then return end

    local match = self.Match
    local reach = self:GetCleaveTiles()
    local best = nil

    local function Consider(name, attack, tiles, aim)
        local value = self:GetTargetValue(tiles) * attack.DAMAGE

        if value > 0 and (not best or value > best.Value) then
            best = {Name = name, Damage = self:Scale(attack.DAMAGE), Tiles = tiles, Value = value, Aim = aim}
        end
    end

    for _, tile in ipairs(reach) do
        if self:GetTargetValue({tile}) > 0 then
            Consider("Scythe Slash", Config.Slash, self:GetSlashTiles(tile.Column, tile.Row), {tile.Column, tile.Row})
        end
    end

    if match.Turn >= self.CleaveReadyTurn then
        Consider("Cleave", Config.Cleave, reach)
    end

    if not best then return end

    if best.Name == "Cleave" then
        self.CleaveReadyTurn = match.Turn + Config.Cleave.COOLDOWN + 1
    end

    -- Cleave starts it too, so every hit is followed by a turn to breathe
    self.AttackReadyTurn = match.Turn + Config.Slash.COOLDOWN + 1

    self.Attack = best
    self.King.isResting = true
end

-- Stunned, he drops the attack he wound up. Damage dealt to Kings fills the Soul Bar
function ReaperBoss:ResolveAttack()
    local match = self.Match
    local attack = self.Attack
    self.Attack = nil

    if not attack or self.King:IsStunned() then return end

    self:SendEffect(attack.Name, {attack.Aim})

    local struck = {}
    local dealt = 0

    for _, tile in ipairs(attack.Tiles) do
        local side = match:GetWhiteKingAt(tile.Column, tile.Row)
        local before = side and side.King.Health

        self:StrikeTile(tile.Column, tile.Row, attack.Damage, struck)

        if side then
            dealt += math.max(before - side.King.Health, 0)
        end
    end

    self:GainSoulPoints(dealt * Config.SoulBar.PER_DAMAGE)
    self:Announce(attack.Name)
end

--TURN--

-- Before the enemies plan: last turn's attack lands, he feeds and spends his Soul Bar, gets in reach, then winds up
-- the next attack
function ReaperBoss:OnEnemyTurn(match)
    self.hasGrasped = false

    if not self:IsKingAlive() then return end

    self:ResolveAttack()

    -- A Detonate Barrier (Siege) can finish him as his attack lands
    if not self:IsKingAlive() or not match:HasStandingKing() or self.King:IsStunned() then
        match:SendTerrain()
        return
    end

    self:Grasp()

    local hasBackedOff = false

    if not self.hasGrasped and not self:Assimilate() then
        hasBackedOff = self:Reposition()
    end

    self:Harvest()
    self:SpendSoulBar()

    if not hasBackedOff and match:HasStandingKing() then
        self:AimAttack()
    end

    match:SendTerrain()
end

-- The tiles about to be hit, and his own tile for the warning mark over his head
function ReaperBoss:GetTerrain()
    if not self.Attack then return {} end

    local marks = {}

    for _, tile in ipairs(self.Attack.Tiles) do
        table.insert(marks, {tile.Column, tile.Row, 1})
    end

    return {BossMarks = marks, BossWarning = {self.King.Column, self.King.Row}}
end

return ReaperBoss
