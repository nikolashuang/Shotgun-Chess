local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local SiegeArt = require(ReplicatedStorage.Shared.UI.SiegeArt)
local BoardClip = require(script.Parent.Parent.UI.BoardClip)
local SoundController = require(script.Parent.SoundController)

-- The last enemy's death plays out before the wagon comes; it rolls like Doctor Rook's
local ARRIVE_DELAY = 1
local ROLL_IN_TIME = 2.2
local ROLL_OUT_TIME = 1.4
-- Tiles past the board's edge the wagon starts and ends at
local OUTSIDE = 3
local ROLL_Z = 7
local HOP_TIME = 0.35
local HOP_HEIGHT = 0.6
-- The tavern's window the merchants hop out of, in tiles over the wagon's front row
local WINDOW_HEIGHT = 0.6
local HOP_ORDER = {"Minsky", "Markel"}
-- How far down its tile a sprite's feet are, like the pieces'
local FEET = 0.95
-- The merchants' names under their feet, as a share of a tile
local NAME_HEIGHT = 0.26
local NAME_COLOR = Color3.fromHex("F1D4AC")
local NAME_STROKE = Color3.fromHex("1E1820")
local FONT = Font.new("rbxasset://fonts/families/Fondamento.json")

-- The intermission's camp: the wagon tavern rolls onto the board and Minsky and Markel hop out in front of it, then
-- climb back in and roll off once the break is over
local SiegeCampController = {}

local board = nil
local sprites = {}
local names = {}
local wheels = {}
local clip = nil
local tavern = nil
local merchants = {}
local isShown = false
-- The merchants are out and open for business
local isOpen = false
-- Bumped by every arrival and goodbye, so an old one's animation stops
local campToken = 0

local function GetSpot(column, row)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - FEET) / BoardConfig.SIZE)
end

-- A sprite standing with the middle of its feet on column, sorted with the pieces by its front row
local function AddSprite(name, sheet, frameSize, sheetRow, column, row)
    local size = frameSize * SpriteConfig.CELL_TILES / SpriteConfig.CELL / BoardConfig.SIZE

    local image = Instance.new("ImageLabel")
    image.Name = name
    image.BackgroundTransparency = 1
    image.AnchorPoint = Vector2.new(0.5, 1)
    image.Position = GetSpot(column, row)
    image.Size = UDim2.fromScale(size.X, size.Y)
    image.ZIndex = BoardConfig.SIZE - row + 1
    image.Image = sheet
    image.ImageRectSize = frameSize
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.Interactable = false
    image.Parent = board:FindFirstChild("Pieces") or board

    table.insert(sprites, {Image = image, Frame = frameSize, Row = sheetRow})
    return image
end

-- The turning insides of the wheels, only over the drawn ones while the wagon rolls
local function AddWheels()
    local frame = SiegeArt.TAVERN_FRAME
    local wheelFrame = SiegeArt.TAVERN_WHEEL_FRAME

    for _, middle in ipairs(SiegeArt.TAVERN_WHEELS) do
        local wheel = Instance.new("ImageLabel")
        wheel.Name = "Wheel"
        wheel.BackgroundTransparency = 1
        wheel.AnchorPoint = Vector2.new(0.5, 0.5)
        wheel.Position = UDim2.fromScale(middle.X / frame.X, middle.Y / frame.Y)
        wheel.Size = UDim2.fromScale(wheelFrame.X / frame.X, wheelFrame.Y / frame.Y)
        wheel.Image = SiegeArt.TAVERN_WHEEL_SHEET
        wheel.ImageRectSize = wheelFrame
        wheel.ResampleMode = Enum.ResamplerMode.Pixelated
        wheel.Interactable = false
        wheel.Parent = tavern

        table.insert(wheels, wheel)
    end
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
    if not isOpen then return nil end

    for name in pairs(SiegeConfig.MERCHANT_TILES) do
        local merchantColumn, merchantRow = SiegeConfig.GetMerchantTile(name)

        if column == merchantColumn and (row == merchantRow or row == merchantRow + 1) then return name end
    end

    return nil
end

local function Animate()
    if not tavern then return end

    local frame = math.floor(time() / SiegeArt.CAMP_FRAME_TIME) % SiegeArt.CAMP_FRAMES
    local pad = SiegeArt.CAMP_PAD

    for _, sprite in ipairs(sprites) do
        sprite.Image.ImageRectOffset = Vector2.new(
            pad + frame * (sprite.Frame.X + pad * 2),
            pad + sprite.Row * (sprite.Frame.Y + pad * 2)
        )
    end

    local wheelTurn = math.floor(time() / SiegeArt.TAVERN_WHEEL_FRAME_TIME) % SiegeArt.CAMP_FRAMES

    for _, wheel in ipairs(wheels) do
        wheel.ImageRectOffset = Vector2.new(pad + wheelTurn * (SiegeArt.TAVERN_WHEEL_FRAME.X + pad * 2), pad)
    end
