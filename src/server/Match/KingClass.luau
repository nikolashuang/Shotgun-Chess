local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local PieceClass = require(script.Parent.PieceClass)

local KingClass = {}

KingClass.__index = KingClass

function KingClass.new(player, column, row, shotgunName, className, team)
    local self = setmetatable({}, KingClass)

    self.Player = player

    -- In duels kings also sit in the match's pieces under an Id, so the other side can target them
    self.Id = nil
    self.Type = "King"
    self.Team = team or "White"

    self.Column = column
    self.Row = row

    self.MaxHealth = 15
    self.Health = 15

    self.ShotgunName = shotgunName
    -- Looks only: the gun skin the player had equipped as the fight began, nil for AI Kings
    self.GunSkin = player and player:GetAttribute("GunSkin")
    self.ClassName = className
    self.Shotgun = ShotgunRules.GetWeapon(shotgunName, className)
    -- Expedition Artifacts that change the shotgun's reach: {Range, Arc}
    self.Tuning = nil
    -- Share of every heal the King actually gets (the Gluttonous Doll cuts it)
    self.HealingScale = 1
    -- Expedition Gun Maintenance; set with SetAmmoBonus so the King starts full
    self.AmmoBonus = 0
    self.Ammo = self.Shotgun.MaxAmmo
    -- Added to every shotgun hit (Expedition upgrades)
    self.DamageBonus = 0

    self.BleedDamage = 0
    self.BleedTurns = 0
    -- Minsky's Flame Doll burns Kings too (duels and co-op)
    self.BurnDamage = 0
    self.BurnTurns = 0
    self.PoisonTurns = 0
    self.PoisonScale = 1
    self.CrippleTurns = 0
    self.VulnerableTurns = 0
    self.HighNoonTurns = 0

    self.StunTurns = 0
    self.isStunShown = false

    return self
end

-- Bleed, Cripple, Vulnerable and stun work the same as on pieces
KingClass.GetBleedDamage = PieceClass.GetBleedDamage
KingClass.ApplyBleed = PieceClass.ApplyBleed
KingClass.BurstBleed = PieceClass.BurstBleed
KingClass.ApplyBurn = PieceClass.ApplyBurn
KingClass.ApplyPoison = PieceClass.ApplyPoison
KingClass.Cripple = PieceClass.Cripple
KingClass.IsCrippled = PieceClass.IsCrippled
KingClass.TickCripple = PieceClass.TickCripple
KingClass.AddVulnerable = PieceClass.AddVulnerable
KingClass.IsVulnerable = PieceClass.IsVulnerable
KingClass.TickVulnerable = PieceClass.TickVulnerable
KingClass.IsBleeding = PieceClass.IsBleeding
KingClass.TickBleed = PieceClass.TickBleed
KingClass.Stun = PieceClass.Stun
KingClass.IsStunned = PieceClass.IsStunned
KingClass.TickStun = PieceClass.TickStun

-- Returns the health actually lost
function KingClass:TakeDamage(amount)
    local dealt = math.min(amount, self.Health)
    -- Siege's Vigor Potion can leave tenths of a point; rounding keeps the sums exact
    self.Health = math.round((self.Health - dealt) * 10) / 10

    return dealt
end

function KingClass:IsAlive()
    return self.Health > 0
end

function KingClass:Heal(amount)
    amount = math.floor(amount * self.HealingScale)
    self.Health = math.min(self.Health + amount, self.MaxHealth)
end

function KingClass:SetTuning(tuning)
    self.Tuning = tuning
    self.Shotgun = ShotgunRules.GetWeapon(self.ShotgunName, self.ClassName, tuning)
end

-- Places the king without checking king movement (abilities that move it their own way)
function KingClass:SetTile(column, row)
    self.Column = column
    self.Row = row
end

function KingClass:MoveTo(column, row)
    if not BoardRules.IsValidKingMove(self.Column, self.Row, column, row) then return false end

    self.Column = column
    self.Row = row

    return true
end

function KingClass:GetMaxAmmo()
    return self.Shotgun.MaxAmmo + self.AmmoBonus
end

function KingClass:SetAmmoBonus(amount)
    self.AmmoBonus = amount
    self.Ammo = self:GetMaxAmmo()
end

function KingClass:CanFire(mode)
    if mode == "Alt" and not self.Shotgun.AltMode then return false end
    if self.Ammo < ShotgunRules.GetAmmoCost(self.Shotgun, mode) then return false end

    return true
end

-- Returns pellets, hitTiles and shot type without spending ammo
function KingClass:GetShot(targetX, targetY, mode, isBlocking)
    return ShotgunRules.GetFireResult(self.Column, self.Row, targetX, targetY, self.Shotgun, mode, isBlocking)
end

function KingClass:SpendAmmo(mode)
    self.Ammo -= ShotgunRules.GetAmmoCost(self.Shotgun, mode)
end

function KingClass:Reload()
    if self.Ammo >= self:GetMaxAmmo() then return false end

    self.Ammo = self:GetMaxAmmo()

    return true
end

return KingClass
