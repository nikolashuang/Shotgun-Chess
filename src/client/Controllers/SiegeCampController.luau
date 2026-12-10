local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local SiegeArt = require(ReplicatedStorage.Shared.UI.SiegeArt)

local FADE_TIME = 0.4
-- How far down its tile a sprite's feet are, like the pieces'
local FEET = 0.95
-- The merchants' names under their feet, as a share of a tile
local NAME_HEIGHT = 0.26
local NAME_COLOR = Color3.fromHex("F1D4AC")
local NAME_STROKE = Color3.fromHex("1E1820")
local FONT = Font.new("rbxasset://fonts/families/Fondamento.json")

-- The intermission's camp: the wagon tavern with Minsky and Markel standing in front of it
local SiegeCampController = {}

local board = nil
local sprites = {}
local names = {}
local isShown = false

-- A sprite standing with the middle of its feet on column, sorted with the pieces by its front row
local function AddSprite(name, sheet, frameSize, sheetRow, column, row)
    local size = frameSize * SpriteConfig.CELL_TILES / SpriteConfig.CELL / BoardConfig.SIZE

    local image = Instance.new("ImageLabel")
    image.Name = name
    image.BackgroundTransparency = 1
    image.AnchorPoint = Vector2.new(0.5, 1)
    image.Position = UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - FEET) / BoardConfig.SIZE)
    image.Size = UDim2.fromScale(size.X, size.Y)
    image.ZIndex = BoardConfig.SIZE - row + 1
    image.Image = sheet
    image.ImageRectSize = frameSize
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.ImageTransparency = 1
    image.Interactable = false
    image.Parent = board:FindFirstChild("Pieces") or board

    TweenService:Create(image, TweenInfo.new(FADE_TIME), {ImageTransparency = 0}):Play()
    table.insert(sprites, {Image = image, Frame = frameSize, Row = sheetRow})
end

-- Over the pieces, so a King standing in front of a merchant doesn't hide who it is
local function AddName(name, column, row)
    local label = Instance.new("TextLabel")
    label.Name = name .. "Name"
    label.BackgroundTransparency = 1
    label.AnchorPoint = Vector2.new(0.5, 1)
    label.Position = UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 1) / BoardConfig.SIZE)
    label.Size = UDim2.fromScale(1.4 / BoardConfig.SIZE, NAME_HEIGHT / BoardConfig.SIZE)
    label.ZIndex = 8
    label.FontFace = FONT
    label.TextScaled = true
    label.TextColor3 = NAME_COLOR
    label.Text = name
    label.Interactable = false
    label.Parent = board

    local stroke = Instance.new("UIStroke")
    stroke.Color = NAME_STROKE
    stroke.Thickness = 2
    stroke.Parent = label

    table.insert(names, label)
end

-- The merchant a click on this tile is for: his own tile or the wagon behind him, or nil
function SiegeCampController.GetMerchantAt(column, row)
    if not isShown then return nil end

    for name in pairs(SiegeConfig.MERCHANT_TILES) do
        local merchantColumn, merchantRow = SiegeConfig.GetMerchantTile(name)

        if column == merchantColumn and (row == merchantRow or row == merchantRow + 1) then return name end
    end

    return nil
end

local function Animate()
    if not isShown then return end

    local frame = math.floor(time() / SiegeArt.CAMP_FRAME_TIME) % SiegeArt.CAMP_FRAMES
    local pad = SiegeArt.CAMP_PAD

    for _, sprite in ipairs(sprites) do
        sprite.Image.ImageRectOffset = Vector2.new(
            pad + frame * (sprite.Frame.X + pad * 2),
            pad + sprite.Row * (sprite.Frame.Y + pad * 2)
        )
    end
end

function SiegeCampController.SetShown(shouldShow)
    if shouldShow == isShown then return end
    isShown = shouldShow

    if not isShown then
        for _, sprite in ipairs(sprites) do
            sprite.Image:Destroy()
        end

        for _, label in ipairs(names) do
            label:Destroy()
        end

        sprites = {}
        names = {}
        return
    end

    local column, row = SiegeConfig.GetWagonTile()
    AddSprite("WagonTavern", SiegeArt.TAVERN_SHEET, SiegeArt.TAVERN_FRAME, 0, column, row)

    for name, sheetRow in pairs(SiegeArt.MERCHANT_ROWS) do
        local merchantColumn, merchantRow = SiegeConfig.GetMerchantTile(name)
        AddSprite(name, SiegeArt.MERCHANT_SHEET, SiegeArt.MERCHANT_FRAME, sheetRow, merchantColumn, merchantRow)
        AddName(name, merchantColumn, merchantRow)
    end

    Animate()
end

local init = false
function SiegeCampController.Init()
    if init then return end
    init = true

    board = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD"):WaitForChild("Root"):WaitForChild("BoardFrame"):WaitForChild("Board")

    RunService.Heartbeat:Connect(Animate)
end

return SiegeCampController
