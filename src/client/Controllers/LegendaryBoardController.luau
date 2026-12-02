local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local SkinConfig = require(ReplicatedStorage.Shared.Skins.SkinConfig)

-- In seconds; while waiting the runes light up one at a time, on your turn they all stay lit
local GLOW_GAP_MIN = 0.6
local GLOW_GAP_MAX = 1.6
local GLOW_IN = TweenInfo.new(0.35, Enum.EasingStyle.Sine)
local GLOW_HOLD = 0.8
local GLOW_OUT = TweenInfo.new(0.9, Enum.EasingStyle.Sine)

-- Legendary board skins: an animated frame one tile wide around the board (art/skins/boards, packed by
-- build_shrine_sheets.py) that plays faster on your turn, and runes on the tiles that light up now and then while
-- you wait and all together on your turn.
-- The frame replaces the board's colored edge and fills its whole frame, and the tiles shrink to fit inside it, so
-- nothing around the board moves. It draws under the board so pieces on the edge rows stay on top
local LegendaryBoardController = {}

local board = nil
local studioSize = nil
local studioPosition = nil
local studioBackground = nil
local frame = nil
local strips = {}
local glows = {}
local skin = nil
local isTurn = false
local connection = nil
local glowThread = nil

local function GetSized(images)
    return images and images[BoardConfig.SIZE]
end

local function MakeImage(name, parent)
    local image = Instance.new("ImageLabel")
    image.Name = name
    image.BackgroundTransparency = 1
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.ZIndex = parent.ZIndex
    image.Parent = parent

    return image
end

local function BuildFrame()
    if frame then return end

    frame = Instance.new("Frame")
    frame.Name = "SkinFrame"
    frame.BackgroundTransparency = 1
    frame.ZIndex = board.ZIndex - 1
    frame.Size = UDim2.fromScale(1, 1)
    frame.Parent = board.Parent

    for _, name in ipairs({"Left", "Right", "Top", "Bottom"}) do
        strips[name] = MakeImage(name, frame)
    end
end

-- Strip sheet layout: every frame's left column side by side, then the right ones; below them the top
-- borders stacked, with the bottom ones beside them
local function ShowFrame(index)
    local tile = SkinConfig.BOARD_IMAGE_TILE
    local size = BoardConfig.SIZE
    local full = (size + 2) * tile
    local width = size * tile
    local count = skin.Frame.Frames

    strips.Left.ImageRectOffset = Vector2.new(index * tile, 0)
    strips.Right.ImageRectOffset = Vector2.new((count + index) * tile, 0)
    strips.Top.ImageRectOffset = Vector2.new(0, full + index * tile)
    strips.Bottom.ImageRectOffset = Vector2.new(width, full + index * tile)
end

local function LayOut()
    local size = BoardConfig.SIZE
    local full = size + 2
    local tile = SkinConfig.BOARD_IMAGE_TILE
    local edge = 1 / full

    board.Size = UDim2.fromScale(size / full, size / full)
    board.Position = UDim2.fromScale(edge, edge)
    board.Parent.BackgroundTransparency = 1
    frame.Visible = true

    strips.Left.Position, strips.Left.Size = UDim2.fromScale(0, 0), UDim2.fromScale(edge, 1)
    strips.Right.Position, strips.Right.Size = UDim2.fromScale(1 - edge, 0), UDim2.fromScale(edge, 1)
    strips.Top.Position, strips.Top.Size = UDim2.fromScale(edge, 0), UDim2.fromScale(1 - 2 * edge, edge)
    strips.Bottom.Position, strips.Bottom.Size = UDim2.fromScale(edge, 1 - edge), UDim2.fromScale(1 - 2 * edge, edge)

    for _, name in ipairs({"Left", "Right"}) do
        strips[name].ImageRectSize = Vector2.new(tile, full * tile)
    end
    for _, name in ipairs({"Top", "Bottom"}) do
        strips[name].ImageRectSize = Vector2.new(size * tile, tile)
    end
end

local function RefreshFrameImage()
    if not skin then return end

    local imageId = GetSized(isTurn and skin.Frame.Turn or skin.Frame.Idle)
    for _, strip in pairs(strips) do
        strip.Image = "rbxassetid://" .. imageId
    end
end

local function BuildGlows()
    local imageId = GetSized(skin.Glow)
    local tiles = GetSized(skin.GlowTiles)
    if not imageId or not tiles then return end

    local tileSize = SkinConfig.BOARD_IMAGE_TILE
    local size = BoardConfig.SIZE

    for _, spot in ipairs(tiles) do
        local tile = board:FindFirstChild(BoardRules.GetTileName(spot[1], spot[2]))

        if tile then
            local glow = MakeImage("SkinGlow", tile)
            glow.Size = UDim2.fromScale(1, 1)
            glow.Image = "rbxassetid://" .. imageId
            glow.ImageTransparency = isTurn and 0 or 1
            glow.ImageRectSize = Vector2.new(tileSize, tileSize)
            glow.ImageRectOffset = Vector2.new((spot[1] - 1) * tileSize, (size - spot[2]) * tileSize)
            table.insert(glows, glow)
        end
    end
end

local function LightRandomRune()
    local dark = {}
    for _, glow in ipairs(glows) do
        if glow.Parent and glow.ImageTransparency >= 1 then
            table.insert(dark, glow)
        end
    end
    if #dark == 0 then return end

    local glow = dark[math.random(#dark)]
    TweenService:Create(glow, GLOW_IN, {ImageTransparency = 0}):Play()
    task.delay(GLOW_IN.Time + GLOW_HOLD, function()
        if glow.Parent and not isTurn then
            TweenService:Create(glow, GLOW_OUT, {ImageTransparency = 1}):Play()
        end
    end)
end

local function Stop()
    if connection then
        connection:Disconnect()
        connection = nil
    end
    if glowThread then
        task.cancel(glowThread)
        glowThread = nil
    end

    for _, glow in ipairs(glows) do
        glow:Destroy()
    end
    glows = {}
end

local function Start()
    local elapsed = 0
    local shown = -1

    connection = RunService.Heartbeat:Connect(function(dt)
        elapsed += dt
        local index = math.floor(elapsed * skin.Frame.Fps) % skin.Frame.Frames
        if index ~= shown then
            shown = index
            ShowFrame(index)
        end
    end)

    glowThread = task.spawn(function()
        while true do
            task.wait(GLOW_GAP_MIN + math.random() * (GLOW_GAP_MAX - GLOW_GAP_MIN))
            if not isTurn then
                LightRandomRune()
            end
        end
    end)
end

-- Called whenever the board is painted; a skin without a Frame puts the board back how Studio built it
function LegendaryBoardController.Apply(boardFrame, newSkin)
    board = boardFrame
    if not studioSize then
        studioSize, studioPosition = board.Size, board.Position
        studioBackground = board.Parent.BackgroundTransparency
    end

    Stop()
    skin = newSkin and newSkin.Frame and GetSized(newSkin.Frame.Idle) and newSkin or nil

    if not skin then
        board.Size, board.Position = studioSize, studioPosition
        board.Parent.BackgroundTransparency = studioBackground
        if frame then frame.Visible = false end
        return
    end

    BuildFrame()
    LayOut()
    RefreshFrameImage()
    BuildGlows()
    Start()
end

function LegendaryBoardController.SetTurn(turn)
    if isTurn == turn then return end

    isTurn = turn
    RefreshFrameImage()

    for _, glow in ipairs(glows) do
        TweenService:Create(glow, turn and GLOW_IN or GLOW_OUT, {ImageTransparency = turn and 0 or 1}):Play()
    end
end

return LegendaryBoardController
