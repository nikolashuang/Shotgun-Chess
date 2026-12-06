local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ExpeditionUI = require(script.Parent.ExpeditionUI)

local ExpeditionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExpeditionRemote")

local TreasureConfig = ExpeditionConfig.Mystery.Treasure

-- Tiles the next dig would uncover light up under the shovel
local DIG_PREVIEW_COLOR = Color3.fromHex("F1D4AC")
local DIG_PREVIEW_TRANSPARENCY = 0.55

local treasurePanel = nil
local treasureGrid = nil
local tileTemplate = nil
local treasureTiles = {}
local previewTiles = {}
-- The node being dug, sent with every dig
local treasureNode = nil
local isDigging = false

-- Treasure Hunt: dig the board a patch at a time to find the buried chest
local TreasureHunt = {}

local function SetSprite(tile, name)
    local size = ExpeditionArt.TREASURE_SPRITE_SIZE
    tile.Sprite.ImageRectOffset = Vector2.new(ExpeditionArt.TREASURE_SPRITES[name] * size, 0)
    tile.Sprite.Visible = true
end

-- Each dig leaves a crater over its whole area, centered on the dug tile; the board clips it at the edges
local function MarkDug(column, row)
    local size = TreasureConfig.SIZE
    local span = TreasureConfig.DIG_SIZE

    local crater = Instance.new("ImageLabel")
    crater.Name = "Crater"
    crater.Image = ExpeditionArt.TREASURE_CRATER
    crater.ResampleMode = Enum.ResamplerMode.Pixelated
    crater.BackgroundTransparency = 1
    crater.AnchorPoint = Vector2.new(0.5, 0.5)
    crater.Position = UDim2.fromScale((column - 0.5) / size, (size - row + 0.5) / size)
    crater.Size = UDim2.fromScale(span / size, span / size)
    crater.ZIndex = tileTemplate.ZIndex - 1
    crater.Interactable = false
    crater.Parent = treasureGrid
end

local function SetDigPreview(column, row)
    for _, tile in ipairs(previewTiles) do
        tile.BackgroundTransparency = 1
    end
    previewTiles = {}

    if not column then return end

    for _, position in ipairs(ExpeditionRules.GetDigTiles(column, row)) do
        local tile = treasureTiles[position[1] .. "," .. position[2]]
        tile.BackgroundTransparency = DIG_PREVIEW_TRANSPARENCY
        table.insert(previewTiles, tile)
    end
end

local function SetDigsLeft(digsLeft)
    treasurePanel.Digs.Text = digsLeft == 1 and "1 dig left" or (digsLeft .. " digs left")
end

