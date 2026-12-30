local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ArgumentRules = require(script.Parent.Parent.ArgumentRules)

local GunslingerConfig = ClassConfig.Classes.Gunslinger

-- Deadly Rounds is applied to the shotgun itself (ShotgunRules.GetWeapon)
-- Quickdraw's revolver is aimed and fired as the Special, High Noon's Winchester as the Ultimate;
-- the gun only leaves the King's hand while one is selected (client side); the server only passes it on to other players
local GunslingerClass = {}

GunslingerClass.__index = GunslingerClass

local SIDEARMS = {
    Revolver = GunslingerConfig.Quickdraw,
    Rifle = GunslingerConfig.HighNoon,
}

function GunslingerClass.new(side)
    local self = setmetatable({}, GunslingerClass)

    self.Side = side
    self.Match = side.Match
    self.RevolverBullets = GunslingerConfig.Quickdraw.Bullets
    -- High Noon is active while the rifle has bullets
    self.RifleBullets = 0

    return self
end

function GunslingerClass:GetBullets(weaponName)
    return weaponName == "Rifle" and self.RifleBullets or self.RevolverBullets
end

-- Quickdraw: one revolver bullet at payload.X, payload.Y
function GunslingerClass:Special(payload)
    return self:FireSidearm("Revolver", payload.X, payload.Y)
end

-- High Noon: one Winchester bullet at payload.X, payload.Y; an empty Winchester is loaded first (the charge pays for it)
function GunslingerClass:Ultimate(payload)
    if self.RifleBullets > 0 then
        return self:FireSidearm("Rifle", payload.X, payload.Y)
    end

    self.RifleBullets = GunslingerConfig.HighNoon.Bullets
    if self:FireSidearm("Rifle", payload.X, payload.Y) then return true end

    -- A bad aim loads nothing, so the charge isn't spent
    self.RifleBullets = 0
    return false
end

-- Bullets left in the Winchester: the Ultimate fires them with no charge needed
function GunslingerClass:HasUltimateLoaded()
    return self.RifleBullets > 0
end

-- While the Winchester is loaded, charge only builds back as far as its spent bullets: none with both left,
-- half with one, the rest once it's empty
function GunslingerClass:GetChargeCap(maxCharge)
    if self.RifleBullets <= 0 then return nil end

    local bullets = GunslingerConfig.HighNoon.Bullets
    return maxCharge * (bullets - self.RifleBullets) / bullets
end

-- One bullet down a straight line, through every enemy on it, each one passed costing Deadly Rounds' damage
function GunslingerClass:FireSidearm(weaponName, targetX, targetY)
    if not ArgumentRules.IsFiniteNumber(targetX) or not ArgumentRules.IsFiniteNumber(targetY) then return false end

    local sidearm = SIDEARMS[weaponName]
    if not sidearm or self:GetBullets(weaponName) <= 0 then return false end

    local match = self.Match
    local side = self.Side
    local king = side.King

    local function IsEnemyTile(column, row)
        local piece = match:GetPieceAt(column, row)
        return piece ~= nil and piece.Team ~= side.Team
    end

    -- Damage upgrades (Expedition, Siege's Gunsmith, damage Artifacts) add to every bullet, as they do to the shotgun
    local damage = sidearm.Damage + king.DamageBonus
    local lineHits, lineTiles = ShotgunRules.GetLineHits(king.Column, king.Row, targetX, targetY, sidearm.Range, damage, GunslingerConfig.DeadlyRounds.DamageLossPerEnemy, IsEnemyTile)
    if not lineHits then return false end

    local lastTile = lineTiles[#lineTiles]
    local shots = {}
    local hitPieces = {}

    for _, hit in ipairs(lineHits) do
        local piece = match:GetPieceAt(hit.Column, hit.Row)

        -- The Altar covers several tiles of the line but is only hit once
        if not piece or table.find(hitPieces, piece) then continue end
        table.insert(hitPieces, piece)

        -- Smoke rolls to hit; a Skirmisher may sidestep; a Guard Pawn's shield is hit in DamagePiece
        if not match:RollHit(hit.Column, hit.Row, side) then continue end
        if not match:IsShieldBlocked(piece, king.Row) and match:TryDodge(piece) then continue end

        match:DamagePiece(piece, match:GetAbilityAttackDamage(side, hit.Damage), side, true, king.Row)
        match:ShowDamage(piece, side)

        table.insert(shots, {Column = hit.Column, Row = hit.Row, Id = piece.Id, Health = piece.Health})
    end

    match:SpendAllyBonus(king)

    -- Spent after the hits, so High Noon's last bullet still builds no charge
    if weaponName == "Rifle" then
        self.RifleBullets -= 1
    else
        self.RevolverBullets -= 1
    end

    side:Send("SidearmFired", weaponName, {Column = lastTile.Column, Row = lastTile.Row}, shots)
    -- Everyone else sees the bullet leave his gun; the damage already reached them through ShowDamage
    match:SendOthers(side, "EnemySidearmFired", king.Id, weaponName, {Column = lastTile.Column, Row = lastTile.Row})

    return true
end

-- mode "Revolver" (Reload with Quickdraw out) loads the revolver; nil leaves Reload to the shotgun
function GunslingerClass:ReloadSidearm(mode)
    if mode ~= "Revolver" then return nil end
    if self.RevolverBullets >= GunslingerConfig.Quickdraw.Bullets then return false end

    self.RevolverBullets = GunslingerConfig.Quickdraw.Bullets

    return true
end

-- The gun in his hands ("Revolver", "Rifle", or nil for the shotgun), shown to the other players
function GunslingerClass:DrawSidearm(weaponName)
    if weaponName ~= nil and not SIDEARMS[weaponName] then return end
    if weaponName == self.Drawn then return end

    self.Drawn = weaponName
    self.Match:SendOthers(self.Side, "KingSidearm", self.Side.King.Id, weaponName)
end

function GunslingerClass:GetState()
    return {
        RifleBullets = self.RifleBullets,
        RevolverBullets = self.RevolverBullets,
    }
end

return GunslingerClass
