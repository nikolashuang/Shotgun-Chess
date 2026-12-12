local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HonoredSingularityConfig = require(ReplicatedStorage.Shared.Sprites.HonoredSingularityConfig)
local SpeedController = require(script.Parent.Parent.Controllers.SpeedController)

-- Grid: the Disgraced One's cuts slice the piece into GRID x GRID blocks that slide apart along the cuts, then drop
local GRID = 3
local GRID_SPLIT = 0.06
local GRID_SPLIT_TIME = 0.1
local GRID_HOLD = 0.18
local GRID_FALL = 0.35
local GRID_FALL_TIME = 0.45
-- Warp: sucked into the blue, spinning and shrinking on the way
local WARP_TIME = 0.45
local WARP_SPIN = 540
local WARP_COLOR = Color3.fromHex("7FD8FF")
-- Blown: flung down Repulsion's blast, tumbling as it goes
local BLOWN_TIME = 0.5
local BLOWN_SPIN = 420
-- Vaporize: Oblivion flashes the piece white-purple, it burns away from the top down, leaving a puff of smoke
local VAPOR_COLOR = Color3.fromHex("E6D2FF")
local VAPOR_FLASH = 0.08
local VAPOR_TIME = 0.3

-- How pieces die when a dev class (Honored One, Disgraced One) kills them; PieceRigClass:Die plays these in
-- place of the Death animation. Each one destroys the rig when it's done
local PieceDeaths = {}