-- Row 1 is drawn at the bottom, like the battle board
function TreasureHunt.Show(run, nodeId, digs)
    treasureNode = nodeId
    ExpeditionUI.ClearChildren(treasureGrid)
    treasureTiles = {}
    previewTiles = {}

    local size = TreasureConfig.SIZE

    local ground = Instance.new("ImageLabel")
    ground.Name = "Ground"
    ground.Image = ExpeditionArt.TREASURE_BOARDS[run.Regions[run.Act]]
    ground.ResampleMode = Enum.ResamplerMode.Pixelated
    ground.BackgroundTransparency = 1
    ground.Size = UDim2.fromScale(1, 1)
    -- Grid lines are drawn on the art, so a smaller board crops whole tiles off the top and right
    local tilePixels = ExpeditionArt.TREASURE_BOARD_TILE_PIXELS
    ground.ImageRectOffset = Vector2.new(0, (ExpeditionArt.TREASURE_BOARD_TILES - size) * tilePixels)
    ground.ImageRectSize = Vector2.one * size * tilePixels
    ground.ZIndex = tileTemplate.ZIndex - 2
    ground.Parent = treasureGrid
    treasureGrid.ClipsDescendants = true

    for column = 1, size do
        for row = 1, size do
            local tile = tileTemplate:Clone()
            tile.Name = column .. "," .. row
            tile.Position = UDim2.fromScale((column - 1) / size, (size - row) / size)
            tile.Size = UDim2.fromScale(1 / size, 1 / size)
            tile.BackgroundColor3 = DIG_PREVIEW_COLOR
            tile.BackgroundTransparency = 1
            tile.BorderSizePixel = 0
            tile.Visible = true

            local sprite = Instance.new("ImageLabel")
            sprite.Name = "Sprite"
            sprite.Image = ExpeditionArt.TREASURE_SPRITE_SHEET
            sprite.ImageRectSize = Vector2.one * ExpeditionArt.TREASURE_SPRITE_SIZE
            sprite.ResampleMode = Enum.ResamplerMode.Pixelated
            sprite.BackgroundTransparency = 1
            sprite.Size = UDim2.fromScale(1, 1)
            sprite.ZIndex = tile.ZIndex
            sprite.Interactable = false
            sprite.Visible = false
            sprite.Parent = tile
            tile.Parent = treasureGrid

            tile.Activated:Connect(function()
                if isDigging or treasurePanel.CloseButton.Visible then return end

                isDigging = true
                ExpeditionRemote:FireServer("Dig", treasureNode, column, row)
            end)

            treasureTiles[tile.Name] = tile
        end
    end

    for _, dug in ipairs(digs) do
        MarkDug(dug[1], dug[2])
    end

    SetDigsLeft(TreasureConfig.DIGS - #digs)
    treasurePanel.Message.Text = string.format("Pick a tile to dig. Each dig uncovers a %dx%d area.", TreasureConfig.DIG_SIZE, TreasureConfig.DIG_SIZE)
    treasurePanel.CloseButton.Visible = false
    treasurePanel.Visible = true
    isDigging = false
end

function TreasureHunt.ShowDig(result)
    isDigging = false
    MarkDug(result.Column, result.Row)
    SetDigsLeft(result.DigsLeft)

    if not result.Done then
        treasurePanel.Message.Text = "Nothing here. Keep digging."
        return
    end

    SetDigPreview(nil)
    SetSprite(treasureTiles[result.TreasureColumn .. "," .. result.TreasureRow], "Chest")
end

-- The hunt's outcome replaces the dig instructions, and the board can be closed
function TreasureHunt.ShowResult(summary, lines)
    local title = summary.Found and "Treasure found!" or "No luck. A few coins for your trouble."
    treasurePanel.Message.Text = title .. "\n" .. table.concat(lines, "\n")
    treasurePanel.CloseButton.Visible = true
end

function TreasureHunt.Hide()
    treasurePanel.Visible = false
end

-- A shovel follows the mouse over the dig board in place of the system cursor
local function InitShovelCursor(screen)
    local shovel = Instance.new("ImageLabel")
    shovel.Name = "ShovelCursor"
    shovel.Image = ExpeditionArt.SHOVEL_CURSOR
    shovel.ResampleMode = Enum.ResamplerMode.Pixelated
    shovel.BackgroundTransparency = 1
    shovel.Size = UDim2.fromOffset(ExpeditionArt.SHOVEL_SIZE, ExpeditionArt.SHOVEL_SIZE)
    shovel.AnchorPoint = ExpeditionArt.SHOVEL_TIP
    shovel.ZIndex = 100
    shovel.Interactable = false
    shovel.Visible = false
    shovel.Parent = screen

    local hoveredDig = nil

    RunService.RenderStepped:Connect(function()
        -- The shovel is placed from the screen's own corner, while AbsolutePosition is measured below the top bar
        local inset = screen.IgnoreGuiInset and Vector2.zero or GuiService:GetGuiInset()
        local mouse = UserInputService:GetMouseLocation() - inset
        local corner = treasureGrid.AbsolutePosition - screen.AbsolutePosition
        local gridSize = treasureGrid.AbsoluteSize

        local isOver = screen.Enabled and treasurePanel.Visible
            and mouse.X >= corner.X and mouse.X <= corner.X + gridSize.X
            and mouse.Y >= corner.Y and mouse.Y <= corner.Y + gridSize.Y

        if isOver ~= shovel.Visible then
            shovel.Visible = isOver
            UserInputService.MouseIconEnabled = not isOver
        end

        local column, row = nil, nil

        if isOver then
            shovel.Position = UDim2.fromOffset(mouse.X, mouse.Y)

            if not isDigging and not treasurePanel.CloseButton.Visible then
                local size = TreasureConfig.SIZE
                local scale = (mouse - corner) / gridSize
                column = math.clamp(math.floor(scale.X * size) + 1, 1, size)
                row = math.clamp(size - math.floor(scale.Y * size), 1, size)
            end
        end

        local hovered = column and (column .. "," .. row)
        if hovered ~= hoveredDig then
            hoveredDig = hovered
            SetDigPreview(column, row)
        end
    end)
end

function TreasureHunt.Init(root)
    treasurePanel = root:WaitForChild("TreasurePanel")
    treasureGrid = treasurePanel:WaitForChild("Grid")
    tileTemplate = treasurePanel:WaitForChild("TileTemplate")

    treasurePanel:WaitForChild("CloseButton").Activated:Connect(function()
        treasurePanel.Visible = false
    end)
    ExpeditionUI.AddHover(treasurePanel.CloseButton)

    InitShovelCursor(root.Parent)
end

return TreasureHunt
