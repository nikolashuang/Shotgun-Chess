local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)

local MonarchConfig = ClassConfig.Classes.Monarch

-- Loyalty makes the first Queen each match cheaper, Morale shields the King and every allied piece for a few turns,
-- Unyielding gives the King and every allied piece extra damage for the rest of the turn
local MonarchClass = {}

MonarchClass.__index = MonarchClass

function MonarchClass.new(side)
    local self = setmetatable({}, MonarchClass)

    self.Side = side
    self.Match = side.Match

    self.hasSummonedQueen = false
    self.isUnyielding = false
    -- Units holding a Morale shield, each with the turns it has left
    self.Shielded = {}

    return self
end

function MonarchClass:GetAllies()
    local allies = {}

    for _, piece in pairs(self.Match.Pieces) do
        if piece.Team == self.Side.Team and piece.Type ~= "King" then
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

    return true
end

-- The King's own shots get the bonus too, so it can be cast with no pieces out
function MonarchClass:Ultimate()
    self.isUnyielding = true

    return true
end

function MonarchClass:GetAllyDamageBonus()
    return self.isUnyielding and MonarchConfig.Unyielding.Damage or 0
end

-- Unyielding lasts until the start of the Monarch's next turn, shields until their turns run out
function MonarchClass:OnPlayerTurnStart()
    self.isUnyielding = false

    for unit, turns in pairs(self.Shielded) do
        if turns <= 1 then
            self:SetShield(unit, 0)
        else
            self.Shielded[unit] = turns - 1
        end
    end
end

function MonarchClass:GetState()
    return {
        QueenCost = not self.hasSummonedQueen and MonarchConfig.Loyalty.QueenCost or nil,
        AllyDamageBonus = self:GetAllyDamageBonus(),
    }
end

return MonarchClass
