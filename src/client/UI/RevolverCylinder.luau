local TweenService = game:GetService("TweenService")

local AtlasImage = require(script.Parent.AtlasImage)

-- Quickdraw's ammo on the HUD: the revolver's cylinder seen from behind, chamber 1 at the top and the rest clockwise.
-- A shot empties the top chamber and rolls the next one up. The cylinder looks the same every 60 degrees,
-- so once a roll ends it snaps back and is redrawn with one bullet fewer, staying pixel-crisp
local RevolverCylinder = {}
RevolverCylinder.__index = RevolverCylinder

local CHAMBERS = 6
-- Chamber centers and the bullets' size as a share of the cylinder sprite (build_sidearms.py: 7 px out on a 29 px sprite)
local CHAMBER_DISTANCE = 7 / 29
local BULLET_SIZE = 9 / 29
-- Height against the ammo bar, a little taller than the shells
local HEIGHT = 1.2
local ROLL_TIME = 0.12
-- A Reload: the cock plays first, then the cylinder spins these many turns (easing to a stop) while the bullets drop in
local RELOAD_DELAY = 0.35
local SPIN_TIME = 0.6
local SPIN_TURNS = 2
-- Seconds between bullets dropping in on a Reload
local LOAD_DELAY = 0.12
local POP_TIME = 0.2
local POP_START_SCALE = 0.4

-- Seconds from a Reload to the cylinder starting to spin, so the spin sound can start with it
RevolverCylinder.RELOAD_DELAY = RELOAD_DELAY

function RevolverCylinder.new(parent, layoutOrder)
    local self = setmetatable({}, RevolverCylinder)

    self.Image = AtlasImage.New("RevolverCylinder", "RevolverCylinder")
    self.Image.Size = UDim2.fromScale(1, HEIGHT)
    self.Image.UIAspectRatioConstraint.DominantAxis = Enum.DominantAxis.Height
    self.Image.LayoutOrder = layoutOrder
    self.Image.Visible = false
    self.Image.Parent = parent

    self.Bullets = {}

    for i = 1, CHAMBERS do
        local angle = math.rad(-90 + (i - 1) * 360 / CHAMBERS)
        local bullet = AtlasImage.New("Bullet" .. i, "RevolverBullet")
        bullet.AnchorPoint = Vector2.new(0.5, 0.5)
        bullet.Position = UDim2.fromScale(0.5 + CHAMBER_DISTANCE * math.cos(angle), 0.5 + CHAMBER_DISTANCE * math.sin(angle))
        bullet.Size = UDim2.fromScale(BULLET_SIZE, BULLET_SIZE)
        bullet.Parent = self.Image

        local scale = Instance.new("UIScale")
        scale.Parent = bullet

        table.insert(self.Bullets, bullet)
    end

    -- Bullets the HUD is heading for; animations in flight catch up to it
    self.Target = nil
    self.Token = 0
    self.Roll = nil

    return self
end

function RevolverCylinder:IsVisible()
    return self.Image.Visible
end

function RevolverCylinder:SetVisible(isVisible)
    self.Image.Visible = isVisible
end

-- The first count chambers, from the top clockwise, hold a bullet
function RevolverCylinder:Draw(count)
    for i, bullet in ipairs(self.Bullets) do
        bullet.Visible = i <= count
        bullet.UIScale.Scale = 1
    end
end

function RevolverCylinder:Stop()
    self.Token += 1

    if self.Roll then
        self.Roll:Cancel()
        self.Roll = nil
    end

    self.Image.Rotation = 0
end

-- Fewer bullets roll the cylinder once per shot; more pop in one at a time on a Reload, or just appear otherwise
function RevolverCylinder:Set(count, isReloading)
    if count == self.Target then return end

    local from = self.Target
    self.Target = count
    self:Stop()

    if not from then
        self:Draw(count)
        return
    end

    self:Draw(from)
    local token = self.Token

    if count < from then
        task.spawn(function()
            for shown = from, count + 1, -1 do
                self.Bullets[1].Visible = false

                self.Roll = TweenService:Create(self.Image, TweenInfo.new(ROLL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Rotation = -360 / CHAMBERS})
                self.Roll:Play()
                self.Roll.Completed:Wait()
                if self.Token ~= token then return end

                self.Roll = nil
                self.Image.Rotation = 0
                self:Draw(shown - 1)
            end
        end)
    elseif isReloading then
        task.spawn(function()
            task.wait(RELOAD_DELAY)
            if self.Token ~= token then return end

            -- Whole turns, so the cylinder ends where it started
            self.Roll = TweenService:Create(self.Image, TweenInfo.new(SPIN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Rotation = -360 * SPIN_TURNS})
            self.Roll:Play()
            self.Roll.Completed:Connect(function(state)
                if state ~= Enum.PlaybackState.Completed or self.Token ~= token then return end

                self.Roll = nil
                self.Image.Rotation = 0
            end)

            for i = from + 1, count do
                task.wait(LOAD_DELAY)
                if self.Token ~= token then return end

                local bullet = self.Bullets[i]
                bullet.Visible = true
                bullet.UIScale.Scale = POP_START_SCALE
                TweenService:Create(bullet.UIScale, TweenInfo.new(POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
            end
        end)
    else
        self:Draw(count)
    end
end

return RevolverCylinder
