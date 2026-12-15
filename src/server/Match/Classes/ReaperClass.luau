local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ArgumentRules = require(script.Parent.Parent.ArgumentRules)

local ReaperConfig = ClassConfig.Classes.Reaper

-- Reap leaves a soul where any piece dies; Assimilate spends one to move like its piece,
-- Reaper's High absorbs them all for healing and next-shot damage
local ReaperClass = {}

ReaperClass.__index = ReaperClass

function ReaperClass.new(side)
    local self = setmetatable({}, ReaperClass)

    self.Side = side
    self.Match = side.Match

    self.Souls = {}

    -- Piece type the king moves like for the rest of this turn
    self.AssimilatedType = nil

    return self
end

function ReaperClass:CountSouls()
    local count = 0

    for _ in pairs(self.Souls) do
        count += 1
    end

    return count
end

-- Souls are dropped by the match (MatchClass:DropSoul), which adds them to every Reaper's Souls

-- Absorbed souls fly into this Reaper's King on everyone's board; taken souls are gone for every other Reaper too
function ReaperClass:RemoveSouls(ids, isAbsorbed)
    local king = self.Side.King
    self.Match:TakeSouls(ids)

    self.Side:Send("SoulsRemoved", ids, isAbsorbed)
    self.Match:SendOthers(self.Side, "SoulsRemoved", ids, isAbsorbed, king.Column, king.Row)
end

-- payload.SoulId; the bonus move doesn't use up the king's own move, so it works before or after it
function ReaperClass:Special(payload)
    if not ArgumentRules.IsWholeNumber(payload.SoulId) then return false end

    local soul = self.Souls[payload.SoulId]
    if not soul then return false end

    self.Souls[soul.Id] = nil
    self.AssimilatedType = soul.Type

    self:RemoveSouls({soul.Id})
    self.Match:SendAll("AbilitySound", "Assimilate")

    return true
end

function ReaperClass:GetMoveType()
    return self.AssimilatedType
end

function ReaperClass:OnKingMoved()
    self.AssimilatedType = nil
end

-- An unused Assimilate expires with the turn
function ReaperClass:OnPlayerTurnStart()
    self.AssimilatedType = nil
end

function ReaperClass:Ultimate()
    local count = self:CountSouls()
    if count == 0 then return false end

    local high = ReaperConfig.ReapersHigh
    local side = self.Side
    local absorbed = {}

    for id in pairs(self.Souls) do
        table.insert(absorbed, id)
    end

    self.Souls = {}

    side.King:Heal(math.min(high.HealPerSoul * count, high.MaxHeal))
    -- Damage upgrades add to every soul's bonus
    side.NextShotBonus += (high.DamagePerSoul + side.King.DamageBonus) * count

    self:RemoveSouls(absorbed, true)
    self.Match:SendAll("AbilitySound", "ReapersHigh")
    side:Send("KingHealed", side.King.Health)
    self.Match:SendOthers(side, "PieceHealed", side.King.Id, side.King.Health)

    return true
end

function ReaperClass:GetState()
    return {Assimilate = self.AssimilatedType, Souls = self:CountSouls()}
end

return ReaperClass
