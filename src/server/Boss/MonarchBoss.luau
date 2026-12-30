local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local BossState = require(script.Parent.BossState)

local Config = BossConfig.Monarch
local Points = ExpeditionConfig.Enemies.Points
local FORWARD = PieceRules.GetForward("Black")
local SAVED_FIELDS = {"isPhaseTwo", "ShieldEndTurn", "ScepterMarks", "ScepterFrom", "ScepterAim", "Horn", "UnyieldingEndTurn", "UnyieldingReadyTurn"}

-- Monarch commands his army instead of shooting. He summons formations (Royal Decree), and at 35%
-- health brings in Maiden's Plan behind a shield. Every attack he orders is marked a turn or more ahead (Royal
-- Scepter, Infantry's Judgement, King's Horn) so the player can step out of it. Runs as the match's Rules
local MonarchBoss = {}
MonarchBoss.__index = MonarchBoss

-- scale grows with the party (BossConfig.GetScale), playerCount sets his own health
function MonarchBoss.GetEnemies(scale, playerCount)
    return {
        {
            Type = "King",
            Column = Config.TILE[1],
            Row = Config.TILE[2],
            Class = Config.Class,
            MaxHealth = BossConfig.GetBossHealth(Config.HEALTH, playerCount),
            DamageBonus = 0,
            -- A scepter, not a shotgun: drawn empty-handed, and the enemy AI never plans a shot for him
            NoGun = true,
        },
    }
end

