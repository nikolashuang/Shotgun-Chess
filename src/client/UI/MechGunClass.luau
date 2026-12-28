local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local GunEffectsConfig = require(ReplicatedStorage.Shared.Sprites.GunEffectsConfig)
local GunSkins = require(ReplicatedStorage.Shared.Skins.GunSkins)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)

local Smoke = GunEffectsConfig.Smoke

-- In seconds. Loading decides how long a reload lasts; these only fit the transformation around it
local FOLD_TIME = 0.62
local UNFOLD_TIME = 0.36
-- Wound up and squeezed tight for a moment before it bursts open
local WIND_TIME = 0.12
-- A shot in the middle of a reload throws the gun back together
local SNAP_TIME = 0.06
local CRANK_TIME = 0.34
-- How far parts spring past their place as they lock back together, as a share of their travel
local OVERSHOOT = 0.14
-- And how far they start the wrong way as they let go
local WINDUP = 0.07

-- Packed up, the gun turns upright on the screen, so its dial can be read, and grows a little
local BOX_SCALE = 1.2
local WIND_SQUEEZE = 0.1
-- Degrees the box rocks against each turn of the crank
local CRANK_ROCK = 4

-- In turns: the main gear's idle speed per second, its kick from a shot and how fast that dies down, and how far one
-- turn of the crank drives it
local IDLE_SPEED = 0.045
local SHOT_SPIN = 2.6
local SPIN_DRAG = 4.5
local GEAR_PER_CRANK = 0.75

-- In sprite pixels
local PISTON_STROKE = 3.2
local PISTON_TIME = 0.24
local FORE_STROKE = 4
local LOCK_JOLT = 1.4
local BEAT_JOLT = 0.8
local JOLT_TIME = 0.16
-- Where steam escapes from the packed gun, above its middle
local BOX_VENT_LIFT = 6

-- The needle hangs on a spring, so it swings past its mark and settles
local NEEDLE_STIFFNESS = 260
local NEEDLE_DAMPING = 17
local MAX_STEP = 1 / 60

local STEAM_LIMIT = 12
local STEAM_START_SIZE = 3
local STEAM_END_SIZE = 11
local STEAM_REACH = NumberRange.new(4, 9)
-- Puffs follow each other out of the vents, so it hisses instead of popping
local STEAM_GAP = 0.045
-- Seconds after a shot, so the hiss isn't lost in the bang
local SHOT_STEAM_DELAY = 0.25
local STEAM_RISE = 3
local STEAM_TIME = NumberRange.new(0.4, 0.75)
local STEAM_TRANSPARENCY = 0.1

local random = Random.new()
-- Every mechanical gun on screen, moved together by one connection that only runs while there are any
local live = {}
local connection = nil

-- A gun skin made of moving parts (Rig in SkinConfig): idling gears, a dial that follows its ammo, and a reload that
-- packs the whole gun into a box, cranks it and springs back open. It fills the frame it's given, which has the shape of
-- the gun's sprite; the parts and where they go come from the rig's config
local MechGunClass = {}

MechGunClass.__index = MechGunClass

local function StepAll(delta)
    delta = math.min(delta, 0.1)

    for i = #live, 1, -1 do
        local mech = live[i]

        if mech.isDestroyed then
            table.remove(live, i)
        elseif mech:IsShowing() then
            mech:Update(delta)
        end
    end

    if #live == 0 then
        connection:Disconnect()
        connection = nil
    end
end

local function Smooth(share)
    return share * share * (3 - 2 * share)
end

-- Each turn of the crank starts heavy and swings through
local function GetCrankTurn(crank)
    local whole = math.floor(crank)
    return whole + Smooth(crank - whole)
end

