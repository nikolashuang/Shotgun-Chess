local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local HonoredRules = require(ReplicatedStorage.Shared.Combat.HonoredRules)
local ArgumentRules = require(script.Parent.Parent.ArgumentRules)

local HonoredConfig = ClassConfig.Classes.HonoredOne
local RepulsionConfig = HonoredConfig.Repulsion
local SingularityConfig = HonoredConfig.Singularity
local MaxConfig = HonoredConfig.MaxSingularity
local OblivionConfig = HonoredConfig.Oblivion

-- Developer-only class. Absolute Barrier makes the King immune, Singularity (his Fire) pulls and Repulsion pushes,
-- Oblivion blows up a Singularity orb, Cognitive Overload stuns the whole enemy team
local HonoredOneClass = {}

HonoredOneClass.__index = HonoredOneClass

function HonoredOneClass.new(side)
    local self = setmetatable({}, HonoredOneClass)

    self.Side = side
    self.Match = side.Match

    -- {Column, Row, Turns} of the Singularity orb, or nil
    self.Orb = nil

    -- Absolute Barrier: DamagePiece and HurtKing skip immune units
    side.King.isImmune = true

    return self
end

function HonoredOneClass:IsEnemy(piece)
    return piece ~= nil and piece.Team ~= self.Side.Team
end

-- Moves the piece onto the tile if it's free; returns the tile when it moved
function HonoredOneClass:TryMove(piece, column, row)
    if not BoardRules.IsOnBoard(column, row) then return nil end
    if self.Match:IsOccupied(column, row) then return nil end
    if piece.isStructure then return nil end

    piece.Column = column
    piece.Row = row

    return column, row
end

-- Shows the blast like a shotgun shot: the caster sees ShotFired, everyone else EnemyShotFired
function HonoredOneClass:SendBlast(pellets, hitTiles, hits)
    local match = self.Match
    local side = self.Side
    local damaged = {}

    for _, hit in ipairs(hits) do
        table.insert(damaged, {Id = hit.Piece.Id, Health = hit.Health, KnockColumn = hit.KnockColumn, KnockRow = hit.KnockRow, Death = hit.Death, Delay = hit.Delay})
    end

    side:Send("ShotFired", pellets, hitTiles, damaged, "Ability")

    for _, other in pairs(match.Sides) do
        if other == side then continue end

        local seen = {}

        for _, hit in ipairs(hits) do
            table.insert(seen, {Id = hit.Piece ~= other.King and hit.Piece.Id or nil, Column = hit.Column, Row = hit.Row, Health = hit.Health, Death = hit.Death, Delay = hit.Delay})
        end

        match:SendTo(other, "EnemyShotFired", side.King.Id, pellets, hitTiles, seen)
    end

    -- Pushed and pulled enemies can land in traps
    for _, hit in ipairs(hits) do
        if hit.KnockColumn and match.Pieces[hit.Piece.Id] then
            match:SendOthers(side, "PieceMoved", hit.Piece.Id, hit.KnockColumn, hit.KnockRow)
            match:OnUnitMoved(hit.Piece)
        end
    end
end

-- Kings are never pushed or pulled, same as the Buck Barrel's knockback
function HonoredOneClass:Repulsion(targetX, targetY)
    local match = self.Match
    local king = self.Side.King
    local orb = self.Orb

    local tiles, stepColumn, stepRow, last, isIntoOrb = HonoredRules.GetRepulsion(king.Column, king.Row, targetX, targetY, orb and orb.Column, orb and orb.Row)
    if #tiles == 0 then return false end

    -- Each tile's dust bursts up as the ball passes it
    local fxTiles = {}
    for _, tile in ipairs(tiles) do
        table.insert(fxTiles, {Column = tile.Column, Row = tile.Row, Distance = tile.Distance})
    end

    match:SendAll("HonoredFx", {Kind = "Repulsion", From = {Column = king.Column, Row = king.Row}, To = last, Tiles = fxTiles, IntoOrb = isIntoOrb})

    local targets = {}
    local distances = {}

    for _, bandTile in ipairs(tiles) do
        local piece = match:GetPieceAt(bandTile.Column, bandTile.Row)

        if self:IsEnemy(piece) and not table.find(targets, piece) then
            table.insert(targets, piece)
            distances[piece] = bandTile.Distance
        end
    end

    -- Farthest first, so an enemy knocked back never blocks one behind it that is also being pushed
    table.sort(targets, function(a, b)
        return distances[a] > distances[b]
    end)

    local hits = {}

    for _, piece in ipairs(targets) do
        local hit = {Piece = piece, Column = piece.Column, Row = piece.Row}
        match:DamagePiece(piece, match:GetAbilityAttackDamage(self.Side, RepulsionConfig.Damage), self.Side, true)
        hit.Health = piece.Health
        -- Shown when the red orb reaches it (seconds); a kill is blown away down the blast (a tile, so duels mirror it)
        hit.Delay = distances[piece] / RepulsionConfig.BallSpeed
        hit.Death = {Style = "Blown", To = {Column = piece.Column + stepColumn * 4, Row = piece.Row + stepRow * 4}}

        -- Pushed back down the blast one tile at a time, stopping at anything in the way
        if piece:IsAlive() and piece.Type ~= "King" then
            for _ = 1, RepulsionConfig.Knockback do
                local column, row = self:TryMove(piece, piece.Column + stepColumn, piece.Row + stepRow)
                if not column then break end

                hit.KnockColumn, hit.KnockRow = column, row
            end
        end

        table.insert(hits, hit)
    end

    -- No pellets: the red orb and its dust trail are the client's HonoredFx; tiles still flash and take their hits
    self:SendBlast({}, tiles, hits)

    if isIntoOrb then
        -- Players see Oblivion once the red orb reaches the Max orb
        local distance = math.sqrt((last.Column - king.Column) ^ 2 + (last.Row - king.Row) ^ 2)
        self:Oblivion(distance / RepulsionConfig.BallSpeed)
    end
    match:SpendAllyBonus(king)

    return true
