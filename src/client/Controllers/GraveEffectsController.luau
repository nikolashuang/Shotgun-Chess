local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local EffectSpriteClass = require(script.Parent.Parent.UI.EffectSpriteClass)
local SoundController = require(script.Parent.SoundController)
local SpeedController = require(script.Parent.SpeedController)

-- Shares of GRASP_TIME: the lane lights up while the claw rises behind the King, the claw shuts on him, then rakes him in.
-- What's left is a beat to see where he landed
local WINDUP_SHARE = 0.45
local GRIP_SHARE = 0.12
local DRAG_SHARE = 0.28

-- In tiles
-- The claw rises this far behind the King and closes in to GRIP_GAP, so its fingertips close on him without hiding him
local RISE_GAP = 0.95
local GRIP_GAP = 0.6
-- The claw and the burst reach up to the pieces' bodies, a little above their tiles' centers
local BODY_LIFT = 0.2
-- How far the lane runs on past the King, under the claw
local LANE_OVERRUN = 0.9
local TREMBLE = 0.05

-- The lane lights up from the Knight outward over this share of the wind-up
local LANE_REVEAL_SHARE = 0.55
-- Degrees the Knight rears away from the King, then snaps toward him with the pull
local KNIGHT_LEAN = 14

local SCRATCH_FADE_TIME = 0.6
local LANE_FADE_TIME = 0.2

-- Under the pieces, and over them and their health bars, like BoardEffectsController's layers
local GROUND_Z = 2
local OVERHEAD_Z = 7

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

-- The Grave Knight's Death's Grasp: a giant ghostly claw rises behind the King and rakes him down a marked lane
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

local function NewEffect(effectName, layer, point, rotation)
    local effect = EffectSpriteClass.new(effectName, layer)
    effect.Image.Size = UDim2.fromScale(effect.Width / BoardConfig.SIZE, effect.Height / BoardConfig.SIZE)
    effect.Image.Rotation = rotation or 0
    effect.BasePosition = ToBoardPosition(point)

    activeEffects[effect] = true

    return effect
end

local function RemoveEffect(effect)
    activeEffects[effect] = nil
    effect:Destroy()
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

-- Sprites are drawn facing up; forward points at the Knight, so the claw and the lane's arrows face the way he's dragged
local function GetRotation(forward)
    return math.deg(math.atan2(forward.X, forward.Y))
end

-- From the Knight's tile out past the King's; each piece is {Effect, Distance from the Knight, in tiles}
local function NewLane(knightPoint, forward, length, rotation)
    local lane = {}
    local distance = 0.5

    while distance < length do
        local effect = NewEffect("GraspLane", GetGround(), knightPoint - forward * distance, rotation)
        effect.Image.ImageTransparency = 1

        table.insert(lane, {Effect = effect, Distance = distance, isRaked = false})
        distance += effect.Height
    end

    return lane
end

-- The claw tears the lane up as it passes, leaving gouges that fade
local function RakeLane(lane, knightPoint, forward, rotation, clawDistance)
    for _, strip in ipairs(lane) do
        if not strip.isRaked and strip.Distance >= clawDistance then
            strip.isRaked = true
            RemoveEffect(strip.Effect)

            local scratch = NewEffect("GraspScratch", GetGround(), knightPoint - forward * strip.Distance, rotation)
            FadeOut(scratch, SCRATCH_FADE_TIME)
        end
    end
end

