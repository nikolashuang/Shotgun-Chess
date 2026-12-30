local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local EffectSpriteClass = require(script.Parent.Parent.UI.EffectSpriteClass)
local GunslingerSprites = require(script.Parent.Parent.UI.GunslingerSprites)
local PieceController = require(script.Parent.PieceController)
local SoundController = require(script.Parent.SoundController)
local SpeedController = require(script.Parent.SpeedController)

-- Over the pieces and their health bars, like the other bosses' effects; the rope hangs just over the pieces
local LAYER_Z = 8
local ROPE_Z = 5

-- In tiles: how far the King sits up on his horse, and the horse's ground below its picture's middle
local SEAT_LIFT = 0.42
-- He holds his gun up clear of the horse's back
local GUN_LIFT = 0.62
local HORSE_SCALE = 0.9
local HORSE_GROUND = 0.96
local HORSE_IDLE_TIME = 0.22
local HORSE_RUN_TIME = 0.05
local HORSE_FADE_TIME = 0.4

-- In tiles: where the rope leaves the saddle and where it's tied round a King, the length of a link and its sag
local SADDLE_HEIGHT = 0.3
local TIED_HEIGHT = 0.1
local LINK_STEP = 0.27
local ROPE_SAG = 0.22
-- Where the coils go round him, down from the top of his rig
local WRAP_Y = 0.42

local THROW_TIME = 0.32
local DRAG_TIME = 0.28
local FLARE_LIFT = 0.3

-- The stick's flight: seconds, how high it arcs (tiles) and how fast it spins (degrees a second)
local STICK_TIME = 0.45
local STICK_ARC = 1.6
local STICK_SPIN = 900

local layer = nil
local ropeLayer = nil
-- Given by the board: GetKing() returns the player's own King's rig, OnKingHit(health) shows him hurt, and
-- FireShot(fx) plays a bullet
local boardLink = nil

-- The mounted King's rig, his horse, and which way it faces
local mount = nil
-- {Boss, King, Loop, Links, Wrap}: rigs at both ends of the rope; Loop flies ahead of it until it lands
local tether = nil

-- Effects play one after another, so a turn's move, drag and shot follow each other
local queue = {}
local isPlaying = false
local playToken = 0