function MonarchBoss.new(scale)
    local self = setmetatable({}, MonarchBoss)

    self.Match = nil
    self.King = nil
    self.PlayerScale = scale
    -- His damage's growth on top of the party's (Expedition's Acts)
    self.ActScale = 1
    -- Turns that passed before he arrived (Siege), so his timers start from his own first turn
    self.TurnOffset = 0

    self.isPhaseTwo = false
    -- Enemy turn Maiden's Plan's shield runs out on
    self.ShieldEndTurn = nil

    -- Tiles struck next enemy turn: {Column, Row}, and {Column, Row, PieceId, FromColumn, FromRow} for Judgement
    self.ScepterMarks = {}
    self.JudgementMarks = {}
    -- Monarch's tile when he wound up the swing, where it's drawn from even if he has moved since
    self.ScepterFrom = nil
    -- The tile he swings toward
    self.ScepterAim = nil
    -- The arrow barrage on its way: {Column, Row, TurnsLeft} around its center
    self.Horn = nil

    -- Ids of pieces holding Morale's shield and damage until the next enemy turn
    self.MoraleIds = {}
    self.UnyieldingIds = {}
    self.UnyieldingEndTurn = nil
    self.UnyieldingReadyTurn = 1

    -- Extra seconds the enemies wait this turn, for his cast to finish
    self.CastTime = 0

    return self
end

function MonarchBoss:Setup(match)
    self.Match = match

    -- Monarch plays by these rules, not the class abilities of an enemy King with a shotgun
    match.Boss = nil

    for _, piece in pairs(match.Pieces) do
        if piece.Team == "Black" and piece.Type == "King" then
            self.King = piece
        end
    end

    self:SendScale()
end

-- For his info card, which shows what his attacks deal
function MonarchBoss:SendScale()
    self.Match:SendAll("BossScale", self.King.Id, self.PlayerScale * self.ActScale)
end

function MonarchBoss:SaveState()
    return BossState.Copy(self, {
        JudgementMarks = self.JudgementMarks,
        MoraleIds = self.MoraleIds,
        UnyieldingIds = self.UnyieldingIds,
    }, SAVED_FIELDS)
end

function MonarchBoss:RestoreState(saved, newIds)
    BossState.Copy(saved, self, SAVED_FIELDS)

    self.MoraleIds = BossState.MapIds(saved.MoraleIds, newIds)
    self.UnyieldingIds = BossState.MapIds(saved.UnyieldingIds, newIds)
    self.JudgementMarks = {}

    for _, mark in ipairs(saved.JudgementMarks) do
        local restored = table.clone(mark)
        restored.PieceId = newIds[mark.PieceId]

        if restored.PieceId then
            table.insert(self.JudgementMarks, restored)
        end
    end
end

function MonarchBoss:Scale(value)
    return BossConfig.Scale(value, self.PlayerScale)
end

function MonarchBoss:ScaleDamage(value)
    return BossConfig.Scale(value, self.PlayerScale * self.ActScale)
end

-- A piece he brings in, scaled for the party; Expedition and Siege set StatsFor to add the Act's or the wave's growth
function MonarchBoss:GetPieceStats(pieceType)
    if self.StatsFor then return self.StatsFor(pieceType) end

    return BossConfig.GetPieceStats(pieceType, self.PlayerScale)
end

-- One tile at a time, for Siege, where he walks round or up to the walls
function MonarchBoss:StepTo(column, row)
    local king = self.King
    if self.Match:InterceptWhite(king, column, row) then return end

    king.Column, king.Row = column, row
    self.Match:SendAll("PieceMoved", king.Id, column, row)
    self.Match:OnUnitMoved(king)
end

function MonarchBoss:IsWindingUp()
    return #self.ScepterMarks > 0
end

function MonarchBoss:IsKingAlive()
    return self.King ~= nil and self.Match.Pieces[self.King.Id] ~= nil
end

function MonarchBoss:Announce(name)
    self.Match:SendAll("BossAbility", self.King.Id, name)
end

function MonarchBoss:GetAllies()
    local allies = {}

    for _, piece in pairs(self.Match.Pieces) do
        if piece.Team == "Black" and piece.Type ~= "King" then
            table.insert(allies, piece)
        end
    end

    table.sort(allies, function(a, b)
        return a.Id < b.Id
    end)

    return allies
end

-- A Siege wave's own pieces don't use up his army limit
function MonarchBoss:GetArmyPoints()
    local total = 0

    for _, piece in ipairs(self:GetAllies()) do
        total += piece.isWavePiece and 0 or Points[piece.Type] or 0
    end

    return total
end

local function GetFormationPoints(name)
    local total = 0

    for _, entry in ipairs(Config.Formations[name].Pieces) do
        total += Points[entry[1]] or 0
    end

    return total
end

local function IsDue(turn, first, every)
    return turn >= first and (turn - first) % every == 0
end

--FORMATIONS--

-- Pieces land on their spot in front of Monarch, or the nearest free tile when it's taken or off the board
-- Pieces summoned during the enemy turn wait until the next one to act
function MonarchBoss:SpawnFormation(name)
    local match = self.Match
    local king = self.King
    local isEnemyTurn = match.Phase == "EnemyTurn"

    for _, entry in ipairs(Config.Formations[name].Pieces) do
        local column = king.Column + entry[2]
        local row = king.Row + entry[3] * FORWARD

        if not BoardRules.IsOnBoard(column, row) or match:IsOccupied(column, row) or not match:CanEnemySpawn(column, row) then
            column, row = match:GetNearestFreeTile(column, row, function(freeColumn, freeRow)
                return match:CanEnemySpawn(freeColumn, freeRow)
            end)
        end

        if column then
            local piece = match:AddPiece(entry[1], "Black", column, row, nil, nil, nil, self:GetPieceStats(entry[1]))

            if isEnemyTurn then
                piece.isResting = true
            end
        end
    end

    self:Announce(Config.Formations[name].DisplayName)
end

-- Royal Decree: a random formation that still fits under the army limit
function MonarchBoss:CastDecree()
    local match = self.Match
    local decree = Config.Decree

    if self.isPhaseTwo or not IsDue(match.Turn - self.TurnOffset, decree.FIRST_TURN, decree.EVERY) then return end

    local room = self:Scale(Config.ARMY_LIMIT) - self:GetArmyPoints()
    local options = {}

    for _, name in ipairs(decree.FORMATIONS) do
        if GetFormationPoints(name) <= room then
            table.insert(options, name)
        end
    end

    if #options == 0 then return end

    self:SpawnFormation(options[match.Random:NextInteger(1, #options)])
    self.CastTime = decree.CAST_TIME
    match:SendAll("MonarchFx", {Kind = "Decree", KingId = self.King.Id})
end

-- Maiden's Plan: once, the moment Monarch drops to 35%. It ignores the army limit and ends Royal Decree
function MonarchBoss:StartPhaseTwo()
    local king = self.King
    local plan = Config.MaidensPlan

    self.isPhaseTwo = true
    self:SpawnFormation("MaidensPlan")
    self.Match:SendAll("AbilitySound", "MaidensPlan")

    king.Shield = (king.Shield or 0) + self:Scale(plan.SHIELD)
    -- Through this player turn and the next, then gone at the start of that enemy turn
    self.ShieldEndTurn = self.Match.Turn + plan.SHIELD_TURNS - 1
    self.Match:SendShield(king)
end

function MonarchBoss:OnPieceDamaged(_, piece)
    if self.isPhaseTwo or piece ~= self.King then return end
    if piece.Health > piece.MaxHealth * Config.PHASE_TWO_HEALTH then return end

    self:StartPhaseTwo()
end

--BUFFS--

function MonarchBoss:EndMorale()
    local match = self.Match

    for _, id in ipairs(self.MoraleIds) do
        local piece = match.Pieces[id]

        if piece then
            piece.Shield = (piece.Shield or 0) - math.min(piece.Shield or 0, piece.MoraleShield or 0)
            piece.MoraleShield = nil
            piece.MoraleDamage = nil
            match:SendShield(piece)
        end
    end

    self.MoraleIds = {}
end

function MonarchBoss:EndUnyielding()
    for _, id in ipairs(self.UnyieldingIds) do
        local piece = self.Match.Pieces[id]

        if piece then
            piece.UnyieldingDamage = nil
        end
    end

    self.UnyieldingIds = {}
    self.UnyieldingEndTurn = nil
end

function MonarchBoss:ExpireBuffs()
    local match = self.Match

    self:EndMorale()

    if self.UnyieldingEndTurn and match.Turn >= self.UnyieldingEndTurn then
        self:EndUnyielding()
    end

    if self.ShieldEndTurn and match.Turn >= self.ShieldEndTurn then
        self.ShieldEndTurn = nil
        self.King.Shield = 0
        match:SendShield(self.King)
    end
end

-- Morale: allies near Monarch get a shield and extra damage until the next enemy turn
function MonarchBoss:CastMorale()
    local match = self.Match
    local morale = Config.Morale
    local king = self.King

    if not IsDue(match.Turn - self.TurnOffset, morale.FIRST_TURN, morale.EVERY) then return end

    for _, piece in ipairs(self:GetAllies()) do
        if BoardRules.GetDistance(king.Column, king.Row, piece.Column, piece.Row) <= morale.RANGE then
            local moraleShield = self:Scale(morale.SHIELD) + math.ceil(piece.MaxHealth * morale.SHIELD_PERCENT)
            piece.Shield = (piece.Shield or 0) + moraleShield
            piece.MoraleShield = moraleShield
            piece.MoraleDamage = self:Scale(morale.DAMAGE)
            match:SendShield(piece)
            table.insert(self.MoraleIds, piece.Id)
        end
    end

    if #self.MoraleIds > 0 then
        match:SendAll("AbilitySound", "Morale")
        self:Announce("Morale")
    end
end

-- Unyielding: once half his pieces are badly hurt, every ally hits harder and heals a little
function MonarchBoss:CastUnyielding()
    local match = self.Match
    local unyielding = Config.Unyielding

    if match.Turn < self.UnyieldingReadyTurn then return end

    local allies = self:GetAllies()
    local low = 0

    for _, piece in ipairs(allies) do
        if piece.Health < piece.MaxHealth * unyielding.LOW_HEALTH then
            low += 1
        end
    end

    if #allies == 0 or low < #allies * unyielding.SHARE then return end

    self.UnyieldingIds = {}

    for _, piece in ipairs(allies) do
        local heal = math.max(math.ceil(piece.MaxHealth * unyielding.HEAL), 1)

        piece.Health = math.min(piece.Health + heal, piece.MaxHealth)
        piece.UnyieldingDamage = self:Scale(unyielding.DAMAGE)
        table.insert(self.UnyieldingIds, piece.Id)
        match:SendAll("PieceHealed", piece.Id, piece.Health, piece.MaxHealth)
    end

    self.UnyieldingEndTurn = match.Turn + unyielding.TURNS
    self.UnyieldingReadyTurn = match.Turn + unyielding.COOLDOWN
    match:SendAll("AbilitySound", "Unyielding")
    self:Announce("Unyielding")
end

--MARKED ATTACKS--

-- Hits whatever white unit stands on the tile, like dynamite; a unit covering several tiles is hit once per volley
function MonarchBoss:StrikeTile(column, row, damage, struck)
    local match = self.Match
    if not BoardRules.IsOnBoard(column, row) then return end

    local piece = match:GetPieceAt(column, row)
    if piece and struck[piece] then return end
    if not match:RollHit(column, row) then return end

    if piece then
        struck[piece] = true
    end

    local kingSide = match:GetWhiteKingAt(column, row)
    local health, targetId = match:DamageWhiteTile(column, row, damage)

    -- Co-op Kings are shown by DamageWhiteTile itself; a solo King and summons are shown here
    if kingSide and not targetId then
        match:SendAll("KingAttacked", nil, health)
    elseif health and not kingSide then
        match:SendAll("PieceDamaged", targetId, health)
    end
end

function MonarchBoss:GetHornTiles()
    local horn = self.Horn
    local radius = Config.Horn.RADIUS
    local tiles = {}

    for column = horn.Column - radius, horn.Column + radius do
        for row = horn.Row - radius, horn.Row + radius do
            if BoardRules.IsOnBoard(column, row) then
                table.insert(tiles, {Column = column, Row = row})
            end
        end
    end

    return tiles
end

function MonarchBoss:ResolveHorn()
    if not self.Horn then return end

    self.Horn.TurnsLeft -= 1
    if self.Horn.TurnsLeft > 0 then return end

    local horn = Config.Horn
    local damage = self:ScaleDamage(self.isPhaseTwo and horn.PHASE_TWO_DAMAGE or horn.DAMAGE)
    local struck = {}

    local tiles = self:GetHornTiles()
    local shown = {}

    for _, tile in ipairs(tiles) do
        table.insert(shown, {tile.Column, tile.Row})
    end

    self.Match:SendAll("MonarchFx", {Kind = "Horn", Tiles = shown})

    for _, tile in ipairs(tiles) do
        self:StrikeTile(tile.Column, tile.Row, damage, struck)
    end

    self.Horn = nil
end

-- A stunned Monarch drops the swing he wound up
function MonarchBoss:ResolveScepter()
    local marks = self.ScepterMarks
    self.ScepterMarks = {}

    if #marks == 0 or self.King:IsStunned() then return end

    local scepter = Config.Scepter
    local damage = self:ScaleDamage(self.isPhaseTwo and scepter.PHASE_TWO_DAMAGE or scepter.DAMAGE)
    local struck = {}

    self.Match:SendAll("MonarchFx", {Kind = "Scepter", Column = self.ScepterFrom[1], Row = self.ScepterFrom[2], Aim = self.ScepterAim, KingId = self.King.Id})

    for _, mark in ipairs(marks) do
        self:StrikeTile(mark.Column, mark.Row, damage, struck)
    end

    self:Announce("Royal Scepter")
end

-- Each marked piece strikes its tiles if it's alive, not stunned and still where it took aim. Having struck, it can
-- only move this turn (the AI treats it like a Regent that rallied)
function MonarchBoss:ResolveJudgement()
    local match = self.Match
    local marks = self.JudgementMarks
    self.JudgementMarks = {}

    local struckPieces = {}
    local hasStruck = false

    for _, mark in ipairs(marks) do
        local piece = match.Pieces[mark.PieceId]
        local isReady = piece ~= nil and not piece:IsStunned() and piece.Column == mark.FromColumn and piece.Row == mark.FromRow

        if isReady then
            struckPieces[piece] = true

            local target = match:GetPieceAt(mark.Column, mark.Row)

            if match:GetWhiteKingAt(mark.Column, mark.Row) or target then
                hasStruck = hasStruck or not target or target.Team == "White"
                match:EnemyAttack(piece, mark.Column, mark.Row)
            end
        end
    end

    -- One sound for the whole volley, however many pieces strike
    if hasStruck then
        match:SendAll("MonarchFx", {Kind = "Judgement"})
    end

    for piece in pairs(struckPieces) do
        if match.Pieces[piece.Id] then
            piece.isRallying = true
        else
            struckPieces[piece] = nil
        end
    end

    return struckPieces
end

function MonarchBoss:AimHorn()
    local match = self.Match
    local horn = Config.Horn

    if self.Horn or not IsDue(match.Turn - self.TurnOffset, horn.FIRST_TURN, horn.EVERY) then return end

    local sides = match:GetStandingSides()
    if #sides == 0 then return end

    -- Co-op: a random King each time
    local target = sides[match.Random:NextInteger(1, #sides)].King

    self.Horn = {Column = target.Column, Row = target.Row, TurnsLeft = horn.TURNS}
    self:Announce("King's Horn")
end

-- The bosses' shared swing toward a tile (BossConfig.Swing); it isn't stopped by what it hits
function MonarchBoss:GetSlashTiles(column, row)
    local king = self.King
    local _, tiles = ShotgunRules.GetFireResult(king.Column, king.Row, column - 0.5, row - 0.5, BossConfig.GetSwingWeapon(), "Normal")

    return self.Match:GetReachableTiles(king.Column, king.Row, tiles or {})
end

-- What a swing over the tiles would hit right now: Kings count for more than summons
function MonarchBoss:GetScepterValue(tiles)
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

-- Royal Scepter: wound up in whichever direction would hit the most, when a white unit is in reach
function MonarchBoss:AimScepter()
    local king = self.King
    local range = BossConfig.Swing.RANGE
    local bestValue = 0

    for column = king.Column - range, king.Column + range do
        for row = king.Row - range, king.Row + range do
            local isOwn = column == king.Column and row == king.Row
            if isOwn or not BoardRules.IsOnBoard(column, row) then continue end

            -- Only aimed at someone, so the swing is drawn toward who it's meant for
            if self:GetScepterValue({{Column = column, Row = row}}) == 0 then continue end

            local tiles = self:GetSlashTiles(column, row)
            local value = self:GetScepterValue(tiles)

            if value > bestValue then
                bestValue = value
                self.ScepterMarks = tiles
                self.ScepterFrom = {king.Column, king.Row}
                self.ScepterAim = {column, row}
            end
        end
    end
end

local function GetKey(column, row)
    return column * 100 + row
end

-- Tiles his own attacks will land on, by key
function MonarchBoss:GetOwnMarkedKeys()
    local keys = {}

    for _, mark in ipairs(self.ScepterMarks) do
        keys[GetKey(mark.Column, mark.Row)] = true
    end

    if self.Horn then
        for _, tile in ipairs(self:GetHornTiles()) do
            keys[GetKey(tile.Column, tile.Row)] = true
        end
    end

    return keys
end

-- Every tile any boss attack will land on, by key
function MonarchBoss:GetMarkedKeys()
    local keys = self:GetOwnMarkedKeys()

    for _, mark in ipairs(self.JudgementMarks) do
        keys[GetKey(mark.Column, mark.Row)] = true
    end

    return keys
end

-- The tile itself and every free tile a King can step to
local function GetReach(match, king)
    local reach = {{Column = king.Column, Row = king.Row}}

    for columnOffset = -1, 1 do
        for rowOffset = -1, 1 do
            local column, row = king.Column + columnOffset, king.Row + rowOffset
            local isNeighbour = columnOffset ~= 0 or rowOffset ~= 0

            if isNeighbour and BoardRules.IsOnBoard(column, row) and not match:IsOccupied(column, row) then
                table.insert(reach, {Column = column, Row = row})
            end
        end
    end

    return reach
end

-- At least one tile each King can reach is left unmarked: a Judgement mark is lifted if every one is covered
function MonarchBoss:KeepEscape()
    local match = self.Match

    for _, side in ipairs(match:GetStandingSides()) do
        local keys = self:GetMarkedKeys()
        local reach = GetReach(match, side.King)
        local isTrapped = true

        for _, tile in ipairs(reach) do
            if not keys[GetKey(tile.Column, tile.Row)] then
                isTrapped = false
                break
            end
        end

        if isTrapped then
            -- Lifting a mark the scepter or the arrows also cover would free nothing
            local ownKeys = self:GetOwnMarkedKeys()

            for index = #self.JudgementMarks, 1, -1 do
                local mark = self.JudgementMarks[index]
                local isReachable = false

                for _, tile in ipairs(reach) do
                    if tile.Column == mark.Column and tile.Row == mark.Row then
                        isReachable = true
                    end
                end

                if isReachable and not ownKeys[GetKey(mark.Column, mark.Row)] then
                    table.remove(self.JudgementMarks, index)
                    break
                end
            end
        end
    end
end

-- The tiles around the Kings the piece could hit if a white unit stood there
function MonarchBoss:GetJudgementTiles(piece, zone)
    local match = self.Match
    local tiles = {}

    for _, tile in ipairs(zone) do
        local blocker = match:GetPieceAt(tile.Column, tile.Row)
        local isAlly = blocker ~= nil and blocker.Team == "Black"

        if not isAlly and match:CanEnemyReach(piece.Column, piece.Row, tile.Column, tile.Row) then
            local function IsBlocked(column, row)
                return (column == tile.Column and row == tile.Row) or match:IsOccupied(column, row)
            end

            local function IsTarget(column, row)
                return column == tile.Column and row == tile.Row
            end

            if PieceRules.IsValidAttack(piece.Type, "Black", piece.Column, piece.Row, tile.Column, tile.Row, IsBlocked, IsTarget) then
                table.insert(tiles, tile)
            end
        end
    end

    return tiles
end

-- Infantry's Judgement: the pieces covering the most tiles around the Kings hold still and mark them
function MonarchBoss:AimJudgement(justStruck)
    local match = self.Match
    local zone = {}
    local inZone = {}

    for _, side in ipairs(match:GetStandingSides()) do
        local king = side.King

        for column = king.Column - 1, king.Column + 1 do
            for row = king.Row - 1, king.Row + 1 do
                local key = GetKey(column, row)

                if BoardRules.IsOnBoard(column, row) and not inZone[key] then
                    inZone[key] = true
                    table.insert(zone, {Column = column, Row = row})
                end
            end
        end
    end

    local candidates = {}

    for _, piece in ipairs(self:GetAllies()) do
        local isFree = not piece:IsStunned() and not piece.isResting and not piece.isStatic and not justStruck[piece]

        if isFree then
            local tiles = self:GetJudgementTiles(piece, zone)

            if #tiles > 0 then
                table.insert(candidates, {Piece = piece, Tiles = tiles})
            end
        end
    end

    table.sort(candidates, function(a, b)
        if #a.Tiles ~= #b.Tiles then return #a.Tiles > #b.Tiles end

        return a.Piece.Id < b.Piece.Id
    end)

    local marked = {}

    for index = 1, math.min(Config.Judgement.MAX_PIECES, #candidates) do
        local candidate = candidates[index]
        local piece = candidate.Piece

        for _, tile in ipairs(candidate.Tiles) do
            local key = GetKey(tile.Column, tile.Row)

            if not marked[key] then
                marked[key] = true
                table.insert(self.JudgementMarks, {
                    Column = tile.Column,
                    Row = tile.Row,
                    PieceId = piece.Id,
                    FromColumn = piece.Column,
                    FromRow = piece.Row,
                })
            end
        end

        piece.isResting = true
    end

    self:KeepEscape()

    if #self.JudgementMarks > 0 then
        self:Announce("Infantry's Judgement")
    end
end

--TURN--

-- Before the enemies plan: buffs wear off, last turn's marked attacks land, then Monarch casts and marks the next
-- ones. Stunned, he casts nothing that turn
function MonarchBoss:OnEnemyTurn(match)
    self.CastTime = 0
    if not self:IsKingAlive() then return end

    self:ExpireBuffs()
    self:ResolveHorn()
    self:ResolveScepter()

    local justStruck = self:ResolveJudgement()

    -- A Detonate Barrier (Siege) can finish him as his attack lands
    if not self:IsKingAlive() or not match:HasStandingKing() or self.King:IsStunned() then
        match:SendTerrain()
        return
    end

    self:CastDecree()
    self:CastUnyielding()
    self:CastMorale()
    self:AimHorn()
    self:AimScepter()
    self:AimJudgement(justStruck)

    match:SendTerrain()
end

-- Nothing of his outlives him; in Siege his army fights on
function MonarchBoss:OnPieceKilled(match, piece)
    if piece ~= self.King then return end

    self:EndMorale()
    self:EndUnyielding()
    self.ScepterMarks, self.JudgementMarks, self.Horn = {}, {}, nil
    match:SendTerrain()
end

-- Every marked tile with the enemy turns left before it's hit, for the boss attack indicators
function MonarchBoss:GetTerrain()
    local marks = {}

    for _, mark in ipairs(self.ScepterMarks) do
        table.insert(marks, {mark.Column, mark.Row, 1})
    end

    for _, mark in ipairs(self.JudgementMarks) do
        table.insert(marks, {mark.Column, mark.Row, 1})
    end

    if self.Horn then
        for _, tile in ipairs(self:GetHornTiles()) do
            table.insert(marks, {tile.Column, tile.Row, self.Horn.TurnsLeft})
        end
    end

    return {BossMarks = marks}
end

return MonarchBoss
