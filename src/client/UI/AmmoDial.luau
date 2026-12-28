local RunService = game:GetService("RunService")

-- A skin's ammo dial on the HUD, in place of the shells (HudDial in the skin's Rig config): a needle over one mark per
-- shell, the count in the window underneath, and gears that turn as shells go in and out
local AmmoDial = {}

AmmoDial.__index = AmmoDial

-- Height against the ammo bar; the revolver's cylinder is about as tall
local HEIGHT = 1.34

-- The needle hangs on a spring, so it swings past its mark and settles
local NEEDLE_STIFFNESS = 240
local NEEDLE_DAMPING = 15
local MAX_STEP = 1 / 60
-- How far past either end it can swing, as a share of the scale
local NEEDLE_SLACK = 0.03

-- The gears' turns per shell, and how quickly they get there
local GEAR_TURN = 0.3
local GEAR_SPEED = 9

-- Bigger magazines get a mark every few shells, so the marks never crowd
local MAX_MARKS = 12
local MARK_WIDTH = 1.4
local MARK_COLOR = Color3.fromHex("3A2A1C")

local FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)
local COUNT_COLOR = Color3.fromHex("F1D4AC")
local EMPTY_COLOR = Color3.fromHex("FF5A52")

function AmmoDial.new(parent, layoutOrder)
    local self = setmetatable({}, AmmoDial)

    self.Frame = Instance.new("Frame")
    self.Frame.Name = "AmmoDial"
    self.Frame.BackgroundTransparency = 1
    self.Frame.Size = UDim2.fromScale(1, HEIGHT)
    self.Frame.LayoutOrder = layoutOrder
    self.Frame.Visible = false
    self.Frame.Parent = parent

    self.Ratio = Instance.new("UIAspectRatioConstraint")
    self.Ratio.DominantAxis = Enum.DominantAxis.Height
    self.Ratio.Parent = self.Frame

    self.Rig = nil
    self.Ammo = 0
    self.MaxAmmo = 0
    -- Share of a full gun the needle points at
    self.Shown = 1
    self.Speed = 0
    self.Turn = 0
    self.TurnGoal = 0
    self.Marks = {}
    self.Gears = {}

    return self
end

-- Sizes and places are in the dial's own pixels, the same as the sheet's
function AmmoDial:NewImage(name, rectName, x, y, zIndex)
    local rect = self.Rig.Rects[rectName]
    local size = self.Rig.HudDial.Size
    local image = Instance.new("ImageLabel")
    image.Name = name
    image.BackgroundTransparency = 1
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Position = UDim2.fromScale(x / size.X, y / size.Y)
    image.Size = UDim2.fromScale(rect[3] / size.X, rect[4] / size.Y)
    image.Image = self.Rig.ASSET_ID
    image.ImageRectOffset = Vector2.new(rect[1], rect[2])
    image.ImageRectSize = Vector2.new(rect[3], rect[4])
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.ZIndex = zIndex
    image.Parent = self.Frame

    return image
end

function AmmoDial:Build()
    for _, child in ipairs(self.Frame:GetChildren()) do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end

    local dial = self.Rig.HudDial
    self.Ratio.AspectRatio = dial.Size.X / dial.Size.Y
    self:NewImage("Plate", "HudPlate", dial.Size.X / 2, dial.Size.Y / 2, 1)
    self.Needle = self:NewImage("Needle", "HudNeedle", dial.Pivot.X, dial.Pivot.Y, 3)

    self.Gears = {}
    for _, place in ipairs(dial.Gears) do
        table.insert(self.Gears, self:NewImage("Gear", "HudGear", place.X, place.Y, 4))
    end

    local window = dial.Window
    self.Count = Instance.new("TextLabel")
    self.Count.Name = "Count"
    self.Count.BackgroundTransparency = 1
    self.Count.Position = UDim2.fromScale(window[1] / dial.Size.X, window[2] / dial.Size.Y)
    self.Count.Size = UDim2.fromScale(window[3] / dial.Size.X, window[4] / dial.Size.Y)
    self.Count.FontFace = FONT
    self.Count.TextScaled = true
    self.Count.ZIndex = 5
    self.Count.Parent = self.Frame

    self.Marks = {}
    self:DrawMarks()
    self:DrawCount()
