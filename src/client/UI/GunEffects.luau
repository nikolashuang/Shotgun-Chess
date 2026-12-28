local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local GunEffectsConfig = require(ReplicatedStorage.Shared.Sprites.GunEffectsConfig)
local BoardClip = require(script.Parent.BoardClip)

local Smoke = GunEffectsConfig.Smoke
local Flash = GunEffectsConfig.Flash

-- Sizes and distances are in tiles, times in seconds
local PIXEL = SpriteConfig.CELL_TILES / SpriteConfig.CELL

-- Smoke lies over the tiles but under the marks, pieces and health bars; the flash and sparks play over the pieces
local SMOKE_Z = 1
local FIRE_Z = 5

-- The most on the board at once, however many Kings are shooting; past this the oldest go first
local MAX_PUFFS = 36
local MAX_SPARKS = 48

local FLASH_SCALE = 0.8

local SMOKE_START_SIZE = 0.6
local SMOKE_END_SIZE = 1.7
local SMOKE_SPREAD = math.rad(50)
local SMOKE_REACH = NumberRange.new(0.2, 1.35)
local SMOKE_RISE = NumberRange.new(0.35, 0.7)
local SMOKE_TURN = 35
-- See-through even at its thickest, and it holds that for this share of its life before fading
local SMOKE_TRANSPARENCY = 0.45
local SMOKE_HOLD = 0.25

local SPARK_SIZE = NumberRange.new(0.05, 0.09)
local SPARK_REACH = NumberRange.new(0.15, 0.45)
local SPARK_TIME = NumberRange.new(0.2, 0.35)
local MUZZLE_SPARK_SPREAD = 1.1
local IMPACT_SPARK_SPREAD = 1.3
-- Hot metal sparks (a CoolColor) fly further as thin streaks, drop, and cool as they go
local HOT_SPARK_REACH = NumberRange.new(0.35, 0.95)
local HOT_SPARK_TIME = NumberRange.new(0.25, 0.5)
local HOT_SPARK_LENGTH = NumberRange.new(0.12, 0.24)
local HOT_SPARK_WIDTH = 0.05
local HOT_SPARK_DROP = 0.45

-- A spent projectile bounces off what it hit, hops and tumbles away
local BOUNCE_REACH = NumberRange.new(0.3, 0.65)
local BOUNCE_TIME = NumberRange.new(0.4, 0.55)
local BOUNCE_HOP = 0.3
local BOUNCE_DROP = 0.35
local BOUNCE_SPREAD = 0.8
local BOUNCE_TURN = 540

local board = nil
local random = Random.new()
-- Layer name -> its frame on the board, made when first needed so it's drawn over the tiles
local layers = {}
-- Everything playing, oldest first: {Gui, Start, Life, Update}
local puffs = {}
local sparks = {}
local flashes = {}
local connection = nil

-- The firing effects of gun skins that have any (GunSkins.GetEffects): only looks, on this player's screen
local GunEffects = {}

local function ToBoardUDim(x, y)
    return UDim2.fromScale(x / BoardConfig.SIZE, 1 - y / BoardConfig.SIZE)
end

local function Between(range)
    return random:NextNumber(range.Min, range.Max)
end

local function GetLayer(name, zIndex)
    if not layers[name] then
        layers[name] = BoardClip.New(board, name, zIndex)
    end

    return layers[name]
end

local function StepList(list, now)
    for i = #list, 1, -1 do
        local effect = list[i]
        local share = (now - effect.Start) / effect.Life

        if share >= 1 then
            effect.Gui:Destroy()
            table.remove(list, i)
        elseif share >= 0 then
            effect.Update(share)
        end
    end
end

-- Runs only while something is playing
local function Step()
    local now = time()
    StepList(puffs, now)
    StepList(sparks, now)
    StepList(flashes, now)

    if #puffs + #sparks + #flashes == 0 then
        connection:Disconnect()
        connection = nil
    end
end

local function Add(list, limit, gui, life, update)
    if #list >= limit then
        list[1].Gui:Destroy()
        table.remove(list, 1)
    end

    update(0)
    table.insert(list, {Gui = gui, Start = time(), Life = life, Update = update})

    if not connection then
        connection = RunService.RenderStepped:Connect(Step)
    end
end

local function NewImage(name, parent, color, transparency)
    local image = Instance.new("ImageLabel")
    image.Name = name
    image.BackgroundTransparency = 1
    image.Image = GunEffectsConfig.ASSET_ID
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.ImageColor3 = color
    image.ImageTransparency = transparency
    image.Interactable = false
    image.Parent = parent

    return image
end