end

-- Calls onStep(0 to 1) every frame for duration; returns whether it finished before the camp was cut short
local function Run(duration, onStep)
    local token = campToken
    local startTime = time()

    while token == campToken do
        local alpha = math.min((time() - startTime) / duration, 1)
        onStep(alpha)
        if alpha >= 1 then return true end

        RunService.RenderStepped:Wait()
    end

    return false
end

-- Rolling, the wagon is over the pieces and goes under the board's border; parked, it's sorted in with them
local function Roll(fromColumn, toColumn, row, duration, easingDirection)
    tavern.Parent = clip
    for _, wheel in ipairs(wheels) do
        wheel.Visible = true
    end

    local hasArrived = Run(duration, function(alpha)
        tavern.Position = GetSpot(fromColumn + (toColumn - fromColumn) * TweenService:GetValue(alpha, Enum.EasingStyle.Quad, easingDirection), row)
    end)
    if not hasArrived then return false end

    tavern.Parent = board:FindFirstChild("Pieces") or board
    for _, wheel in ipairs(wheels) do
        wheel.Visible = false
    end

    return true
end

-- A merchant climbing out of the wagon's window, or back in
local function Hop(name, isLeaving)
    local image = merchants[name]
    local wagonColumn, wagonRow = SiegeConfig.GetWagonTile()
    local column, row = SiegeConfig.GetMerchantTile(name)
    local window = Vector2.new(wagonColumn, wagonRow + WINDOW_HEIGHT)
    local ground = Vector2.new(column, row)

    return Run(HOP_TIME, function(alpha)
        local inside = isLeaving and alpha or 1 - alpha
        local spot = ground:Lerp(window, inside) + Vector2.new(0, math.sin(alpha * math.pi) * HOP_HEIGHT)

        image.Position = GetSpot(spot.X, spot.Y)
        image.ImageTransparency = math.clamp(inside * 4 - 3, 0, 1)
    end)
end

local function ClearNames()
    for _, label in ipairs(names) do
        label:Destroy()
    end

    names = {}
end

-- Takes the camp away at once, wherever it was up to
function SiegeCampController.Clear()
    campToken += 1
    isShown = false
    isOpen = false
    ClearNames()

    for _, sprite in ipairs(sprites) do
        sprite.Image:Destroy()
    end

    if clip then
        clip:Destroy()
    end

    sprites = {}
    wheels = {}
    merchants = {}
    tavern = nil
    clip = nil
end

local function Arrive()
    local token = campToken
    task.wait(ARRIVE_DELAY)
    if token ~= campToken then return end

    local column, row = SiegeConfig.GetWagonTile()
    clip = BoardClip.New(board, "WagonTavernClip", ROLL_Z)
    tavern = AddSprite("WagonTavern", SiegeArt.TAVERN_SHEET, SiegeArt.TAVERN_FRAME, 0, BoardConfig.SIZE + OUTSIDE, row)
    AddWheels()
    Animate()

    if not Roll(BoardConfig.SIZE + OUTSIDE, column, row, ROLL_IN_TIME, Enum.EasingDirection.Out) then return end

    for _, name in ipairs(HOP_ORDER) do
        local merchantColumn, merchantRow = SiegeConfig.GetMerchantTile(name)
        merchants[name] = AddSprite(name, SiegeArt.MERCHANT_SHEET, SiegeArt.MERCHANT_FRAME, SiegeArt.MERCHANT_ROWS[name], merchantColumn, merchantRow)
        merchants[name].ImageTransparency = 1
        Animate()
        if not Hop(name, false) then return end

        SoundController.Play("PieceMove")
        AddName(name, merchantColumn, merchantRow)
    end

    isOpen = true
end

local function Leave()
    -- Sent off before they had all set up shop: nothing to pack away
    if not isOpen then
        SiegeCampController.Clear()
        return
    end

    campToken += 1
    isOpen = false
    ClearNames()

    for _, name in ipairs(HOP_ORDER) do
        if not Hop(name, true) then return end
    end

    local column, row = SiegeConfig.GetWagonTile()
    if Roll(column, -OUTSIDE, row, ROLL_OUT_TIME, Enum.EasingDirection.In) then
        SiegeCampController.Clear()
    end
end

function SiegeCampController.SetShown(shouldShow)
    if shouldShow == isShown then return end

    if shouldShow then
        -- The last goodbye may still be rolling off
        SiegeCampController.Clear()
        isShown = true
        task.spawn(Arrive)
    else
        isShown = false
        task.spawn(Leave)
    end
end

local init = false
function SiegeCampController.Init()
    if init then return end
    init = true

    board = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD"):WaitForChild("Root"):WaitForChild("BoardFrame"):WaitForChild("Board")

    RunService.Heartbeat:Connect(Animate)
end

return SiegeCampController
