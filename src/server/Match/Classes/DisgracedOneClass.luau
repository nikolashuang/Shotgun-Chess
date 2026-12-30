local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local DisgracedRules = require(ReplicatedStorage.Shared.Combat.DisgracedRules)
local ArgumentRules = require(script.Parent.Parent.ArgumentRules)

local DisgracedConfig = ClassConfig.Classes.DisgracedOne
local GlobalSlashConfig = DisgracedConfig.GlobalSlash
local FlameArrowConfig = DisgracedConfig.FlameArrow
local AltarConfig = DisgracedConfig.AltarOfCarnage

-- His cuts (Global Slash, the Altar's toll) slice the pieces they kill into a grid; Slash's do too (client, shot type)
local GRID_DEATH = {Style = "Grid"}

-- Developer-only class. Intimidate freezes enemies near the King, Slash takes the shotgun's place (ShotgunRules),
-- Global Slash and Flame Arrow are the Special's two modes, and the Altar of Carnage cuts every enemy each turn
local DisgracedOneClass = {}

DisgracedOneClass.__index = DisgracedOneClass

function DisgracedOneClass.new(side)
    local self = setmetatable({}, DisgracedOneClass)

    self.Side = side
    self.Match = side.Match

    return self
end

function DisgracedOneClass:IsEnemy(piece)
    return piece ~= nil and piece.Team ~= self.Side.Team
end

-- Intimidate: MatchClass asks before any enemy moves
function DisgracedOneClass:BlocksMove(piece)
    local king = self.Side.King
    if self.Side.isOut or not king:IsAlive() then return false end

    return DisgracedRules.IsIntimidated(king.Column, king.Row, piece.Column, piece.Row)
end

-- Hurts an enemy now and shows it once the effect reaches it on players' screens
-- death (optional) is how a kill goes: his cuts slice pieces into a grid
-- buildsCharge marks his own cuts and arrows, which Unyielding boosts too; the Altar's aren't his attack
function DisgracedOneClass:Hurt(piece, damage, delay, buildsCharge, death)
    local match = self.Match
    if piece.isImmune then return end

    local dealt = buildsCharge and match:GetAbilityAttackDamage(self.Side, damage) or match:GetAbilityDamage(self.Side, damage)
    match:DamagePiece(piece, dealt, self.Side, buildsCharge)

    task.delay(delay, function()
        match:ShowDamage(piece, nil, death)
    end)
end

function DisgracedOneClass:GlobalSlash(targetX, targetY)
    local match = self.Match
    local king = self.Side.King

    local tiles, stepColumn, stepRow, lean = DisgracedRules.GetGlobalSlash(king.Column, king.Row, targetX, targetY)
    if #tiles == 0 then return false end

    local targets = {}
    local struck = {}
    local hit = {}
    local length = 0

    for _, tile in ipairs(tiles) do
        length = math.max(length, tile.Distance)

        local piece = match:GetPieceAt(tile.Column, tile.Row)

        if self:IsEnemy(piece) and not hit[piece] then
            hit[piece] = true
            table.insert(targets, {Piece = piece, Distance = tile.Distance})
            table.insert(struck, tile)
        end
    end

    -- Directions go out as tiles so duels mirror them for the Black player
    match:SendAll("DisgracedFx", {
        Kind = "GlobalSlash",
        From = {Column = king.Column, Row = king.Row},
        Toward = {Column = king.Column + stepColumn, Row = king.Row + stepRow},
        Lean = {Column = king.Column - stepRow * lean, Row = king.Row + stepColumn * lean},
        Length = length,
        Struck = struck,
    })

    for _, target in ipairs(targets) do
        self:Hurt(target.Piece, GlobalSlashConfig.Damage, GlobalSlashConfig.Windup + target.Distance / GlobalSlashConfig.Speed, true, GRID_DEATH)
    end
    match:SpendAllyBonus(king)

    return true
end

-- Only fires with an enemy on the line, so the energy is never spent on nothing
function DisgracedOneClass:FlameArrow(targetX, targetY)
    local match = self.Match
    local king = self.Side.King

    local _, target, blast = DisgracedRules.GetFlameArrow(king.Column, king.Row, targetX, targetY, function(column, row)
        return self:IsEnemy(match:GetPieceAt(column, row))
    end)
    if not target then return false end

    match:SendAll("DisgracedFx", {
        Kind = "FlameArrow",
        From = {Column = king.Column, Row = king.Row},
        To = {Column = target.Column, Row = target.Row},
    })

    local distance = math.sqrt((target.Column - king.Column) ^ 2 + (target.Row - king.Row) ^ 2)
    local delay = FlameArrowConfig.Windup + distance / FlameArrowConfig.Speed + FlameArrowConfig.RevealDelay

    local hit = {}

    for _, tile in ipairs(blast) do
        local piece = match:GetPieceAt(tile.Column, tile.Row)

        if self:IsEnemy(piece) and not hit[piece] then
            hit[piece] = true
            self:Hurt(piece, FlameArrowConfig.Damage, delay, true)
        end
    end
    match:SpendAllyBonus(king)

    return true
end

-- payload.X, payload.Y is the aim; payload.Mode is "GlobalSlash" or "FlameArrow" (swapped with Right Click)
function DisgracedOneClass:Special(payload)
    if not ArgumentRules.IsFiniteNumber(payload.X) or not ArgumentRules.IsFiniteNumber(payload.Y) then return false end

    if payload.Mode == "GlobalSlash" then
        return self:GlobalSlash(payload.X, payload.Y)
    elseif payload.Mode == "FlameArrow" then
        return self:FlameArrow(payload.X, payload.Y)
    end

    return false
end

-- Looked up on the board rather than remembered, so a saved fight picks it back up
function DisgracedOneClass:GetAltar()
    for _, piece in pairs(self.Match.Pieces) do
        if piece.Type == "Altar" and piece.Owner == self.Side then return piece end
    end

    return nil
end

-- The Altar rises on the 3x3 behind the King, or the nearest free one; a new one replaces the old
function DisgracedOneClass:Ultimate()
    local match = self.Match
    local side = self.Side
    local king = side.King

    local old = self:GetAltar()

    -- The new one can stand where the old one did
    local column, row = DisgracedRules.GetAltarTile(king.Column, king.Row, PieceRules.GetForward(side.Team), function(tileColumn, tileRow)
        if match.Rules and match.Rules.CanSummonAt and not match.Rules:CanSummonAt(match, tileColumn, tileRow) then return false end
        if old and match:GetPieceAt(tileColumn, tileRow) == old then return true end

        return not match:IsOccupied(tileColumn, tileRow)
    end)
    if not column then return false end

    if old then
        match.Pieces[old.Id] = nil
        match:SendAll("PieceDamaged", old.Id, 0)
    end

    match:SendAll("DisgracedFx", {Kind = "Altar"})
    match:AddPiece("Altar", side.Team, column, row).Owner = side

    return true
end

-- The Altar's toll; it doesn't build the ultimate back up, or the Altar would pay for itself
function DisgracedOneClass:OnPlayerTurnStart()
    if not self:GetAltar() then return end

    local match = self.Match
    local targets = {}
    local tiles = {}

    for _, piece in pairs(match.Pieces) do
        if self:IsEnemy(piece) and not piece.isImmune then
            table.insert(targets, piece)
            table.insert(tiles, {Column = piece.Column, Row = piece.Row})
        end
    end

    -- Sent with no one to cut too, since its slash is heard every round it stands
    match:SendAll("DisgracedFx", {Kind = "AltarCuts", Tiles = tiles})

    for _, piece in ipairs(targets) do
        self:Hurt(piece, AltarConfig.Damage, AltarConfig.RevealDelay, false, GRID_DEATH)
    end
end

function DisgracedOneClass:GetState()
    return {}
end

return DisgracedOneClass
