local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local GunPartsConfig = require(ReplicatedStorage.Shared.Sprites.GunPartsConfig)
local GunSkins = require(ReplicatedStorage.Shared.Skins.GunSkins)
local SpeedController = require(script.Parent.Parent.Controllers.SpeedController)
local MechGunClass = require(script.Parent.MechGunClass)

local PIXEL = SpriteConfig.CELL_TILES / SpriteConfig.CELL

-- The pivot is a square this many tiles wide, centered on the King's hand
local PIVOT_TILES = 2
local REVOLVER_HOLD = Vector2.new(0.7, 0.53)
-- Shotguns sit closer in against the King's body than the revolver
local SHOTGUN_HOLD = Vector2.new(0.55, 0.55)
-- Held shotguns (and the Winchester) are drawn smaller than the sprite's pixel scale
local SHOTGUN_SCALE = 0.8
-- The Gunslinger's revolver is drawn in full detail, then shrunk to sit in proportion with the King
local REVOLVER_SCALE = 0.55

-- In tiles and seconds
local KICK = 0.12
local KICK_TIME = 0.15

-- The Ronin's katana: degrees a swing starts behind the aim and ends past it, and tiles a thrust reaches
local SWING_START = 75
local SWING_END = -65
local SWING_TIME = 0.12
local SWING_RETURN_TIME = 0.14
local THRUST_REACH = 0.75
local THRUST_TIME = 0.07
local THRUST_RETURN_TIME = 0.16

-- Pump guns tilt up and rack the slide once the shot's kick has settled; angles in degrees
local RACK_DELAY = 0.2
local RACK_TILT = 25
local RACK_TILT_TIME = 0.08
local RACK_SLIDE_TIME = 0.07

-- Reloads: pump guns tilt up while shells go in underneath, break actions tip down and drop their barrels
local PUMP_RELOAD_TILT = 30
local BREAK_RELOAD_TILT = -10
local BREAK_ANGLE = 35
local POSE_TIME = 0.12
local CLOSE_TIME = 0.08
local SHELL_TIME = 0.16
-- Pixels a shell travels into the gun
local SHELL_TRAVEL = 6

local spriteNames = {}
for name, sprite in pairs(SpriteConfig.Guns) do
    spriteNames[sprite] = name
end

local function NewFrame(name, parent, zIndex)
    local frame = Instance.new("Frame")
    frame.Name = name
    frame.BackgroundTransparency = 1
    frame.BorderSizePixel = 0
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    frame.Position = UDim2.fromScale(0.5, 0.5)
    frame.Size = UDim2.fromScale(1, 1)
    frame.ZIndex = zIndex or 4
    frame.Interactable = false
    frame.Parent = parent
    return frame
end

-- A box of the sprite canvas (width by height pixels), placed by its top-left pixel corner
local function PlaceBox(gui, x, y, w, h, width, height)
    gui.AnchorPoint = Vector2.zero
    gui.Position = UDim2.fromScale(x / width, y / height)
    gui.Size = UDim2.fromScale(w / width, h / height)
end

-- One piece of a gun sprite: the pixels at x, y inside source {AssetId, X, Y, Detail, Width, Height}
-- Everything is in sprite pixels but the source's X and Y; a skin's sheet has Detail pixels for each of them
local function NewPiece(parent, source, x, y, w, h, zIndex)
    local image = Instance.new("ImageLabel")
    image.Name = "Piece"
    image.BackgroundTransparency = 1
    image.Image = source.AssetId
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.ImageRectOffset = Vector2.new(source.X + x * source.Detail, source.Y + y * source.Detail)
    image.ImageRectSize = Vector2.new(w * source.Detail, h * source.Detail)
    image.ZIndex = zIndex or 4
    image.Interactable = false
    image.Parent = parent
    PlaceBox(image, x, y, w, h, source.Width, source.Height)
    return image
end

-- colors swaps the box's color for the skin's
local function NewBox(parent, box, width, height, zIndex, colors)
    local frame = NewFrame("Box", parent, zIndex)
    frame.BackgroundTransparency = 0
    frame.BackgroundColor3 = Color3.fromHex(colors and colors[box[5]] or box[5])
    PlaceBox(frame, box[1], box[2], box[3], box[4], width, height)
    return frame
end

