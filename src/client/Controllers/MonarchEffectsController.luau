local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local MonarchEffectsConfig = require(ReplicatedStorage.Shared.Sprites.MonarchEffectsConfig)
local HonoredSingularityConfig = require(ReplicatedStorage.Shared.Sprites.HonoredSingularityConfig)
local SoundController = require(script.Parent.SoundController)
local PieceController = require(script.Parent.PieceController)
local SpeedController = require(script.Parent.SpeedController)

local Effects = MonarchEffectsConfig.Effects

-- King's Horn: each tile catches ARROWS_PER_TILE arrows, spread up to SPREAD tiles from its center, falling FALL tiles
-- along their own lean (the stuck arrows' ARROW_LEAN) over FALL_TIME, started at random within STAGGER seconds of each
-- other
local ARROWS_PER_TILE = 2
local SPREAD = 0.22
local FALL = 2.6
local LEAN = MonarchEffectsConfig.ARROW_LEAN
local FALL_TIME = 0.28
local STAGGER = 0.45
-- A landed arrow stays stuck in the tile this long before it fades
local STUCK_TIME = 0.6
local FADE = TweenInfo.new(0.3)
-- Each landing arrow plays its strike, up to this many a barrage, so it sounds like a volley without stacking into
-- noise (SoundController also skips repeats closer together than its cooldown)
local IMPACT_SOUNDS = 10

-- Over the pieces and their health bars, like the other ability effects
local LAYER_Z = 8

-- The held scepter: where his hand is on the piece sprite (shares of it, like a held gun), how far it leans
-- (degrees) and its draw order among the sprite's parts (the guns' own)
local HELD_HAND = Vector2.new(0.64, 0.6)
local HELD_LEAN = 12
local HELD_Z = 4

-- Royal Decree, in seconds: he raises the scepter as its sound starts, holds it up, and drives its foot into the floor
-- on the sound's thump, DECREE_THUMP in. The sound plays at one speed, so none of this follows the Speed setting.
-- BossConfig's Decree.CAST_TIME keeps him from walking off before the thump
local DECREE_THUMP = 1.02
local DECREE_RAISE = 0.35
local DECREE_DROP = 0.09
local DECREE_LOWER = 0.25
-- Held upright, where his hand is with the scepter up and with its foot on the ground (shares of the sprite)
local RAISED_HAND = Vector2.new(0.64, 0.24)
local PLANTED_HAND = Vector2.new(0.64, 0.73)

-- Infantry's Judgement lands with the pieces, once they've hopped up to their targets
local JUDGEMENT_HOP = SpriteConfig.Anims.Hop.Frames * SpriteConfig.Anims.Hop.FrameTime

local board = nil
local layer = nil

-- The Monarch boss's attacks landing: King's Horn's arrows and the Royal Scepter's swing (the server's MonarchFx events)
local MonarchEffectsController = {}

local function ToBoardPosition(column, row)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5) / BoardConfig.SIZE)
end

local function GetLayer()
    if layer and layer.Parent then return layer end

    layer = Instance.new("Frame")
    layer.Name = "MonarchEffects"
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = LAYER_Z
    layer.ClipsDescendants = true
    layer.Interactable = false
    layer.Parent = board

    return layer
end

local function SetFrame(image, effectName, frame, sheet)
    local rect = (sheet or MonarchEffectsConfig).Effects[effectName].Rects[frame]

    image.ImageRectOffset = Vector2.new(rect[1], rect[2])
    image.ImageRectSize = Vector2.new(rect[3], rect[4])
end

-- A sprite at the pieces' pixel scale, centered on position. sheet is his own unless another is given
local function NewSprite(effectName, position, sheet)
    local rect = (sheet or MonarchEffectsConfig).Effects[effectName].Rects[1]
    local pixel = 1 / MonarchEffectsConfig.TILE_PIXELS / BoardConfig.SIZE

    local image = Instance.new("ImageLabel")
    image.Name = effectName
    image.BackgroundTransparency = 1
    image.Image = (sheet or MonarchEffectsConfig).ASSET_ID
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Position = position
    image.Size = UDim2.fromScale(rect[3] * pixel, rect[4] * pixel)
    image.ZIndex = LAYER_Z
    image.Interactable = false
    SetFrame(image, effectName, 1, sheet)
    image.Parent = GetLayer()

    return image