end

-- Damages every enemy on the tiles and pulls the survivors toward the King, nearest first so pieces pulled in a row
-- don't block each other. A kill warps into the blue at getWarpTile(piece). Returns the hits for SendBlast and whether
-- anything died
function HonoredOneClass:PullIn(tiles, damage, pull, getWarpTile)
    local match = self.Match
    local side = self.Side
    local king = side.King
    local targets = {}

    for _, tile in pairs(tiles) do
        local piece = match:GetPieceAt(tile.Column, tile.Row)

        if self:IsEnemy(piece) and not table.find(targets, piece) then
            table.insert(targets, piece)
        end
    end

    table.sort(targets, function(a, b)
        return BoardRules.GetDistance(king.Column, king.Row, a.Column, a.Row) < BoardRules.GetDistance(king.Column, king.Row, b.Column, b.Row)
    end)

    local hits = {}
    local hasKill = false

    for _, piece in ipairs(targets) do
        local hit = {Piece = piece, Column = piece.Column, Row = piece.Row}

        if match:DamagePiece(piece, match:GetAbilityAttackDamage(side, damage), side, true) then
            hasKill = true
        end

        hit.Health = piece.Health
        hit.Death = {Style = "Warp", To = getWarpTile(piece)}

        if piece:IsAlive() and piece.Type ~= "King" then
            local column = piece.Column + math.sign(king.Column - piece.Column) * pull
            local row = piece.Row + math.sign(king.Row - piece.Row) * pull

            hit.KnockColumn, hit.KnockRow = self:TryMove(piece, column, row)
        end

        table.insert(hits, hit)
    end

    return hits, hasKill
end

-- A Max Singularity kill leaves an orb for Repulsion to set off; one per player, so a new one replaces the old
function HonoredOneClass:DropOrb(column, row)
    if not BoardRules.IsOnBoard(column, row) then return end

    self.Orb = {Column = column, Row = row, Turns = MaxConfig.OrbTurns}
    self.Match:SendAll("HonoredFx", {Kind = "Orb", Tile = {Column = column, Row = row}})
end

-- One lap of a massive orb around the King through the 5x5, starting and ending where he aims
function HonoredOneClass:MaxSingularity(targetX, targetY)
    local king = self.Side.King
    local tiles, endTile = HonoredRules.GetMaxSingularity(king.Column, king.Row, targetX, targetY)
    if #tiles == 0 then return false end

    -- The lap starts and ends on endTile; sent as a tile (not an angle) so duels mirror it for the Black player
    self.Match:SendAll("HonoredFx", {Kind = "MaxSingularity", Center = {Column = king.Column, Row = king.Row}, Start = endTile})

    -- Kills are sucked into the massive orb where its lap passes them, 2 tiles out from the King
    local hits, hasKill = self:PullIn(tiles, MaxConfig.Damage, MaxConfig.Pull, function(piece)
        local deltaColumn, deltaRow = piece.Column - king.Column, piece.Row - king.Row
        local length = math.max(math.sqrt(deltaColumn * deltaColumn + deltaRow * deltaRow), 0.01)

        return {Column = king.Column + deltaColumn / length * MaxConfig.Radius, Row = king.Row + deltaRow / length * MaxConfig.Radius}
    end)
    self:SendBlast({}, tiles, hits)
    self.Match:SpendAllyBonus(king)

    if hasKill then
        self:DropOrb(endTile.Column, endTile.Row)
    end

    return true