-- The sprite canvas minus one cut-out box, as up to four boxes
local function CutOut(width, height, cut)
    local x, y, w, h = cut[1], cut[2], cut[3], cut[4]
    local boxes = {
        {0, 0, width, y},
        {0, y + h, width, height - y - h},
        {0, y, x, h},
        {x + w, y, width - x - w, h},
    }
    local kept = {}

    for _, box in ipairs(boxes) do
        if box[3] > 0 and box[4] > 0 then
            table.insert(kept, box)
        end
    end

    return kept
end

-- A gun held in a King's hand: aims with Pose, and animates its shots and reloads
-- Pump guns rack their slide after a shot; break actions drop their barrels to load
local GunRigClass = {}

GunRigClass.__index = GunRigClass

function GunRigClass.GetScale(sprite)
    return sprite == SpriteConfig.Guns.Revolver and REVOLVER_SCALE or SHOTGUN_SCALE
end

function GunRigClass.GetHold(sprite)
    return sprite == SpriteConfig.Guns.Revolver and REVOLVER_HOLD or SHOTGUN_HOLD
end

-- {X, Y, Width, Height} of a gun's sprite; the katana has a sheet of its own, so its rects come with it
function GunRigClass.GetRect(sprite, isFlipped)
    local rect = isFlipped and sprite.FlippedRect or sprite.Rect
    return sprite.AssetId and rect or SpriteConfig.Rects[rect]
end

function GunRigClass.new(rig, sprite, skinName)
    local self = setmetatable({}, GunRigClass)

    self.Pivot = NewFrame("GunPivot", rig)
    self.Pivot.Size = UDim2.fromScale(PIVOT_TILES, PIVOT_TILES)
    -- Turns around the hand on top of the aim, for tilting the gun up
    self.Tilt = NewFrame("GunTilt", self.Pivot)
    -- The sprite's canvas, anchored on the grip; its pieces are rebuilt whenever the sprite or facing changes
    self.Image = NewFrame("Shotgun", self.Tilt)
    self.Pieces = nil
    -- Takes the pieces' place for skins made of moving parts
    self.Mech = nil
    self.Ammo = 1
    self.MaxAmmo = 1

    self.Slide = nil
    self.Hinge = nil
    self.Shell = nil

    self.Sprite = nil
    self.SkinName = skinName
    self.Action = nil
    self.isFlipped = false

    -- Degrees the muzzle is lifted, how far the slide is racked back and the barrels are open (0 to 1)
    self.TiltValue = Instance.new("NumberValue")
    self.SlideValue = Instance.new("NumberValue")
    self.BreakValue = Instance.new("NumberValue")
    for _, value in pairs({self.TiltValue, self.SlideValue, self.BreakValue}) do
        value.Parent = self.Pivot
        value.Changed:Connect(function()
            self:Apply()
        end)
    end

    self.Pivot:GetAttributeChangedSignal("GunTransparency"):Connect(function()
        self:ApplyFade()
    end)

    self.isReloading = false
    self.isReloadPosed = false
    self.LoadedShells = 0
    -- Bumped by every new animation so older ones stop
    self.Token = 0

    self:Pose(sprite, 0)

    return self
end

function GunRigClass:FlipY(y, h)
    local height = SpriteConfig.Rects[self.Sprite.Rect][4]
    return self.isFlipped and height - y - h or y
end