-- The Gunslinger King boss on the board (the server's GunslingerFx events), drawn from art/GunslingerEffects.blend
local GunslingerEffectsController = {}

--HORSE--

local function SetHorseFrame(horse, effectName, frame, isFacingRight)
    GunslingerSprites.SetFrame(horse, effectName, frame)

    -- Drawn facing left
    if isFacingRight then
        horse.ImageRectOffset += Vector2.new(horse.ImageRectSize.X, 0)
        horse.ImageRectSize *= Vector2.new(-1, 1)
    end
end

-- Puts the boss King in the saddle, his gun along with him
function GunslingerEffectsController.Mount(rig)
    rig:SetSeatLift(SEAT_LIFT)

    local seat = Instance.new("Frame")
    seat.Name = "Seat"
    seat.BackgroundTransparency = 1
    seat.Position = UDim2.fromScale(0, -GUN_LIFT)
    seat.Size = UDim2.fromScale(1, 1)
    seat.ZIndex = 4
    seat.Interactable = false
    seat.Parent = rig.Rig

    local gunPivot = rig.Rig:FindFirstChild("GunPivot")
    if gunPivot then
        gunPivot.Parent = seat
    end

    -- Same draw order as the King's sprite, but added later, so it covers his base
    local horse = GunslingerSprites.New("Horse", rig.Rig, UDim2.fromScale(0.5, HORSE_GROUND), HORSE_SCALE, 3)
    horse.AnchorPoint = Vector2.new(0.5, 1)

    mount = {Rig = rig, Horse = horse, Column = rig.Column, isFacingRight = false, isFading = false}
end

local function StepHorse()
    if not mount then return end

    local rig, horse = mount.Rig, mount.Horse

    if not horse.Parent or not rig.Rig.Parent then
        mount = nil
        return
    end

    if rig.Sprite.Anim == "Death" then
        if not mount.isFading then
            mount.isFading = true
            TweenService:Create(horse, TweenInfo.new(SpeedController.Scale(HORSE_FADE_TIME)), {ImageTransparency = 1}):Play()
        end
        return
    end

    if rig.Column ~= mount.Column then
        mount.isFacingRight = rig.Column > mount.Column
        mount.Column = rig.Column
    end

    local isRunning = rig.HopConnection ~= nil
    local effectName = isRunning and "HorseRun" or "Horse"
    local frameTime = isRunning and SpeedController.Scale(HORSE_RUN_TIME) or HORSE_IDLE_TIME
    local frame = math.floor(time() / frameTime) % GunslingerSprites.GetFrameCount(effectName) + 1

    SetHorseFrame(horse, effectName, frame, mount.isFacingRight)
end

--ROPE--

local function GetRigPoint(rig, height)
    return rig.Rig.Position - UDim2.fromScale(0, height / BoardConfig.SIZE)
end

-- Links laid end to end along a slack line between two points of the board
local function DrawRope(from, to)
    local size = BoardConfig.SIZE
    local fromPoint = Vector2.new(from.X.Scale, from.Y.Scale) * size
    local toPoint = Vector2.new(to.X.Scale, to.Y.Scale) * size
    local length = (toPoint - fromPoint).Magnitude
    local count = math.max(math.ceil(length / LINK_STEP), 1)

    local function GetPoint(share)
        return fromPoint:Lerp(toPoint, share) + Vector2.new(0, math.sin(share * math.pi) * ROPE_SAG)
    end

    for index = 1, math.max(count, #tether.Links) do
        local link = tether.Links[index]

        if index > count then
            link.Visible = false
            continue
        end

        if not link then
            link = GunslingerSprites.New("RopeLink", ropeLayer, UDim2.new(), 1 / size, ROPE_Z)
            tether.Links[index] = link
        end

        local startPoint, endPoint = GetPoint((index - 1) / count), GetPoint(index / count)
        local middle = (startPoint + endPoint) / 2 / size
        local direction = endPoint - startPoint

        link.Position = UDim2.fromScale(middle.X, middle.Y)
        link.Rotation = math.deg(math.atan2(direction.Y, direction.X))
        link.Visible = true
    end
end

local function StepRope()
    if not tether then return end

    if not tether.Boss.Rig.Parent or not tether.King.Rig.Parent or tether.King.Sprite.Anim == "Death" then
        GunslingerEffectsController.ClearTether()
        return
    end

    DrawRope(GetRigPoint(tether.Boss, SADDLE_HEIGHT), tether.Loop and tether.Loop.Position or GetRigPoint(tether.King, TIED_HEIGHT))
end

function GunslingerEffectsController.ClearTether()
    if not tether then return end

    for _, link in ipairs(tether.Links) do
        link:Destroy()
    end

    if tether.Loop then
        tether.Loop:Destroy()
    end

    if tether.Wrap then
        tether.Wrap:Destroy()
    end

    tether = nil
end

-- A teammate's King, or the player's own, who isn't one of PieceController's pieces
local function GetKingRig(targetId)
    local piece = targetId and PieceController.Get(targetId)

    return piece and piece.Rig or boardLink.GetKing()
end

--EFFECTS--

local function Glide(duration, onStep)
    local token = playToken
    local startTime = time()
    local length = SpeedController.Scale(duration)

    while token == playToken do
        local alpha = math.min((time() - startTime) / length, 1)
        onStep(alpha, time() - startTime)
        if alpha >= 1 then return true end

        RunService.RenderStepped:Wait()
    end

    return false
end

local function WaitForRide(boss)
    local token = playToken

    while token == playToken and boss.Rig.Parent and boss.HopConnection do
        RunService.RenderStepped:Wait()
    end

    return token == playToken and boss.Rig.Parent ~= nil
end

-- The noose twirls out to the King and pulls tight round him; a miss drops and is gone
local function PlayLasso(fx, boss)
    local king = GetKingRig(fx.TargetId)
    if not king then return end

    GunslingerEffectsController.ClearTether()
    SoundController.Play("RopeWhoosh")

    local loop = GunslingerSprites.New("LassoLoop", layer, GetRigPoint(boss, SADDLE_HEIGHT), 1 / BoardConfig.SIZE, LAYER_Z)
    tether = {Boss = boss, King = king, Loop = loop, Links = {}, Wrap = nil}

    local frames = GunslingerSprites.GetFrameCount("LassoLoop")
    local hasLanded = Glide(THROW_TIME, function(alpha, elapsed)
        if not loop.Parent then return end

        loop.Position = GetRigPoint(boss, SADDLE_HEIGHT):Lerp(GetRigPoint(king, TIED_HEIGHT), alpha)
        GunslingerSprites.SetFrame(loop, "LassoLoop", math.floor(elapsed / 0.05) % frames + 1)
    end)

    if not hasLanded or not tether or tether.Loop ~= loop then return end

    if not fx.isCaught then
        GunslingerEffectsController.ClearTether()
        return
    end

    loop:Destroy()
    tether.Loop = nil
    tether.Wrap = GunslingerSprites.New("RopeWrap", king.Rig, UDim2.fromScale(0.5, WRAP_Y), 0.8, 5)
end

-- Hauled along the ground to the tile the horse left
local function PlayDrag(fx, boss)
    local king = GetKingRig(fx.TargetId)
    if not king or not WaitForRide(boss) then return end

    local from = king.Rig.Position
    local isOwnKing = not (fx.TargetId and PieceController.Get(fx.TargetId))
    local fromColumn = from.X.Scale * BoardConfig.SIZE + 0.5
    local fromRow = (1 - from.Y.Scale) * BoardConfig.SIZE + 0.5

    -- A King who has moved again since is left where he went
    local function IsHeld()
        return king.Rig.Parent ~= nil and king.Column == fx.Column and king.Row == fx.Row
    end

    Glide(DRAG_TIME, function(alpha)
        if not IsHeld() then return end

        local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        king:PlaceAt(fromColumn + (fx.Column - fromColumn) * eased, fromRow + (fx.Row - fromRow) * eased)
    end)

    if IsHeld() then
        king:SetTile(fx.Column, fx.Row)
    end

    SoundController.Play("PieceMove")

    if isOwnKing then
        boardLink.OnKingHit(fx.Health)
    end
end

local function PlayShot(fx, boss)
    if not WaitForRide(boss) then return end

    boardLink.FireShot(fx)
    task.wait(SpeedController.Scale(0.15))
end

local function PlayReload()
    SoundController.Play("RevolverCock")
    task.wait(SpeedController.Scale(0.25))
    SoundController.Play("RevolverSpin")
end

-- The stick is lit where it lands; this one is only its way there
local function PlayDynamite(fx, boss)
    if not WaitForRide(boss) then return end

    local stick = EffectSpriteClass.new("Dynamite", layer)
    stick.Image.Size = UDim2.fromScale(stick.Width / BoardConfig.SIZE, stick.Height / BoardConfig.SIZE)
    stick.Image.ZIndex = LAYER_Z

    local from = GetRigPoint(boss, SEAT_LIFT + SADDLE_HEIGHT)
    local target = UDim2.fromScale((fx.Column - 0.5) / BoardConfig.SIZE, 1 - (fx.Row - 0.5) / BoardConfig.SIZE)
    stick.BasePosition = from
    SoundController.Play("DynamiteThrow")

    Glide(STICK_TIME, function(alpha, elapsed)
        stick.BasePosition = from:Lerp(target, alpha) - UDim2.fromScale(0, math.sin(alpha * math.pi) * STICK_ARC / BoardConfig.SIZE)
        stick.Image.Rotation = elapsed * STICK_SPIN
    end)

    stick:Destroy()
end

-- The sun flares over the King who called it; the marks land on their own through the statuses
local function PlayHighNoon(_, boss)
    if not WaitForRide(boss) then return end

    SoundController.Play("HighNoonBell")
    GunslingerSprites.PlayOnce("HighNoonFlare", layer, GetRigPoint(boss, SEAT_LIFT + FLARE_LIFT), 1 / BoardConfig.SIZE, LAYER_Z)
end

local PLAYERS = {
    Lasso = PlayLasso,
    LassoEnd = GunslingerEffectsController.ClearTether,
    Drag = PlayDrag,
    Shot = PlayShot,
    Reload = PlayReload,
    Dynamite = PlayDynamite,
    ["High Noon"] = PlayHighNoon,
}

local function RunQueue()
    if isPlaying then return end
    isPlaying = true

    while #queue > 0 do
        local fx = table.remove(queue, 1)
        local boss = PieceController.Get(fx.Id)

        if boss then
            local ok, err = pcall(PLAYERS[fx.Kind], fx, boss.Rig)

            if not ok then
                warn("[GunslingerEffects] " .. tostring(err))
            end
        elseif fx.Kind == "LassoEnd" then
            GunslingerEffectsController.ClearTether()
        end
    end

    isPlaying = false
end

function GunslingerEffectsController.Play(fx)
    if typeof(fx) ~= "table" or not PLAYERS[fx.Kind] or not layer then return end

    table.insert(queue, fx)
    task.spawn(RunQueue)
end

function GunslingerEffectsController.Clear()
    playToken += 1
    queue = {}
    mount = nil
    GunslingerEffectsController.ClearTether()

    if layer then
        layer:ClearAllChildren()
    end
end

local function NewLayer(name, zIndex, board)
    local frame = Instance.new("Frame")
    frame.Name = name
    frame.BackgroundTransparency = 1
    frame.Size = UDim2.fromScale(1, 1)
    frame.ZIndex = zIndex
    frame.Interactable = false
    frame.Parent = board

    return frame
end

local init = false
function GunslingerEffectsController.Init(board, link)
    if init then return end
    init = true

    boardLink = link
    layer = NewLayer("GunslingerEffects", LAYER_Z, board)
    ropeLayer = NewLayer("LassoRope", ROPE_Z, board)

    RunService.RenderStepped:Connect(function()
        StepHorse()
        StepRope()
    end)

    -- Loaded ahead of time, so he isn't seen floating over a horse that hasn't come in yet
    task.spawn(function()
        ContentProvider:PreloadAsync({GunslingerSprites.GetAssetId()})
    end)
end

return GunslingerEffectsController
