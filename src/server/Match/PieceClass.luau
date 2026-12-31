local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)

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
    -- Deals its turns left as damage, so it's strongest when it's fresh (Siege's Venomous Slugs)
    self.PoisonTurns = 0
    -- Share of the poison that gets through (bosses resist it)
    self.PoisonScale = 1
    -- Can't move, but can still do everything else (the Bandit boss's Cripple, the Hunter boss's traps, the Gunslinger
    -- boss's lasso)
    self.CrippleTurns = 0
    -- Takes more damage (the Hunter boss)
    self.VulnerableTurns = 0
    -- Marked by the Gunslinger boss, whose own guns hit it harder
    self.HighNoonTurns = 0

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
    -- Wanderer's Path and its bleeds deal tenths of a point; rounding keeps the sums exact
    self.Health = math.round((self.Health - dealt) * 10) / 10

    return dealt
end

function PieceClass:IsAlive()
    return self.Health > 0
end

-- What a bleed takes each turn. share is of max health, the usual one when nil
function PieceClass:GetBleedDamage(share)
    -- Bosses are the only Kings with no shotgun
    return ShotgunRules.GetBleedDamage(self.MaxHealth, share, self.Type == "King" and self.hasNoGun)
end

-- Bleeding again adds its turns to the ones left; the damage doesn't stack, the stronger bleed's counts for all of them
function PieceClass:ApplyBleed(turns, share)
    local damage = self:GetBleedDamage(share)

    self.BleedDamage = self.BleedTurns > 0 and math.max(self.BleedDamage, damage) or damage
    self.BleedTurns += turns
end

-- Uses up every turn of bleed left and returns the damage they'd have dealt (the Ronin's Wind Weaver)
function PieceClass:BurstBleed()
    local damage = math.round(self.BleedTurns * self.BleedDamage * 10) / 10
    self.BleedTurns = 0

    return damage
end

-- onTurn is the match's turn, so being caught during its own turn doesn't use the Cripple up before the next one
function PieceClass:Cripple(turns, onTurn)
    self.CrippleTurns = math.max(self.CrippleTurns, turns)
    self.CrippledOnTurn = onTurn
end

function PieceClass:IsCrippled()
    return self.CrippleTurns > 0
end

function PieceClass:TickCripple(turn)
    if self.CrippledOnTurn == turn then return end

    self.CrippleTurns = math.max(self.CrippleTurns - 1, 0)
end

-- Adds to the turns left. isFresh keeps one landed during the enemy turn from ticking at the end of that same turn
function PieceClass:AddVulnerable(turns, isFresh)
    self.VulnerableTurns += turns
    self.isVulnerableFresh = isFresh
end

function PieceClass:IsVulnerable()
    return self.VulnerableTurns > 0
end

function PieceClass:TickVulnerable()
    if not self.isVulnerableFresh then
        self.VulnerableTurns = math.max(self.VulnerableTurns - 1, 0)
    end

    self.isVulnerableFresh = false
end

function PieceClass:ApplyBurn(damage, turns)
    self.BurnDamage = damage
    self.BurnTurns = turns
end

-- Every new hit adds its turns to the ones left, and so to the damage
function PieceClass:ApplyPoison(turns, scale)
    self.PoisonTurns += turns
    self.PoisonScale = scale
end

function PieceClass:IsBleeding()
    return self.BleedTurns > 0 or self.BurnTurns > 0 or self.PoisonTurns > 0
end

-- Bleed, burn and poison tick together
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

    if self.PoisonTurns > 0 then
        damage += math.max(math.round(self.PoisonTurns * self.PoisonScale), 1)
        self.PoisonTurns -= 1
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
