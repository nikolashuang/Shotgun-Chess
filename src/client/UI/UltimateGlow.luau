local RunService = game:GetService("RunService")

local GLOW_COLOR = Color3.fromHex("F1D4AC")
local SHINE_COLOR = Color3.fromHex("FFFFFF")
local SHADE_COLOR = Color3.fromHex("1A161C")
-- How far the gray shade covers the button while it charges
local SHADE_TRANSPARENCY = 0.55
local GLOW_THICKNESS = 4
-- Degrees a second the shine travels round the border
local SPIN_SPEED = 220

-- The Ultimate button's look: grayed out while it builds charge, and a glowing border with a shine spinning round it
-- while it's ready (or still in use, like a loaded Winchester). The Special borrows the glow when a stronger one is ready
local UltimateGlow = {}

UltimateGlow.__index = UltimateGlow

function UltimateGlow.new(button)
    local self = setmetatable({}, UltimateGlow)

    self.Shade = Instance.new("Frame")
    self.Shade.Name = "ChargingShade"
    self.Shade.Size = UDim2.fromScale(1, 1)
    self.Shade.BorderSizePixel = 0
    self.Shade.BackgroundColor3 = SHADE_COLOR
    self.Shade.BackgroundTransparency = SHADE_TRANSPARENCY
    self.Shade.ZIndex = 10
    self.Shade.Visible = false
    self.Shade.Parent = button

    self.Glow = Instance.new("Frame")
    self.Glow.Name = "ReadyGlow"
    self.Glow.AnchorPoint = Vector2.new(0.5, 0.5)
    self.Glow.Position = UDim2.fromScale(0.5, 0.5)
    self.Glow.Size = UDim2.new(1, GLOW_THICKNESS * 2, 1, GLOW_THICKNESS * 2)
    self.Glow.BackgroundTransparency = 1
    self.Glow.ZIndex = 10
    self.Glow.Visible = false
    self.Glow.Parent = button

    local stroke = Instance.new("UIStroke")
    stroke.Thickness = GLOW_THICKNESS
    stroke.Color = Color3.new(1, 1, 1)
    stroke.Parent = self.Glow

    -- A soft gold border with one bright band, which the rotation carries round
    self.Gradient = Instance.new("UIGradient")
    self.Gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, GLOW_COLOR),
        ColorSequenceKeypoint.new(0.4, GLOW_COLOR),
        ColorSequenceKeypoint.new(0.5, SHINE_COLOR),
        ColorSequenceKeypoint.new(0.6, GLOW_COLOR),
        ColorSequenceKeypoint.new(1, GLOW_COLOR),
    })
    self.Gradient.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.3),
        NumberSequenceKeypoint.new(0.35, 0.2),
        NumberSequenceKeypoint.new(0.5, 0),
        NumberSequenceKeypoint.new(0.65, 0.2),
        NumberSequenceKeypoint.new(1, 0.3),
    })
    self.Gradient.Parent = stroke

    self.Spin = nil

    return self
end

-- isReady glows and spins; otherwise isCharging grays it out; neither leaves the button plain
function UltimateGlow:Set(isReady, isCharging)
    self.Shade.Visible = not isReady and isCharging
    self.Glow.Visible = isReady

    if isReady and not self.Spin then
        self.Spin = RunService.RenderStepped:Connect(function(dt)
            self.Gradient.Rotation = (self.Gradient.Rotation + SPIN_SPEED * dt) % 360
        end)
    elseif not isReady and self.Spin then
        self.Spin:Disconnect()
        self.Spin = nil
    end
end

return UltimateGlow
