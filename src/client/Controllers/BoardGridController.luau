local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)

-- The board's own colors, built in Studio
local CLASSIC_LIGHT = Color3.fromHex("D49A77")
local CLASSIC_DARK = Color3.fromHex("9C574B")

-- Lays out the board's tiles for the match's size: the 10x10 board built in Studio, or a bigger one for a co-op
-- Expedition. New tiles are copies of the Studio A1 tile
local BoardGridController = {}

local board = nil
local template = nil
local onTileAdded = nil

-- tileAdded is called for every new tile, so it can be bound like the Studio ones
function BoardGridController.Init(boardFrame, tileAdded)
    board = boardFrame
    onTileAdded = tileAdded

    template = board:WaitForChild("A1"):Clone()
    template:SetAttribute("BaseColor", nil)

    for _, child in ipairs(template:GetChildren()) do
        if child.Name == "SkinImage" or child.Name == "SkinAccent" or child.Name == "SkinGlow" then
            child:Destroy()
        end
    end
end

-- Returns true when the tiles were rebuilt (the caller repaints and redraws what sits on them)
function BoardGridController.SetSize(size)
    local isBuilt = board:FindFirstChild(BoardRules.GetTileName(size, size)) ~= nil
        and board:FindFirstChild(BoardRules.GetTileName(size + 1, 1)) == nil

    BoardConfig.SIZE = size
    if isBuilt then return false end

    for _, child in ipairs(board:GetChildren()) do
        if child:GetAttribute("Column") then
            child:Destroy()
        end
    end

    for column = 1, size do
        for row = 1, size do
            local tile = template:Clone()
            tile.Name = BoardRules.GetTileName(column, row)
            tile.Size = UDim2.fromScale(1 / size, 1 / size)
            tile.Position = UDim2.fromScale((column - 1) / size, (size - row) / size)
            -- A1 is dark, like a real chessboard
            tile.BackgroundColor3 = (column + row) % 2 == 0 and CLASSIC_DARK or CLASSIC_LIGHT
            tile:SetAttribute("Column", column)
            tile:SetAttribute("Row", row)
            tile.Parent = board

            onTileAdded(tile)
        end
    end

    return true
end

return BoardGridController
