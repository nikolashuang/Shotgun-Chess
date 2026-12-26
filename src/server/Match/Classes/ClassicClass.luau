local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ArgumentRules = require(script.Parent.Parent.ArgumentRules)

local StompConfig = ClassConfig.Classes.Classic.Stomp

-- Resolve softens every hit on the King (ClassConfig.ReduceDamage, applied by the match), Stomp attacks an enemy beside
-- him and captures like a summon, Castle swaps him with an ally
local ClassicClass = {}

ClassicClass.__index = ClassicClass

function ClassicClass.new(side)
    local self = setmetatable({}, ClassicClass)

    self.Side = side
    self.Match = side.Match

    return self
end

-- A King landing on a new tile sets off what's there (souls, traps, the Haunted Mansion's chests)
function ClassicClass:LandKing(kingSide)
    local match = self.Match
    match:OnUnitMoved(kingSide.King)

    if match.Rules and match.Rules.OnKingMoved then
        match.Rules:OnKingMoved(match, kingSide)
    end
end

-- Everyone sees the lunge: the Classic player through his own event, a rival King hit through his
function ClassicClass:SendStomp(target, isCapture)
    local king = self.Side.King

    for _, viewer in pairs(self.Match.Sides) do
        if viewer == self.Side then
            viewer:Send("KingStomped", {TargetId = target.Id, Health = target.Health, Column = king.Column, Row = king.Row})
        elseif target == viewer.King then
            viewer:Send("KingAttacked", king.Id, target.Health)
        else
            viewer:Send("PieceAttacked", king.Id, target.Id, target.Health, isCapture)
        end
    end
end

-- payload.Column, payload.Row is the enemy's tile; follows a commanded piece's attack (MatchClass:Command)
function ClassicClass:Special(payload)
    local column, row = payload.Column, payload.Row
    if not ArgumentRules.IsTile(column, row) then return false end

    local match = self.Match
    local side = self.Side
    local king = side.King
    if BoardRules.GetDistance(king.Column, king.Row, column, row) > StompConfig.Range then return false end

    local target = match:GetPieceAt(column, row)
    if not target or target.Team == side.Team then return false end

    -- Damage upgrades and a teammate's Unyielding add to it, as they do to his shots
    local damage = match:GetAbilityDamage(side, StompConfig.Damage + king.DamageBonus + match:GetAllyBonus(king))
    match:SpendAllyBonus(king)

    -- Attacks into smoke can miss: he still lunges
    if not match:RollHit(column, row, side) then
        self:SendStomp(target, false)
        return true
    end

    local isKill = match:DamagePiece(target, damage, side, true, king.Row)
    local rules = match.Rules
    local canEnter = not rules or not rules.CanKingEnter or rules:CanKingEnter(match, column, row, side)
    local isCapture = isKill and canEnter and not PieceRules.IsWide(target.Type)

    if isCapture then
        king:SetTile(column, row)
    end

    self:SendStomp(target, isCapture)

    if isCapture then
        self:LandKing(side)
    end

    return true
end

-- The side of a teammate whose King this is, nil for any other piece
function ClassicClass:GetTeammateSide(piece)
    for _, teamSide in ipairs(self.Match:GetTeamSides(self.Side.Team)) do
        if teamSide ~= self.Side and teamSide.King == piece then return teamSide end
    end

    return nil
end

-- payload.Column, payload.Row is the ally's tile; it doesn't use up the turn's move
function ClassicClass:Ultimate(payload)
    local column, row = payload.Column, payload.Row
    if not ArgumentRules.IsTile(column, row) then return false end

    local match = self.Match
    local side = self.Side
    local king = side.King

    -- Siege's barriers, the Altar and Dangerous Payload's cart stay put
    local ally = match:GetPieceAt(column, row)
    if not ally or ally == king or ally.Team ~= side.Team then return false end
    if ally.isStructure or ally.isEscorted then return false end
    if match:IsKingSheltered(king) or match:IsKingSheltered(ally) then return false end

    local allySide = self:GetTeammateSide(ally)
    if allySide and (allySide.isOut or allySide.isDowned) then return false end

    -- Deadman Walking keeps him on the path
    if match.Rules and match.Rules.CanSummonAt and not match.Rules:CanSummonAt(match, column, row) then return false end

    ally.Column, ally.Row = king.Column, king.Row
    king:SetTile(column, row)

    match:SendKingMoved(side, "KingMoved")

    if allySide then
        match:SendKingMoved(allySide, "KingMoved")
    else
        match:SendAll("PieceMoved", ally.Id, ally.Column, ally.Row)
    end

    self:LandKing(side)

    if allySide then
        self:LandKing(allySide)
    else
        match:OnUnitMoved(ally)
        match:CheckPromotion(ally.Owner or side, ally)
    end

    return true
end

function ClassicClass:GetState()
    return {}
end

return ClassicClass