-- getRotation (optional) returns how far the frame is turned on screen in degrees, so steam still rises straight up
function MechGunClass.new(parent, gunName, skinName, getRotation)
    local self = setmetatable({}, MechGunClass)

    self.GunName = gunName
    self.SkinName = skinName
    self.Rig = GunSkins.GetRig(gunName, skinName)
    self.Gun = self.Rig.Guns[gunName]
    self.Sounds = GunSkins.GetSounds(gunName, skinName) or {}
    self.Steam = (GunSkins.GetEffects(gunName, skinName) or {}).Steam
    self.GetRotation = getRotation

    local rect = SpriteConfig.Rects[SpriteConfig.Guns[gunName].Rect]
    self.Width = rect[3]
    self.Height = rect[4]
    self.isFlipped = false
    self.Transparency = 0

    -- How collapsed the gun is (0 to 1), and whether it's meant to be
    self.Fold = 0
    self.isFolding = false
    self.UnfoldTime = UNFOLD_TIME
    -- Turns of the crank so far, and how many the loaded shells call for
    self.Crank = 0
    self.CrankGoal = 0
    -- Seconds left of being wound up
    self.WindLeft = 0
    self.Turn = random:NextNumber()
    self.Spin = 0
    self.PistonLeft = 0
    self.JoltLeft = 0
    self.JoltSize = 0
    -- The pump guns' slide, 0 to 1 (GunRigClass)
    self.Rack = 0
    -- Share of a full gun the needle points at; nil until the ammo is known
    self.Dial = nil
    self.DialGoal = 1
    -- What one shell is worth on it, and where it stood as the reload began
    self.DialShell = 1
    self.DialStart = 0
    self.DialSpeed = 0

    self.Frame = Instance.new("Frame")
    self.Frame.Name = "MechGun"
    self.Frame.BackgroundTransparency = 1
    self.Frame.Size = UDim2.fromScale(1, 1)
    self.Frame.ZIndex = parent.ZIndex
    self.Frame.Interactable = false

    self.Parts = {}
    for _, entry in ipairs(self.Gun.Parts) do
        local image = Instance.new("ImageLabel")
        image.Name = entry[1]
        image.BackgroundTransparency = 1
        image.AnchorPoint = Vector2.new(0.5, 0.5)
        image.Image = self.Rig.ASSET_ID
        image.ResampleMode = Enum.ResamplerMode.Pixelated
        image.ZIndex = entry[3]
        image.Interactable = false
        image.Parent = self.Frame

        table.insert(self.Parts, {
            Name = entry[1],
            Image = image,
            Rect = self.Rig.Rects[entry[2]],
            Window = self.Rig.Windows[entry[1]],
            X = entry[4],
            Y = entry[5],
            FoldX = entry[6],
            FoldY = entry[7],
            FoldRotation = entry[8],
            FoldScale = entry[9],
        })
    end

    -- The packed gun's middle, which it turns and grows around
    local sumX, sumY = 0, 0
    for _, part in ipairs(self.Parts) do
        if part.Name == "Upper" or part.Name == "Lower" then
            sumX += part.FoldX / 2
            sumY += part.FoldY / 2
        end
    end
    self.CenterX = sumX
    self.CenterY = sumY

    -- Puffs in the air: {Image, Start, Life, X, Y, DirectionX, DirectionY, Reach, Kind, Rotation}
    self.Puffs = {}

    self:SetFlipped(false)
    self:Draw()
    self.Frame.Parent = parent

    self.Frame.Destroying:Once(function()
        self.isDestroyed = true
    end)
    table.insert(live, self)
    if not connection then
        connection = RunService.RenderStepped:Connect(StepAll)
    end

    return self
end

-- Guns on closed screens hold still
function MechGunClass:IsShowing()
    if not self.Screen or not self.Frame:IsDescendantOf(self.Screen) then
        self.Screen = self.Frame:FindFirstAncestorOfClass("ScreenGui")
    end

    return self.Screen ~= nil and self.Screen.Enabled
end

-- Guns aimed left are drawn mirrored top to bottom, like every gun sprite
function MechGunClass:SetFlipped(isFlipped)
    self.isFlipped = isFlipped

    for _, part in ipairs(self.Parts) do
        local rect = part.Rect
        local y = isFlipped and self.Rig.MirrorHeight - rect[2] - rect[4] or rect[2]
        part.Image.ImageRectOffset = Vector2.new(rect[1], y)
        part.Image.ImageRectSize = Vector2.new(rect[3], rect[4])
    end
    self:Draw()
end

function MechGunClass:SetTransparency(transparency)
    self.Transparency = transparency

    for _, part in ipairs(self.Parts) do
        part.Image.ImageTransparency = transparency
    end
end

