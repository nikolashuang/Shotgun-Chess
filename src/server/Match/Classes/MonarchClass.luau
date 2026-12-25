local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)

local MonarchConfig = ClassConfig.Classes.Monarch

-- Loyalty makes every Queen cheaper, Morale shields every allied King and piece for a few turns,
-- Unyielding gives every allied King and piece extra damage on their next attack
local MonarchClass = {}

MonarchClass.__index = MonarchClass

function MonarchClass.new(side)
    local self = setmetatable({}, MonarchClass)

    self.Side = side
    self.Match = side.Match

    -- Units Unyielding empowered that haven't attacked since
    self.Empowered = {}
    -- Units holding a Morale shield, each with the turns it has left
    self.Shielded = {}

    return self
end

-- His team's pieces and his teammates' Kings (co-op and 2v2); Siege barriers are on the team but aren't pieces
function MonarchClass:GetAllies()
    local allies = {}

    for _, piece in pairs(self.Match.Pieces) do
        if piece.Team == self.Side.Team and piece ~= self.Side.King and not piece.isStructure then
            table.insert(allies, piece)
        end
    end

    return allies
end

function MonarchClass:GetSummonCost(pieceType)
    if pieceType == "Queen" then
        return MonarchConfig.Loyalty.QueenCost
    end

    return nil
end

function MonarchClass:SetShield(unit, amount)
    unit.Shield = amount
    self.Shielded[unit] = amount > 0 and MonarchConfig.Morale.Turns or nil
    self.Match:SendShield(unit)
end

local function GetMoraleShield(unit)
    return MonarchConfig.Morale.Shield + math.ceil(unit.MaxHealth * MonarchConfig.Morale.ShieldShare)
end

-- A unit holds one Morale at a time: a teammate's older one mustn't run out and take this one with it
function MonarchClass:ReplaceShields()
    for _, teamSide in ipairs(self.Match:GetTeamSides(self.Side.Team)) do
        if teamSide ~= self.Side and teamSide.ClassName == "Monarch" then
            teamSide.Ability.Shielded = {}
        end
    end
end

-- The King is always there to shield, so it can be cast with no pieces out
function MonarchClass:Special()
    self:ReplaceShields()
    self:SetShield(self.Side.King, GetMoraleShield(self.Side.King))

    for _, piece in ipairs(self:GetAllies()) do
        self:SetShield(piece, GetMoraleShield(piece))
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

-- Worked out from the King's shotgun as it is now, so upgrades count
function MonarchClass:GetUnyieldingDamage()
    local king = self.Side.King

    return math.ceil(ShotgunRules.GetShellDamage(king.Shotgun, king.DamageBonus) * MonarchConfig.Unyielding.DamageShare)
end

function MonarchClass:GetAllyDamageBonus(unit)
    return self.Empowered[unit] and self:GetUnyieldingDamage() or 0
end

-- Each unit keeps Unyielding until it attacks, hit or miss
function MonarchClass:OnAllyAttacked(unit)
    self.Empowered[unit] = nil
end

-- Shields last until their turns run out, even if the Monarch falls first
function MonarchClass:OnTeamTurnStart()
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
        QueenCost = MonarchConfig.Loyalty.QueenCost,
    }
end

return MonarchClass
