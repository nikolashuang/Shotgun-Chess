local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local RoninRules = require(ReplicatedStorage.Shared.Combat.RoninRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ArgumentRules = require(script.Parent.Parent.ArgumentRules)

local RoninConfig = ClassConfig.Classes.Ronin
local TemperedConfig = RoninConfig.TemperedWind
local ThrustConfig = RoninConfig.SteelThrust
local WeaverConfig = RoninConfig.WindWeaver

-- He fires his shotgun like anyone, and draws his katana for his abilities. Wanderer's Path makes him hit harder alone and
-- raises a shield when he's hurt.
-- Landing Steel Thrusts readies Tempered Wind, a dash through an enemy, and Wind Weaver is a tornado that pushes enemies out
-- of its way and deals all their bleed at once
local RoninClass = {}

RoninClass.__index = RoninClass

function RoninClass.new(side)
    local self = setmetatable({}, RoninClass)

    self.Side = side
    self.Match = side.Match

    -- Steel Thrusts landed since the last Tempered Wind, up to the ones that ready it
    self.Thrusts = 0
    -- His turns until Wanderer's Path can raise its shield again, 0 when it's ready
    self.ShieldCooldown = 0
    -- Whether the other players see the katana in his hands
    self.isDrawn = false

    return self
end

function RoninClass:IsEnemy(piece)
    return piece ~= nil and piece.Team ~= self.Side.Team
end

-- Wanderer's Path: no standing ally (a teammate's King or anyone's summon) close by; walls and Altars aren't company
function RoninClass:IsWandering()
    local king = self.Side.King

    for _, piece in pairs(self.Match.Pieces) do
        if piece ~= king and piece.Team == self.Side.Team and piece:IsAlive() and not piece.isStructure
            and BoardRules.GetDistance(king.Column, king.Row, piece.Column, piece.Row) <= RoninConfig.WanderersPath.Range then
            return false
        end
    end

    return true
end

-- MatchClass:AbsorbShield calls this with damage about to reach his health; returns true when a shield went up to meet it
-- What's left of the shield drops at the start of his next turn
function RoninClass:RaiseShield()
    if self.ShieldCooldown > 0 then return false end

    local king = self.Side.King
    self.ShieldCooldown = RoninConfig.WanderersPath.ShieldTurns
    king.WanderShield = RoninRules.GetShield(king.MaxHealth)
    self.Match:SendShield(king)

    return true
end

-- MatchClass:Fire runs every shot through this
function RoninClass:ScaleHit(damage)
    return RoninRules.ScaleDamage(damage, self:IsWandering())
end

-- Wanderer's Path: his bleeds cut deeper alone. Nil is the usual share
function RoninClass:GetBleedShare()
    return self:IsWandering() and RoninConfig.WanderersPath.BleedShare or nil
end

-- An ability's damage, with the same upgrades his shots get
function RoninClass:GetHitDamage(ability)
    local match = self.Match
    local king = self.Side.King
    local boosted = ShotgunRules.BoostDamage(ability.Damage + king.DamageBonus, match:GetAllyScale(king))

    return match:GetAbilityDamage(self.Side, self:ScaleHit(boosted))
end

-- One ability cut on one enemy; returns whether it landed
function RoninClass:Strike(target, ability)
    local match = self.Match
    local side = self.Side
    local king = side.King

    local damage = self:GetHitDamage(ability)
    match:SpendAllyBonus(king)

    -- Attacks into smoke can miss: he still swings
    if not match:RollHit(target.Column, target.Row, side) then return false end

    -- A Guard Pawn's shield takes the hit and keeps the bleed off
    local isGuarded = match:IsShieldBlocked(target, king.Row)
    match:DamagePiece(target, damage, side, true, king.Row)

    if not isGuarded and target:IsAlive() then
        target:ApplyBleed(ability.BleedTurns, self:GetBleedShare())
    end

    return true
end

-- Everyone sees the cut. With no KingId the Ronin is the viewer's own King, and with no Hit.Id the one he hit is
function RoninClass:SendCut(fx, target, targetTile)
    local side = self.Side

    for _, viewer in pairs(self.Match.Sides) do
        local sent = table.clone(fx)
        sent.KingId = viewer ~= side and side.King.Id or nil
        sent.Hit = {Id = target ~= viewer.King and target.Id or nil, Column = targetTile.Column, Row = targetTile.Row, Health = target.Health}

        viewer:Send("RoninFx", sent)
    end
end

function RoninClass:CanLand(column, row)
    local match = self.Match
    local king = self.Side.King

    if not BoardRules.IsOnBoard(column, row) or match:IsOccupied(column, row) then return false end
    -- Lit dynamite: he can't dash into a blast area, only out of one
    if match:IsBlastTile(column, row) and not match:IsBlastTile(king.Column, king.Row) then return false end

    return not match.Rules or not match.Rules.CanKingEnter or match.Rules:CanKingEnter(match, column, row, self.Side)
end

function RoninClass:TemperedWind(targetX, targetY)
    local match = self.Match
    local side = self.Side
    local king = side.King

    local _, targetTile, landing = RoninRules.GetTemperedWind(king.Column, king.Row, targetX, targetY, function(column, row)
        return self:IsEnemy(match:GetPieceAt(column, row))
    end, function(column, row)
        return match:IsOccupied(column, row)
    end, function(column, row)
        return self:CanLand(column, row)
    end)
    if not targetTile then return false end

    self.Thrusts = 0

    local target = match:GetPieceAt(targetTile.Column, targetTile.Row)
    local from = {Column = king.Column, Row = king.Row}
    self:Strike(target, TemperedConfig)

    local hasMoved = landing.Column ~= from.Column or landing.Row ~= from.Row
    king:SetTile(landing.Column, landing.Row)
    self:SendCut({Kind = "TemperedWind", From = from, To = landing}, target, targetTile)

    -- Landing sets off what's on the tile, as a step would
    if hasMoved then
        match:OnUnitMoved(king)

        if match.Rules and match.Rules.OnKingMoved then
            match.Rules:OnKingMoved(match, side)
        end
    end

    return true
end

function RoninClass:SteelThrust(targetX, targetY)
    local match = self.Match
    local king = self.Side.King

    local _, targetTile = RoninRules.GetSteelThrust(king.Column, king.Row, targetX, targetY, function(column, row)
        return self:IsEnemy(match:GetPieceAt(column, row))
    end)
    if not targetTile then return false end

    local target = match:GetPieceAt(targetTile.Column, targetTile.Row)
    if self:Strike(target, ThrustConfig) then
        self.Thrusts = math.min(self.Thrusts + 1, TemperedConfig.Thrusts)
    end
    self:SendCut({Kind = "SteelThrust", From = {Column = king.Column, Row = king.Row}}, target, targetTile)

    return true
end

-- MatchClass:Special charges for the mode this returns
function RoninClass:GetSpecialMode()
    return RoninRules.GetSpecialMode(self.Thrusts)
end

-- payload.X, payload.Y is the aim
function RoninClass:Special(payload)
    if not ArgumentRules.IsFiniteNumber(payload.X) or not ArgumentRules.IsFiniteNumber(payload.Y) then return false end

    return self[self:GetSpecialMode()](self, payload.X, payload.Y)
end

-- The katana in his hands ("Katana", or nil for the shotgun), shown to the other players
function RoninClass:DrawSidearm(weaponName)
    local isDrawn = weaponName == "Katana"
    if isDrawn == self.isDrawn then return end

    self.isDrawn = isDrawn
    self.Match:SendOthers(self.Side, "KingSidearm", self.Side.King.Id, isDrawn and "Katana" or nil)
end

-- Everyone sees the tornado. With no KingId the Ronin is the viewer's own King
function RoninClass:SendTornado(stepColumn, stepRow)
    local side = self.Side
    local king = side.King
    local range = WeaverConfig.Range

    for _, viewer in pairs(self.Match.Sides) do
        viewer:Send("RoninFx", {
            Kind = "WindWeaver",
            KingId = viewer ~= side and king.Id or nil,
            From = {Column = king.Column, Row = king.Row},
            To = {Column = king.Column + stepColumn * range, Row = king.Row + stepRow * range},
        })
    end
end

-- A King is a piece to everyone but his own player, who hears about it as his King moving
function RoninClass:SendPushed(piece)
    for _, owner in pairs(self.Match.Sides) do
        if owner.King == piece then
            self.Match:SendKingMoved(owner, "KingMoved")
            return
        end
    end

    self.Match:SendAll("PieceMoved", piece.Id, piece.Column, piece.Row)
end

-- The tornado's hit on one enemy, then every turn of bleed on it at once, its own included. Like his cuts it can miss in
-- smoke, and a Guard Pawn's shield takes the hit and keeps the bleed off
function RoninClass:HitWithWind(target, damage, bleedShare)
    local match = self.Match
    local side = self.Side
    local fromRow = side.King.Row

    -- A King's death can take his pieces with him
    if target.isImmune or not match.Pieces[target.Id] or not match:RollHit(target.Column, target.Row, side) then return end

    local isGuarded = match:IsShieldBlocked(target, fromRow)
    match:DamagePiece(target, damage, side, true, fromRow)

    -- The match shows a shield's damage and takes a broken clone off the board itself
    if isGuarded or target.isClone then return end

    if target:IsAlive() then
        target:ApplyBleed(WeaverConfig.BleedTurns, bleedShare)
        match:DamagePiece(target, target:BurstBleed(), side, true, nil, true)
    end

    match:ShowDamage(target)
end

-- Wind Weaver; payload.X, payload.Y is the aim. Every enemy is hit and pushed, bosses and rival Kings included
-- With nobody in the tornado it isn't cast, so the charge is kept
function RoninClass:Ultimate(payload)
    if not ArgumentRules.IsFiniteNumber(payload.X) or not ArgumentRules.IsFiniteNumber(payload.Y) then return false end

    local match = self.Match
    local side = self.Side
    local king = side.King
    local tiles, stepColumn, stepRow = RoninRules.GetWindWeaver(king.Column, king.Row, payload.X, payload.Y)
    local caught = {}

    for _, tile in ipairs(tiles) do
        local piece = match:GetPieceAt(tile.Column, tile.Row)
        -- Deadman Walking's snipers stay out of it; the Honored One's King is pushed but can't be hurt
        if self:IsEnemy(piece) and (not piece.isImmune or piece.Type == "King") then
            table.insert(caught, piece)
        end
    end

    if #caught == 0 then return false end

    self:SendTornado(stepColumn, stepRow)

    -- The same for everyone in it, worked out before any of them fall
    local damage = self:GetHitDamage(WeaverConfig)
    local bleedShare = self:GetBleedShare()

    for _, target in ipairs(caught) do
        self:HitWithWind(target, damage, bleedShare)
    end

    match:SpendAllyBonus(king)
    -- Counts as him attacking even when it all misses (MatchClass:CastAbility)
    side.HitsLanded = (side.HitsLanded or 0) + 1

    -- Only the ones still standing are pushed
    local units = {}

    for _, piece in ipairs(caught) do
        if match.Pieces[piece.Id] and not piece.isStructure and not piece.isEscorted then
            table.insert(units, {Unit = piece, Column = piece.Column, Row = piece.Row})
        end
    end

    local moves = RoninRules.GetWindMoves(tiles, units, function(column, row)
        -- Enemies never stand on Siege's doors
        return match:IsOccupied(column, row) or (match.Rules and match.Rules.IsDoor and match.Rules:IsDoor(column, row))
    end)

    for _, move in ipairs(moves) do
        move.Unit.Column, move.Unit.Row = move.Column, move.Row
        self:SendPushed(move.Unit)
    end

    -- Moved enemies can land in traps, once they're all in place
    for _, move in ipairs(moves) do
        if match.Pieces[move.Unit.Id] then
            match:OnUnitMoved(move.Unit)

            if match.Rules and match.Rules.OnUnitPushed then
                match.Rules:OnUnitPushed(move.Unit)
            end
        end
    end

    -- A boss's warning mark follows him
    match:SendTerrain()

    return true
end

-- The shield lasts 1 turn
function RoninClass:OnPlayerTurnStart()
    self.ShieldCooldown = math.max(self.ShieldCooldown - 1, 0)

    local king = self.Side.King
    if (king.WanderShield or 0) > 0 then
        king.WanderShield = 0
        self.Match:SendShield(king)
    end
end

-- Practice Sandbox's Refill
function RoninClass:Refill()
    self.Thrusts = TemperedConfig.Thrusts
    self.ShieldCooldown = 0
end

function RoninClass:GetState()
    return {
        Thrusts = self.Thrusts,
        IsWandering = self:IsWandering(),
        ShieldCooldown = self.ShieldCooldown,
    }
end

-- Solo Expedition: leaving a fight and coming back keeps his Steel Thrusts and doesn't hand out a new shield
function RoninClass:SaveState()
    return {Thrusts = self.Thrusts, ShieldCooldown = self.ShieldCooldown}
end

function RoninClass:RestoreState(saved)
    self.Thrusts = saved.Thrusts or 0
    self.ShieldCooldown = saved.ShieldCooldown or 0
end

return RoninClass