function MechGunClass:SetAmmo(ammo, maxAmmo)
    self.DialGoal = maxAmmo > 0 and math.clamp(ammo / maxAmmo, 0, 1) or 0
    self.DialShell = maxAmmo > 0 and 1 / maxAmmo or 1
    -- The first reading is where the needle already stands
    self.Dial = self.Dial or self.DialGoal
end

function MechGunClass:PlaySound(kind)
    SoundController.PlaySkinSound(self.Sounds[kind])
end

-- Throws the works round and lets off steam; a shot in the middle of a reload also slams the gun back together
function MechGunClass:Fire()
    self.isFolding = false
    self.Crank = math.ceil(self.Crank)
    self.CrankGoal = self.Crank
    self.WindLeft = 0
    self.UnfoldTime = SNAP_TIME
    self.Spin = SHOT_SPIN
    self.PistonLeft = PISTON_TIME

    task.delay(SHOT_STEAM_DELAY, function()
        if self.isDestroyed then return end
        self:LetOffSteam(self.Steam and self.Steam.FirePuffs or 0, "Vent")
    end)
end

function MechGunClass:BeginReload()
    self.isFolding = true
    self.UnfoldTime = UNFOLD_TIME
    self.WindLeft = WIND_TIME
    self.DialStart = math.min(self.Dial or self.DialGoal, self.DialGoal)
end

-- One turn of the crank for every shell
function MechGunClass:LoadShell()
    if not self.isFolding then
        self:BeginReload()
    end

    self.CrankGoal += 1
end

-- It springs open once the crank has caught up
function MechGunClass:EndReload()
    self.isFolding = false
end

function MechGunClass:Jolt(size)
    self.JoltLeft = JOLT_TIME
    self.JoltSize = size
end

function MechGunClass:Lock()
    self:Jolt(LOCK_JOLT)
    self.PistonLeft = PISTON_TIME

    if self.UnfoldTime == SNAP_TIME then return end
    self:PlaySound("Lock")
    self:LetOffSteam(self.Steam and self.Steam.LockPuffs or 0, "Steam")
end

