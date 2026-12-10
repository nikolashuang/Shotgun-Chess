local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ArgumentRules = require(script.Parent.Parent.ArgumentRules)

local HonoredConfig = ClassConfig.Classes.HonoredOne
local RepulsionConfig = HonoredConfig.Repulsion
local SingularityConfig = HonoredConfig.Singularity
local OblivionConfig = HonoredConfig.Oblivion

-- Long enough to reach the edge of any board; the line stops there
local LINE_RANGE = 99

-- Developer-only class. Absolute Barrier makes the King immune, Repulsion and Singularity push and pull,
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
        table.insert(damaged, {Id = hit.Piece.Id, Health = hit.Health, KnockColumn = hit.KnockColumn, KnockRow = hit.KnockRow})
    end

    side:Send("ShotFired", pellets, hitTiles, damaged, "Ability")

    for _, other in pairs(match.Sides) do
        if other == side then continue end

        local seen = {}

        for _, hit in ipairs(hits) do
            table.insert(seen, {Id = hit.Piece ~= other.King and hit.Piece.Id or nil, Column = hit.Column, Row = hit.Row, Health = hit.Health})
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

    local _, hitTiles = ShotgunRules.GetPreciseShot(king.Column, king.Row, targetX, targetY, LINE_RANGE)
    if not hitTiles then return false end

    -- Running into the orb consumes Repulsion: the line stops on the orb's tile
    local orb = self.Orb
    local isIntoOrb = false

    if orb then
        for index, tile in ipairs(hitTiles) do
            if tile.Column == orb.Column and tile.Row == orb.Row then
                isIntoOrb = true
                for extra = #hitTiles, index + 1, -1 do
                    table.remove(hitTiles, extra)
                end
                break
            end
        end
    end

    local last = hitTiles[#hitTiles]
    match:SendAll("HonoredFx", {Kind = "Repulsion", From = {Column = king.Column, Row = king.Row}, To = {Column = last.Column, Row = last.Row}, IntoOrb = isIntoOrb})

    local stepColumn = hitTiles[1].Column - king.Column
    local stepRow = hitTiles[1].Row - king.Row
    local sides = {{-stepRow, stepColumn}, {stepRow, -stepColumn}}

    local hits = {}
    local struck = {}

    for _, tile in ipairs(hitTiles) do
        local piece = match:GetPieceAt(tile.Column, tile.Row)
        if not self:IsEnemy(piece) or struck[piece] then continue end

        struck[piece] = true

        local hit = {Piece = piece, Column = piece.Column, Row = piece.Row}
        match:DamagePiece(piece, RepulsionConfig.Damage, self.Side, true)
        hit.Health = piece.Health

        if piece:IsAlive() and piece.Type ~= "King" then
            -- 50/50 left or right; a blocked side sends it the other way
            local first = match.Random:NextInteger(1, 2)

            for _, index in ipairs({first, 3 - first}) do
                local offset = sides[index]
                local column = piece.Column + offset[1] * RepulsionConfig.Knockback
                local row = piece.Row + offset[2] * RepulsionConfig.Knockback

                hit.KnockColumn, hit.KnockRow = self:TryMove(piece, column, row)
                if hit.KnockColumn then break end
            end
        end

        table.insert(hits, hit)
    end

    -- No pellets: the ball is the client's HonoredFx; tiles still flash and take their hits as it passes
    self:SendBlast({}, hitTiles, hits)

    if isIntoOrb then
        -- Players see the blast once the ball reaches the orb: the impact frame, then the flight
        local distance = math.sqrt((last.Column - king.Column) ^ 2 + (last.Row - king.Row) ^ 2)
        self:Oblivion(RepulsionConfig.ImpactHold + distance / RepulsionConfig.BallSpeed)
    end

    return true
end

function HonoredOneClass:Singularity(targetX, targetY)
    local match = self.Match
    local side = self.Side
    local king = side.King

    local function IsEnemyTile(column, row)
        return self:IsEnemy(match:GetPieceAt(column, row))
    end

    local weapon = ShotgunRules.GetWeapon(SingularityConfig.Weapon, nil, {Range = SingularityConfig.Range, Width = 0})
    local pellets, hitTiles = ShotgunRules.GetFireResult(king.Column, king.Row, targetX, targetY, weapon, "Normal", IsEnemyTile)
    if not pellets then return false end

    -- The middle of the spread, where everything is pulled in: the ring closes there and the orb drops there
    local originX, originY = ShotgunRules.GetKingOrigin(king.Column, king.Row)
    local angle = math.atan2(targetY - originY, targetX - originX)
    local distance = weapon.MaxRange / 2
    local pivotColumn = math.floor(originX + math.cos(angle) * distance) + 1
    local pivotRow = math.floor(originY + math.sin(angle) * distance) + 1

    match:SendAll("HonoredFx", {Kind = "Singularity", Center = {Column = pivotColumn, Row = pivotRow}})

    local targets = {}

    for _, tile in pairs(hitTiles) do
        local piece = match:GetPieceAt(tile.Column, tile.Row)

        if self:IsEnemy(piece) and not table.find(targets, piece) then
            table.insert(targets, piece)
        end
    end

    -- Nearest first, so pieces pulled in a row don't block each other
    table.sort(targets, function(a, b)
        return BoardRules.GetDistance(king.Column, king.Row, a.Column, a.Row) < BoardRules.GetDistance(king.Column, king.Row, b.Column, b.Row)
    end)

    local hits = {}
    local hasKill = false

    for _, piece in ipairs(targets) do
        local hit = {Piece = piece, Column = piece.Column, Row = piece.Row}

        if match:DamagePiece(piece, SingularityConfig.Damage, side, true) then
            hasKill = true
        end

        hit.Health = piece.Health

        if piece:IsAlive() and piece.Type ~= "King" then
            local column = piece.Column + math.sign(king.Column - piece.Column) * SingularityConfig.Pull
            local row = piece.Row + math.sign(king.Row - piece.Row) * SingularityConfig.Pull

            hit.KnockColumn, hit.KnockRow = self:TryMove(piece, column, row)
        end

        table.insert(hits, hit)
    end

    self:SendBlast({}, hitTiles, hits)

    if hasKill and BoardRules.IsOnBoard(pivotColumn, pivotRow) then
        self.Orb = {Column = pivotColumn, Row = pivotRow, Turns = SingularityConfig.OrbTurns}
        match:SendAll("HonoredFx", {Kind = "Orb", Tile = {Column = pivotColumn, Row = pivotRow}})
    end

    return true
end

-- payload.X, payload.Y is the aim; payload.Mode is "Repulsion" or "Singularity" (swapped with Right Click)
function HonoredOneClass:Special(payload)
    if not ArgumentRules.IsFiniteNumber(payload.X) or not ArgumentRules.IsFiniteNumber(payload.Y) then return false end

    if payload.Mode == "Repulsion" then
        return self:Repulsion(payload.X, payload.Y)
    elseif payload.Mode == "Singularity" then
        return self:Singularity(payload.X, payload.Y)
    end

    return false
end

-- Hits every piece in the blast, allies included; the caster's own King is saved by Absolute Barrier
-- delay is how long until the Repulsion ball reaches the orb on players' screens, added to the reveal
function HonoredOneClass:Oblivion(delay)
    local match = self.Match
    local side = self.Side
    local orb = self.Orb

    self.Orb = nil
    match:SendAll("HonoredFx", {Kind = "Oblivion", Center = {Column = orb.Column, Row = orb.Row}, Radius = OblivionConfig.Radius})

    local caught = {}

    for _, piece in pairs(match.Pieces) do
        if BoardRules.GetDistance(orb.Column, orb.Row, piece.Column, piece.Row) <= OblivionConfig.Radius then
            table.insert(caught, piece)
        end
    end

    for _, piece in ipairs(caught) do
        if piece.isImmune then continue end

        local isEnemy = piece.Team ~= side.Team

        match:DamagePiece(piece, OblivionConfig.Damage, isEnemy and side or nil, isEnemy)

        -- Everyone sees the pieces fall once the blast lands on their screen
        task.delay(OblivionConfig.RevealDelay + delay, function()
            match:ShowDamage(piece)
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