end

function AmmoDial:GetAngle(share)
    local angles = self.Rig.HudDial.Angles

    return angles.Min + (angles.Max - angles.Min) * share
end

-- One mark per shell, from the first to a full gun; empty is the red end
function AmmoDial:DrawMarks()
    for _, mark in ipairs(self.Marks) do
        mark:Destroy()
    end
    self.Marks = {}

    local dial = self.Rig.HudDial
    local interval = math.ceil(self.MaxAmmo / MAX_MARKS)
    local middle = (dial.Marks.Min + dial.Marks.Max) / 2

    for shell = interval, self.MaxAmmo, math.max(interval, 1) do
        local degrees = self:GetAngle(shell / self.MaxAmmo)
        local angle = math.rad(degrees)
        local mark = Instance.new("Frame")
        mark.Name = "Mark"
        mark.BorderSizePixel = 0
        mark.BackgroundColor3 = MARK_COLOR
        mark.AnchorPoint = Vector2.new(0.5, 0.5)
        mark.Position = UDim2.fromScale((dial.Pivot.X + math.sin(angle) * middle) / dial.Size.X, (dial.Pivot.Y - math.cos(angle) * middle) / dial.Size.Y)
        mark.Size = UDim2.fromScale(MARK_WIDTH / dial.Size.X, (dial.Marks.Max - dial.Marks.Min) / dial.Size.Y)
        mark.Rotation = degrees
        mark.ZIndex = 2
        mark.Parent = self.Frame
        table.insert(self.Marks, mark)
    end
end

function AmmoDial:DrawCount()
    self.Count.Text = string.format("%d/%d", self.Ammo, self.MaxAmmo)
    self.Count.TextColor3 = self.Ammo > 0 and COUNT_COLOR or EMPTY_COLOR
end

function AmmoDial:SetAmmo(ammo, maxAmmo)
    if ammo == self.Ammo and maxAmmo == self.MaxAmmo then return end

    local isNewMax = maxAmmo ~= self.MaxAmmo
    self.TurnGoal += (ammo - self.Ammo) * GEAR_TURN
    self.Ammo = ammo
    self.MaxAmmo = maxAmmo

    if not self.Rig then return end
    if isNewMax then
        self:DrawMarks()
    end
    self:DrawCount()
end

function AmmoDial:Update(delta)
    delta = math.min(delta, 0.1)
    local goal = self.MaxAmmo > 0 and math.clamp(self.Ammo / self.MaxAmmo, 0, 1) or 0
    self.Turn += (self.TurnGoal - self.Turn) * (1 - math.exp(-GEAR_SPEED * delta))

    while delta > 0 do
        local step = math.min(delta, MAX_STEP)
        self.Speed += ((goal - self.Shown) * NEEDLE_STIFFNESS - self.Speed * NEEDLE_DAMPING) * step
        self.Shown += self.Speed * step
        delta -= step
    end

    self.Needle.Rotation = self:GetAngle(math.clamp(self.Shown, -NEEDLE_SLACK, 1 + NEEDLE_SLACK))
    for i, wheel in ipairs(self.Gears) do
        wheel.Rotation = self.Turn * 360 * (i % 2 == 0 and -1 or 1)
    end
end

function AmmoDial:IsVisible()
    return self.Frame.Visible
end

-- rig is the config of the skin whose dial to show, nil to put it away
function AmmoDial:Show(rig)
    self.Frame.Visible = rig ~= nil

    if not rig then
        if self.Connection then
            self.Connection:Disconnect()
            self.Connection = nil
        end
        return
    end

    if rig ~= self.Rig then
        self.Rig = rig
        self:Build()
    end
    if not self.Connection then
        self.Connection = RunService.RenderStepped:Connect(function(delta)
            self:Update(delta)
        end)
    end
end

return AmmoDial
