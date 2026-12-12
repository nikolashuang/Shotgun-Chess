local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)

local DisgracedConfig = ClassConfig.Classes.DisgracedOne

-- Long enough to reach the edge of any board; lines stop there
local LINE_RANGE = 99

-- The Disgraced One's hit areas, shared so the client's previews match what the server hits
local DisgracedRules = {}

-- Intimidate: an enemy this close to the King can't move
function DisgracedRules.IsIntimidated(kingColumn, kingRow, column, row)
    return BoardRules.GetDistance(kingColumn, kingRow, column, row) <= DisgracedConfig.Intimidate.Radius
end

-- The aim snapped to the 8 chess directions, as a column and row step
local function GetStep(kingColumn, kingRow, targetX, targetY)
    local originX, originY = ShotgunRules.GetKingOrigin(kingColumn, kingRow)
    local index = math.round(math.atan2(targetY - originY, targetX - originX) / (math.pi / 4))
    local angle = index * math.pi / 4

    return math.round(math.cos(angle)), math.round(math.sin(angle))
end

local function CountSteps(column, row, stepColumn, stepRow)
    local count = 0

    while BoardRules.IsOnBoard(column + stepColumn * (count + 1), row + stepRow * (count + 1)) do
        count += 1
    end

    return count
end

-- Every tile in front of the King within the cut's width, out to the board's edge
-- An even width can't be centered on a tile, so the extra column goes to the side with more board
-- width defaults to the Global Slash's; the Honored One's Repulsion uses the same shape
-- Returns the tiles (each with its Distance down the cut), the step it flies along and the side it leans to (1 or -1)
function DisgracedRules.GetGlobalSlash(kingColumn, kingRow, targetX, targetY, width)
    local stepColumn, stepRow = GetStep(kingColumn, kingRow, targetX, targetY)
    local length = math.sqrt(stepColumn * stepColumn + stepRow * stepRow)
    local left = CountSteps(kingColumn, kingRow, -stepRow, stepColumn)
    local right = CountSteps(kingColumn, kingRow, stepRow, -stepColumn)
    local side = left >= right and 1 or -1
    local cutWidth = width or DisgracedConfig.GlobalSlash.Width
    local lean = cutWidth % 2 == 0 and side * 0.5 or 0

    local tiles = {}

    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            local deltaColumn, deltaRow = column - kingColumn, row - kingRow
            local forward = (deltaColumn * stepColumn + deltaRow * stepRow) / length
            local across = (deltaRow * stepColumn - deltaColumn * stepRow) / length

            if forward > 0.01 and math.abs(across - lean) < cutWidth / 2 then
                table.insert(tiles, {Column = column, Row = row, Distance = forward})
            end
        end
    end

    return tiles, stepColumn, stepRow, side
end

-- A straight line that stops at the first enemy and blows up there
-- Returns the line's tiles, the enemy's tile and the blast's tiles; the last two are nil when nothing is in the way
function DisgracedRules.GetFlameArrow(kingColumn, kingRow, targetX, targetY, isEnemyTile)
    local _, line = ShotgunRules.GetPreciseShot(kingColumn, kingRow, targetX, targetY, LINE_RANGE)
    if not line then return {} end

    local flown = {}

    for _, tile in ipairs(line) do
        table.insert(flown, tile)

        if isEnemyTile(tile.Column, tile.Row) then
            local radius = DisgracedConfig.FlameArrow.Radius
            local blast = {}

            for column = tile.Column - radius, tile.Column + radius do
                for row = tile.Row - radius, tile.Row + radius do
                    if BoardRules.IsOnBoard(column, row) then
                        table.insert(blast, {Column = column, Row = row})
                    end
                end
            end

            return flown, tile, blast
        end
    end

    return flown
end

-- The middle tile of the free 3x3 closest to a tile, or nil with no room; isFree(column, row) is true for tiles it can stand on
function DisgracedRules.GetNearestAltarTile(wantedColumn, wantedRow, isFree)
    local footprint = PieceConfig.FOOTPRINT.Altar
    local bestColumn, bestRow, bestDistance = nil, nil, math.huge

    local function HasRoom(column, row)
        for tileColumn = column - footprint, column + footprint do
            for tileRow = row - footprint, row + footprint do
                if not isFree(tileColumn, tileRow) then return false end
            end
        end

        return true
    end

    for column = 1 + footprint, BoardConfig.SIZE - footprint do
        for row = 1 + footprint, BoardConfig.SIZE - footprint do
            local distance = (column - wantedColumn) ^ 2 + (row - wantedRow) ^ 2

            if distance < bestDistance and HasRoom(column, row) then
                bestColumn, bestRow, bestDistance = column, row, distance
            end
        end
    end

    return bestColumn, bestRow
end

-- Where the Altar of Carnage goes: as close as it fits to right behind the King
-- forward is the way the King's team faces (1 or -1)
function DisgracedRules.GetAltarTile(kingColumn, kingRow, forward, isFree)
    return DisgracedRules.GetNearestAltarTile(kingColumn, kingRow - forward * (PieceConfig.FOOTPRINT.Altar + 1), isFree)
end

return DisgracedRules
