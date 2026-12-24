local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local ReaperEffectsConfig = require(ReplicatedStorage.Shared.Sprites.ReaperEffectsConfig)
local PieceController = require(script.Parent.PieceController)
local SoundController = require(script.Parent.SoundController)
local SpeedController = require(script.Parent.SpeedController)

local Effects = ReaperEffectsConfig.Effects

-- Over the pieces and their health bars, like the other ability effects
local LAYER_Z = 8

-- Degrees he leans into a swing, and the seconds he takes to straighten up
local LEAN = 18
local LEAN_TIME = 0.35

-- In tiles, from a tile's center up to the middle of the sprite: the undead's flames stand on the ground, the rest is
-- drawn around his body
local RISE_LIFT = 0.35
local BODY_LIFT = 0.4
-- Undead rise one after another, within this many seconds, each appearing once its flames are this many frames in
local RISE_STAGGER = 0.5
local RISE_REVEAL_FRAME = 5

local board = nil
local layer = nil

-- The Reaper boss's attacks and abilities (the server's ReaperFx events), drawn from art/ReaperEffects.blend
local ReaperEffectsController = {}

local function ToBoardPosition(column, row, lift)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5 + (lift or 0)) / BoardConfig.SIZE)
end

local function GetLayer()
    if layer and layer.Parent then return layer end

    layer = Instance.new("Frame")
    layer.Name = "ReaperEffects"
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = LAYER_Z
    layer.Interactable = false
    layer.Parent = board

    return layer
end

local function SetFrame(image, rect)
    image.ImageRectOffset = Vector2.new(rect[1], rect[2])
    image.ImageRectSize = Vector2.new(rect[3], rect[4])
end

-- Plays the effect through once at the pieces' pixel scale, centered on position
local function PlayOnce(effectName, position, rotation, isReversed)
    local effect = Effects[effectName]
    local count = #effect.Rects
    local first = effect.Rects[1]
    local pixel = 1 / ReaperEffectsConfig.TILE_PIXELS / BoardConfig.SIZE

    local image = Instance.new("ImageLabel")
    image.Name = effectName
    image.BackgroundTransparency = 1
    image.Image = ReaperEffectsConfig.ASSET_ID
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Position = position
    image.Size = UDim2.fromScale(first[3] * pixel, first[4] * pixel)
    image.Rotation = rotation or 0
    image.ZIndex = LAYER_Z
    image.Interactable = false
    SetFrame(image, effect.Rects[isReversed and count or 1])
    image.Parent = GetLayer()

    task.spawn(function()
        for index = 2, count do
            task.wait(SpeedController.Scale(effect.FrameTime))
            if not image.Parent then return end

            SetFrame(image, effect.Rects[isReversed and count - index + 1 or index])
        end

        task.wait(SpeedController.Scale(effect.FrameTime))
        image:Destroy()
    end)
end

local function Lean(kingId, degrees)
    local king = PieceController.Get(kingId)
    if not king then return end

    king.Rig:Tilt(degrees, 0, SpeedController.Scale(LEAN_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end

--KINDS--

-- Drawn swinging upward, so it's turned to face the tile he aimed at
local function PlaySlash(fx)
    local aim = fx.Tiles[1]
    local across, up = aim[1] - fx.Column, aim[2] - fx.Row

    SoundController.Play("Slash")
    PlayOnce("Slash", ToBoardPosition(fx.Column, fx.Row), math.deg(math.atan2(across, up)))
    Lean(fx.KingId, across < 0 and -LEAN or LEAN)
end

local function PlayCleave(fx)
    SoundController.Play("Slash")
    PlayOnce("Cleave", ToBoardPosition(fx.Column, fx.Row))
    Lean(fx.KingId, LEAN)
end

local function PlayResurrection(fx)
    for index, tile in ipairs(fx.Tiles) do
        -- The undead are on the board already, so they stay out of sight until their flames are up
        local undead = PieceController.GetAt(tile[1], tile[2])
        local rig = undead and undead.Rig

        if rig then
            rig.Rig.Visible = false
        end

        local flamesAt = (index - 1) / #fx.Tiles * RISE_STAGGER

        task.delay(SpeedController.Scale(flamesAt), function()
            if not board then return end

            PlayOnce("Rise", ToBoardPosition(tile[1], tile[2], RISE_LIFT))
        end)

        task.delay(SpeedController.Scale(flamesAt + RISE_REVEAL_FRAME * Effects.Rise.FrameTime), function()
            if not rig or not rig.Rig.Parent then return end

            rig.Rig.Visible = true
            rig.Sprite:Play("Hop")
        end)
    end
end

local function PlayConsumption(fx)
    PlayOnce("Drain", ToBoardPosition(fx.Column, fx.Row, BODY_LIFT))
end

-- He burns away where he stood and gathers where he lands
local function PlayAssimilate(fx)
    local from, to = fx.Tiles[1], fx.Tiles[2]

    PlayOnce("Vanish", ToBoardPosition(from[1], from[2], BODY_LIFT))
    PlayOnce("Vanish", ToBoardPosition(to[1], to[2], BODY_LIFT), 0, true)
end

local PLAYERS = {
    ["Scythe Slash"] = PlaySlash,
    Cleave = PlayCleave,
    Resurrection = PlayResurrection,
    ["Soul Consumption"] = PlayConsumption,
    Assimilate = PlayAssimilate,
}

function ReaperEffectsController.Play(fx)
    local play = typeof(fx) == "table" and PLAYERS[fx.Kind]
    if not play or not board then return end

    play(fx)
end

function ReaperEffectsController.Clear()
    if layer then
        layer:ClearAllChildren()
    end
end

local init = false
function ReaperEffectsController.Init(boardFrame)
    if init then return end
    init = true

    board = boardFrame

    -- Loaded ahead of time, since a swing is over before a fresh image would show
    task.spawn(function()
        ContentProvider:PreloadAsync({ReaperEffectsConfig.ASSET_ID})
    end)
end

return ReaperEffectsController
