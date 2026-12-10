local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SupplyRoomFloor = require(ReplicatedStorage.Shared.UI.SupplyRoomFloor)

local DIAGONAL = math.sqrt(2)

-- Walking on the supply room's floor: floor points to spots on the room's picture and back, and a way between two
-- points around the props. Floor points are in room units (SupplyRoomFloor)
local SupplyRoomPath = {}

local floor = SupplyRoomFloor

local function IsOpen(column, row)
    local line = floor.ROWS_OPEN[row]
    return line ~= nil and column >= 1 and column <= floor.COLUMNS and string.sub(line, column, column) == "."
end

local function SquareOf(x, y)
    return math.floor((x - floor.LEFT) / floor.GRID) + 1, math.floor(y / floor.GRID) + 1
end

local function CenterOf(column, row)
    return floor.LEFT + (column - 0.5) * floor.GRID, (row - 0.5) * floor.GRID
end

local function Key(column, row)
    return row * 1000 + column
end

-- Art cells on the room's picture
function SupplyRoomPath.ToCells(x, y)
    return floor.U0 + x * floor.U_PER_UNIT, floor.V0 + y * floor.V_PER_UNIT
end

function SupplyRoomPath.FromCells(u, v)
    return (u - floor.U0) / floor.U_PER_UNIT, (v - floor.V0) / floor.V_PER_UNIT
end

function SupplyRoomPath.IsWalkable(x, y)
    return IsOpen(SquareOf(x, y))
end

-- The open square nearest a point, searched ring by ring outward
local function NearestOpen(x, y)
    local column, row = SquareOf(x, y)
    if IsOpen(column, row) then return column, row end

    for radius = 1, math.max(floor.COLUMNS, floor.ROWS) do
        local bestColumn, bestRow, bestDistance = nil, nil, math.huge
        for c = column - radius, column + radius do
            for r = row - radius, row + radius do
                if math.max(math.abs(c - column), math.abs(r - row)) == radius and IsOpen(c, r) then
                    local cx, cy = CenterOf(c, r)
                    local distance = (cx - x) ^ 2 + (cy - y) ^ 2
                    if distance < bestDistance then
                        bestColumn, bestRow, bestDistance = c, r, distance
                    end
                end
            end
        end
        if bestColumn then return bestColumn, bestRow end
    end
end

-- Whether walking straight from a to b stays on open floor (a itself may be just off it)
local function IsClear(ax, ay, bx, by)
    local steps = math.ceil(math.max(math.abs(bx - ax), math.abs(by - ay)) / (floor.GRID / 2))
    for i = 1, steps do
        local t = i / steps
        if not SupplyRoomPath.IsWalkable(ax + (bx - ax) * t, ay + (by - ay) * t) then return false end
    end
    return true
end

-- A* over the grid's squares, eight ways, without cutting past corners
local function FindSquares(startColumn, startRow, goalColumn, goalRow)
    local function Guess(c, r)
        local dc, dr = math.abs(c - goalColumn), math.abs(r - goalRow)
        return math.max(dc, dr) + (DIAGONAL - 1) * math.min(dc, dr)
    end

    local startKey = Key(startColumn, startRow)
    local open = {{startColumn, startRow}}
    local isOpenSet = {[startKey] = true}
    local cost = {[startKey] = 0}
    local cameFrom = {}

    while #open > 0 do
        -- The grid is small, so a scan for the best square is quick enough
        local bestIndex, bestScore = 1, math.huge
        for i, square in ipairs(open) do
            local score = cost[Key(square[1], square[2])] + Guess(square[1], square[2])
            if score < bestScore then
                bestIndex, bestScore = i, score
            end
        end

        local square = table.remove(open, bestIndex)
        local c, r = square[1], square[2]
        isOpenSet[Key(c, r)] = nil

        if c == goalColumn and r == goalRow then
            local squares = {}
            local key = Key(c, r)
            while key do
                table.insert(squares, 1, key)
                key = cameFrom[key]
            end
            return squares
        end

        for dc = -1, 1 do
            for dr = -1, 1 do
                local nc, nr = c + dc, r + dr
                local isStep = dc ~= 0 or dr ~= 0
                local isDiagonal = dc ~= 0 and dr ~= 0
                if isStep and IsOpen(nc, nr) and (not isDiagonal or (IsOpen(nc, r) and IsOpen(c, nr))) then
                    local key = Key(nc, nr)
                    local newCost = cost[Key(c, r)] + (isDiagonal and DIAGONAL or 1)
                    if cost[key] == nil or newCost < cost[key] then
                        cost[key] = newCost
                        cameFrom[key] = Key(c, r)
                        if not isOpenSet[key] then
                            isOpenSet[key] = true
                            table.insert(open, {nc, nr})
                        end
                    end
                end
            end
        end
    end
end

-- Points to walk through from (fromX, fromY) to (toX, toY), or the nearest open floor to it, leaving out the start.
-- Empty when there is nowhere to go
function SupplyRoomPath.Find(fromX, fromY, toX, toY)
    local goalColumn, goalRow = NearestOpen(toX, toY)
    if not goalColumn then return {} end

    local goalX, goalY = toX, toY
    if not SupplyRoomPath.IsWalkable(toX, toY) then
        goalX, goalY = CenterOf(goalColumn, goalRow)
    end
    if IsClear(fromX, fromY, goalX, goalY) then
        return {{goalX, goalY}}
    end

    local startColumn, startRow = NearestOpen(fromX, fromY)
    local squares = FindSquares(startColumn, startRow, goalColumn, goalRow)
    if not squares then return {} end

    local points = {}
    for _, key in ipairs(squares) do
        table.insert(points, {CenterOf(key % 1000, key // 1000)})
    end
    points[#points] = {goalX, goalY}

    -- Straighten the walk: from each point, head for the furthest one in a clear line
    local path = {}
    local x, y = fromX, fromY
    local index = 1
    while index <= #points do
        local furthest = index
        for j = #points, index + 1, -1 do
            if IsClear(x, y, points[j][1], points[j][2]) then
                furthest = j
                break
            end
        end
        table.insert(path, points[furthest])
        x, y = points[furthest][1], points[furthest][2]
        index = furthest + 1
    end
    return path
end

return SupplyRoomPath
