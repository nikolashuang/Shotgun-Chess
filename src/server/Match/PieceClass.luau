local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)

local PieceClass = {}

PieceClass.__index = PieceClass

function PieceClass.new(id, pieceType, team, column, row)
    local self = setmetatable({}, PieceClass)

    self.Id = id
    self.Type = pieceType
    self.Team = team

    self.Column = column
    self.Row = row

    self.MaxHealth = PieceConfig.Health[pieceType]
    self.Health = self.MaxHealth
    -- Added to the piece's base damage (Expedition Act scaling, summon upgrades)
    self.DamageBonus = 0

    self.BleedDamage = 0
    self.BleedTurns = 0
    -- Minsky's Flame Doll; a new burn restarts rather than stacks
    self.BurnDamage = 0
    self.BurnTurns = 0

    self.StunTurns = 0
    self.isStunShown = false

    -- A Guard Pawn's shield health
    if pieceType == "GuardPawn" then
        self.GuardShield = PieceConfig.GuardPawn.SHIELD
    end

    return self
end

-- A Regent's Rally adds to its allies' damage until the next enemy turn, and so do the Monarch boss's Morale and
-- Unyielding
function PieceClass:GetDamage()
    local base = PieceConfig.Damage[self.Type] or 0
    local buffs = (self.RallyDamage or 0) + (self.MoraleDamage or 0) + (self.UnyieldingDamage or 0)

    -- A penalty (the Puppeteer Doll) never takes a piece that hits below 1
    return math.max(base + self.DamageBonus + buffs, math.min(base, 1))
end

-- Returns the health actually lost
function PieceClass:TakeDamage(amount)
    local dealt = math.min(amount, self.Health)
    self.Health -= dealt

    return dealt
end

function PieceClass:IsAlive()
    return self.Health > 0
end

-- Reapplying refreshes the bleed instead of stacking it
function PieceClass:ApplyBleed(damage, turns)
    self.BleedDamage = damage
    self.BleedTurns = turns
end

function PieceClass:ApplyBurn(damage, turns)
    self.BurnDamage = damage
    self.BurnTurns = turns
end

function PieceClass:IsBleeding()
    return self.BleedTurns > 0 or self.BurnTurns > 0
end

-- Bleed and burn tick together
function PieceClass:TickBleed()
    local damage = 0

    if self.BleedTurns > 0 then
        self.BleedTurns -= 1
        damage += self.BleedDamage
    end

    if self.BurnTurns > 0 then
        self.BurnTurns -= 1
        damage += self.BurnDamage
    end

    return damage
end

function PieceClass:Stun(turns)
    self.StunTurns = math.max(self.StunTurns, turns)
end

function PieceClass:IsStunned()
    return self.StunTurns > 0
end

-- Called once per enemy turn; returns true when the piece may move or attack this turn
function PieceClass:TickStun()
    if not self:IsStunned() then return true end

    self.StunTurns -= 1

    return false
end

return PieceClass
