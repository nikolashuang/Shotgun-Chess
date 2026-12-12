local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local DisgracedRules = require(ReplicatedStorage.Shared.Combat.DisgracedRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)

local RepulsionConfig = ClassConfig.Classes.HonoredOne.Repulsion
local MaxConfig = ClassConfig.Classes.HonoredOne.MaxSingularity

-- The Honored One's hit areas, shared so the client's previews match what the server hits
local HonoredRules = {}

-- Repulsion: a band Width tiles wide from the King to the board's edge, snapped to the 8 chess directions
-- (the Global Slash's shape). Running into a Singularity orb stops it there: nothing farther down the band is hit
-- orbColumn, orbRow are optional. Returns the tiles (each with its Distance down the band), the step it flies along,
-- the tile the ball ends on, and whether that's the orb
function HonoredRules.GetRepulsion(kingColumn, kingRow, targetX, targetY, orbColumn, orbRow)
    local tiles, stepColumn, stepRow = DisgracedRules.GetGlobalSlash(kingColumn, kingRow, targetX, targetY, RepulsionConfig.Width)

    for _, tile in ipairs(tiles) do
        if tile.Column == orbColumn and tile.Row == orbRow then
            local kept = {}

            for _, other in ipairs(tiles) do
                if other.Distance <= tile.Distance + 0.01 then
                    table.insert(kept, other)
                end
            end

            return kept, stepColumn, stepRow, {Column = orbColumn, Row = orbRow}, true
        end
    end

    -- Down the middle until the next step leaves the board
    local endColumn, endRow = kingColumn, kingRow

    while BoardRules.IsOnBoard(endColumn + stepColumn, endRow + stepRow) do
        endColumn += stepColumn
        endRow += stepRow
    end

    return tiles, stepColumn, stepRow, {Column = endColumn, Row = endRow}, false
end

-- Max Singularity: every tile around the King out to Radius (the 5x5). The lap starts and ends Radius tiles out in the
-- aimed direction, snapped to the 8 chess directions
-- Returns the tiles, the tile the lap ends on (may be off the board) and the angle it starts at
function HonoredRules.GetMaxSingularity(kingColumn, kingRow, targetX, targetY)
    local originX, originY = ShotgunRules.GetKingOrigin(kingColumn, kingRow)
    local angle = math.round(math.atan2(targetY - originY, targetX - originX) / (math.pi / 4)) * math.pi / 4
    local radius = MaxConfig.Radius
    local tiles = {}

    for column = kingColumn - radius, kingColumn + radius do
        for row = kingRow - radius, kingRow + radius do
            if (column ~= kingColumn or row ~= kingRow) and BoardRules.IsOnBoard(column, row) then
                table.insert(tiles, {Column = column, Row = row})
            end
        end
    end

    local endTile = {Column = kingColumn + math.round(math.cos(angle)) * radius, Row = kingRow + math.round(math.sin(angle)) * radius}

    return tiles, endTile, angle
end

return HonoredRules
