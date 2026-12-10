local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local SiegeSpriteConfig = require(ReplicatedStorage.Shared.Sprites.SiegeSpriteConfig)

-- Panels, buttons and text for Siege's supply room and shops, so they all look alike
local SiegeUI = {
    TEXT_COLOR = Color3.fromHex("E9E3D6"),
    DIM_COLOR = Color3.fromHex("A79AA0"),
    TITLE_COLOR = Color3.fromHex("F1D4AC"),
    PANEL_COLOR = Color3.fromHex("271F29"),
    PANEL_STROKE = Color3.fromHex("9C574B"),
    BUTTON_COLOR = Color3.fromHex("332A35"),
    PICKED_COLOR = Color3.fromHex("4A3D48"),
    SILVER_COLOR = Color3.fromHex("D3DCEA"),
    FONT = Font.new("rbxasset://fonts/families/Fondamento.json"),
}

function SiegeUI.NewText(parent, name, text, position, size, color, alignment)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.BackgroundTransparency = 1
    label.Position = position
    label.Size = size
    label.FontFace = SiegeUI.FONT
    label.TextScaled = true
    label.TextWrapped = true
    label.TextColor3 = color or SiegeUI.TEXT_COLOR
    label.TextXAlignment = alignment or Enum.TextXAlignment.Center
    label.Text = text
    label.Parent = parent

    return label
end

function SiegeUI.NewButton(parent, name, position, size, text)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Text = ""
    button.AutoButtonColor = true
    button.BackgroundColor3 = SiegeUI.BUTTON_COLOR
    button.BorderSizePixel = 0
    button.Position = position
    button.Size = size
    button.Parent = parent

    local stroke = Instance.new("UIStroke")
    stroke.Color = SiegeUI.PANEL_STROKE
    stroke.Thickness = 2
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = button

    if text then
        SiegeUI.NewText(button, "Label", text, UDim2.fromScale(0.06, 0.14), UDim2.fromScale(0.88, 0.72))
    end

    return button
end

-- Active, so clicks on it stop here instead of reaching what's underneath
function SiegeUI.NewPanel(parent, name, position, size, zIndex)
    local panel = Instance.new("Frame")
    panel.Name = name
    panel.BackgroundColor3 = SiegeUI.PANEL_COLOR
    panel.BorderSizePixel = 0
    panel.Position = position
    panel.Size = size
    panel.ZIndex = zIndex
    panel.Active = true
    panel.Visible = false
    panel.Parent = parent

    local stroke = Instance.new("UIStroke")
    stroke.Color = SiegeUI.PANEL_STROKE
    stroke.Thickness = 3
    stroke.Parent = panel

    return panel
end

function SiegeUI.AddClose(panel, position, size, onClose)
    local close = SiegeUI.NewButton(panel, "CloseButton", position, size, "X")
    close.Activated:Connect(onClose)

    return close
end

function SiegeUI.SetEnabled(button, isEnabled)
    button:SetAttribute("Enabled", isEnabled)
    button.AutoButtonColor = isEnabled

    for _, child in ipairs(button:GetDescendants()) do
        if child:IsA("TextLabel") then
            child.TextTransparency = isEnabled and 0 or 0.55
        end
    end
end

function SiegeUI.SetPicked(button, isPicked)
    button.BackgroundColor3 = isPicked and SiegeUI.PICKED_COLOR or SiegeUI.BUTTON_COLOR
    button:FindFirstChildOfClass("UIStroke").Color = isPicked and SiegeUI.TITLE_COLOR or SiegeUI.PANEL_STROKE
end

-- Anything sold or carried in Siege: items, barriers, slugs and artifacts
function SiegeUI.GetInfo(name)
    local info = SiegeConfig.GetGoods(name) or ExpeditionConfig.Artifacts.Pool[name]

    return info and info.DisplayName or name, SiegeConfig.Minsky.Descriptions[name] or (info and info.Description) or ""
end

-- A barrier's sprite in image (the first frame, undamaged); returns false for things without one
function SiegeUI.SetBarrierSprite(image, name)
    local rows = SiegeSpriteConfig.Pieces[name]
    image.Visible = rows ~= nil
    if not rows then return false end

    image.Image = SiegeSpriteConfig.ASSET_ID
    image.ImageRectOffset = Vector2.new(SiegeSpriteConfig.Columns[name], rows.Idle)
    image.ImageRectSize = Vector2.new(SpriteConfig.CELL, SpriteConfig.CELL)
    image.ResampleMode = Enum.ResamplerMode.Pixelated

    return true
end

return SiegeUI