-- colors {Color, CoreColor}; x, y is the barrel's tip on the board
local function PlayFlash(colors, x, y, angle)
    -- Centered on the muzzle, so turning it swings the fire around the barrel's tip
    local pivot = Instance.new("Frame")
    pivot.Name = "MuzzleFlash"
    pivot.BackgroundTransparency = 1
    pivot.AnchorPoint = Vector2.new(0.5, 0.5)
    pivot.Position = ToBoardUDim(x, y)
    pivot.Size = UDim2.fromScale(1 / BoardConfig.SIZE, 1 / BoardConfig.SIZE)
    pivot.Rotation = -math.deg(angle)
    pivot.Interactable = false

    local images = {}
    local pixel = PIXEL * FLASH_SCALE
    for i, hex in ipairs({colors.Color, colors.CoreColor}) do
        local image = NewImage("Fire", pivot, Color3.fromHex(hex), 0)
        image.ImageRectSize = Vector2.new(Flash.Width, Flash.Height)
        image.Position = UDim2.fromScale(0.5 - Flash.Muzzle.X * pixel, 0.5 - Flash.Muzzle.Y * pixel)
        image.Size = UDim2.fromScale(Flash.Width * pixel, Flash.Height * pixel)
        image.ZIndex = i
        images[i] = image
    end

    pivot.Parent = GetLayer("GunFire", FIRE_Z)

    Add(flashes, MAX_PUFFS, pivot, Flash.Frames * Flash.FrameTime, function(share)
        local frame = math.min(math.floor(share * Flash.Frames), Flash.Frames - 1)

        for i, image in ipairs(images) do
            image.ImageRectOffset = Vector2.new(Flash.X + (frame + (i - 1) * Flash.Frames) * Flash.Pitch, Flash.Y)
        end
    end)
end

-- Puffs burst out of the barrel, slow down, then drift up as they come apart
local function PlaySmoke(smoke, x, y, angle)
    local layer = GetLayer("GunSmoke", SMOKE_Z)
    local startColor = Color3.fromHex(smoke.Color)
    local fadeColor = Color3.fromHex(smoke.FadeColor)

    for i = 1, smoke.Puffs do
        local image = NewImage("Smoke", layer, startColor, SMOKE_TRANSPARENCY)
        local kind = random:NextInteger(0, Smoke.Kinds - 1)
        local direction = angle + random:NextNumber(-SMOKE_SPREAD, SMOKE_SPREAD)
        -- Spread evenly from the muzzle outward, so the burst never bunches into one cloud
        local reach = SMOKE_REACH.Min + (SMOKE_REACH.Max - SMOKE_REACH.Min) * (i - random:NextNumber()) / smoke.Puffs
        local rise = Between(SMOKE_RISE)
        local rotation = random:NextInteger(0, 3) * 90
        local turn = random:NextNumber(-SMOKE_TURN, SMOKE_TURN)

        image.AnchorPoint = Vector2.new(0.5, 0.5)
        image.ImageRectSize = Vector2.new(Smoke.Size, Smoke.Size)

        Add(puffs, MAX_PUFFS, image, random:NextNumber(smoke.MinTime, smoke.MaxTime), function(share)
            local out = 1 - (1 - share) ^ 4
            local size = SMOKE_START_SIZE + (SMOKE_END_SIZE - SMOKE_START_SIZE) * out
            local fade = math.max(0, (share - SMOKE_HOLD) / (1 - SMOKE_HOLD))
            -- Tears apart faster than it fades, so most of its life is thin strands
            local frame = math.min(math.floor(math.sqrt(share) * Smoke.Frames), Smoke.Frames - 1)

            image.Position = ToBoardUDim(x + math.cos(direction) * reach * out, y + math.sin(direction) * reach * out + rise * share * share)
            image.Size = UDim2.fromScale(size / BoardConfig.SIZE, size / BoardConfig.SIZE)
            image.Rotation = rotation + turn * out
            image.ImageRectOffset = Vector2.new(Smoke.X + frame * Smoke.Pitch, Smoke.Y + kind * Smoke.Pitch)
            image.ImageColor3 = startColor:Lerp(fadeColor, share)
            image.ImageTransparency = SMOKE_TRANSPARENCY + (1 - SMOKE_TRANSPARENCY) * fade
        end)
    end
end

local function ThrowHotSpark(style, x, y, direction, spread)
    local spark = Instance.new("Frame")
    local length = Between(HOT_SPARK_LENGTH)
    local reach = Between(HOT_SPARK_REACH)
    local flight = direction + random:NextNumber(-spread, spread)
    local reachX, reachY = math.cos(flight) * reach, math.sin(flight) * reach
    local hotColor = Color3.fromHex(style.Color)
    local coolColor = Color3.fromHex(style.CoolColor)

    spark.Name = "Spark"
    spark.BorderSizePixel = 0
    spark.AnchorPoint = Vector2.new(0.5, 0.5)
    spark.Interactable = false
    spark.Parent = GetLayer("GunFire", FIRE_Z)

    Add(sparks, MAX_SPARKS, spark, Between(HOT_SPARK_TIME), function(share)
        local out = 1 - (1 - share) ^ 2
        -- Points along its own path, which bends down as it slows
        local speedX = reachX * (1 - share)
        local speedY = reachY * (1 - share) - HOT_SPARK_DROP * share

        spark.Position = ToBoardUDim(x + reachX * out, y + reachY * out - HOT_SPARK_DROP * share * share)
        spark.Rotation = -math.deg(math.atan2(speedY, speedX))
        spark.Size = UDim2.fromScale(math.max(length * (1 - share), HOT_SPARK_WIDTH) / BoardConfig.SIZE, HOT_SPARK_WIDTH / BoardConfig.SIZE)
        spark.BackgroundColor3 = hotColor:Lerp(coolColor, share)
        spark.BackgroundTransparency = share ^ 3
    end)
