local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local FONT = Font.new("rbxasset://fonts/families/Fondamento.json")
local FILL_COLOR = Color3.fromHex("332A35")
local CARD_COLOR = Color3.fromHex("271F29")
local EDGE_COLOR = Color3.fromHex("D49A77")
local TEXT_COLOR = Color3.fromHex("F1D4AC")
local HOVER_COLOR = Color3.fromHex("9C574B")

-- Pixels of the idle sprite cropped for a portrait, the same head crop the info card uses
local PORTRAIT_SIZE = 12
local PORTRAIT_INSET = 10

local Z_INDEX = 40

-- Badge of Honor: a box under the player's Pawn on the last row, with a portrait for each piece it can become
local PromotionController = {}

local box = nil
local shownPieceId = nil

local function NewPortrait(pieceType, parent)
    local headRow = SpriteConfig.HeadRows[pieceType] or 0

    local portrait = Instance.new("ImageLabel")
    portrait.Name = "Portrait"
    portrait.BackgroundTransparency = 1
    portrait.AnchorPoint = Vector2.new(0.5, 0)
    portrait.Position = UDim2.fromScale(0.5, 0.06)
    portrait.Size = UDim2.fromScale(0.7, 0.58)
    portrait.Image = SpriteConfig.ASSET_ID
    portrait.ImageRectOffset = Vector2.new(SpriteConfig.Teams.White + PORTRAIT_INSET, SpriteConfig.Pieces[pieceType].Idle + headRow)
    portrait.ImageRectSize = Vector2.new(PORTRAIT_SIZE, PORTRAIT_SIZE)
    portrait.ResampleMode = Enum.ResamplerMode.Pixelated
    portrait.ScaleType = Enum.ScaleType.Fit
    portrait.ZIndex = Z_INDEX + 2
    portrait.Parent = parent
end

local function NewChoice(pieceId, pieceType, index, count)
    local button = Instance.new("TextButton")
    button.Name = pieceType
    button.Text = ""
    button.AutoButtonColor = false
    button.BackgroundColor3 = CARD_COLOR
    button.Position = UDim2.fromScale((index - 1) / count + 0.03, 0.06)
    button.Size = UDim2.fromScale(1 / count - 0.06, 0.88)
    button.ZIndex = Z_INDEX + 1

    local stroke = Instance.new("UIStroke")
    stroke.Color = EDGE_COLOR
    stroke.Thickness = 1
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = button

    NewPortrait(pieceType, button)

    local label = Instance.new("TextLabel")
    label.Name = "Label"
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromScale(0.05, 0.66)
    label.Size = UDim2.fromScale(0.9, 0.3)
    label.FontFace = FONT
    label.TextScaled = true
    label.TextColor3 = TEXT_COLOR
    label.Text = pieceType
    label.ZIndex = Z_INDEX + 2
    label.Parent = button

    button.MouseEnter:Connect(function()
        button.BackgroundColor3 = HOVER_COLOR
    end)

    button.MouseLeave:Connect(function()
        button.BackgroundColor3 = CARD_COLOR
    end)

    button.Activated:Connect(function()
        BoardRemote:FireServer("Promote", pieceId, pieceType)
        PromotionController.Hide()
    end)

    return button
end

function PromotionController.Hide()
    if box then
        box:Destroy()
        box = nil
    end

    shownPieceId = nil
end

function PromotionController.GetPieceId()
    return shownPieceId
end

-- options are the piece types the Pawn can become; the box sits on the tiles just below it
function PromotionController.Show(board, pieceId, column, row, options)
    PromotionController.Hide()
    shownPieceId = pieceId

    local size = BoardConfig.SIZE
    local width = #options * 1.1

    box = Instance.new("Frame")
    box.Name = "PromotionBox"
    box.AnchorPoint = Vector2.new(0.5, 0)
    -- Kept inside the board when the Pawn stands on an edge column
    local centerX = math.clamp(column - 0.5, width / 2, size - width / 2)
    box.Position = UDim2.fromScale(centerX / size, (size - row + 1) / size)
    box.Size = UDim2.fromScale(width / size, 1.45 / size)
    box.BackgroundColor3 = FILL_COLOR
    box.ZIndex = Z_INDEX

    local stroke = Instance.new("UIStroke")
    stroke.Color = EDGE_COLOR
    stroke.Thickness = 2
    stroke.Parent = box

    for index, pieceType in ipairs(options) do
        NewChoice(pieceId, pieceType, index, #options).Parent = box
    end

    box.Parent = board
end

return PromotionController
