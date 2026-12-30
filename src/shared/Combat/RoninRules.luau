local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)

local RoninConfig = ClassConfig.Classes.Ronin

-- The Ronin's aims, damage and wind, shared so the client's previews match what the server does
local RoninRules = {}

-- Wanderer's Path on a hit, to a tenth of a point
function RoninRules.ScaleDamage(damage, isWandering)
    if not isWandering then return damage end

    return math.round(damage * (1 + RoninConfig.WanderersPath.DamageShare) * 10) / 10
end

-- The Special he casts right now, worked out from the Steel Thrusts he has landed since the last Tempered Wind
function RoninRules.GetSpecialMode(thrusts)
    return thrusts >= RoninConfig.TemperedWind.Thrusts and "TemperedWind" or "SteelThrust"
end

-- Wanderer's Path's shield, to a tenth of a point
function RoninRules.GetShield(maxHealth)
    return math.round(maxHealth * RoninConfig.WanderersPath.ShieldShare * 10) / 10
end

-- Tempered Wind: down one of the 8 directions to the first enemy, unless something else is in the way
-- He lands on the tile behind it, or as close in front as he can when that's taken
-- canLand(column, row) is true for tiles the King can end on
-- Returns the tiles on the way, then the enemy's tile and his landing tile, both nil with no enemy to lock onto
function RoninRules.GetTemperedWind(kingColumn, kingRow, targetX, targetY, isEnemyTile, isOccupied, canLand)
    local _, line = ShotgunRules.GetPreciseShot(kingColumn, kingRow, targetX, targetY, RoninConfig.TemperedWind.Range)
    if not line then return {} end

    local path = {}

    for index, tile in ipairs(line) do
        if isEnemyTile(tile.Column, tile.Row) then
            table.insert(path, tile)

            local behind = {Column = tile.Column + line[1].Column - kingColumn, Row = tile.Row + line[1].Row - kingRow}
            if canLand(behind.Column, behind.Row) then return path, tile, behind end

            for step = index - 1, 1, -1 do
                if canLand(line[step].Column, line[step].Row) then return path, tile, line[step] end
            end

            return path, tile, {Column = kingColumn, Row = kingRow}
        end

        if isOccupied(tile.Column, tile.Row) then break end

        table.insert(path, tile)
    end

    return path
end

-- Steel Thrust: the first enemy down one of the 8 directions; allies don't stop it
-- Returns the tiles up to it and its tile, nil with no enemy in reach
function RoninRules.GetSteelThrust(kingColumn, kingRow, targetX, targetY, isEnemyTile)
    local _, line = ShotgunRules.GetPreciseShot(kingColumn, kingRow, targetX, targetY, RoninConfig.SteelThrust.Range)
    local path = {}

    for _, tile in ipairs(line or {}) do
        table.insert(path, tile)
        if isEnemyTile(tile.Column, tile.Row) then return path, tile end
    end

    return path
end

-- Wind Weaver: the tornado's tiles, 3 wide and Range long, down one of the 8 directions
-- A diagonal's sides are the tiles beside its middle line, so it covers as many tiles as a straight one
-- Returns the tiles, each with its Step down the line and the way it pushes, then the step the tornado flies along
function RoninRules.GetWindWeaver(kingColumn, kingRow, targetX, targetY)
    local originX, originY = ShotgunRules.GetKingOrigin(kingColumn, kingRow)
    local angle = math.round(math.atan2(targetY - originY, targetX - originX) / (math.pi / 4)) * math.pi / 4
    local stepColumn, stepRow = math.round(math.cos(angle)), math.round(math.sin(angle))
    local isDiagonal = stepColumn ~= 0 and stepRow ~= 0
    local tiles = {}

    local function AddTile(column, row, step, pushColumn, pushRow)
        if not BoardRules.IsOnBoard(column, row) then return end

        table.insert(tiles, {Column = column, Row = row, Step = step, PushColumn = pushColumn, PushRow = pushRow})
    end

    for step = 1, RoninConfig.WindWeaver.Range do
        local middleColumn, middleRow = kingColumn + stepColumn * step, kingRow + stepRow * step
        AddTile(middleColumn, middleRow, step, stepColumn, stepRow)

        if isDiagonal then
            AddTile(middleColumn - stepColumn, middleRow, step, -stepColumn, stepRow)
            AddTile(middleColumn, middleRow - stepRow, step, stepColumn, -stepRow)
        else
            AddTile(middleColumn - stepRow, middleRow + stepColumn, step, -stepRow, stepColumn)
            AddTile(middleColumn + stepRow, middleRow - stepColumn, step, stepRow, -stepColumn)
        end
    end

    return tiles, stepColumn, stepRow
end

-- Where the tornado leaves each unit on its tiles. units is a list of {Unit, Column, Row}
-- Each is pushed a tile at a time and stops at anything in the way, the farthest first so they make room for the others
-- Returns {Unit, Column, Row} for the ones that move
function RoninRules.GetWindMoves(tiles, units, isOccupied)
    local caught = {}
    local moves = {}
    -- Tiles this wind has already cleared or filled
    local changed = {}

    local function GetKey(column, row)
        return column * 100 + row
    end

    for _, tile in ipairs(tiles) do
        for _, entry in ipairs(units) do
            if entry.Column == tile.Column and entry.Row == tile.Row then
                table.insert(caught, {Entry = entry, Tile = tile})
            end
        end
    end

    table.sort(caught, function(a, b)
        if a.Tile.Step ~= b.Tile.Step then return a.Tile.Step > b.Tile.Step end

        return GetKey(a.Tile.Column, a.Tile.Row) < GetKey(b.Tile.Column, b.Tile.Row)
    end)

    for _, target in ipairs(caught) do
        local column, row = target.Entry.Column, target.Entry.Row

        for _ = 1, RoninConfig.WindWeaver.Tiles do
            local nextColumn, nextRow = column + target.Tile.PushColumn, row + target.Tile.PushRow
            if not BoardRules.IsOnBoard(nextColumn, nextRow) then break end

            local isTaken = changed[GetKey(nextColumn, nextRow)]
            if isTaken == nil then
                isTaken = isOccupied(nextColumn, nextRow)
            end
            if isTaken then break end

            changed[GetKey(column, row)] = false
            changed[GetKey(nextColumn, nextRow)] = true
            column, row = nextColumn, nextRow
        end

        if column ~= target.Entry.Column or row ~= target.Entry.Row then
            table.insert(moves, {Unit = target.Entry.Unit, Column = column, Row = row})
        end
    end

    return moves
end

return RoninRules