end

-- style is {Color, CoolColor (optional)}; spread is how far off direction it can fly, in radians
local function ThrowSpark(style, x, y, direction, spread)
    if style.CoolColor then
        ThrowHotSpark(style, x, y, direction, spread)
        return
    end

    local spark = Instance.new("Frame")
    local size = Between(SPARK_SIZE)
    local reach = Between(SPARK_REACH)
    local flight = direction + random:NextNumber(-spread, spread)

    spark.Name = "Spark"
    spark.BorderSizePixel = 0
    spark.AnchorPoint = Vector2.new(0.5, 0.5)
    spark.BackgroundColor3 = Color3.fromHex(style.Color)
    spark.Size = UDim2.fromScale(size / BoardConfig.SIZE, size / BoardConfig.SIZE)
    spark.Interactable = false
    spark.Parent = GetLayer("GunFire", FIRE_Z)

    Add(sparks, MAX_SPARKS, spark, Between(SPARK_TIME), function(share)
        local out = 1 - (1 - share) ^ 2
        spark.Position = ToBoardUDim(x + math.cos(flight) * reach * out, y + math.sin(flight) * reach * out)
        spark.BackgroundTransparency = share * share
    end)
end

-- The burst at the barrel's tip as a shot leaves it; effects is the skin's (GunSkins.GetEffects)
function GunEffects.PlayMuzzle(effects, x, y, angle)
    if effects.Smoke then
        PlaySmoke(effects.Smoke, x, y, angle)
    end
    if effects.MuzzleFlash then
        PlayFlash(effects.MuzzleFlash, x, y, angle)
    end
    if effects.Sparks then
        for _ = 1, effects.Sparks.Count do
            ThrowSpark(effects.Sparks, x, y, angle, MUZZLE_SPARK_SPREAD)
        end
    end
end

local function NewProjectileImage(projectile, parent)
    local rect = projectile.Rect
    local image = NewImage("Projectile", parent, Color3.new(1, 1, 1), 0)
    image.Image = projectile.AssetId
    image.ImageRectOffset = Vector2.new(rect[1], rect[2])
    image.ImageRectSize = Vector2.new(rect[3], rect[4])
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Size = UDim2.fromScale(projectile.Size / BoardConfig.SIZE, projectile.Size / BoardConfig.SIZE)

    return image
end

local function PlayBounce(projectile, x, y, angle)
    local image = NewProjectileImage(projectile, GetLayer("GunFire", FIRE_Z))
    local flight = angle + math.pi + random:NextNumber(-BOUNCE_SPREAD, BOUNCE_SPREAD)
    local reach = Between(BOUNCE_REACH)
    local turn = BOUNCE_TURN * (random:NextInteger(0, 1) * 2 - 1)

    Add(sparks, MAX_SPARKS, image, Between(BOUNCE_TIME), function(share)
        local hop = BOUNCE_HOP * 4 * share * (1 - share) - BOUNCE_DROP * share * share

        image.Position = ToBoardUDim(x + math.cos(flight) * reach * share, y + math.sin(flight) * reach * share + hop)
        image.Rotation = turn * share
        image.ImageTransparency = math.max(0, share - 0.6) / 0.4
    end)
end

-- A few sparks thrown back from where a pellet stops, and what was fired bouncing off if the skin has it
function GunEffects.PlayImpact(effects, x, y, angle)
    local impact = effects.Impact
    if not impact then return end

    for _ = 1, impact.Count do
        ThrowSpark(impact, x, y, angle + math.pi, IMPACT_SPARK_SPREAD)
    end
    if impact.Bounces and effects.Projectile then
        PlayBounce(effects.Projectile, x, y, angle)
    end
end

-- Something solid flying at the head of a pellet's streak (the Clockwork's gears), nil for skins without one
function GunEffects.NewProjectile(effects, parent)
    local projectile = effects.Projectile
    if not projectile then return nil end

    local image = NewProjectileImage(projectile, parent)
    image.ZIndex = FIRE_Z
    image.Visible = false

    return image
end

-- Colors a pellet's streak, dark tail to bright head
function GunEffects.TintTracer(effects, tracer)
    local colors = effects.Tracer
    if not colors then return end

    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new(Color3.fromHex(colors.TailColor), Color3.fromHex(colors.HeadColor))
    gradient.Parent = tracer
    tracer.BackgroundColor3 = Color3.new(1, 1, 1)
end

function GunEffects.Clear()
    for _, list in ipairs({puffs, sparks, flashes}) do
        for _, effect in ipairs(list) do
            effect.Gui:Destroy()
        end
        table.clear(list)
    end

    for _, layer in pairs(layers) do
        layer:Destroy()
    end
    table.clear(layers)

    if connection then
        connection:Disconnect()
        connection = nil
    end
end

function GunEffects.Init(boardFrame)
    board = boardFrame
end

return GunEffects