end

-- Steps through the frames once, then calls onFinished with the last frame still showing
local function PlayOnce(image, effectName, onFinished, sheet)
    local effect = (sheet or MonarchEffectsConfig).Effects[effectName]

    task.spawn(function()
        for frame = 2, #effect.Rects do
            task.wait(effect.FrameTime)
            if not image.Parent then return end

            SetFrame(image, effectName, frame, sheet)
        end

        task.wait(effect.FrameTime)
        if image.Parent and onFinished then
            onFinished()
        end
    end)
end

local function FadeOut(image)
    local fade = TweenService:Create(image, FADE, {ImageTransparency = 1})
    fade.Completed:Connect(function()
        image:Destroy()
    end)
    fade:Play()
end

--KING'S HORN--

local function DropArrow(column, row, random, onLanded)
    local cell = 1 / BoardConfig.SIZE
    local target = ToBoardPosition(column, row)
        + UDim2.fromScale(random:NextNumber(-SPREAD, SPREAD) * cell, random:NextNumber(-SPREAD, SPREAD) * cell)
    -- Tilted clockwise, the point aims down and to the left; the arrow flies along that line
    local angle = math.rad(LEAN)
    local back = Vector2.new(math.sin(angle), -math.cos(angle))
    -- Its center stops half an arrow back from the point, so the point lands on the target
    local halfLength = Effects.HornArrow.Rects[1][4] / 2 / MonarchEffectsConfig.TILE_PIXELS
    local landed = target + UDim2.fromScale(back.X * halfLength * cell, back.Y * halfLength * cell)

    local arrow = NewSprite("HornArrow", landed + UDim2.fromScale(back.X * FALL * cell, back.Y * FALL * cell))
    arrow.Rotation = LEAN

    local fall = TweenService:Create(arrow, TweenInfo.new(FALL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Position = landed})
    fall.Completed:Connect(function()
        arrow:Destroy()
        onLanded()

        local impact = NewSprite("ArrowImpact", target)
        PlayOnce(impact, "ArrowImpact", function()
            task.wait(STUCK_TIME)
            if impact.Parent then
                FadeOut(impact)
            end
        end)
    end)
    fall:Play()
end

local function PlayHorn(fx)
    local random = Random.new()
    local sounds = 0

    local function OnLanded()
        if sounds >= IMPACT_SOUNDS then return end

        sounds += 1
        SoundController.Play("HornArrow")
    end

    for _, tile in ipairs(fx.Tiles) do
        for _ = 1, ARROWS_PER_TILE do
            task.delay(random:NextNumber(0, STAGGER), function()
                if not board then return end

                DropArrow(tile[1], tile[2], random, OnLanded)
            end)
        end
    end
end

--ROYAL SCEPTER--

-- Boss Kings without a shotgun carry the scepter in his hand, at the pieces' pixel scale
function MonarchEffectsController.AttachScepter(rig)
    local rect = Effects.HeldScepter.Rects[1]
    local grip = MonarchEffectsConfig.HELD_GRIP

    local image = Instance.new("ImageLabel")
    image.Name = "HeldScepter"
    image.BackgroundTransparency = 1
    image.Image = MonarchEffectsConfig.ASSET_ID
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.AnchorPoint = Vector2.new(grip[1] / rect[3], grip[2] / rect[4])
    image.Position = UDim2.fromScale(HELD_HAND.X, HELD_HAND.Y)
    image.Size = UDim2.fromScale(rect[3] / SpriteConfig.CELL, rect[4] / SpriteConfig.CELL)
    image.Rotation = HELD_LEAN
    image.ZIndex = HELD_Z
    image.Interactable = false
    SetFrame(image, "HeldScepter", 1)
    image.Parent = rig
end

local function GetHeld(kingId)
    local piece = kingId and PieceController.Get(kingId)
    return piece and piece.Rig.Rig:FindFirstChild("HeldScepter"), piece
