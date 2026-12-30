local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local RoninEffectsConfig = require(ReplicatedStorage.Shared.Sprites.RoninEffectsConfig)
local PieceController = require(script.Parent.PieceController)
local ShotgunController = require(script.Parent.ShotgunController)
local SoundController = require(script.Parent.SoundController)
local SpeedController = require(script.Parent.SpeedController)

local Effects = RoninEffectsConfig.Effects
local TILE_PIXELS = RoninEffectsConfig.TILE_PIXELS

-- Seconds a dash takes for each tile crossed, and into a thrust before the point lands
local DASH_TILE_TIME = 0.045
local THRUST_HIT_TIME = 0.06
-- Seconds the katana stays out from the start of a cut
local CUT_TIME = 0.35
-- Tiles from the King's middle to where the thrust's drawing starts
local THRUST_START = 0.5
-- How far down the tornado's drawing its root is, so the root is what travels over the tiles
local TORNADO_ROOT = 0.94

-- Under the pieces (3) for wind on the ground, over them for cuts
local GROUND_ZINDEX = 2
local CUT_ZINDEX = 8

local board = nil
local boardLink = nil
local layers = {}

-- The Ronin's cuts, dashes and wind, from the server's RoninFx events
local RoninEffectsController = {}

local function ToBoardPosition(column, row)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5) / BoardConfig.SIZE)
end

local function GetLayer(zIndex)
    if layers[zIndex] and layers[zIndex].Parent then return layers[zIndex] end

    local layer = Instance.new("Frame")
    layer.Name = "RoninEffects"
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = zIndex
    layer.ClipsDescendants = true
    layer.Interactable = false
    layer.Parent = board
    layers[zIndex] = layer

    return layer
end

-- Plays an effect once on a tile and returns its image; angle turns it from pointing right, and stretch lengthens it
-- (diagonals are longer)
local function PlayAt(effectName, column, row, zIndex, angle, stretch)
    local effect = Effects[effectName]
    local rects = effect.Rects
    local tilePixels = TILE_PIXELS * BoardConfig.SIZE

    local image = Instance.new("ImageLabel")
    image.Name = effectName
    image.BackgroundTransparency = 1
    image.Image = RoninEffectsConfig.ASSET_ID
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Position = ToBoardPosition(column, row)
    image.Size = UDim2.fromScale(rects[1][3] / tilePixels * (stretch or 1), rects[1][4] / tilePixels)
    image.Rotation = -math.deg(angle or 0)
    image.Interactable = false

    local function SetFrame(frame)
        local rect = rects[frame]
        image.ImageRectOffset = Vector2.new(rect[1], rect[2])
        image.ImageRectSize = Vector2.new(rect[3], rect[4])
    end

    SetFrame(1)
    image.Parent = GetLayer(zIndex)

    task.spawn(function()
        for frame = 2, #rects do
            task.wait(SpeedController.Scale(effect.FrameTime))
            if not image.Parent then return end
            SetFrame(frame)
        end

        task.wait(SpeedController.Scale(effect.FrameTime))
        image:Destroy()
    end)

    return image
end