function GunRigClass:DrawSprite()
    local sprite = self.Sprite
    local name = spriteNames[sprite]
    local parts = name and GunPartsConfig.Guns[name]
    local rect = GunRigClass.GetRect(sprite, self.isFlipped)
    local width, height = rect[3], rect[4]
    local pixel = PIXEL * GunRigClass.GetScale(sprite)

    local art = name and GunSkins.GetArt(name, self.SkinName, self.isFlipped)
        or {AssetId = sprite.AssetId or SpriteConfig.ASSET_ID, X = rect[1], Y = rect[2], Detail = 1}
    local source = {AssetId = art.AssetId, X = art.X, Y = art.Y, Detail = art.Detail, Width = width, Height = height}

    self.Action = parts and parts.Action
    self.Parts = parts

    local grip = sprite.Grip
    local gripY = self.isFlipped and height - grip.Y or grip.Y
    self.Image.AnchorPoint = Vector2.new(grip.X / width, gripY / height)
    self.Image.Size = UDim2.fromScale(width * pixel / PIVOT_TILES, height * pixel / PIVOT_TILES)

    -- Turning around keeps the moving gun as it is, mid-reload too
    if self.Mech and self.Mech.GunName == name and self.Mech.SkinName == self.SkinName then
        self.Mech:SetFlipped(self.isFlipped)
        return
    end

    if self.Pieces then
        self.Pieces:Destroy()
    end
    self.Slide = nil
    self.Hinge = nil
    self.Shell = nil
    self.Mech = nil

    if name and GunSkins.GetRig(name, self.SkinName) then
        self.Mech = MechGunClass.new(self.Image, name, self.SkinName, function()
            return self.Pivot.Rotation + self.Tilt.Rotation
        end)
        self.Mech:SetFlipped(self.isFlipped)
        self.Mech:SetAmmo(self.Ammo, self.MaxAmmo)
        self.Pieces = self.Mech.Frame
        self:ApplyFade()
        return
    end

    self.Pieces = NewFrame("Pieces", self.Image)

    if not parts then
        NewPiece(self.Pieces, source, 0, 0, width, height)
        self:ApplyFade()
        return
    end

    local shellParent = self.Pieces
    local shellScale = 1

    if parts.Action == "Pump" then
        local cut = parts.Slide
        local slideY = self:FlipY(cut[2], cut[4])

        for _, box in ipairs(CutOut(width, height, {cut[1], slideY, cut[3], cut[4]})) do
            NewPiece(self.Pieces, source, box[1], box[2], box[3], box[4])
        end
        for _, patch in ipairs(parts.Patches) do
            NewBox(self.Pieces, {patch[1], self:FlipY(patch[2], patch[4]), patch[3], patch[4], patch[5]}, width, height, nil, art.Colors)
        end

        self.Slide = NewFrame("Slide", self.Pieces, 5)
        PlaceBox(self.Slide, cut[1], slideY, cut[3], cut[4], width, height)
        local slideSource = {
            AssetId = art.AssetId,
            X = art.X + cut[1] * art.Detail,
            Y = art.Y + slideY * art.Detail,
            Detail = art.Detail,
            Width = cut[3],
            Height = cut[4],
        }
        local slideImage = NewPiece(self.Slide, slideSource, 0, 0, cut[3], cut[4], 5)
        slideImage.Name = "SlideImage"
        for _, mark in ipairs(parts.SlideMarks or {}) do
            local markY = self.isFlipped and cut[4] - mark[2] - mark[4] or mark[2]
            NewBox(self.Slide, {mark[1], markY, mark[3], mark[4], mark[5]}, cut[3], cut[4], 5, art.Colors)
        end
    else
        local hingeX = parts.Hinge.X
        local hingeY = self.isFlipped and height - parts.Hinge.Y or parts.Hinge.Y

        NewPiece(self.Pieces, source, 0, 0, hingeX, height)

        -- A frame twice the canvas, centered on the hinge, so turning it swings the barrels around the hinge
        self.Hinge = NewFrame("Hinge", self.Pieces)
        self.Hinge.Position = UDim2.fromScale(hingeX / width, hingeY / height)
        self.Hinge.Size = UDim2.fromScale(2, 2)

        local barrels = NewPiece(self.Hinge, source, hingeX, 0, width - hingeX, height)
        barrels.Position = UDim2.fromScale(0.5, 0.5 - hingeY / height / 2)
        barrels.Size = UDim2.fromScale((width - hingeX) / width / 2, 1 / 2)

        shellParent = self.Hinge
        shellScale = 2
    end

    local shellSize = GunPartsConfig.Shell.Size
    self.Shell = NewFrame("Shell", shellParent, 6)
    self.Shell.Size = UDim2.fromScale(shellSize.X / width / shellScale, shellSize.Y / height / shellScale)
    self.Shell.Visible = false
    for _, box in ipairs(GunPartsConfig.Shell.Boxes) do
        NewBox(self.Shell, box, shellSize.X, shellSize.Y, 6)
    end

    self:Apply()

    self:ApplyFade()
end

-- See-through along with a hidden King (PieceRigClass:SetHidden sets GunTransparency on the pivot). Redrawing the sprite
-- makes new pieces, so it's put back on them every time
function GunRigClass:ApplyFade()
    local transparency = self.Pivot:GetAttribute("GunTransparency") or 0

    if self.Mech then
        self.Mech:SetTransparency(transparency)
        return
    end

    for _, piece in ipairs(self.Pieces:GetDescendants()) do
        if piece:IsA("ImageLabel") then
            piece.ImageTransparency = transparency
        elseif piece:IsA("Frame") and piece.BackgroundTransparency < 1 then
            piece.BackgroundTransparency = transparency
        end
    end
end