end

-- His own scepter is hidden while the swing draws it sweeping
local function SetHeldVisible(kingId, isVisible)
    local held = GetHeld(kingId)

    if held then
        held.Visible = isVisible
    end
end

-- The swing's frames are drawn around Monarch's tile center (SCEPTER_PIVOT), sweeping down the board, so they're turned
-- around that point to face the tile he aimed at
local function PlayScepter(fx)
    local rect = Effects.ScepterSwing.Rects[1]
    local pivot = MonarchEffectsConfig.SCEPTER_PIVOT
    local pixel = 1 / MonarchEffectsConfig.TILE_PIXELS / BoardConfig.SIZE
    local angle = fx.Aim and math.atan2(fx.Column - fx.Aim[1], fx.Row - fx.Aim[2]) or 0
    local right, down = (rect[3] / 2 - pivot[1]) * pixel, (rect[4] / 2 - pivot[2]) * pixel
    local offset = UDim2.fromScale(right * math.cos(angle) - down * math.sin(angle), right * math.sin(angle) + down * math.cos(angle))

    local swing = NewSprite("ScepterSwing", ToBoardPosition(fx.Column, fx.Row) + offset)
    swing.Rotation = math.deg(angle)
    SoundController.Play("ScepterWhack")
    SetHeldVisible(fx.KingId, false)
    PlayOnce(swing, "ScepterSwing", function()
        swing:Destroy()
        SetHeldVisible(fx.KingId, true)
    end)
end

--ROYAL DECREE--

local function MoveHeld(held, hand, lean, duration, style, direction)
    TweenService:Create(held, TweenInfo.new(duration, style, direction), {
        Position = UDim2.fromScale(hand.X, hand.Y),
        Rotation = lean,
    }):Play()
end

-- A puff of dust where the scepter's foot hits
local function PuffFloor(rig)
    local floor = rig.Rig.Position + UDim2.fromScale((PLANTED_HAND.X - 0.5) / BoardConfig.SIZE, 0.36 / BoardConfig.SIZE)
    local puff = NewSprite("DebrisDust", floor, HonoredSingularityConfig)

    PlayOnce(puff, "DebrisDust", function()
        puff:Destroy()
    end, HonoredSingularityConfig)
end

-- Raise, hold, thump, and back to how he holds it
local function PlayDecree(fx)
    local held, king = GetHeld(fx.KingId)

    if not held then
        SoundController.Play("RoyalDecree")
        return
    end

    -- A swing landing this turn finishes first
    while held.Parent and not held.Visible do
        task.wait()
    end

    local thumpAt = os.clock() + DECREE_THUMP

    SoundController.Play("RoyalDecree")
    MoveHeld(held, RAISED_HAND, 0, DECREE_RAISE, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

    task.wait(thumpAt - DECREE_DROP - os.clock())
    if not held.Parent then return end
    MoveHeld(held, PLANTED_HAND, 0, DECREE_DROP, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

    task.wait(thumpAt - os.clock())
    if not held.Parent then return end
    PuffFloor(king.Rig)

    task.wait(DECREE_LOWER)
    if held.Parent then
        MoveHeld(held, HELD_HAND, HELD_LEAN, DECREE_LOWER, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    end
end

--INFANTRY'S JUDGEMENT--

local function PlayJudgement()
    task.wait(SpeedController.Scale(JUDGEMENT_HOP))
    SoundController.Play("InfantrysJudgement")
end

local PLAYERS = {
    Horn = PlayHorn,
    Scepter = PlayScepter,
    Decree = PlayDecree,
    Judgement = PlayJudgement,
}

function MonarchEffectsController.Play(fx)
    local play = typeof(fx) == "table" and PLAYERS[fx.Kind]
    if not play or not board then return end

    task.spawn(play, fx)
end

function MonarchEffectsController.Clear()
    if layer then
        layer:ClearAllChildren()
    end
end

local init = false
function MonarchEffectsController.Init(boardFrame)
    if init then return end
    init = true

    board = boardFrame
end

return MonarchEffectsController
