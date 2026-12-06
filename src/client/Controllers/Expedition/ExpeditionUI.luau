local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)

-- Look and small helpers shared by the Expedition map and its panels
local ExpeditionUI = {}

ExpeditionUI.HIGHLIGHT_COLOR = Color3.fromHex("F1D4AC")
ExpeditionUI.LOCKED_TEXT_COLOR = Color3.fromHex("7A6E73")
ExpeditionUI.LEGEND_FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)
ExpeditionUI.ACT_NAMES = {"Act I", "Act II", "Act III"}

local HOVER_SCALE = 1.06
local HOVER_TIME = 0.12

local VOTE_ICON_STROKE = Color3.fromHex("F1D4AC")
local VOTE_ICON_FILL = Color3.fromHex("332A35")

function ExpeditionUI.ClearChildren(container)
    for _, child in pairs(container:GetChildren()) do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end
end

function ExpeditionUI.Tween(instance, time, goal, style, direction)
    local tween = TweenService:Create(instance, TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
    tween:Play()

    return tween
end

function ExpeditionUI.SetIcon(image, nodeType)
    local tile = ExpeditionArt.NODE_TILE

    image.Image = ExpeditionArt.NODE_ICONS
    image.ImageRectOffset = Vector2.new(ExpeditionArt.NodeOrder[nodeType] * tile, 0)
    image.ImageRectSize = Vector2.new(tile, tile)
    image.ResampleMode = Enum.ResamplerMode.Pixelated
end

-- Encounter buttons grow and light their border on hover, like the camp's cards; a locked choice stays still
function ExpeditionUI.AddHover(button)
    local scale = button:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
    scale.Parent = button
    button.AutoButtonColor = false

    local stroke = button:FindFirstChildOfClass("UIStroke")
    local strokeColor = stroke and stroke.Color

    local function SetHovered(isHovered)
        TweenService:Create(scale, TweenInfo.new(HOVER_TIME), {Scale = isHovered and HOVER_SCALE or 1}):Play()

        if stroke then
            stroke.Color = isHovered and ExpeditionUI.HIGHLIGHT_COLOR or strokeColor
        end
    end

    button.MouseEnter:Connect(function()
        if button:GetAttribute("Enabled") == false then return end
        SetHovered(true)
    end)
    button.MouseLeave:Connect(function()
        SetHovered(false)
    end)
    button.Activated:Connect(function()
        SetHovered(false)
    end)
    -- A button hidden mid-hover never gets its MouseLeave
    button:GetPropertyChangedSignal("Visible"):Connect(function()
        if not button.Visible then
            scale.Scale = 1
            if stroke then stroke.Color = strokeColor end
        end
    end)
end

-- A row of voters' avatar headshots hung under a map node or a Mystery choice; an empty list takes it down
function ExpeditionUI.SetVoteIcons(button, userIds, isNode)
    local row = button:FindFirstChild("VoteIcons")

    if #userIds == 0 then
        if row then
            row:Destroy()
        end
        return
    end

    if not row then
        row = Instance.new("Frame")
        row.Name = "VoteIcons"
        row.BackgroundTransparency = 1
        -- Under a map node; above a choice button, whose note sits underneath it
        row.AnchorPoint = Vector2.new(0.5, isNode and 0 or 1)
        row.Position = UDim2.fromScale(0.5, isNode and 1.02 or -0.06)
        row.Size = isNode and UDim2.fromScale(2.6, 0.62) or UDim2.fromScale(1, 0.55)
        row.ZIndex = button.ZIndex + 2
        row.Interactable = false

        local layout = Instance.new("UIListLayout")
        layout.FillDirection = Enum.FillDirection.Horizontal
        layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Padding = UDim.new(0.02, 0)
        layout.Parent = row

        row.Parent = button
    end

    for _, child in ipairs(row:GetChildren()) do
        if child:IsA("ImageLabel") then
            child:Destroy()
        end
    end

    for index, userId in ipairs(userIds) do
        local icon = Instance.new("ImageLabel")
        icon.Name = tostring(userId)
        icon.LayoutOrder = index
        icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
        icon.Size = UDim2.fromScale(1, 1)
        icon.BackgroundColor3 = VOTE_ICON_FILL
        icon.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48", userId)
        icon.ZIndex = row.ZIndex

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0.5, 0)
        corner.Parent = icon

        local stroke = Instance.new("UIStroke")
        stroke.Color = VOTE_ICON_STROKE
        stroke.Thickness = 1.5
        stroke.Parent = icon

        icon.Parent = row
    end
end

return ExpeditionUI