-- sound (optional) is which of the skin's Sounds goes with it
function MechGunClass:LetOffSteam(count, sound)
    if count <= 0 or not self:IsShowing() then return end
    if sound then
        self:PlaySound(sound)
    end

    local isPacked = self.Fold > 0.5

    for i = 1, count do
        if #self.Puffs >= STEAM_LIMIT then return end

        local vent = self.Gun.Vents[(i - 1) % #self.Gun.Vents + 1]
        local image = Instance.new("ImageLabel")
        image.Name = "Steam"
        image.BackgroundTransparency = 1
        image.AnchorPoint = Vector2.new(0.5, 0.5)
        image.Image = GunEffectsConfig.ASSET_ID
        image.ImageRectSize = Vector2.new(Smoke.Size, Smoke.Size)
        image.ImageColor3 = Color3.fromHex(self.Steam.Color)
        image.ImageTransparency = 1
        image.ResampleMode = Enum.ResamplerMode.Pixelated
        image.ZIndex = 20
        image.Interactable = false
        image.Parent = self.Frame

        -- Straight out of the top of the gun, fanned a little
        local angle = math.rad(-90) + random:NextNumber(-0.7, 0.7)
        local up = self.isFlipped and -1 or 1
        table.insert(self.Puffs, {
            Image = image,
            Age = -(i - 1) * STEAM_GAP,
            Life = random:NextNumber(STEAM_TIME.Min, STEAM_TIME.Max),
            X = isPacked and self.CenterX or vent[1],
            Y = self:Mirror(isPacked and self.CenterY - BOX_VENT_LIFT or vent[2]),
            DirectionX = math.cos(angle),
            DirectionY = math.sin(angle) * up,
            Reach = random:NextNumber(STEAM_REACH.Min, STEAM_REACH.Max),
            Kind = random:NextInteger(0, Smoke.Kinds - 1),
            Rotation = random:NextInteger(0, 3) * 90,
        })
    end
end

-- Flips a height for guns aimed left
function MechGunClass:Mirror(y)
    return self.isFlipped and self.Height - y or y
end

function MechGunClass:UpdateSteam(delta)
    if #self.Puffs == 0 then return end

    -- Up on the screen, in the turned gun's own directions
    local rotation = math.rad(self.GetRotation and self.GetRotation() or 0)
    local upX, upY = -math.sin(rotation), -math.cos(rotation)

    for i = #self.Puffs, 1, -1 do
        local puff = self.Puffs[i]
        puff.Age += delta
        local share = puff.Age / puff.Life

        -- Not out of the vent yet
        if share < 0 then continue end

        if share >= 1 then
            puff.Image:Destroy()
            table.remove(self.Puffs, i)
            continue
        end

        local out = 1 - (1 - share) ^ 3
        local rise = STEAM_RISE * share * share
        local size = STEAM_START_SIZE + (STEAM_END_SIZE - STEAM_START_SIZE) * out
        local frame = math.min(math.floor(math.sqrt(share) * Smoke.Frames), Smoke.Frames - 1)
        local transparency = STEAM_TRANSPARENCY + (1 - STEAM_TRANSPARENCY) * share

        puff.Image.Position = UDim2.fromScale(
            (puff.X + puff.DirectionX * puff.Reach * out + upX * rise) / self.Width,
            (puff.Y + puff.DirectionY * puff.Reach * out + upY * rise) / self.Height
        )
        puff.Image.Size = UDim2.fromScale(size / self.Width, size / self.Height)
        puff.Image.Rotation = puff.Rotation
        puff.Image.ImageRectOffset = Vector2.new(Smoke.X + frame * Smoke.Pitch, Smoke.Y + puff.Kind * Smoke.Pitch)
        puff.Image.ImageTransparency = 1 - (1 - transparency) * (1 - self.Transparency)
    end
end

-- Whether it's packing or packed: it stays that way until every shell has had its turn of the crank
function MechGunClass:IsPacking()
    return self.isFolding or self.Crank < self.CrankGoal
end

function MechGunClass:UpdateFold(delta)
    local before = self.Fold

    if self:IsPacking() then
        self.Fold = math.min(before + delta / FOLD_TIME, 1)
    elseif before == 1 and self.WindLeft > 0 then
        self.WindLeft -= delta
    elseif before > 0 then
        self.Fold = math.max(before - delta / self.UnfoldTime, 0)

        if self.Fold == 0 then
            self:Lock()
        end
    end

    -- Something hits home, on the way in or out
    for _, beat in ipairs(self.Rig.Beats) do
        if (before < beat) ~= (self.Fold < beat) and self.UnfoldTime ~= SNAP_TIME then
            self:Jolt(BEAT_JOLT)
            self:PlaySound("Click")
        end
    end

    if self.Fold == 1 and self.Crank < self.CrankGoal then
        -- Catches up when shells load faster than it turns
        local pace = math.max(1, self.CrankGoal - self.Crank)
        local turnsBefore = math.floor(self.Crank)
        local isNewTurn = self.Crank == turnsBefore
        self.Crank = math.min(self.Crank + delta / CRANK_TIME * pace, self.CrankGoal)

        -- Heard as each turn begins, not as its shell loads: the first shells load while it's still packing
        if isNewTurn or (math.floor(self.Crank) > turnsBefore and self.Crank < self.CrankGoal) then
            self:PlaySound("Crank")
        end

        if math.floor(self.Crank) > turnsBefore then
            self:LetOffSteam(self.Steam and self.Steam.CrankPuffs or 0)
        end
    end
end

-- Through a reload the needle climbs with the crank, not ahead of it
function MechGunClass:GetDialGoal()
    if not self:IsPacking() then return self.DialGoal end

    local waiting = self.CrankGoal - GetCrankTurn(self.Crank)

    return math.max(self.DialGoal - waiting * self.DialShell, math.min(self.DialStart, self.DialGoal))
end

function MechGunClass:UpdateDial(delta)
    if not self.Dial then return end

    local goal = self:GetDialGoal()

    while delta > 0 do
        local step = math.min(delta, MAX_STEP)
        self.DialSpeed += ((goal - self.Dial) * NEEDLE_STIFFNESS - self.DialSpeed * NEEDLE_DAMPING) * step
        self.Dial += self.DialSpeed * step
        delta -= step
    end
end

function MechGunClass:Update(delta)
    self:UpdateFold(delta)
    self:UpdateDial(delta)

    self.Spin *= math.exp(-SPIN_DRAG * delta)
    self.Turn = (self.Turn + (IDLE_SPEED + self.Spin) * delta) % 60
    self.PistonLeft = math.max(self.PistonLeft - delta, 0)
    self.JoltLeft = math.max(self.JoltLeft - delta, 0)

    self:Draw()
    self:UpdateSteam(delta)
end

-- How far a part is into its own share of the collapse. It draws back a little before it goes, and opening up, springs
-- a little past its place
function MechGunClass:GetFoldShare(window)
    local share = math.clamp((self.Fold - window[1]) / (window[2] - window[1]), 0, 1)
    local slack = self:IsPacking() and WINDUP or OVERSHOOT

    return Smooth(share) - slack * math.sin(math.pi * share) * (1 - share)
end

-- Degrees that stand the packed gun upright on the screen. Guns aimed left are already half a turn round
function MechGunClass:GetUprightTurn()
    if not self.GetRotation then return 0 end

    local rotation = self.GetRotation() - (self.isFlipped and 180 or 0)

    return -((rotation + 180) % 360 - 180)
end

function MechGunClass:Draw()
    local rig = self.Rig
    local mirror = self.isFlipped and -1 or 1
    local crankTurn = GetCrankTurn(self.Crank)
    local mainTurn = self.Turn + crankTurn * GEAR_PER_CRANK
    local piston = math.max(math.sin(math.pi * self.PistonLeft / PISTON_TIME), 0.5 - 0.5 * math.cos(math.pi * 2 * crankTurn))
    local jolt = self.JoltSize * math.sin(math.pi * 3 * self.JoltLeft / JOLT_TIME) * self.JoltLeft / JOLT_TIME
    local dialAngles = rig.DialAngles
    local dial = math.clamp(self.Dial or 1, -0.04, 1.04)

    -- The whole box: upright, a little bigger, rocking with the crank and squeezed just before it bursts open
    local boxShare = Smooth(math.clamp((self.Fold - 0.3) / 0.5, 0, 1))
    local squeeze = 0
    if self.Fold == 1 and not self:IsPacking() then
        squeeze = WIND_SQUEEZE * math.sin(math.pi / 2 * math.clamp(1 - self.WindLeft / WIND_TIME, 0, 1))
    end
    local boxScale = 1 + (BOX_SCALE - 1 - squeeze) * boxShare
    local boxTurn = self:GetUprightTurn() * boxShare + CRANK_ROCK * math.sin(math.pi * 2 * crankTurn) * mirror
    local cos, sin = math.cos(math.rad(boxTurn)), math.sin(math.rad(boxTurn))
    local centerY = self:Mirror(self.CenterY)

    for _, part in ipairs(self.Parts) do
        local share = self:GetFoldShare(part.Window)
        local x = part.X + (part.FoldX - part.X) * share
        local y = part.Y + (part.FoldY - part.Y) * share
        local rotation = part.FoldRotation * share
        local scale = 1 + (part.FoldScale - 1) * share
        local ratio = rig.GearRatios[part.Name]

        if ratio then
            rotation += mainTurn * ratio * 360 + (rig.GearOffsets[part.Name] or 0)
        elseif part.Name == "Needle" then
            rotation += dialAngles.Min + (dialAngles.Max - dialAngles.Min) * dial
        elseif part.Name == "Crank" then
            local rest = rig.CrankRest
            rotation += rest.Rotation * (1 - share) + crankTurn * 360
            scale = rest.Scale + (part.FoldScale - rest.Scale) * share
        elseif part.Name == "Rod" then
            x -= PISTON_STROKE * piston
        elseif part.Name == "Fore" then
            x -= FORE_STROKE * self.Rack
        end

        local offsetX = (x + jolt - self.CenterX) * boxScale
        local offsetY = (self:Mirror(y) - centerY) * boxScale
        scale *= boxScale

        local image = part.Image
        image.Position = UDim2.fromScale(
            (self.CenterX + offsetX * cos - offsetY * sin) / self.Width,
            (centerY + offsetX * sin + offsetY * cos) / self.Height
        )
        image.Size = UDim2.fromScale(part.Rect[3] / rig.Detail * scale / self.Width, part.Rect[4] / rig.Detail * scale / self.Height)
        image.Rotation = rotation * mirror + boxTurn
    end
end

function MechGunClass:Destroy()
    self.Frame:Destroy()
end

return MechGunClass
