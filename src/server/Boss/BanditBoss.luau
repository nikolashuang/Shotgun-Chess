local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local AIBoard = require(ServerScriptService.AI.AIBoard)
local BossState = require(script.Parent.BossState)
local MonarchBoss = require(script.Parent.MonarchBoss)

local Config = BossConfig.Bandit
local AI = Config.AI
-- He vanishes by the Prowler Rook's rules
local StealthConfig = PieceConfig.ProwlerRook
local SAVED_FIELDS = {"hasStealth", "StealthEndTurn", "StealthReadyTurn", "Smokes", "SmokeEndTurn", "SmokeReadyTurn", "CloneReadyTurn", "ChainReadyTurn", "hasCalledBackup"}
local SAVED_UNIT_FIELDS = {"Attack", "CrippleReadyTurn", "isRevealed", "hasCrippled"}

local DIRECTIONS = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, 1}, {1, -1}, {-1, 1}, {-1, -1}}

-- The Bandit King fights alone, hunting whoever is isolated. Every enemy turn he may use one ability
-- (chain, smoke, clones or Stealth), takes a step and marks his next attack, each picked by what the board makes of it.
-- With a King in reach he Cripples instead, without warning.
-- His clones run through the same code with nothing real behind it. Runs as the match's Rules
local BanditBoss = {}
BanditBoss.__index = BanditBoss

-- Shared with the Monarch boss
BanditBoss.Scale = MonarchBoss.Scale
BanditBoss.SendScale = MonarchBoss.SendScale
BanditBoss.GetPieceStats = MonarchBoss.GetPieceStats
BanditBoss.IsKingAlive = MonarchBoss.IsKingAlive
BanditBoss.Announce = MonarchBoss.Announce
-- He picks his own steps, unlike the bosses the enemy AI moves
BanditBoss.MovesItself = true

local function GetKey(column, row)
    return column * 100 + row
end

function BanditBoss.GetEnemies(scale, playerCount)
    return {
        {
            Type = "King",
            Column = Config.TILE[1],
            Row = Config.TILE[2],
            Class = Config.Class,
            MaxHealth = BossConfig.GetBossHealth(Config.HEALTH, playerCount),
            DamageBonus = 0,
            NoGun = true,
        },
    }
end