end

-- Cast from his hand in the shotgun's place (MatchClass:Fire), with the weapon ShotgunRules makes for him
function HonoredOneClass:Singularity(targetX, targetY)
    local match = self.Match
    local side = self.Side
    local king = side.King

    local function IsEnemyTile(column, row)
        return self:IsEnemy(match:GetPieceAt(column, row))
    end

    local weapon = king.Shotgun
    local pellets, hitTiles = ShotgunRules.GetFireResult(king.Column, king.Row, targetX, targetY, weapon, "Normal", IsEnemyTile)
    if not pellets then return false end

    -- The middle of the spread, where everything is pulled in: the ring closes there and the orb drops there
    local originX, originY = ShotgunRules.GetKingOrigin(king.Column, king.Row)
    local angle = math.atan2(targetY - originY, targetX - originX)
    local distance = weapon.MaxRange / 2
    local pivotColumn = math.floor(originX + math.cos(angle) * distance) + 1
    local pivotRow = math.floor(originY + math.sin(angle) * distance) + 1

    -- The spread's tiles go too, so the debris tears up where it hits
    local fxTiles = {}
    for _, tile in pairs(hitTiles) do
        table.insert(fxTiles, {Column = tile.Column, Row = tile.Row})
    end

    match:SendAll("HonoredFx", {Kind = "Singularity", Center = {Column = pivotColumn, Row = pivotRow}, Tiles = fxTiles})

    -- Kills are sucked into the blue at the middle of the spread; only Max Singularity leaves an orb
    local hits = self:PullIn(hitTiles, SingularityConfig.Damage, SingularityConfig.Pull, function()
        return {Column = pivotColumn, Row = pivotRow}
    end)

    self:SendBlast({}, hitTiles, hits)

    return true
end

-- payload.X, payload.Y is the aim; payload.Mode is "Repulsion" or "MaxSingularity" (swapped with Right Click)
function HonoredOneClass:Special(payload)
    if not ArgumentRules.IsFiniteNumber(payload.X) or not ArgumentRules.IsFiniteNumber(payload.Y) then return false end

    if payload.Mode == "Repulsion" then
        return self:Repulsion(payload.X, payload.Y)
    elseif payload.Mode == "MaxSingularity" then
        return self:MaxSingularity(payload.X, payload.Y)
    end

    return false
end

-- Wipes out every enemy on the board; allies are spared
-- delay is how long until the Repulsion ball reaches the orb on players' screens, added to the reveal
function HonoredOneClass:Oblivion(delay)
    local match = self.Match
    local side = self.Side
    local orb = self.Orb

    self.Orb = nil
    match:SendAll("HonoredFx", {Kind = "Oblivion", Center = {Column = orb.Column, Row = orb.Row}})

    local caught = {}

    for _, piece in pairs(match.Pieces) do
        if self:IsEnemy(piece) and not piece.isImmune then
            table.insert(caught, piece)
        end
    end

    for _, piece in ipairs(caught) do
        match:DamagePiece(piece, match:GetAbilityAttackDamage(side, OblivionConfig.Damage), side, true)

        -- Everyone sees the pieces vaporize once the blast lands on their screen
        task.delay(OblivionConfig.RevealDelay + delay, function()
            match:ShowDamage(piece, nil, {Style = "Vaporize"})
        end)
    end
end

function HonoredOneClass:OnEnemyTurnEnd()
    if not self.Orb then return end

    self.Orb.Turns -= 1
    if self.Orb.Turns > 0 then return end

    self.Orb = nil
    self.Match:SendAll("HonoredFx", {Kind = "Orb"})
end

-- Stuns every enemy piece, Kings included
function HonoredOneClass:Ultimate()
    local match = self.Match
    local side = self.Side
    local turns = HonoredConfig.CognitiveOverload.StunTurns
    local targets = {}

    for _, piece in pairs(match.Pieces) do
        if piece.Team == side.EnemyTeam then
            table.insert(targets, piece)
        end
    end

    if #targets == 0 then return false end

    match:SendAll("HonoredFx", {Kind = "Overload"})

    for _, piece in ipairs(targets) do
        match:StunPiece(piece, turns, "Stars", side)
    end

    return true
end

function HonoredOneClass:GetState()
    return {}
end

return HonoredOneClass
