local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local EffectSpriteClass = require(script.Parent.Parent.UI.EffectSpriteClass)
local SoundController = require(script.Parent.SoundController)
local SpeedController = require(script.Parent.SpeedController)

-- Shares of GRASP_TIME: the way opens up while the hand rises under the King, its fingers close on him, then it hauls him
-- in. What's left is a beat to see where he landed
local WINDUP_SHARE = 0.45
local GRIP_SHARE = 0.12
local DRAG_SHARE = 0.28

-- Shares of the wind-up: when the way has opened end to end, and when the hand starts to rise
local OPEN_SHARE = 0.55
local RISE_SHARE = 0.42

-- In tiles
-- How far the hand sits past the King, so he stands in its palm with the fingers behind him
local HAND_REACH = 0.25
-- How far the way runs on past the King, under the fingers
local OVERRUN = 0.95
local TREMBLE = 0.05
-- From the middle of an eruption's sprite down to the ground it bursts out of, and how far off the crack's middle it is
local ERUPT_LIFT = 0.62
local ERUPT_SPREAD = 0.28
-- Rocks adrift in the rift: how far from its middle, and how much they bob
local ROCK_SPREAD = 0.52
local ROCK_BOB = 0.1

-- Degrees the caster rears away from the King, then snaps toward him with the pull
local CASTER_LEAN = 14

local HAND_TRANSPARENCY = 0.08
local SCAR_FADE_TIME = 0.6
local RIFT_OPEN_TIME = 0.35
local RIFT_SHUT_TIME = 0.22
local CLOSE_FADE_TIME = 0.2
local SWAP_TIME = 0.05

-- Under the pieces, and over them and their health bars, like BoardEffectsController's layers
local GROUND_Z = 2
local OVERHEAD_Z = 7
-- Within the ground layer
local PATH_Z = 1
local PATH_DETAIL_Z = 2
local HAND_Z = 3

local board = nil
local layers = {}
local activeEffects = {}
-- Grabs wait for each other, since two Grave Knights can drag the same King one after the other
local queue = {}
local isPlaying = false
-- King rig -> the tile his last grab leaves him on, which his rig already counts as his
local landings = {}
-- Goes up on Clear, so a grab in progress stops when its match ends
local matchToken = 0

-- Death's Grasp: a spectral hand rises under the King, closes on him and hauls him to the caster. The Grave Knight's
-- breaks up through the ground; the Reaper boss's reaches out of a rift he tears open
local GraveEffectsController = {}

local function GetLayer(name, zIndex)
    if layers[name] then return layers[name] end

    local layer = Instance.new("Frame")
    layer.Name = name
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = zIndex
    layer.Interactable = false
    layer.Parent = board

    layers[name] = layer

    return layer
end

local function GetGround()
    return GetLayer("GraspGround", GROUND_Z)
end

local function GetOverhead()
    return GetLayer("GraspOverhead", OVERHEAD_Z)
end

-- point is in tiles (column, row)
local function ToBoardPosition(point)
    return UDim2.fromScale((point.X - 0.5) / BoardConfig.SIZE, 1 - (point.Y - 0.5) / BoardConfig.SIZE)
end

local function NewEffect(effectName, layer, point, rotation, zIndex)
    local effect = EffectSpriteClass.new(effectName, layer)
    effect.Image.Size = UDim2.fromScale(effect.Width / BoardConfig.SIZE, effect.Height / BoardConfig.SIZE)
    effect.Image.Rotation = rotation or 0
    effect.Image.ZIndex = zIndex or 1
    effect.BasePosition = ToBoardPosition(point)

    activeEffects[effect] = true

    return effect
end

local function RemoveEffect(effect)
    activeEffects[effect] = nil
    effect:Destroy()
end

-- New sprites take a frame to show, so what they replace stays until then
local function RemoveOnceReplaced(effect)
    task.delay(SWAP_TIME, RemoveEffect, effect)
end

local function PlayAndRemove(effect)
    effect:PlayOnce(function()
        RemoveEffect(effect)
    end)
end