local function PlayGrasp(grasp, token)
    local knightRig, kingRig = grasp.KnightRig, grasp.KingRig
    local knightPoint = grasp.KnightPoint
    local fromPoint, toPoint = grasp.From, grasp.To
    local forward = (knightPoint - fromPoint).Unit
    local rotation = GetRotation(forward)
    local lift = Vector2.new(0, BODY_LIFT)
    local total = SpeedController.Scale(PieceConfig.GraveKnight.GRASP_TIME)
    -- Positive tips a piece to the right
    local lean = -math.sign(forward.X) * KNIGHT_LEAN

    -- A King who moved again or died before the claw got to him isn't dragged back
    local function IsHeld()
        local landing = landings[kingRig]
        return kingRig.Rig.Parent ~= nil and landing ~= nil and kingRig.Column == landing.X and kingRig.Row == landing.Y
    end

    if not IsHeld() then return end

    local lane = NewLane(knightPoint, forward, (knightPoint - fromPoint).Magnitude + LANE_OVERRUN, rotation)
    local laneLength = lane[#lane].Distance

    local claw = NewEffect("GraspRise", GetGround(), fromPoint - forward * RISE_GAP + lift, rotation)
    claw:PlayOnce()

    local isDone = Animate(total * WINDUP_SHARE, token, function(riseAlpha)
        local reached = riseAlpha / LANE_REVEAL_SHARE * laneLength

        for _, strip in ipairs(lane) do
            strip.Effect.Image.ImageTransparency = strip.Distance <= reached and 0.15 or 1
        end

        knightRig:SetTilt(-lean * math.min(riseAlpha * 2, 1))
    end)
    if not isDone then return end

    -- The claw comes up over him and shuts
    RemoveEffect(claw)
    claw = NewEffect("GraspShut", GetOverhead(), fromPoint - forward * RISE_GAP + lift, rotation)

    isDone = Animate(total * GRIP_SHARE, token, function(gripAlpha)
        local gap = RISE_GAP + (GRIP_GAP - RISE_GAP) * math.min(gripAlpha * 2, 1)
        claw.BasePosition = ToBoardPosition(fromPoint - forward * gap + lift)

        kingRig:SetTremble(gripAlpha < 1 and (math.random() * 2 - 1) * TREMBLE or 0)
        knightRig:SetTilt(-lean + lean * 2 * gripAlpha)
    end)
    if not isDone then return end

    if IsHeld() then
        -- Speeds up all the way in, so it lands like a yank
        isDone = Animate(total * DRAG_SHARE, token, function(dragAlpha)
            local point = fromPoint:Lerp(toPoint, dragAlpha ^ 2)

            if IsHeld() then
                kingRig:PlaceAt(point.X, point.Y)
            end

            claw.BasePosition = ToBoardPosition(point - forward * GRIP_GAP + lift)
            RakeLane(lane, knightPoint, forward, rotation, (knightPoint - point):Dot(forward) + GRIP_GAP)
            knightRig:SetTilt(lean * (1 - dragAlpha))
        end)
        if not isDone then return end

        SoundController.Play("PieceMove")
    end

    for _, leftover in ipairs(lane) do
        if not leftover.isRaked then
            FadeOut(leftover.Effect, LANE_FADE_TIME)
        end
    end

    local burst = NewEffect("GraspBurst", GetGround(), toPoint)
    burst:PlayOnce(function()
        RemoveEffect(burst)
    end)

    RemoveEffect(claw)
    claw = NewEffect("GraspFade", GetOverhead(), toPoint - forward * GRIP_GAP + lift, rotation)
    claw:PlayOnce(function()
        RemoveEffect(claw)
    end)

    Animate(total * (1 - WINDUP_SHARE - GRIP_SHARE - DRAG_SHARE), token, function() end)
end

-- A cut short grab never leaves a piece leaning or a King between tiles
local function Settle(grasp)
    grasp.KnightRig:SetTilt(0)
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

            -- The Reaper boss rakes two Kings in at once
            while queue[1] and queue[1].KnightRig == grasp.KnightRig and queue[1].KingRig ~= grasp.KingRig do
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

-- The King's tile changes at once, like any move; only his sprite waits for the claw
function GraveEffectsController.Play(knightRig, kingRig, column, row)
    local from = Vector2.new(kingRig.Column, kingRig.Row)

    kingRig.Column = column
    kingRig.Row = row
    landings[kingRig] = Vector2.new(column, row)

    -- The Knight's tile is kept too, in case he's killed or moves on before his grab plays
    table.insert(queue, {
        KnightRig = knightRig,
        KingRig = kingRig,
        KnightPoint = Vector2.new(knightRig.Column, knightRig.Row),
        From = from,
        To = Vector2.new(column, row),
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
