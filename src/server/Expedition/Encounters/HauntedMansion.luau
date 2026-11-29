local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)

local Config = ExpeditionConfig.Exclusives.HauntedMansion

local UNDEAD = {G = "Ghost", Z = "Zombie"}
local CHESTS = {["$"] = "Gold", A = "Artifact"}

-- Gravehollow Regional Encounter: a dark maze of walls with Ghosts (drift through walls) and Zombies (shamble every
-- other turn). Chests along the way hold Gold or an Artifact, paid out if the King makes it to the exit
-- Co-op: the maze is stretched over the bigger board (wider halls, same layout), every King lights his own
-- surroundings, chests go to everyone, and the first King to reach the exit leads the party out
local HauntedMansion = {}
HauntedMansion.__index = HauntedMansion

local function GetKey(column, row)
    return column * 100 + row
end

-- The layout cell a board tile falls in, counted from 1 like the board
local function ToCell(tile)
    return math.ceil(tile * BoardConfig.DEFAULT_SIZE / BoardConfig.SIZE)
end

-- The board tile at the far corner of a layout cell
local function ToTile(cell)
    return math.floor(cell * BoardConfig.SIZE / BoardConfig.DEFAULT_SIZE)
end

-- Calls back with every tile of the board, the symbol of the layout cell it falls in, and whether it's the cell's
-- first tile (the one that gets its Ghost, Zombie or chest); the first string of the layout is the top row
local function ForEachTile(callback)
    for row = 1, BoardConfig.SIZE do
        local cellRow = ToCell(row)
        local line = Config.LAYOUT[BoardConfig.DEFAULT_SIZE - cellRow + 1]
        local isFirstRow = row == 1 or ToCell(row - 1) ~= cellRow

        for column = 1, BoardConfig.SIZE do
            local cellColumn = ToCell(column)
            local isFirst = isFirstRow and (column == 1 or ToCell(column - 1) ~= cellColumn)

            callback(column, row, line:sub(cellColumn, cellColumn), isFirst)
        end
    end
end

local function GetExits()
    local exits = {}

    for _, exit in ipairs(Config.EXITS) do
        table.insert(exits, {ToTile(exit[1]), ToTile(exit[2])})
    end

    return exits
end

function HauntedMansion.GetEnemies()
    local enemies = {}

    ForEachTile(function(column, row, symbol, isFirst)
        local pieceType = UNDEAD[symbol]
        if not pieceType or not isFirst then return end

        table.insert(enemies, {
            Type = pieceType,
            Column = column,
            Row = row,
            MaxHealth = PieceConfig.Health[pieceType],
            DamageBonus = 0,
        })
    end)

    return enemies
end

function HauntedMansion.new(_, kings)
    local self = setmetatable({}, HauntedMansion)

    self.Walls = {}
    -- Tile key -> "Gold" or "Artifact", until a King picks it up
    self.Chests = {}
    -- What the Kings have picked up, paid out on reaching the exit
    self.Collected = {}
    self.Exits = GetExits()
    self.Match = nil

    local units = {}

    ForEachTile(function(column, row, symbol, isFirst)
        if symbol == "#" then
            self.Walls[GetKey(column, row)] = true
        elseif CHESTS[symbol] and isFirst then
            self.Chests[GetKey(column, row)] = CHESTS[symbol]
        elseif UNDEAD[symbol] and isFirst then
            units[GetKey(column, row)] = true
        end
    end)

    -- The Kings start at the entrance: the open tiles nearest KING_TILE
    local start = Config.KING_TILE
    local open = {}

    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            local key = GetKey(column, row)

            if not self.Walls[key] and not units[key] and not self.Chests[key] then
                table.insert(open, {column, row, BoardRules.GetDistance(start[1], start[2], column, row)})
            end
        end
    end

    table.sort(open, function(a, b)
        if a[3] ~= b[3] then return a[3] < b[3] end
        if a[2] ~= b[2] then return a[2] < b[2] end

        return a[1] < b[1]
    end)

    self.KingTiles = {}

    for index = 1, kings or 1 do
        table.insert(self.KingTiles, {open[index][1], open[index][2]})
    end

    return self
end

-- A diagonal step can't squeeze between two walls touching at the corner
function HauntedMansion:CanKingEnter(match, column, row, side)
    local king = side and side.King or match.King
    local columnStep = column - king.Column
    local rowStep = row - king.Row

    if columnStep ~= 0 and rowStep ~= 0 then
        local isSideWall = self.Walls[GetKey(king.Column + columnStep, king.Row)]
        local isOtherWall = self.Walls[GetKey(king.Column, king.Row + rowStep)]

        if isSideWall and isOtherWall then return false end
    end

    return true
end

function HauntedMansion:Setup(match)
    self.Match = match
end

function HauntedMansion:OnKingMoved(match, side)
    local king = side and side.King or match.King
    local key = GetKey(king.Column, king.Row)
    local chest = self.Chests[key]
    if not chest then return end

    self.Chests[key] = nil
    table.insert(self.Collected, chest)
    match:SendTerrain()
end

-- Zombies only act every other turn
function HauntedMansion:OnEnemyTurn(match)
    for _, piece in pairs(match.Pieces) do
        if piece.Type == "Zombie" and match.Turn % 2 == 0 then
            piece.isResting = true
        end
    end
end

function HauntedMansion:CheckResult(match)
    for _, side in ipairs(match:GetStandingSides()) do
        local king = side.King

        for _, exit in ipairs(self.Exits) do
            if king.Column == exit[1] and king.Row == exit[2] then return "Victory" end
        end
    end

    return nil
end

function HauntedMansion:GetTerrain()
    local tiles = {}

    for key in pairs(self.Walls) do
        table.insert(tiles, {key // 100, key % 100, "Wall"})
    end

    for key, chest in pairs(self.Chests) do
        table.insert(tiles, {key // 100, key % 100, chest})
    end

    for _, exit in ipairs(self.Exits) do
        table.insert(tiles, {exit[1], exit[2], "Goal"})
    end

    return {
        Tiles = tiles,
        LightRange = Config.LIGHT_RANGE,
        NoCornerCutting = true,
    }
end

return HauntedMansion