-- The flipped sprite is mirrored top to bottom, so "up" on the gun turns the other way
function GunRigClass:Apply()
    local up = self.isFlipped and 1 or -1

    self.Tilt.Rotation = up * self.TiltValue.Value

    if self.Mech then
        self.Mech.Rack = self.SlideValue.Value
    end

    if self.Hinge then
        self.Hinge.Rotation = -up * BREAK_ANGLE * self.BreakValue.Value
    end

    if self.Slide then
        local width = SpriteConfig.Rects[self.Sprite.Rect][3]
        local cut = self.Parts.Slide
        local x = cut[1] - self.Parts.SlideBack * self.SlideValue.Value
        self.Slide.Position = UDim2.fromScale(x / width, self.Slide.Position.Y.Scale)
    end
end

function GunRigClass:Pose(sprite, angle)
    local isFlipped = math.cos(angle) < 0
    self.Angle = angle

    if sprite ~= self.Sprite or isFlipped ~= self.isFlipped then
        -- A new gun (the revolver) starts out of any animation
        if sprite ~= self.Sprite then
            self:Reset()
        end
        self.Sprite = sprite
        self.isFlipped = isFlipped
        self:DrawSprite()
    end

    local hold = GunRigClass.GetHold(sprite)
    self.Pivot.Position = UDim2.fromScale(isFlipped and 1 - hold.X or hold.X, hold.Y)
    self.Pivot.Rotation = -math.deg(angle)
end

-- Redraws the gun in another skin; its pose and any animation carry on
function GunRigClass:SetSkin(skinName)
    if skinName == self.SkinName then return end

    self.SkinName = skinName
    self:DrawSprite()
end

-- What a skin's ammo dial reads
function GunRigClass:SetAmmo(ammo, maxAmmo)
    self.Ammo = ammo
    self.MaxAmmo = maxAmmo

    if self.Mech then
        self.Mech:SetAmmo(ammo, maxAmmo)
    end
end

function GunRigClass:SetVisible(isVisible)
    self.Image.Visible = isVisible
end

-- Stops every animation and puts the gun back to rest
function GunRigClass:Reset()
    self.Token += 1
    self.isReloadPosed = false
    if self.Shell then
        self.Shell.Visible = false
    end
    self.TiltValue.Value = 0
    self.SlideValue.Value = 0
    self.BreakValue.Value = 0
end

-- Tweens one of the gun's values, then waits for it; false once a newer animation has taken over
function GunRigClass:Step(token, value, target, duration)
    TweenService:Create(value, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Value = target}):Play()
    task.wait(duration)

    return token == self.Token
end