function BanditBoss.new(scale)
    local self = setmetatable({}, BanditBoss)

    self.Match = nil
    self.King = nil
    self.PlayerScale = scale
    -- His damage's growth on top of the party's (Expedition's Acts)
    self.ActScale = 1

    -- He and his clones, each {Piece, isReal, Attack, CrippleReadyTurn, isRevealed, hasCrippled}. Attack is what it's
    -- winding up: {Name, Tiles, From = {Column, Row}, Aim = {Column, Row}, Direction}. It lands from
    -- From even if Wind Weaver has moved him since
    self.Self = nil
    self.Clones = {}

    -- His own Stealth, apart from what smoke hides
    self.hasStealth = false
    self.StealthEndTurn = 0
    self.StealthReadyTurn = 1

    -- Centers of the smoke screens, empty when there are none
    self.Smokes = {}
    self.SmokeEndTurn = 0
    self.SmokeReadyTurn = 1

    self.CloneReadyTurn = 1
    self.ChainReadyTurn = 1
    self.hasCalledBackup = false

    return self
end

local function NewUnit(piece, isReal, crippleReadyTurn)
    return {
        Piece = piece,
        isReal = isReal,
        Attack = nil,
        CrippleReadyTurn = crippleReadyTurn,
        -- Seen inside smoke until the next enemy turn, after attacking or being hit
        isRevealed = false,
        -- Used Cripple this turn, in place of its marked attack, ability and step
        hasCrippled = false,
    }
end

function BanditBoss:Setup(match)
    self.Match = match

    -- He plays by these rules, not the class abilities of an enemy King with a shotgun
    match.Boss = nil

    for _, piece in pairs(match.Pieces) do
        if piece.Team == "Black" and piece.Type == "King" and not piece.isClone then
            self.King = piece
        end
    end

    self.Self = NewUnit(self.King, true, 1)
    self:SendScale()
end

function BanditBoss:SaveState()
    local clones = {}

    for _, clone in ipairs(self.Clones) do
        table.insert(clones, BossState.Copy(clone, {Id = clone.Piece.Id}, SAVED_UNIT_FIELDS))
    end

    return BossState.Copy(self, {Self = BossState.Copy(self.Self, {}, SAVED_UNIT_FIELDS), Clones = clones}, SAVED_FIELDS)
end

function BanditBoss:RestoreState(saved, newIds)
    BossState.Copy(saved, self, SAVED_FIELDS)
    BossState.Copy(saved.Self, self.Self, SAVED_UNIT_FIELDS)

    for _, savedClone in ipairs(saved.Clones) do
        local piece = self.Match.Pieces[newIds[savedClone.Id]]

        if piece then
            piece.StatusSource = self.King
            table.insert(self.Clones, BossState.Copy(savedClone, NewUnit(piece, false, 1), SAVED_UNIT_FIELDS))
        end
    end

    if #self.Smokes > 0 then
        self:SendEffect("Smoke Screens", {Tiles = self.Smokes})
    end
end

function BanditBoss:IsWindingUp()
    return self.Self.Attack ~= nil
end

function BanditBoss:StepTo(column, row)
    local king = self.King
    if self.Match:InterceptWhite(king, column, row) then return end

    king.Column, king.Row = column, row
    self:SendEffect("Step", {Id = king.Id, Column = column, Row = row})
    self.Match:OnUnitMoved(king)
end

function BanditBoss:SendEffect(kind, fields)
    fields.Kind = kind
    self.Match:SendAll("BanditFx", fields)
end

function BanditBoss:IsUnitAlive(unit)
    return self.Match.Pieces[unit.Piece.Id] == unit.Piece
end

function BanditBoss:GetUnit(piece)
    if piece == self.King then return self.Self end

    for _, clone in ipairs(self.Clones) do
        if clone.Piece == piece then return clone end
    end

    return nil
end

-- Clones are Kings too, so the fight is won by his death alone
function BanditBoss:CheckResult()
    return not self:IsKingAlive() and "Victory" or nil
end

--TARGETS--

-- Every white unit he can go after: {Unit, Column, Row, isKing}
function BanditBoss:GetWhites()
    local match = self.Match
    local whites = {}

    for _, side in ipairs(match:GetStandingSides()) do
        table.insert(whites, {Unit = side.King, Column = side.King.Column, Row = side.King.Row, isKing = true})
    end

    for _, piece in pairs(match.Pieces) do
        if piece.Team == "White" and piece.Type ~= "King" and not piece.isStructure then
            table.insert(whites, {Unit = piece, Column = piece.Column, Row = piece.Row, isKing = false})
        end
    end

    return whites
end

local function CountFriendsNear(whites, unit, column, row)
    local count = 0

    for _, white in ipairs(whites) do
        if white.Unit ~= unit and BoardRules.GetDistance(column, row, white.Column, white.Row) <= Config.Opportunist.RADIUS then
            count += 1
        end
    end

    return count
end

-- Opportunist: isolated targets take more
function BanditBoss:GetDamage(whites, target, baseDamage)
    local isIsolated = CountFriendsNear(whites, target.Unit, target.Column, target.Row) == 0
    local bonus = isIsolated and 1 + Config.Opportunist.BONUS or 1

    return math.round(baseDamage * self.PlayerScale * self.ActScale * bonus)
end

local function FindWhite(whites, column, row)
    for _, white in ipairs(whites) do
        if white.Column == column and white.Row == row then return white end
    end

    return nil
end

function BanditBoss:GetNearestKingDistance(whites, column, row)
    local nearest = math.huge

    for _, white in ipairs(whites) do
        if white.isKing then
            nearest = math.min(nearest, BoardRules.GetDistance(column, row, white.Column, white.Row))
        end
    end

    return nearest
end

--ATTACK SHAPES--

-- The straight line in one direction, stopping before one of his own side or a wall
function BanditBoss:GetLineTiles(unit, column, row, direction, range)
    local tiles = {}

    for step = 1, range do
        local tileColumn, tileRow = column + direction[1] * step, row + direction[2] * step
        if not BoardRules.IsOnBoard(tileColumn, tileRow) or not self.Match:CanEnemyReach(column, row, tileColumn, tileRow) then break end

        local blocker = self.Match:GetPieceAt(tileColumn, tileRow)
        if blocker and blocker ~= unit.Piece and (blocker.Team == "Black" or blocker.isStructure) then break end

        table.insert(tiles, {Column = tileColumn, Row = tileRow})
    end

    return tiles
end

local function GetFirstInLine(whites, tiles)
    for _, tile in ipairs(tiles) do
        local white = FindWhite(whites, tile.Column, tile.Row)
        if white then return white end
    end

    return nil
end

-- The Pump's spread toward a tile. With isBlocking the daggers stop at the first white unit, like pellets
local function GetThrow(column, row, aim, isBlocking)
    local weapon = ShotgunRules.GetWeapon(Config.Throw.PATTERN)
    return ShotgunRules.GetFireResult(column, row, aim.Column - 0.5, aim.Row - 0.5, weapon, "Normal", isBlocking)
end

local function GetThrowDamage(column, row, target)
    local weapon = ShotgunRules.GetWeapon(Config.Throw.PATTERN)
    local distance = BoardRules.GetDistance(column, row, target.Column, target.Row)

    return Config.Throw.DAMAGE * ShotgunRules.GetDamage(distance, weapon) / weapon.MaxDamage
end

--CHOOSING AN ATTACK--

-- Chance the target is still on a marked tile when the attack lands. A King who can't move is a sure hit; one who can
-- is likelier to be caught the more of the tiles around him are marked
function BanditBoss:GetHoldChance(target, tiles)
    local unit = target.Unit
    if unit:IsCrippled() or unit:IsStunned() then return 1 end
    if not target.isKing then return AI.SUMMON_HOLD end

    local marked = {}
    for _, tile in ipairs(tiles) do
        marked[GetKey(tile.Column, tile.Row)] = true
    end

    local open, covered = 0, 0

    for column = target.Column - 1, target.Column + 1 do
        for row = target.Row - 1, target.Row + 1 do
            local isOwn = column == target.Column and row == target.Row

            if isOwn or BoardRules.IsOnBoard(column, row) and not self.Match:IsOccupied(column, row) then
                open += 1
                covered += marked[GetKey(column, row)] and 1 or 0
            end
        end
    end

    return AI.MIN_HOLD + (1 - AI.MIN_HOLD) * covered / open
end

function BanditBoss:GetHitValue(whites, target, tiles, baseDamage, bleedTurns)
    local weight = target.isKing and Config.KING_VALUE or 1
    local damage = self:GetDamage(whites, target, baseDamage) + bleedTurns * target.Unit:GetBleedDamage()

    return weight * damage * self:GetHoldChance(target, tiles)
end

-- The best attack to mark from a tile against where everyone stands now, or nil if nothing is in reach
function BanditBoss:GetBestAttack(unit, column, row, whites)
    local match = self.Match
    local best = nil

    local function Consider(name, value, tiles, aim, direction)
        if value > 0 and #tiles > 0 and (not best or value > best.Value) then
            best = {Name = name, Value = value, Tiles = tiles, From = {Column = column, Row = row}, Aim = aim, Direction = direction}
        end
    end

    for _, direction in ipairs(DIRECTIONS) do
        local aim = {Column = column + direction[1], Row = row + direction[2]}
        local stabTiles = self:GetLineTiles(unit, column, row, direction, Config.Stab.RANGE)
        local stabbed = GetFirstInLine(whites, stabTiles)

        if stabbed and not match:IsKingHidden(stabbed.Unit) then
            Consider("Stab", self:GetHitValue(whites, stabbed, stabTiles, Config.Stab.DAMAGE, Config.Stab.BLEED_TURNS), stabTiles, aim, direction)
        end
    end

    local function IsWhiteTile(tileColumn, tileRow)
        return FindWhite(whites, tileColumn, tileRow) ~= nil
    end

    local range = ShotgunRules.GetWeapon(Config.Throw.PATTERN).MaxRange

    for _, aimed in ipairs(whites) do
        if BoardRules.GetDistance(column, row, aimed.Column, aimed.Row) > range or match:IsKingHidden(aimed.Unit) then continue end

        local _, throwTiles = GetThrow(column, row, aimed)
        local _, hitTiles = GetThrow(column, row, aimed, IsWhiteTile)
        local value = 0

        throwTiles = match:GetReachableTiles(column, row, throwTiles or {})

        for _, tile in ipairs(match:GetReachableTiles(column, row, hitTiles or {})) do
            local target = FindWhite(whites, tile.Column, tile.Row)

            if target then
                value += self:GetHitValue(whites, target, throwTiles, GetThrowDamage(column, row, target), Config.Throw.BLEED_TURNS)
            end
        end

        Consider("Dagger Throw", value, throwTiles, {Column = aimed.Column, Row = aimed.Row})
    end

    return best
end

function BanditBoss:AimAttack(unit)
    local piece = unit.Piece
    unit.Attack = self:GetBestAttack(unit, piece.Column, piece.Row, self:GetWhites())
end

--LANDING AN ATTACK--

-- Hits the white unit for real, or only shows the number when a clone swings. Returns false when smoke makes it miss
function BanditBoss:StrikeTarget(unit, whites, target, baseDamage, bleedTurns, hits)
    local match = self.Match
    if not match:RollHit(target.Column, target.Row) then return false end

    local damage = self:GetDamage(whites, target, baseDamage)
    table.insert(hits, {Column = target.Column, Row = target.Row, Damage = damage})

    if not unit.isReal then return true end

    local health, targetId = match:DamageWhiteTile(target.Column, target.Row, damage)

    -- Co-op Kings are shown by DamageWhiteTile itself; a solo King and summons are shown here
    if target.isKing and not targetId then
        match:SendAll("KingAttacked", nil, health)
    elseif not target.isKing then
        match:SendAll("PieceDamaged", targetId, health)
    end

    if target.Unit:IsAlive() and not target.Unit.isImmune and bleedTurns > 0 then
        target.Unit:ApplyBleed(bleedTurns)
    end

    return true
end

function BanditBoss:LandStab(unit, attack, whites, hits)
    local from = attack.From or unit.Piece
    local tiles = self:GetLineTiles(unit, from.Column, from.Row, attack.Direction, Config.Stab.RANGE)
    local target = GetFirstInLine(whites, tiles)

    if target then
        self:StrikeTarget(unit, whites, target, Config.Stab.DAMAGE, Config.Stab.BLEED_TURNS, hits)
    end
end

function BanditBoss:LandThrow(unit, attack, whites, hits)
    local from = attack.From or unit.Piece

    local function IsWhiteTile(tileColumn, tileRow)
        return FindWhite(whites, tileColumn, tileRow) ~= nil
    end

    local pellets, hitTiles = GetThrow(from.Column, from.Row, attack.Aim, IsWhiteTile)

    for _, tile in ipairs(self.Match:GetReachableTiles(from.Column, from.Row, hitTiles or {})) do
        local target = FindWhite(whites, tile.Column, tile.Row)

        if target then
            self:StrikeTarget(unit, whites, target, GetThrowDamage(from.Column, from.Row, target), Config.Throw.BLEED_TURNS, hits)
        end
    end

    return pellets
end

-- Last turn's wind up lands on whoever is still there. Stunned, it's dropped
function BanditBoss:ResolveAttack(unit)
    local attack = unit.Attack
    unit.Attack = nil

    if not attack or unit.Piece:IsStunned() then return end

    self:Reveal(unit)

    local from = attack.From or unit.Piece
    local whites = self:GetWhites()
    local hits = {}
    local effect = {Id = unit.Piece.Id, Column = from.Column, Row = from.Row, Aim = attack.Aim, Hits = hits}

    if attack.Name == "Dagger Throw" then
        effect.Pellets = self:LandThrow(unit, attack, whites, hits)
    else
        self:LandStab(unit, attack, whites, hits)
    end

    self:SendEffect(attack.Name, effect)

    if unit.isReal then
        self:Announce(attack.Name)
    end
end

--CRIPPLE--

-- The free tile past the target, or the closest one to it still next to the target
function BanditBoss:GetTileBehind(piece, target, direction)
    local behindColumn, behindRow = target.Column + direction[1], target.Row + direction[2]
    local best, bestDistance = nil, math.huge

    for column = target.Column - 1, target.Column + 1 do
        for row = target.Row - 1, target.Row + 1 do
            if BoardRules.IsOnBoard(column, row) and not self.Match:IsOccupied(column, row) and self.Match:CanEnemyStand(piece.Column, piece.Row, column, row) then
                local distance = (column - behindColumn) ^ 2 + (row - behindRow) ^ 2

                if distance < bestDistance then
                    best, bestDistance = {Column = column, Row = row}, distance
                end
            end
        end
    end

    -- Any further round than his side of the target isn't behind him
    return bestDistance <= 2 and best or nil
end

-- The King Cripple is worth the most on from a tile, or nil when none is in reach. One already held is left alone
function BanditBoss:GetBestCripple(unit, column, row, whites)
    local match = self.Match
    local hasBackup = match:CountPieces(Config.Backup.PIECE, "Black") > 0
    local holdValue = AI.CRIPPLE_VALUE + (hasBackup and AI.CRIPPLE_BACKUP_VALUE or 0)
    local best = nil

    for _, direction in ipairs(DIRECTIONS) do
        local target = GetFirstInLine(whites, self:GetLineTiles(unit, column, row, direction, Config.Cripple.RANGE))
        if not target or not target.isKing or target.Unit:IsCrippled() or match:IsKingHidden(target.Unit) then continue end

        local damage = self:GetDamage(whites, target, Config.Cripple.DAMAGE) + Config.Cripple.BLEED_TURNS * target.Unit:GetBleedDamage()
        local score = Config.KING_VALUE * (damage + holdValue) * match:GetHitChance(target.Column, target.Row)

        if score > 0 and (not best or score > best.Score) then
            best = {Target = target, Direction = direction, Score = score}
        end
    end

    return best
end

-- What he could Cripple right now
function BanditBoss:FindCripple(unit)
    local piece = unit.Piece
    if piece:IsStunned() or self.Match.Turn < unit.CrippleReadyTurn or self.Match:IsMoveBlocked(piece) then return nil end

    return self:GetBestCripple(unit, piece.Column, piece.Row, self:GetWhites())
end

-- No warning: it lands at once in place of what he had marked, and he ends up behind the King
function BanditBoss:CastCripple(unit, cripple)
    local match = self.Match
    local piece = unit.Piece
    local target, direction = cripple.Target, cripple.Direction
    local hits = {}
    local effect = {
        Id = piece.Id,
        Column = piece.Column,
        Row = piece.Row,
        Aim = {Column = piece.Column + direction[1], Row = piece.Row + direction[2]},
        Hits = hits,
    }

    self:Reveal(unit)
    unit.Attack = nil
    unit.hasCrippled = true
    unit.CrippleReadyTurn = match.Turn + Config.Cripple.COOLDOWN + 1

    if self:StrikeTarget(unit, self:GetWhites(), target, Config.Cripple.DAMAGE, Config.Cripple.BLEED_TURNS, hits) then
        if unit.isReal and target.Unit:IsAlive() and not target.Unit.isImmune then
            target.Unit:Cripple(Config.Cripple.TURNS, match.Turn)
        end

        effect.Landing = self:GetTileBehind(piece, target, direction)
    end

    if effect.Landing then
        piece.Column, piece.Row = effect.Landing.Column, effect.Landing.Row
    end

    self:SendEffect("Cripple", effect)

    if unit.isReal then
        self:Announce("Cripple")
    end

    if effect.Landing then
        match:OnUnitMoved(piece)
    end
end

--HIDING--

function BanditBoss:IsInSmoke(column, row)
    for _, smoke in ipairs(self.Smokes) do
        if BoardRules.GetDistance(column, row, smoke.Column, smoke.Row) <= Config.Smoke.RADIUS then return true end
    end

    return false
end

function BanditBoss:IsSmokeHidden(unit)
    return not unit.isRevealed and self:IsInSmoke(unit.Piece.Column, unit.Piece.Row)
end

-- Hidden by his own Stealth or by smoke, tracked apart: losing one never takes away the other
function BanditBoss:UpdateHidden(unit)
    if not self:IsUnitAlive(unit) then return end

    local isHidden = unit.isReal and self.hasStealth or self:IsSmokeHidden(unit)
    if isHidden == (unit.Piece.isStealthed == true) then return end

    unit.Piece.isStealthed = isHidden or nil
    self.Match:SendAll("PieceStealthed", unit.Piece.Id, isHidden)
end

function BanditBoss:EndStealth()
    if not self.hasStealth then return end

    self.hasStealth = false
    self.StealthReadyTurn = self.Match.Turn + StealthConfig.COOLDOWN
end

-- Wind Weaver can blow him or a clone into smoke or out of it
function BanditBoss:OnUnitPushed(piece)
    local unit = self:GetUnit(piece)

    if unit then
        self:UpdateHidden(unit)
    end
end

-- Attacking gives away both; smoke covers him again on the next enemy turn
function BanditBoss:Reveal(unit)
    if unit.isReal then
        self:EndStealth()
    end

    unit.isRevealed = true
    self:UpdateHidden(unit)
end

function BanditBoss:CastStealth()
    self.hasStealth = true
    self.StealthEndTurn = self.Match.Turn + StealthConfig.STEALTH_TURNS
    self:UpdateHidden(self.Self)
    self:Announce("Stealth")
end

-- One over him, one within reach of a King, and one far from both to slip away to; none overlap
function BanditBoss:CastSmoke()
    local match = self.Match
    local king = self.King
    local radius = Config.Smoke.RADIUS
    local whites = self:GetWhites()
    local centers = {}

    local function PickCenter(getScore)
        local best, bestScore = nil, -math.huge

        for column = 1 + radius, BoardConfig.SIZE - radius do
            for row = 1 + radius, BoardConfig.SIZE - radius do
                local isClear = match:CanEnemySpawn(column, row - radius)

                for _, center in ipairs(centers) do
                    if BoardRules.GetDistance(column, row, center.Column, center.Row) <= radius * 2 then
                        isClear = false
                    end
                end

                local score = isClear and getScore(column, row) + match.Random:NextNumber() or -math.huge

                if score > bestScore then
                    best, bestScore = {Column = column, Row = row}, score
                end
            end
        end

        if best then
            table.insert(centers, best)
        end
    end

    PickCenter(function(column, row)
        return BoardRules.GetDistance(column, row, king.Column, king.Row) <= radius and 1 or -100
    end)

    PickCenter(function(column, row)
        return -math.abs(self:GetNearestKingDistance(whites, column, row) - AI.SMOKE_KING_DISTANCE)
    end)

    for _ = #centers + 1, Config.Smoke.COUNT do
        PickCenter(function(column, row)
            local nearest = self:GetNearestKingDistance(whites, column, row)

            for _, center in ipairs(centers) do
                nearest = math.min(nearest, BoardRules.GetDistance(column, row, center.Column, center.Row))
            end

            return nearest
        end)
    end

    self.Smokes = centers
    self.SmokeEndTurn = match.Turn + Config.Smoke.TURNS
    self:SendEffect("Smoke Screens", {Column = king.Column, Row = king.Row, Tiles = centers})
    self:Announce("Smoke Screens")
end

function BanditBoss:ClearSmoke()
    if #self.Smokes == 0 then return end

    self.Smokes = {}
    self.SmokeReadyTurn = self.Match.Turn + Config.Smoke.COOLDOWN
    self:SendEffect("Smoke Cleared", {})
end

--CLONES--

function BanditBoss:RemoveClone(clone)
    local index = table.find(self.Clones, clone)
    if index then
        table.remove(self.Clones, index)
    end

    local piece = clone.Piece
    piece.Health = 0
    self.Match.Pieces[piece.Id] = nil
    self:SendEffect("Clone Gone", {Id = piece.Id, Column = piece.Column, Row = piece.Row})
end

-- Any hit that would hurt a clone destroys it. It isn't a kill: no soul, ultimate charge or Index entry
function BanditBoss:BreakClone(piece, amount)
    local clone = self:GetUnit(piece)
    if amount <= 0 or not clone then return false end

    self:RemoveClone(clone)
    self.Match:SendTerrain()

    return true
end

-- He and three copies step out of the smoke in random order, so nobody can tell which spot is his
function BanditBoss:CastDoppelganger()
    local match = self.Match
    local king = self.King
    local range = Config.Doppelganger.RANGE

    for _, clone in ipairs(table.clone(self.Clones)) do
        self:RemoveClone(clone)
    end

    local free = {}

    for column = king.Column - range, king.Column + range do
        for row = king.Row - range, king.Row + range do
            if BoardRules.IsOnBoard(column, row) and not match:IsOccupied(column, row) and match:CanEnemyStand(king.Column, king.Row, column, row) then
                table.insert(free, {Column = column, Row = row})
            end
        end
    end

    match.Random:Shuffle(free)

    local spots = {{Column = king.Column, Row = king.Row}}
    table.move(free, 1, math.min(#free, Config.Doppelganger.CLONES), 2, spots)
    match.Random:Shuffle(spots)

    self:EndStealth()
    self.Self.isRevealed = false
    king.Column, king.Row = spots[1].Column, spots[1].Row
    self:SendEffect("Doppelganger", {Id = king.Id, Column = king.Column, Row = king.Row, Tiles = spots})

    for index = 2, #spots do
        local copy = match:AddPiece("King", "Black", spots[index].Column, spots[index].Row, king.Health, nil, Config.Class, {
            MaxHealth = king.MaxHealth,
            NoGun = true,
        })

        copy.isClone = true
        -- Hovering it shows his bleeds as its own
        copy.StatusSource = king
        copy.isResting = true
        table.insert(self.Clones, NewUnit(copy, false, self.Self.CrippleReadyTurn))
    end

    self.CloneReadyTurn = match.Turn + Config.Doppelganger.COOLDOWN + 1
    self:Announce("Doppelganger")
    match:OnUnitMoved(king)
end

--CHAIN REPOSITION--

-- Tiles the target could be swung to, a quarter or half turn either way around him. Only when every one of those is
-- taken does he look at the rest of the arc
function BanditBoss:GetSwings(target)
    local king = self.King
    local acrossColumns, acrossRows = target.Column - king.Column, target.Row - king.Row
    local swings, fallbacks = {}, {}

    for _, turn in ipairs({1, -1}) do
        for angle = 15, 180, 15 do
            local radians = math.rad(angle * turn)
            local column = king.Column + math.round(acrossColumns * math.cos(radians) - acrossRows * math.sin(radians))
            local row = king.Row + math.round(acrossColumns * math.sin(radians) + acrossRows * math.cos(radians))

            if BoardRules.IsOnBoard(column, row) and not self.Match:IsOccupied(column, row) then
                local isFull = table.find(Config.Chain.ANGLES, angle) ~= nil
                table.insert(isFull and swings or fallbacks, {Column = column, Row = row, Angle = angle * turn})
            end
        end
    end

    return #swings > 0 and swings or fallbacks
end

-- The swing that best cuts a King off from his allies, and how much it's worth over leaving him there
function BanditBoss:GetBestSwing()
    local match = self.Match
    local king = self.King
    local whites = self:GetWhites()
    local before = self:GetBestAttack(self.Self, king.Column, king.Row, whites)
    local best = nil

    for index, target in ipairs(whites) do
        local isInReach = target.isKing and BoardRules.GetDistance(king.Column, king.Row, target.Column, target.Row) <= Config.Chain.RANGE
            and match:CanEnemyReach(king.Column, king.Row, target.Column, target.Row)
        if not isInReach or match:IsKingHidden(target.Unit) or match:GetHitChance(target.Column, target.Row) < 1 then continue end

        local friendsBefore = CountFriendsNear(whites, target.Unit, target.Column, target.Row)
        if friendsBefore == 0 then continue end

        for _, swing in ipairs(self:GetSwings(target)) do
            local friendsAfter = CountFriendsNear(whites, target.Unit, swing.Column, swing.Row)
            if friendsAfter >= friendsBefore then continue end

            local moved = table.clone(whites)
            moved[index] = {Unit = target.Unit, Column = swing.Column, Row = swing.Row, isKing = true}

            local after = self:GetBestAttack(self.Self, king.Column, king.Row, moved)
            local score = (after and after.Value or 0) - (before and before.Value or 0)
                + (friendsBefore - friendsAfter) * AI.SEPARATE_VALUE
                + (friendsAfter == 0 and AI.ISOLATE_VALUE or 0)

            if not best or score > best.Score then
                best = {Target = target, Swing = swing, Score = score}
            end
        end
    end

    return best
end

function BanditBoss:CastChain(best)
    local match = self.Match
    local king = self.King
    local target, swing = best.Target, best.Swing
    local hits = {}

    self:Reveal(self.Self)
    self:StrikeTarget(self.Self, self:GetWhites(), target, Config.Chain.DAMAGE, 0, hits)

    match:SendAll("KingSwung", {
        BanditId = king.Id,
        KingId = target.Unit.Id,
        Column = swing.Column,
        Row = swing.Row,
        Angle = swing.Angle,
        Hits = hits,
    })

    if target.Unit:IsAlive() then
        target.Unit:SetTile(swing.Column, swing.Row)
        match:OnUnitMoved(target.Unit)
    end

    self.ChainReadyTurn = match.Turn + Config.Chain.COOLDOWN + 1
    self:Announce("Chain Reposition")
end

--BACKUP--

-- Prowler Rooks step in from the edges, spread apart and never right next to a player's King
function BanditBoss:CallBackup()
    local match = self.Match
    local whites = self:GetWhites()
    local edges = {}

    self.hasCalledBackup = true

    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            local isEdge = column == 1 or row == 1 or column == BoardConfig.SIZE or row == BoardConfig.SIZE

            if isEdge and not match:IsOccupied(column, row) and match:CanEnemySpawn(column, row) and self:GetNearestKingDistance(whites, column, row) > 1 then
                table.insert(edges, {Column = column, Row = row})
            end
        end
    end

    match.Random:Shuffle(edges)

    local placed = {}

    for gap = Config.Backup.GAP, 1, -1 do
        for _, tile in ipairs(edges) do
            if #placed >= Config.Backup.COUNT then break end

            local isApart = true
            for _, other in ipairs(placed) do
                if BoardRules.GetDistance(tile.Column, tile.Row, other.Column, other.Row) < gap then
                    isApart = false
                end
            end

            if isApart then
                table.insert(placed, tile)
            end
        end
    end

    for _, tile in ipairs(placed) do
        local rook = match:AddPiece(Config.Backup.PIECE, "Black", tile.Column, tile.Row, nil, nil, nil, self:GetPieceStats(Config.Backup.PIECE))

        -- Called in the middle of the enemy turn, they wait for the next one
        rook.isResting = match.Phase == "EnemyTurn" or nil
    end

    self:SendEffect("Backup", {Tiles = placed})
    self:Announce("Backup")
end

--BEING HIT--

-- The hit that finds him in smoke only does half, and shows him until the next enemy turn. Bleeding doesn't count
function BanditBoss:OnPieceHit(piece, amount, isTick)
    local unit = self:GetUnit(piece)
    if not unit or isTick or amount <= 0 or not self:IsSmokeHidden(unit) then return amount end

    unit.isRevealed = true
    self:UpdateHidden(unit)

    return math.ceil(amount * Config.Smoke.DAMAGE_SHARE)
end

function BanditBoss:OnPieceDamaged(match, piece)
    if piece ~= self.King then return end

    -- His clones always show his health. When he bleeds they flinch along, so it doesn't give him away
    for _, clone in ipairs(self.Clones) do
        clone.Piece.Health = piece.Health
        match:SendAll(match.Phase == "EnemyTurn" and "PieceDamaged" or "PieceHealth", clone.Piece.Id, piece.Health)
    end

    if not self.hasCalledBackup and piece.Health < piece.MaxHealth * Config.Backup.HEALTH then
        self:CallBackup()
    end
end

-- Nothing of his outlives him
function BanditBoss:OnPieceKilled(match, piece)
    if piece ~= self.King then return end

    for _, clone in ipairs(table.clone(self.Clones)) do
        self:RemoveClone(clone)
    end

    self.Self.Attack = nil
    self:ClearSmoke()
    match:SendTerrain()
end

--TURN--

-- One ability a turn at most, whichever the board makes the most of; nothing if none is worth it
function BanditBoss:ChooseAbility(context)
    local match = self.Match
    local king = self.King
    local whites = self:GetWhites()
    local distance = self:GetNearestKingDistance(whites, king.Column, king.Row)
    local danger = AIBoard.GetDanger(context, king.Column, king.Row, king)
    local hurt = 1 - king.Health / king.MaxHealth
    local cloneCount = #self.Clones
    local options = {}

    local function Consider(score, cast)
        table.insert(options, {Score = score * match.Random:NextNumber(1 - AI.JITTER, 1 + AI.JITTER), Cast = cast})
    end

    if match.Turn >= self.ChainReadyTurn then
        local swing = self:GetBestSwing()

        if swing then
            -- The chain shows which one is him, so he's slower to throw it with clones out
            Consider(swing.Score * (cloneCount > 0 and AI.CHAIN_CLONE_SHARE or 1), function()
                self:CastChain(swing)
                return true
            end)
        end
    end

    if #self.Smokes == 0 and match.Turn >= self.SmokeReadyTurn then
        Consider(4 + danger * 0.8 + hurt * 6 + (distance <= 5 and 2 or 0), function()
            self:CastSmoke()
        end)
    end

    if match.Turn >= self.CloneReadyTurn then
        local missing = 1 - cloneCount / Config.Doppelganger.CLONES

        Consider(missing * (5 + danger * 0.4 + (#self.Smokes > 0 and 3 or 0) + (distance <= 6 and 2 or -2)), function()
            self:CastDoppelganger()
        end)
    end

    -- With clones out, the one that vanishes is the real one
    if not self.hasStealth and cloneCount == 0 and match.Turn >= self.StealthReadyTurn and not self:IsInSmoke(king.Column, king.Row) then
        Consider(3 + danger * 0.5 + (distance >= 4 and 4 or 0), function()
            self:CastStealth()
        end)
    end

    local best = nil

    for _, option in ipairs(options) do
        if option.Score >= AI.MIN_ABILITY and (not best or option.Score > best.Score) then
            best = option
        end
    end

    return best
end

-- What the attack from there would do and whether it lines up his next Cripple, against what could hit him there and how
-- far the nearest King is
function BanditBoss:ScoreTile(unit, context, whites, column, row)
    local attack = self:GetBestAttack(unit, column, row, whites)
    local score = attack and attack.Value or -self:GetNearestKingDistance(whites, column, row) * AI.APPROACH

    if self.Match.Turn + 1 >= unit.CrippleReadyTurn and self:GetBestCripple(unit, column, row, whites) then
        score += AI.CRIPPLE_LINE_VALUE
    end

    if unit.isReal then
        local health = self.King.Health / self.King.MaxHealth
        local caution = health < Config.Backup.HEALTH and AI.LOW_CAUTION or health < 0.5 and AI.HURT_CAUTION or AI.CAUTION
        local cover = self:IsInSmoke(column, row) and AI.SMOKE_COVER or 1

        score -= AIBoard.GetDanger(context, column, row, self.King) * caution * cover
    end

    return score * (1 + (self.Match.Random:NextNumber() - 0.5) * AI.JITTER)
end

-- A King's step, or for him a jump to any open tile in another smoke screen
function BanditBoss:Move(unit, context)
    local match = self.Match
    local piece = unit.Piece
    if match:IsMoveBlocked(piece) then return end

    local whites = self:GetWhites()
    local best = {Column = piece.Column, Row = piece.Row, Score = self:ScoreTile(unit, context, whites, piece.Column, piece.Row)}

    local function Consider(column, row, isTeleport)
        if not BoardRules.IsOnBoard(column, row) or match:IsOccupied(column, row) then return end
        if not match:CanEnemyStand(piece.Column, piece.Row, column, row) then return end

        local score = self:ScoreTile(unit, context, whites, column, row) - (isTeleport and AI.TELEPORT_COST or 0)

        if score > best.Score then
            best = {Column = column, Row = row, Score = score, isTeleport = isTeleport}
        end
    end

    for _, direction in ipairs(DIRECTIONS) do
        Consider(piece.Column + direction[1], piece.Row + direction[2], false)
    end

    if unit.isReal and self:IsInSmoke(piece.Column, piece.Row) then
        local radius = Config.Smoke.RADIUS

        for _, smoke in ipairs(self.Smokes) do
            if BoardRules.GetDistance(piece.Column, piece.Row, smoke.Column, smoke.Row) <= radius then continue end

            for column = smoke.Column - radius, smoke.Column + radius do
                for row = smoke.Row - radius, smoke.Row + radius do
                    Consider(column, row, true)
                end
            end
        end
    end

    if best.Column == piece.Column and best.Row == piece.Row then return end
    if not best.isTeleport and match:InterceptWhite(piece, best.Column, best.Row) then return end

    piece.Column, piece.Row = best.Column, best.Row
    self:SendEffect(best.isTeleport and "Teleport" or "Step", {Id = piece.Id, Column = best.Column, Row = best.Row})
    match:OnUnitMoved(piece)
end

-- Clones do everything he does but the abilities, to nobody's harm
function BanditBoss:TakeCloneTurns()
    for _, clone in ipairs(table.clone(self.Clones)) do
        if self:IsUnitAlive(clone) and not clone.Piece:IsStunned() and not clone.hasCrippled then
            self:Move(clone)
        end

        -- A trap can break it on the way
        if self:IsUnitAlive(clone) and not clone.Piece:IsStunned() then
            self:AimAttack(clone)
        end
    end
end

function BanditBoss:TakeOwnTurn(match)
    if self.King:IsStunned() then return end

    local hasCrippled = self.Self.hasCrippled
    local ability = not hasCrippled and self:ChooseAbility(AIBoard.BuildContext(match))

    -- Swinging a King round holds him where he stands, and Cripple already moved him
    local isAnchored = ability and ability.Cast() or hasCrippled
    if not match:HasStandingKing() then return end

    if not isAnchored then
        self:Move(self.Self, AIBoard.BuildContext(match))
    end

    -- A trap can finish or stun him on the way
    if self:IsKingAlive() and not self.King:IsStunned() then
        self:AimAttack(self.Self)
    end
end

-- Before the other enemies plan: smoke and Stealth run out, last turn's attacks land (or a Cripple in their
-- place), then everyone picks what's next
function BanditBoss:OnEnemyTurn(match)
    if not self:IsKingAlive() then return end

    local units = {self.Self}
    table.move(self.Clones, 1, #self.Clones, 2, units)

    -- The enemy AI never moves them
    for _, unit in ipairs(units) do
        unit.Piece.isResting = true
        unit.isRevealed = false
        unit.hasCrippled = false
    end

    if #self.Smokes > 0 and match.Turn >= self.SmokeEndTurn then
        self:ClearSmoke()
    end

    if self.hasStealth and match.Turn >= self.StealthEndTurn then
        self:EndStealth()
    end

    for _, unit in ipairs(units) do
        if self:IsUnitAlive(unit) then
            local cripple = self:FindCripple(unit)

            if cripple then
                self:CastCripple(unit, cripple)
            else
                self:ResolveAttack(unit)
            end
        end
    end

    if match:HasStandingKing() and self:IsKingAlive() then
        self:TakeOwnTurn(match)
    end

    if match:HasStandingKing() and self:IsKingAlive() then
        self:TakeCloneTurns()
    end

    self:UpdateHidden(self.Self)

    for _, clone in ipairs(self.Clones) do
        self:UpdateHidden(clone)
    end

    match:SendTerrain()
end

-- Every tile about to be hit, his and his clones' alike
function BanditBoss:GetTerrain()
    local marks = {}
    local marked = {}

    local function AddMarks(unit)
        for _, tile in ipairs(unit and unit.Attack and unit.Attack.Tiles or {}) do
            local key = GetKey(tile.Column, tile.Row)

            if not marked[key] then
                marked[key] = true
                table.insert(marks, {tile.Column, tile.Row, 1})
            end
        end
    end

    AddMarks(self.Self)

    for _, clone in ipairs(self.Clones) do
        AddMarks(clone)
    end

    return {BossMarks = marks}
end

return BanditBoss