local function FadeOut(effect, duration)
    local fade = TweenService:Create(effect.Image, TweenInfo.new(SpeedController.Scale(duration)), {ImageTransparency = 1})
    fade.Completed:Connect(function()
        RemoveEffect(effect)
    end)
    fade:Play()
end

-- Calls onStep(alpha) every frame until the time is up; false if the match ended first
local function Animate(duration, token, onStep)
    local startTime = time()

    while true do
        if matchToken ~= token then return false end

        local alpha = math.min((time() - startTime) / duration, 1)
        onStep(alpha)

        if alpha >= 1 then return true end
        task.wait()
    end
end

-- Sprites are drawn with the caster above them, so they're turned to have him where he stands
local function GetRotation(forward)
    return math.deg(math.atan2(forward.X, forward.Y))
end

--THE GROUND TORN OPEN (Grave Knight)--

-- Stones and soul fire bursting up out of the crack. They always go up the screen, whichever way it runs
local function Erupt(point)
    local eruption = NewEffect(math.random() < 0.5 and "GraspEruptA" or "GraspEruptB", GetGround(), point + Vector2.new(0, ERUPT_LIFT), 0, PATH_DETAIL_Z)
    PlayAndRemove(eruption)
end

local TornGround = {}

-- Strips from the end past the King back to the caster; Distance is from him, in tiles
function TornGround.New(path)
    local distance = path.Length

    while distance > 0.3 do
        local kind = math.random() < 0.5 and "A" or "B"
        local strip = NewEffect("GraspLane" .. kind, GetGround(), path.Origin, path.Rotation, PATH_Z)
        local center = distance - strip.Height / 2

        strip.BasePosition = ToBoardPosition(path.Origin - path.Forward * center)
        strip.Image.ImageTransparency = 1
        table.insert(path.Strips, {Effect = strip, Kind = kind, Distance = center, isOpen = false, isPassed = false})
        distance -= strip.Height
    end
end

local function EruptAlong(path, strip)
    local side = Vector2.new(-path.Forward.Y, path.Forward.X)
    Erupt(path.Origin - path.Forward * strip.Distance + side * (math.random() * 2 - 1) * ERUPT_SPREAD)
end

function TornGround.Open(path, reached)
    for _, strip in ipairs(path.Strips) do
        if not strip.isOpen and strip.Distance <= reached then
            strip.isOpen = true
            strip.Effect.Image.ImageTransparency = 0
            EruptAlong(path, strip)
        end
    end
end

-- The fire goes out behind the hand, throwing up what's left
function TornGround.Pass(path, handDistance)
    for _, strip in ipairs(path.Strips) do
        if not strip.isPassed and strip.Distance >= handDistance then
            strip.isPassed = true
            RemoveOnceReplaced(strip.Effect)
            EruptAlong(path, strip)

            local scar = NewEffect("GraspScar" .. strip.Kind, GetGround(), path.Origin - path.Forward * strip.Distance, path.Rotation, PATH_Z)
            FadeOut(scar, SCAR_FADE_TIME)
        end
    end
end

function TornGround.Close(path)
    for _, strip in ipairs(path.Strips) do
        if not strip.isPassed then
            FadeOut(strip.Effect, CLOSE_FADE_TIME)
        end
    end
end

--THE RIFT (Reaper boss)--

local Rift = {}

local function SetRiftWidth(strip, share, duration, style, onDone)
    local size = strip.Effect.Image.Size
    local tween = TweenService:Create(strip.Effect.Image, TweenInfo.new(SpeedController.Scale(duration), style, Enum.EasingDirection.Out), {
        Size = UDim2.fromScale(strip.Width * share, size.Y.Scale),
    })

    if onDone then
        tween.Completed:Connect(onDone)
    end
    tween:Play()
end