local function Tween(instance, duration, goals, style, direction)
    local tween = TweenService:Create(instance, TweenInfo.new(SpeedController.Scale(duration), style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goals)
    tween:Play()
    return tween
end

-- Where a tile is from the rig, in the rig's own scale (one tile); rows count up the board
local function GetOffset(rig, tile)
    if not tile or not rig.Column then return 0, 0 end

    return tile.Column - rig.Column, -(tile.Row - rig.Row)
end

local function Grid(rig, image, finish)
    local size, position, anchor = image.Size, image.Position, image.AnchorPoint
    local left = position.X.Scale - anchor.X * size.X.Scale
    local top = position.Y.Scale - anchor.Y * size.Y.Scale
    local cellWidth, cellHeight = size.X.Scale / GRID, size.Y.Scale / GRID
    local rectSize = image.ImageRectSize / GRID
    local middle = (GRID - 1) / 2

    for column = 0, GRID - 1 do
        for row = 0, GRID - 1 do
            local cell = Instance.new("ImageLabel")
            cell.Name = "Cut"
            cell.BackgroundTransparency = 1
            cell.Image = image.Image
            cell.ImageColor3 = image.ImageColor3
            cell.ResampleMode = Enum.ResamplerMode.Pixelated
            cell.ImageRectOffset = image.ImageRectOffset + Vector2.new(image.ImageRectSize.X * column / GRID, image.ImageRectSize.Y * row / GRID)
            cell.ImageRectSize = rectSize
            cell.AnchorPoint = Vector2.new(0.5, 0.5)
            cell.Size = UDim2.fromScale(cellWidth, cellHeight)
            cell.ZIndex = image.ZIndex
            cell.Interactable = false

            local x = left + cellWidth * (column + 0.5)
            local y = top + cellHeight * (row + 0.5)
            cell.Position = UDim2.fromScale(x, y)
            cell.Parent = image.Parent

            -- Slide apart along the cuts, hold a beat so the grid reads, then each block drops away
            local splitX = x + (column - middle) * GRID_SPLIT
            local splitY = y + (row - middle) * GRID_SPLIT
            Tween(cell, GRID_SPLIT_TIME, {Position = UDim2.fromScale(splitX, splitY)})

            task.delay(SpeedController.Scale(GRID_SPLIT_TIME + GRID_HOLD + math.random() * 0.1), function()
                if not cell.Parent then return end

                Tween(cell, GRID_FALL_TIME, {
                    Position = UDim2.fromScale(splitX + (column - middle) * 0.08, splitY + GRID_FALL),
                    Rotation = math.random(-35, 35),
                    ImageTransparency = 1,
                }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            end)
        end
    end

    image.Visible = false
    task.delay(SpeedController.Scale(GRID_SPLIT_TIME + GRID_HOLD + 0.1 + GRID_FALL_TIME), finish)
end

local function Warp(rig, image, finish, to)
    local x, y = GetOffset(rig, to)

    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Position = UDim2.fromScale(0.5, 0.5)
    Tween(image, WARP_TIME, {
        Position = UDim2.fromScale(0.5 + x, 0.5 + y),
        Size = UDim2.fromScale(0, 0),
        Rotation = WARP_SPIN,
        ImageColor3 = WARP_COLOR,
    }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Connect(finish)
end

local function Blown(rig, image, finish, to)
    local x, y = GetOffset(rig, to)
    local spin = (x + y >= 0) and BLOWN_SPIN or -BLOWN_SPIN

    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Position = UDim2.fromScale(0.5, 0.5)
    Tween(image, BLOWN_TIME, {
        Position = UDim2.fromScale(0.5 + x, 0.5 + y),
        Rotation = spin,
        ImageTransparency = 1,
    }).Completed:Connect(finish)
end

-- The smoke left on the tile, stepped through its frames once
local function PlaySmoke(parent)
    local effect = HonoredSingularityConfig.Effects.VaporSmoke
    local rect = effect.Rects[1]
    local tilePixels = HonoredSingularityConfig.TILE_PIXELS

    local smoke = Instance.new("ImageLabel")
    smoke.Name = "VaporSmoke"
    smoke.BackgroundTransparency = 1
    smoke.Image = HonoredSingularityConfig.ASSET_ID
    smoke.ResampleMode = Enum.ResamplerMode.Pixelated
    smoke.AnchorPoint = Vector2.new(0.5, 1)
    smoke.Position = UDim2.fromScale(0.5, 0.95)
    smoke.Size = UDim2.fromScale(rect[3] / tilePixels, rect[4] / tilePixels)
    smoke.ZIndex = 4
    smoke.Interactable = false
    smoke.Parent = parent

    task.spawn(function()
        for _, frame in ipairs(effect.Rects) do
            if not smoke.Parent then return end

            smoke.ImageRectOffset = Vector2.new(frame[1], frame[2])
            smoke.ImageRectSize = Vector2.new(frame[3], frame[4])
            task.wait(SpeedController.Scale(effect.FrameTime))
        end

        smoke:Destroy()
    end)
end

local function Vaporize(rig, image, finish)
    local size = image.Size

    Tween(image, VAPOR_FLASH, {ImageColor3 = VAPOR_COLOR})
    task.delay(SpeedController.Scale(VAPOR_FLASH), function()
        if not image.Parent then return end

        -- Burns away from the top down, standing on its feet (the sprite is anchored at its base)
        Tween(image, VAPOR_TIME, {Size = UDim2.new(size.X.Scale * 1.15, 0, 0, 0), ImageTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    end)

    -- The smoke outlives the rig, so it sits on the rig's parent (the piece layer) where the piece stood
    local holder = Instance.new("Frame")
    holder.Name = "VaporSmokeTile"
    holder.BackgroundTransparency = 1
    holder.AnchorPoint = rig.Rig.AnchorPoint
    holder.Position = rig.Rig.Position
    holder.Size = rig.Rig.Size
    holder.ZIndex = rig.Rig.ZIndex
    holder.Interactable = false
    holder.Parent = rig.Rig.Parent
    PlaySmoke(holder)

    local effect = HonoredSingularityConfig.Effects.VaporSmoke
    task.delay(SpeedController.Scale(#effect.Rects * effect.FrameTime + 0.1), function()
        holder:Destroy()
    end)

    task.delay(SpeedController.Scale(VAPOR_FLASH + VAPOR_TIME), finish)
end

local STYLES = {
    Grid = Grid,
    Warp = Warp,
    Blown = Blown,
    Vaporize = Vaporize,
}

-- Plays death.Style on the rig; returns false for an unknown style so the rig dies the usual way
function PieceDeaths.Play(rig, death)
    local play = STYLES[death.Style]
    if not play then return false end

    local image = rig.Sprite.Image
    local isDone = false

    play(rig, image, function()
        if isDone then return end
        isDone = true
        rig:Destroy()
    end, death.To)

    return true
end

return PieceDeaths