-- The Ronin's rig, and the gun rig's key for it (nil for the player's own King)
local function GetRonin(fx)
    local other = PieceController.Get(fx.KingId or 0)
    if other then return other.Rig, other.Rig.Rig end

    return (boardLink.GetKing()), nil
end

-- The katana leaves its scabbard for the cut, in place of his shotgun
local function DrawKatana(rig, gunKey, seconds)
    ShotgunController.HoldBlade(seconds, gunKey, function()
        if rig then rig:SetOutfit(ShotgunController.IsBladeOut(gunKey) and "RoninDrawn" or "Ronin") end
    end)
    if rig then rig:SetOutfit("RoninDrawn") end
end

local function LandHit(hit)
    if hit.Id then
        PieceController.ApplyDamage(hit.Id, hit.Health)
    else
        boardLink.OnKingHit(hit.Health)
    end
end

-- He's gone in a streak of wind, cuts as he passes the enemy, and stops on his landing tile
local function PlayTemperedWind(fx)
    local rig, gunKey = GetRonin(fx)
    local from, to, hit = fx.From, fx.To, fx.Hit
    local angle = math.atan2(hit.Row - from.Row, hit.Column - from.Column)
    local steps = math.max(math.abs(to.Column - from.Column), math.abs(to.Row - from.Row))
    local hitStep = math.max(math.abs(hit.Column - from.Column), math.abs(hit.Row - from.Row))
    local tileTime = SpeedController.Scale(DASH_TILE_TIME)

    if not gunKey then
        boardLink.SetKingTile(to.Column, to.Row)
    end

    SoundController.Play("RopeWhoosh")
    DrawKatana(rig, gunKey, math.min(hitStep, steps) * tileTime + SpeedController.Scale(CUT_TIME))

    if rig and steps > 0 then
        rig.Column, rig.Row = to.Column, to.Row
        rig:Hop(from.Column, from.Row, to.Column, to.Row, function()
            SoundController.Play("PieceMove")
        end, steps * tileTime)
    end

    for step = 0, steps - 1 do
        local share = (step + 0.5) / steps

        task.delay(step * tileTime, PlayAt, "DashWind", from.Column + (to.Column - from.Column) * share,
            from.Row + (to.Row - from.Row) * share, GROUND_ZINDEX, angle, angle % (math.pi / 2) > 0.1 and math.sqrt(2) or 1)
    end

    -- Landing in front of the enemy, he cuts as he arrives
    task.wait(math.min(hitStep, steps) * tileTime)
    if not board then return end

    SoundController.Play("Slash")
    ShotgunController.PlayBlade("Swing", angle, gunKey)
    PlayAt("Slash", hit.Column, hit.Row, CUT_ZINDEX, angle)
    LandHit(hit)
    boardLink.Refresh()
end

local function PlaySteelThrust(fx)
    local rig, gunKey = GetRonin(fx)
    local from, hit = fx.From, fx.Hit
    local stepColumn, stepRow = math.sign(hit.Column - from.Column), math.sign(hit.Row - from.Row)
    local angle = math.atan2(stepRow, stepColumn)
    local reach = THRUST_START + Effects.Thrust.Rects[1][3] / TILE_PIXELS / 2

    SoundController.Play("DaggerThrow")
    DrawKatana(rig, gunKey, SpeedController.Scale(CUT_TIME))
    ShotgunController.PlayBlade("Thrust", angle, gunKey)
    PlayAt("Thrust", from.Column + stepColumn * reach, from.Row + stepRow * reach, CUT_ZINDEX, angle, math.sqrt(stepColumn ^ 2 + stepRow ^ 2))

    task.wait(SpeedController.Scale(THRUST_HIT_TIME))
    LandHit(hit)
    boardLink.Refresh()
end

-- He swings the katana and the tornado spins away down its line from the tile in front of him; the pieces themselves move through PieceMoved
local function PlayWindWeaver(fx)
    local rig, gunKey = GetRonin(fx)
    local from, to = fx.From, fx.To

    SoundController.Play("RopeWhoosh")
    DrawKatana(rig, gunKey, SpeedController.Scale(CUT_TIME))
    ShotgunController.PlayBlade("Swing", math.atan2(to.Row - from.Row, to.Column - from.Column), gunKey)

    local spin = Effects.Tornado
    local tornado = PlayAt("Tornado", from.Column + math.sign(to.Column - from.Column), from.Row + math.sign(to.Row - from.Row), CUT_ZINDEX)
    tornado.AnchorPoint = Vector2.new(0.5, TORNADO_ROOT)

    local flight = TweenInfo.new(SpeedController.Scale(#spin.Rects * spin.FrameTime), Enum.EasingStyle.Linear)
    TweenService:Create(tornado, flight, {Position = ToBoardPosition(to.Column, to.Row)}):Play()
end

local PLAYERS = {
    TemperedWind = PlayTemperedWind,
    SteelThrust = PlaySteelThrust,
    WindWeaver = PlayWindWeaver,
}

function RoninEffectsController.Play(fx)
    local play = typeof(fx) == "table" and PLAYERS[fx.Kind]
    if not play or not board then return end

    task.spawn(play, fx)
end

function RoninEffectsController.Clear()
    for _, layer in pairs(layers) do
        layer:ClearAllChildren()
    end
end

local init = false
-- link: GetKing() for the player's own King's rig, SetKingTile(column, row), OnKingHit(health) and Refresh()
function RoninEffectsController.Init(boardFrame, link)
    if init then return end
    init = true

    board = boardFrame
    boardLink = link
end

return RoninEffectsController