-- Two pointed ends with as many stretches between them as it takes to reach the caster
function Rift.New(path)
    local distance = path.Length

    local function AddStrip(effectName)
        local strip = NewEffect(effectName, GetGround(), path.Origin, path.Rotation, PATH_Z)
        local center = distance - strip.Height / 2
        local width = strip.Image.Size.X.Scale

        strip.BasePosition = ToBoardPosition(path.Origin - path.Forward * center)
        strip.Image.Size = UDim2.fromScale(0, strip.Image.Size.Y.Scale)
        table.insert(path.Strips, {Effect = strip, Width = width, Distance = center})
        distance -= strip.Height
    end

    AddStrip("RiftFar")
    local endLength = path.Length - distance

    while distance - endLength > 0.2 do
        AddStrip("RiftMid")
    end

    AddStrip("RiftNear")
end

local ROCKS = {"RiftRockA", "RiftRockB", "RiftRockC"}

-- It tears open all at once, from a slit
function Rift.Open(path)
    if path.isOpen then return end
    path.isOpen = true

    local side = Vector2.new(-path.Forward.Y, path.Forward.X)

    for index, strip in ipairs(path.Strips) do
        SetRiftWidth(strip, 1, RIFT_OPEN_TIME, Enum.EasingStyle.Back)

        -- None in its narrow ends. One on either side of the hand's way, drifting opposite ways
        if index == 1 or index == #path.Strips then continue end

        for _, direction in ipairs({-1, 1}) do
            local spread = ROCK_SPREAD * (0.75 + math.random() * 0.25)
            local along = (math.random() - 0.5) * strip.Effect.Height * 0.7
            local point = path.Origin - path.Forward * (strip.Distance + along) + side * direction * spread
            local rock = NewEffect(ROCKS[math.random(#ROCKS)], GetGround(), point, 0, PATH_DETAIL_Z)

            rock.BobHeight = ROCK_BOB * direction
            rock.Image.ImageTransparency = 1
            TweenService:Create(rock.Image, TweenInfo.new(SpeedController.Scale(RIFT_OPEN_TIME)), {ImageTransparency = 0}):Play()
            table.insert(path.Rocks, rock)
        end
    end
end

function Rift.Pass() end

function Rift.Close(path)
    for _, strip in ipairs(path.Strips) do
        SetRiftWidth(strip, 0, RIFT_SHUT_TIME, Enum.EasingStyle.Quad, function()
            RemoveEffect(strip.Effect)
        end)
    end

    for _, rock in ipairs(path.Rocks) do
        FadeOut(rock, RIFT_SHUT_TIME)
    end
end

--THE GRAB--

local function PlayGrasp(grasp, token)
    local casterRig, kingRig = grasp.CasterRig, grasp.KingRig
    local prefix = grasp.isRift and "Rift" or "Grasp"
    local ground = grasp.isRift and Rift or TornGround
    local fromPoint, toPoint = grasp.From, grasp.To
    local forward = (grasp.CasterPoint - fromPoint).Unit
    local rotation = GetRotation(forward)
    local reach = forward * HAND_REACH
    local total = SpeedController.Scale(PieceConfig.GraveKnight.GRASP_TIME)
    -- Positive tips a piece to the right
    local lean = -math.sign(forward.X) * CASTER_LEAN

    -- A King who moved again or died before the hand got to him isn't dragged back
    local function IsHeld()
        local landing = landings[kingRig]
        return kingRig.Rig.Parent ~= nil and landing ~= nil and kingRig.Column == landing.X and kingRig.Row == landing.Y
    end

    if not IsHeld() then return end

    local path = {
        Origin = grasp.CasterPoint,
        Forward = forward,
        Rotation = rotation,
        Length = (grasp.CasterPoint - fromPoint).Magnitude + OVERRUN,
        Strips = {},
        Rocks = {},
    }
    ground.New(path)

    local hand = nil

    local isDone = Animate(total * WINDUP_SHARE, token, function(windupAlpha)
        ground.Open(path, windupAlpha / OPEN_SHARE * path.Length)
        casterRig:SetTilt(-lean * math.min(windupAlpha * 2, 1))

        if windupAlpha >= RISE_SHARE and not hand then
            hand = NewEffect(prefix .. "Rise", GetGround(), fromPoint + reach, rotation, HAND_Z)
            hand.Image.ImageTransparency = HAND_TRANSPARENCY
            hand:PlayOnce()
        end
    end)
    if not isDone then return end

    -- He's left standing in the palm while the fingers come up over him
    RemoveOnceReplaced(hand)
    local palm = NewEffect(prefix .. "Palm", GetGround(), fromPoint + reach, rotation, HAND_Z)
    local fingers = NewEffect(prefix .. "Fingers", GetOverhead(), fromPoint + reach, rotation)

    for _, part in ipairs({palm, fingers}) do
        part.Image.ImageTransparency = HAND_TRANSPARENCY
        part:PlayOnce()
    end

    isDone = Animate(total * GRIP_SHARE, token, function(gripAlpha)
        kingRig:SetTremble(gripAlpha < 1 and (math.random() * 2 - 1) * TREMBLE or 0)
        casterRig:SetTilt(-lean + lean * 2 * gripAlpha)
    end)
    if not isDone then return end

    if IsHeld() then
        -- Speeds up all the way in, so it lands like a yank
        isDone = Animate(total * DRAG_SHARE, token, function(dragAlpha)
            local point = fromPoint:Lerp(toPoint, dragAlpha ^ 2)

            if IsHeld() then
                kingRig:PlaceAt(point.X, point.Y)
            end

            palm.BasePosition = ToBoardPosition(point + reach)
            fingers.BasePosition = palm.BasePosition
            ground.Pass(path, (grasp.CasterPoint - point):Dot(forward) + OVERRUN * 0.75)
            casterRig:SetTilt(lean * (1 - dragAlpha))
        end)
        if not isDone then return end

        SoundController.Play("PieceMove")
    end

    ground.Close(path)
    PlayAndRemove(NewEffect(prefix .. "Burst", GetGround(), toPoint, 0, PATH_DETAIL_Z))

    RemoveOnceReplaced(palm)
    RemoveOnceReplaced(fingers)
    PlayAndRemove(NewEffect(prefix .. "Fade", GetOverhead(), toPoint + reach, rotation))

    Animate(total * (1 - WINDUP_SHARE - GRIP_SHARE - DRAG_SHARE), token, function() end)
end

-- A cut short grab never leaves a piece leaning or a King between tiles
local function Settle(grasp)
    grasp.CasterRig:SetTilt(0)
    grasp.KingRig:SetTremble(0)
end

local function PlayQueue()
    if isPlaying then return end
    isPlaying = true

    task.spawn(function()
        -- Grabs sent together arrive in the same frame
        task.wait()

        while #queue > 0 do
            local grasp = table.remove(queue, 1)

            -- The Reaper boss hauls two Kings in at once
            while queue[1] and queue[1].CasterRig == grasp.CasterRig and queue[1].KingRig ~= grasp.KingRig do
                local paired = table.remove(queue, 1)

                task.spawn(function()
                    PlayGrasp(paired, matchToken)
                    Settle(paired)
                end)
            end

            PlayGrasp(grasp, matchToken)
            Settle(grasp)
        end

        isPlaying = false
    end)
end

-- The King's tile changes at once, like any move; only his sprite waits for the hand. isRift: cast by the Reaper boss
function GraveEffectsController.Play(casterRig, kingRig, column, row, isRift)
    local from = Vector2.new(kingRig.Column, kingRig.Row)

    kingRig.Column = column
    kingRig.Row = row
    landings[kingRig] = Vector2.new(column, row)

    -- The caster's tile is kept too, in case he's killed or moves on before his grab plays
    table.insert(queue, {
        CasterRig = casterRig,
        KingRig = kingRig,
        CasterPoint = Vector2.new(casterRig.Column, casterRig.Row),
        From = from,
        To = Vector2.new(column, row),
        isRift = isRift,
    })

    PlayQueue()
end

function GraveEffectsController.Clear()
    matchToken += 1
    queue = {}
    landings = {}

    for effect in pairs(activeEffects) do
        effect:Destroy()
    end

    activeEffects = {}
end

local init = false
function GraveEffectsController.Init(boardFrame)
    if init then return end
    init = true

    board = boardFrame
end

return GraveEffectsController
