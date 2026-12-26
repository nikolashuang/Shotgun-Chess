local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local HunterSprites = require(script.Parent.Parent.UI.HunterSprites)
local BoardEffectsController = require(script.Parent.BoardEffectsController)
local PieceController = require(script.Parent.PieceController)
local SoundController = require(script.Parent.SoundController)
local SpeedController = require(script.Parent.SpeedController)

-- Over the pieces and their health bars, like the other bosses' effects
local LAYER_Z = 8
-- In tiles, from a tile's center up to the middle of a body
local BODY_LIFT = 0.35

-- Degrees he leans into a swing, and seconds to straighten up
local LEAN = 18
local LEAN_TIME = 0.35
local LUNGE_TIME = 0.16

local board = nil
local layer = nil

-- The Hunter King boss's attacks (the server's HunterFx events), drawn from art/HunterEffects.blend
local HunterEffectsController = {}

local function PlayAt(effectName, column, row, lift, rotation)
    local position = UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5 + lift) / BoardConfig.SIZE)
    HunterSprites.PlayOnce(effectName, layer, position, 1 / BoardConfig.SIZE, LAYER_Z, rotation)
end

local function Lean(rig, across)
    rig:Tilt(across < 0 and -LEAN or LEAN, 0, SpeedController.Scale(LEAN_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end

-- Drawn upward, so it's turned to face the tile he aimed at
local function PlayClaw(fx)
    local across, up = fx.Target.Column - fx.Column, fx.Target.Row - fx.Row

    SoundController.Play("ClawSlash")
    PlayAt("ClawSlash", fx.Column, fx.Row, 0, math.deg(math.atan2(across, up)))

    local king = PieceController.Get(fx.Id)
    if king then
        Lean(king.Rig, across)
    end
end

-- He tears straight through the target and lands behind it, leaving the X on it
local function PlayFangs(fx)
    SoundController.Play("ClawSlash")
    PlayAt("ClawX", fx.Target.Column, fx.Target.Row, BODY_LIFT)

    local king = PieceController.Get(fx.Id)
    if not king then return end

    local rig = king.Rig
    local fromColumn, fromRow = rig.Column, rig.Row
    local duration = SpeedController.Scale(LUNGE_TIME)
    local startTime = time()

    rig.Column, rig.Row = fx.Column, fx.Row

    task.spawn(function()
        -- Moved again since, he's left to that
        while rig.Rig.Parent and rig.Column == fx.Column and rig.Row == fx.Row do
            local alpha = math.min((time() - startTime) / duration, 1)

            if alpha >= 1 then
                rig:SetTile(fx.Column, fx.Row)
                Lean(rig, fx.Column - fromColumn)
                return
            end

            rig:PlaceAt(fromColumn + (fx.Column - fromColumn) * alpha, fromRow + (fx.Row - fromRow) * alpha)
            RunService.RenderStepped:Wait()
        end
    end)
end

local function PlayStrike(fx)
    for _, tile in ipairs(fx.Tiles) do
        BoardEffectsController.FlyBolas(fx.Column, fx.Row, tile.Column, tile.Row)
    end
end

local PLAYERS = {
    ["Claw Slash"] = PlayClaw,
    ["Bare Fangs"] = PlayFangs,
    ["Hunting Strike"] = PlayStrike,
}

function HunterEffectsController.Play(fx)
    local play = typeof(fx) == "table" and PLAYERS[fx.Kind]
    if not play or not board then return end

    play(fx)
end

function HunterEffectsController.Clear()
    if layer then
        layer:ClearAllChildren()
    end
end

local init = false
function HunterEffectsController.Init(boardFrame)
    if init then return end
    init = true

    board = boardFrame

    layer = Instance.new("Frame")
    layer.Name = "HunterEffects"
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = LAYER_Z
    layer.Interactable = false
    layer.Parent = board

    -- Loaded ahead of time, since a slash is over before a fresh image would show
    task.spawn(function()
        ContentProvider:PreloadAsync({HunterSprites.GetAssetId()})
    end)
end

return HunterEffectsController