function GunRigClass:Kick()
    self.Image.Position = UDim2.fromScale(0.5 - KICK / PIVOT_TILES, 0.5)

    TweenService:Create(self.Image, TweenInfo.new(SpeedController.Scale(KICK_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Position = UDim2.fromScale(0.5, 0.5),
    }):Play()
end

-- Firing cuts off any reload pose; pump guns then tilt up and rack the slide before aiming again
-- shouldRack is false for blasts that don't cycle the gun (Knife swings, the revolver)
-- The katana doesn't fire: its swings and thrusts are played by Swing and Thrust
function GunRigClass:Fire(shouldRack)
    if self.Sprite.IsBlade then return end

    self:Reset()
    self:Kick()

    if self.Mech and shouldRack then
        self.Mech:Fire()
    end

    if not shouldRack or self.Action ~= "Pump" then return end

    local token = self.Token

    task.spawn(function()
        task.wait(SpeedController.Scale(RACK_DELAY))
        if token ~= self.Token then return end

        if not self:Step(token, self.TiltValue, RACK_TILT, SpeedController.Scale(RACK_TILT_TIME)) then return end
        if not self:Step(token, self.SlideValue, 1, SpeedController.Scale(RACK_SLIDE_TIME)) then return end
        if not self:Step(token, self.SlideValue, 0, SpeedController.Scale(RACK_SLIDE_TIME)) then return end
        self:Step(token, self.TiltValue, 0, SpeedController.Scale(RACK_TILT_TIME))
    end)
end

-- The katana sweeps across the aim, then comes back to it
function GunRigClass:Swing()
    self:Reset()
    self.TiltValue.Value = SWING_START

    local token = self.Token

    task.spawn(function()
        if not self:Step(token, self.TiltValue, SWING_END, SpeedController.Scale(SWING_TIME)) then return end
        self:Step(token, self.TiltValue, 0, SpeedController.Scale(SWING_RETURN_TIME))
    end)
end

function GunRigClass:Thrust()
    self:Reset()

    local token = self.Token
    local rest = UDim2.fromScale(0.5, 0.5)
    TweenService:Create(self.Image, TweenInfo.new(SpeedController.Scale(THRUST_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Position = rest + UDim2.fromScale(THRUST_REACH / PIVOT_TILES, 0),
    }):Play()

    task.delay(SpeedController.Scale(THRUST_TIME), function()
        if token ~= self.Token then
            self.Image.Position = rest
            return
        end

        TweenService:Create(self.Image, TweenInfo.new(SpeedController.Scale(THRUST_RETURN_TIME)), {Position = rest}):Play()
    end)
end

function GunRigClass:PoseReload()
    self.Token += 1
    self.isReloadPosed = true

    if self.Action == "Break" then
        TweenService:Create(self.TiltValue, TweenInfo.new(POSE_TIME), {Value = BREAK_RELOAD_TILT}):Play()
        TweenService:Create(self.BreakValue, TweenInfo.new(POSE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Value = 1}):Play()
    else
        TweenService:Create(self.TiltValue, TweenInfo.new(POSE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Value = PUMP_RELOAD_TILT}):Play()
    end
end

function GunRigClass:BeginReload()
    self.isReloading = true
    self.LoadedShells = 0

    if self.Mech then
        self:Reset()
        self.Mech:BeginReload()
        return
    end

    self:PoseReload()
end

-- One shell goes in; a shot mid-reload put the gun back up, so it goes back into the reload pose first
function GunRigClass:LoadShell()
    if not self.isReloading then return end

    if self.Mech then
        self.Mech:LoadShell()
        return
    end

    local delay = 0
    if not self.isReloadPosed then
        self:PoseReload()
        delay = POSE_TIME
    end

    self.LoadedShells += 1

    local parts = self.Parts
    if not parts or not self.Shell then return end

    local token = self.Token
    local shellIndex = self.LoadedShells
    local rect = SpriteConfig.Rects[self.Sprite.Rect]
    local width, height = rect[3], rect[4]
    local shellSize = GunPartsConfig.Shell.Size
    local startPosition, endPosition

    if parts.Action == "Break" then
        -- Slides along the open barrel into its chamber; the shell is a child of the hinge
        local chamber = parts.Chambers[(shellIndex - 1) % #parts.Chambers + 1]
        local chamberY = self.isFlipped and height - chamber.Y or chamber.Y
        local hingeY = self.isFlipped and height - parts.Hinge.Y or parts.Hinge.Y
        local function ToHinge(x, y)
            return UDim2.fromScale((x - parts.Hinge.X) / width / 2 + 0.5, (y - shellSize.Y / 2 - hingeY) / height / 2 + 0.5)
        end

        startPosition = ToHinge(chamber.X - SHELL_TRAVEL - shellSize.X, chamberY)
        endPosition = ToHinge(chamber.X - shellSize.X + 1, chamberY)
    else
        -- Pushed up into the loading port under the gun
        local portY = self.isFlipped and height - parts.LoadPort.Y or parts.LoadPort.Y
        local down = self.isFlipped and -1 or 1
        local x = (parts.LoadPort.X - shellSize.X / 2) / width

        startPosition = UDim2.fromScale(x, (portY - shellSize.Y / 2 + down * SHELL_TRAVEL) / height)
        endPosition = UDim2.fromScale(x, (portY - shellSize.Y / 2) / height)
    end

    task.delay(delay, function()
        if token ~= self.Token or not self.Shell then return end

        local shell = self.Shell
        shell.AnchorPoint = Vector2.zero
        shell.Position = startPosition
        shell.Visible = true
        TweenService:Create(shell, TweenInfo.new(SHELL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Position = endPosition}):Play()

        task.wait(SHELL_TIME)
        if token ~= self.Token then return end
        shell.Visible = false
    end)
end

-- Closes the barrels or lowers the gun once the last shell is in
function GunRigClass:EndReload()
    self.isReloading = false

    if self.Mech then
        self.Mech:EndReload()
        return
    end
    if not self.isReloadPosed then return end

    self.isReloadPosed = false
    self.Token += 1
    local token = self.Token

    task.spawn(function()
        -- Lets the last shell finish going in
        task.wait(SHELL_TIME)
        if token ~= self.Token then return end

        if self.Shell then
            self.Shell.Visible = false
        end
        if self.Action == "Break" then
            if not self:Step(token, self.BreakValue, 0, CLOSE_TIME) then return end
        end
        self:Step(token, self.TiltValue, 0, POSE_TIME)
    end)
end

return GunRigClass
