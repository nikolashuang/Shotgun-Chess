local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)

local MonarchConfig = ClassConfig.Classes.Monarch

-- Loyalty makes the first Queen each match cheaper, Morale shields the King and every allied piece for a few turns,
-- Unyielding gives the King and every allied piece extra damage on their next attack
local MonarchClass = {}

MonarchClass.__index = MonarchClass

function MonarchClass.new(side)
    local self = setmetatable({}, MonarchClass)

    self.Side = side
    self.Match = side.Match

    self.hasSummonedQueen = false
    -- Units Unyielding empowered that haven't attacked since
    self.Empowered = {}
    -- Units holding a Morale shield, each with the turns it has left
    self.Shielded = {}

    return self
end

-- Siege barriers are on the player's team but aren't his pieces
function MonarchClass:GetAllies()
    local allies = {}

    for _, piece in pairs(self.Match.Pieces) do
        if piece.Team == self.Side.Team and piece.Type ~= "King" and not piece.isStructure then
            table.insert(allies, piece)
        end
    end

    return allies
end

function MonarchClass:GetSummonCost(pieceType)
    if pieceType == "Queen" and not self.hasSummonedQueen then
        return MonarchConfig.Loyalty.QueenCost
    end

    return nil
end

function MonarchClass:OnSummoned(pieceType)
    if pieceType == "Queen" then
        self.hasSummonedQueen = true
    end
end

function MonarchClass:SetShield(unit, amount)
    unit.Shield = amount
    self.Shielded[unit] = amount > 0 and MonarchConfig.Morale.Turns or nil
    self.Match:SendShield(unit)
end

-- The King is always there to shield, so it can be cast with no pieces out
function MonarchClass:Special()
    self:SetShield(self.Side.King, MonarchConfig.Morale.Shield)

    for _, piece in ipairs(self:GetAllies()) do
        self:SetShield(piece, MonarchConfig.Morale.Shield)
    end
    self.Match:SendAll("AbilitySound", "Morale")

    return true
end

-- The King's own shots get the bonus too, so it can be cast with no pieces out; pieces summoned later don't get it
function MonarchClass:Ultimate()
    self.Empowered[self.Side.King] = true

    for _, piece in ipairs(self:GetAllies()) do
        self.Empowered[piece] = true
    end
    self.Match:SendAll("AbilitySound", "Unyielding")

    return true
end

function MonarchClass:GetAllyDamageBonus(unit)
    return self.Empowered[unit] and MonarchConfig.Unyielding.Damage or 0
end

-- Each unit keeps Unyielding until it attacks, hit or miss
function MonarchClass:OnAllyAttacked(unit)
    self.Empowered[unit] = nil
end

-- Shields last until their turns run out
function MonarchClass:OnPlayerTurnStart()
    for unit, turns in pairs(self.Shielded) do
        if turns <= 1 then
            self:SetShield(unit, 0)
        else
            self.Shielded[unit] = turns - 1
        end
    end
end

function MonarchClass:GetEmpoweredIds()
    local ids = {}

    for unit in pairs(self.Empowered) do
        if unit ~= self.Side.King and unit.Id and self.Match.Pieces[unit.Id] == unit then
            table.insert(ids, unit.Id)
        end
    end

    return ids
end

function MonarchClass:GetState()
    return {
        QueenCost = not self.hasSummonedQueen and MonarchConfig.Loyalty.QueenCost or nil,
        KingDamageBonus = self:GetAllyDamageBonus(self.Side.King),
        EmpoweredPieces = self:GetEmpoweredIds(),
    }
end

return MonarchClass
