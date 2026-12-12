local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local HonoredEffectsConfig = require(ReplicatedStorage.Shared.Sprites.HonoredEffectsConfig)
local HonoredSingularityConfig = require(ReplicatedStorage.Shared.Sprites.HonoredSingularityConfig)
local SpeedController = require(script.Parent.SpeedController)

local Effects = HonoredEffectsConfig.Effects
local TILE_PIXELS = HonoredEffectsConfig.TILE_PIXELS

-- Tiles per second, matching the shotgun's pellets so hits land as the ball passes
local BALL_SPEED = ClassConfig.Classes.HonoredOne.Repulsion.BallSpeed
-- Red's orb is small and crisp, at the pieces' pixel scale. Behind it, a wake is laid every TRAIL_STEP
-- tiles (dust walls either side of its channel, sweeping back and then pushing outward), and a front where it stops
-- (splitting down the middle and peeling back along both sides); each plays once, fading to nothing as it spreads
local TRAIL_STEP = 1.5

-- Seconds; Oblivion's slow impact frame holds this long (ClassConfig's RevealDelay counts it) before the board blows
local OBLIVION_HOLD = ClassConfig.Classes.HonoredOne.Oblivion.ImpactHold
local IMPACT_HOLD = 0.12
local HEART_SCALE = 1.6
local EXPLOSION_FADE_FROM = 0.55

-- Cognitive Overload, in seconds: the hand sign over the board, the eyes popping in and stretching out past the
-- screen's edges, then the domain rushes out of the middle with a jittering white splatter and rings, and leaves
-- by slicing into a spinning X that closes on them (the X is a window onto the still domain)
local OVERLOAD_FADE = 0.3
local OVERLOAD_EYES_AT = 0.7
local OVERLOAD_EYES_POP = 0.3
local OVERLOAD_EYES_HOLD = 0.8
local OVERLOAD_EYES_STRETCH = 0.3
local OVERLOAD_DOMAIN_AT = 2.2
-- How long the domain takes to rush out of the middle, and how zoomed in the nebula starts
local OVERLOAD_BURST = 0.55
local NEBULA_RUSH = 2.2
local OVERLOAD_DOMAIN_TIME = 1.8
local OVERLOAD_EXIT_TIME = 2.2
-- The splatter and rings shake by up to this share of the screen, this often (seconds)
local JITTER = 0.006
local JITTER_TIME = 0.05
-- Degrees the X turns while it thins away
local EXIT_SPIN = 270
-- Share of the screen's height the hand fills, and the share of its width each eye takes
local HAND_HEIGHT = 0.62
local EYE_WIDTH = 0.42
-- Share of the screen's width each eye hangs off its edge
local EYE_CROP = 0.05
-- Share of the screen's height the splatter and its rings fill
local SPLATTER_HEIGHT = 0.42
local HALO_HEIGHT = 0.9
-- The two slashes the domain breaks into on the way out (degrees from horizontal)
local EXIT_ANGLES = {32, -32}

local MaxConfig = ClassConfig.Classes.HonoredOne.MaxSingularity

-- Blue's debris, like the reference clip: chunks of ground torn up and whipped round into the blue
local DEBRIS_KINDS = {"DebrisSlabA", "DebrisSlabB", "DebrisRockA", "DebrisRockB", "DebrisSplinter"}
local DEBRIS_PER_TILE = 2
-- Tiles a chunk lifts off the ground as it's torn up
local DEBRIS_LIFT = 0.25
-- Seconds to be pulled in (each chunk takes 80-125% of it) and the spread of start times
local DEBRIS_PULL_TIME = 0.65
local DEBRIS_STAGGER = 0.15
-- How tightly the spiral winds (radians turned each time the distance halves is this times 0.69), the distance it
-- counts down to, and how much a chunk tumbles as it goes round (1 = turns with its path)
local DEBRIS_SWIRL = 0.9
local DEBRIS_CORE = 0.08
local DEBRIS_TUMBLE = 1.4
-- Max Singularity's chunks spin up to this much (degrees) over the lap
local DEBRIS_SPIN = 720
-- Max Singularity: chunks dragged along behind the orb trail it by DEBRIS_LAG_MIN to DEBRIS_LAG_MAX (radians) and
-- swirl up to DEBRIS_ORBIT_SPREAD tiles either side of its path, so they read as a vortex around it, not under it;
-- they get swallowed where the lap ends over DEBRIS_SWALLOW_TIME seconds
local DEBRIS_LAG_MIN = 0.35
local DEBRIS_LAG_MAX = 1.3
local DEBRIS_ORBIT_SPREAD = 0.6
local DEBRIS_SWALLOW_TIME = 0.2

local board = nil
local layer = nil
-- The orb sits on its tile under the pieces, like souls and traps
local groundLayer = nil
-- Red's dust trail: on the ground under the pieces (so the pieces it blows away stay visible), clipped to the board
local trailLayer = nil
local orb = nil
-- The Repulsion orb held in the King's hand while it's aimed: {Image, Stop}
local handOrb = nil
-- A Repulsion ball on its way into the orb: Oblivion waits for it to arrive. {Done, Waiters}
local flight = nil
-- A Max Singularity lap still rolling: the orb it leaves waits until it's done. {Done, Waiters}
local lap = nil
-- The hand orb is drawn small next to the King, like a marble in his palm
local HAND_ORB_SCALE = 0.6

-- The Honored One's (dev class) effects, played from the server's HonoredFx events so everyone in the match sees them
local HonoredEffectsController = {}

local function ToBoardPosition(column, row)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5) / BoardConfig.SIZE)
end

local function GetLayer()
    if layer and layer.Parent then return layer end

    layer = Instance.new("Frame")
    layer.Name = "HonoredEffects"
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = 8
    layer.Interactable = false
    layer.Parent = board

    return layer
end

local function GetTrailLayer()
    if trailLayer and trailLayer.Parent then return trailLayer end

    trailLayer = Instance.new("Frame")
    trailLayer.Name = "HonoredTrail"
    trailLayer.BackgroundTransparency = 1
    trailLayer.Size = UDim2.fromScale(1, 1)
    trailLayer.ZIndex = 2
    trailLayer.ClipsDescendants = true
    trailLayer.Interactable = false
    trailLayer.Parent = board

    return trailLayer
end

local function GetGroundLayer()
    if groundLayer and groundLayer.Parent then return groundLayer end

    groundLayer = Instance.new("Frame")
    groundLayer.Name = "HonoredGround"
    groundLayer.BackgroundTransparency = 1
    groundLayer.Size = UDim2.fromScale(1, 1)
    groundLayer.ZIndex = 2
    groundLayer.Interactable = false
    groundLayer.Parent = board

    return groundLayer
end

-- Max Singularity's orb lives on a sheet of its own
local function GetSheet(effectName)
    return HonoredSingularityConfig.Effects[effectName] and HonoredSingularityConfig or HonoredEffectsConfig
end

local function SetFrame(image, effectName, frame)
    local rect = GetSheet(effectName).Effects[effectName].Rects[frame]

    -- Mirrored sprites read their rect right to left
    if image:GetAttribute("Mirrored") then
        image.ImageRectOffset = Vector2.new(rect[1] + rect[3], rect[2])
        image.ImageRectSize = Vector2.new(-rect[3], rect[4])
        return
    end

    image.ImageRectOffset = Vector2.new(rect[1], rect[2])
    image.ImageRectSize = Vector2.new(rect[3], rect[4])
end

local function NewSprite(effectName, parent, zIndex)
    local image = Instance.new("ImageLabel")
    image.Name = effectName
    image.BackgroundTransparency = 1
    image.Image = GetSheet(effectName).ASSET_ID
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.ZIndex = zIndex or 8
    image.Interactable = false
    SetFrame(image, effectName, 1)
    image.Parent = parent

    return image
end

-- A sprite on the board, centered on a tile, at the pieces' pixel scale
local function NewBoardSprite(effectName, column, row)
    local image = NewSprite(effectName, GetLayer())
    local rect = GetSheet(effectName).Effects[effectName].Rects[1]

    image.Size = UDim2.fromScale(rect[3] / TILE_PIXELS / BoardConfig.SIZE, rect[4] / TILE_PIXELS / BoardConfig.SIZE)
    image.Position = ToBoardPosition(column, row)

    return image
end

-- Steps through the frames; one-shots follow the game speed and call onDone after the last frame
-- Returns a function that stops a looped sprite
-- startFrame (optional) starts partway through, so copies of one effect don't move in step
-- isRealTime keeps a one-shot off the Game Speed setting, so it stays in step with a reveal the server times
local function Play(image, effectName, isLooped, onDone, startFrame, isRealTime)
    local effect = GetSheet(effectName).Effects[effectName]
    local frame = startFrame or 1
    SetFrame(image, effectName, frame)
    local isStopped = false

    task.spawn(function()
        while not isStopped and image.Parent do
            task.wait((isLooped or isRealTime) and effect.FrameTime or SpeedController.Scale(effect.FrameTime))
            if isStopped or not image.Parent then break end

            if frame < #effect.Rects then
                frame += 1
            elseif isLooped then
                frame = 1
            else
                break
            end

            SetFrame(image, effectName, frame)
        end

        if not isStopped and onDone then
            onDone()
        end
    end)

    return function()
        isStopped = true
    end
end

local function FadeAndDestroy(image, duration)
    local tween = TweenService:Create(image, TweenInfo.new(SpeedController.Scale(duration)), {ImageTransparency = 1})
    tween.Completed:Connect(function()
        image:Destroy()
    end)
    tween:Play()
end

--SINGULARITY--

--DEBRIS--

-- A chunk torn out of the ground, in the air above the pieces, at a random tilt
local function NewDebris(column, row)
    local kind = DEBRIS_KINDS[math.random(1, #DEBRIS_KINDS)]
    local chunk = NewBoardSprite(kind, column, row)
    chunk.ZIndex = 9
    chunk.Rotation = math.random(0, 359)

    return chunk
end

local function PuffDust(column, row)
    local puff = NewBoardSprite("DebrisDust", column, row)
    puff.ZIndex = 8
    Play(puff, "DebrisDust", false, function()
        puff:Destroy()
    end)
end

-- Pulls a chunk off its tile and down a smooth spiral into the point. Every chunk turns the same way, so together
-- they read as one vortex; like water down a drain, it starts slow and whips round faster the closer it gets (a log
-- spiral), lifting off the ground as it's torn up and dropping into the point, shrinking and fading at the end
local function SpiralIn(chunk, fromX, fromY, toX, toY, delay)
    local deltaX, deltaY = fromX - toX, fromY - toY
    local startRadius = math.max(math.sqrt(deltaX * deltaX + deltaY * deltaY), 0.1)
    local startAngle = math.atan2(deltaY, deltaX)
    local startRotation = chunk.Rotation
    local startSize = chunk.Size
    local duration = SpeedController.Scale(DEBRIS_PULL_TIME * (0.8 + math.random() * 0.45))

    task.delay(SpeedController.Scale(delay), function()
        if not chunk.Parent then return end

        local startTime = time()
        local connection = nil

        connection = RunService.RenderStepped:Connect(function()
            local progress = math.min((time() - startTime) / duration, 1)
            -- Slow to come loose, then sucked in harder and harder
            local pulled = progress * progress * (3 - 2 * progress) * 0.35 + progress ^ 2.4 * 0.65
            local radius = startRadius * (1 - pulled)
            local turned = DEBRIS_SWIRL * math.log(startRadius / math.max(radius, DEBRIS_CORE))
            local angle = startAngle + turned
            -- Up off the ground as it tears loose, settling into the point as it arrives
            local lift = DEBRIS_LIFT * math.sin(math.min(progress * 2.2, 1) * math.pi / 2) * (1 - pulled)

            chunk.Position = ToBoardPosition(toX + math.cos(angle) * radius, toY + math.sin(angle) * radius + lift)
            chunk.Rotation = startRotation + math.deg(turned) * DEBRIS_TUMBLE
            local shrink = 1 - math.clamp((progress - 0.65) / 0.35, 0, 1) * 0.7
            chunk.Size = UDim2.fromScale(startSize.X.Scale * shrink, startSize.Y.Scale * shrink)
            chunk.ImageTransparency = math.clamp((progress - 0.85) / 0.15, 0, 1)

            if progress < 1 then return end

            connection:Disconnect()
            chunk:Destroy()
        end)
    end)
end

-- Blue tears the spread's tiles up and pulls the chunks round and into the blue at its middle
local function PlaySingularity(fx)
    local ring = NewBoardSprite("SingularityRing", fx.Center.Column, fx.Center.Row)

    Play(ring, "SingularityRing", false, function()
        ring:Destroy()
    end)

    for _, tile in ipairs(fx.Tiles or {}) do
        PuffDust(tile.Column, tile.Row)

        for _ = 1, DEBRIS_PER_TILE do
            local x = tile.Column + (math.random() - 0.5) * 0.7
            local y = tile.Row + (math.random() - 0.5) * 0.7
            SpiralIn(NewDebris(x, y), x, y, fx.Center.Column, fx.Center.Row, math.random() * DEBRIS_STAGGER)
        end
    end
end

-- A massive orb rolls one lap around the King, from fx.Start back to it, then the ring closes where it ends
local function PlayMaxSingularity(fx)
    local center, start = fx.Center, fx.Start
    local startAngle = math.atan2(start.Row - center.Row, start.Column - center.Column)
    local radius = MaxConfig.Radius
    local duration = SpeedController.Scale(MaxConfig.RollTime)

    local myLap = {Done = false, Waiters = {}}
    lap = myLap

    local ball = NewBoardSprite("MaxSingularityOrb", start.Column, start.Row)
    ball.ZIndex = 10
    local stopBall = Play(ball, "MaxSingularityOrb", true)

    -- Debris from every tile of the 5x5: each chunk waits on the ground until the orb comes round to it, is torn up,
    -- then dragged round behind the orb at the orb's distance
    local chunks = {}
    for column = center.Column - radius, center.Column + radius do
        for row = center.Row - radius, center.Row + radius do
            if column == center.Column and row == center.Row then continue end
            if column < 1 or row < 1 or column > BoardConfig.SIZE or row > BoardConfig.SIZE then continue end

            for _ = 1, DEBRIS_PER_TILE do
                local x = column + (math.random() - 0.5) * 0.7
                local y = row + (math.random() - 0.5) * 0.7
                local angle = math.atan2(y - center.Row, x - center.Column)
                local image = NewDebris(x, y)
                image.Visible = false

                table.insert(chunks, {
                    Image = image,
                    Radius = math.sqrt((x - center.Column) ^ 2 + (y - center.Row) ^ 2),
                    Orbit = radius + (math.random() - 0.5) * 2 * DEBRIS_ORBIT_SPREAD,
                    -- Share of the lap at which the orb reaches it
                    LiftAt = ((angle - startAngle) % (math.pi * 2)) / (math.pi * 2),
                    Lag = DEBRIS_LAG_MIN + math.random() * (DEBRIS_LAG_MAX - DEBRIS_LAG_MIN),
                    Spin = math.random(-DEBRIS_SPIN, DEBRIS_SPIN),
                    Rotation = image.Rotation,
                    X = x,
                    Y = y,
                })
            end
        end
    end

    local startTime = time()
    local connection = nil

    connection = RunService.RenderStepped:Connect(function()
        local progress = math.min((time() - startTime) / duration, 1)
        local angle = startAngle + progress * math.pi * 2
        ball.Position = ToBoardPosition(center.Column + math.cos(angle) * radius, center.Row + math.sin(angle) * radius)

        for _, chunk in ipairs(chunks) do
            if progress < chunk.LiftAt then continue end

            if not chunk.Image.Visible then
                chunk.Image.Visible = true
                PuffDust(chunk.X, chunk.Y)
            end

            -- Swept up into the orb's path over a short stretch of the lap, then kept just behind it
            local caught = math.clamp((progress - chunk.LiftAt) / 0.15, 0, 1)
            local chunkAngle = angle - chunk.Lag * caught
            local chunkRadius = chunk.Radius + (chunk.Orbit - chunk.Radius) * caught
            local orbitX = center.Column + math.cos(chunkAngle) * chunkRadius
            local orbitY = center.Row + math.sin(chunkAngle) * chunkRadius

            chunk.Image.Position = ToBoardPosition(chunk.X + (orbitX - chunk.X) * caught, chunk.Y + (orbitY - chunk.Y) * caught + DEBRIS_LIFT * caught)
            chunk.Image.Rotation = chunk.Rotation + chunk.Spin * (progress - chunk.LiftAt)
        end

        if progress < 1 then return end

        connection:Disconnect()
        stopBall()
        FadeAndDestroy(ball, 0.2)
        PlaySingularity({Center = start})

        -- Only now does the orb it left appear
        myLap.Done = true
        if lap == myLap then
            lap = nil
        end
        for _, waiter in ipairs(myLap.Waiters) do
            task.spawn(waiter)
        end

        -- Everything it dragged round is swallowed where the lap ends
        for _, chunk in ipairs(chunks) do
            local swallow = TweenService:Create(chunk.Image, TweenInfo.new(SpeedController.Scale(DEBRIS_SWALLOW_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
                Position = ToBoardPosition(start.Column, start.Row),
                ImageTransparency = 1,
            })
            swallow.Completed:Connect(function()
                chunk.Image:Destroy()
            end)
            swallow:Play()
        end
    end)
end

-- A nil tile removes the orb
local function SetOrb(tile)
    if orb then
        orb.Stop()
        orb.Image:Destroy()
        orb = nil
    end

    if not tile then return end

    local image = NewBoardSprite("SingularityOrb", tile.Column, tile.Row)
    image.Parent = GetGroundLayer()
    image.ZIndex = 2
    orb = {Image = image, Column = tile.Column, Row = tile.Row, Stop = Play(image, "SingularityOrb", true)}
end

--REPULSION--

-- pivot is the King's gun pivot (centered on his hand); nil takes the orb away
-- effectName is the mode's charge: RepulsionCharge (red) or SingularityCharge (blue)
function HonoredEffectsController.SetHandOrb(pivot, effectName)
    if handOrb and handOrb.Image.Parent == pivot and handOrb.Effect == effectName then return end

    if handOrb then
        handOrb.Stop()
        handOrb.Image:Destroy()
        handOrb = nil
    end

    if not pivot then return end

    -- The pivot is GUN_PIVOT_TILES wide, so the orb is sized against that to keep the pieces' pixel scale
    local rect = Effects[effectName].Rects[1]
    local pivotTiles = pivot.Size.X.Scale
    local image = NewSprite(effectName, pivot, 5)
    image.Position = UDim2.fromScale(0.5, 0.5)
    image.Size = UDim2.fromScale(rect[3] / TILE_PIXELS / pivotTiles * HAND_ORB_SCALE, rect[4] / TILE_PIXELS / pivotTiles * HAND_ORB_SCALE)

    handOrb = {Image = image, Effect = effectName, Stop = Play(image, effectName, true)}
end

-- A piece of Red's dust trail (RepulsionWake or RepulsionFront) on the orb's path, facing the way it flies
local function DropDust(effectName, column, row, rotation)
    local effect = GetSheet(effectName).Effects[effectName]
    local dust = NewBoardSprite(effectName, column, row)
    dust.Parent = GetTrailLayer()
    -- The path point sits at the effect's Anchor (the wake's channel, the front's starting wall)
    dust.AnchorPoint = Vector2.new(effect.Anchor[1], effect.Anchor[2])
    dust.ZIndex = 2
    -- Lined up exactly with the orb's path, so the trail stays symmetrical
    dust.Rotation = rotation

    Play(dust, effectName, false, function()
        dust:Destroy()
    end)

    -- Fades as it spreads, holding at first so the push reads
    TweenService:Create(dust, TweenInfo.new(SpeedController.Scale(#effect.Rects * effect.FrameTime), Enum.EasingStyle.Quad, Enum.EasingDirection.In), {ImageTransparency = 1}):Play()
end

-- The impact frame: the board drops to black and white for a beat with a burst centered on a tile. It's drawn at
-- twice the board's size and clipped to the board, so it covers the board wherever the tile is. heartEffect
-- (optional) is drawn over the burst's middle. Yields for hold (seconds, IMPACT_HOLD by default)
local function PlayImpact(column, row, heartEffect, hold, isRealTime)
    local clip = Instance.new("Frame")
    clip.Name = "ImpactClip"
    clip.BackgroundTransparency = 1
    clip.Size = UDim2.fromScale(1, 1)
    clip.ClipsDescendants = true
    clip.ZIndex = 10
    clip.Interactable = false
    clip.Parent = GetLayer()

    local impact = NewSprite("OblivionImpact", clip, 10)
    impact.Size = UDim2.fromScale(2, 2)
    impact.Position = ToBoardPosition(column, row)

    if heartEffect then
        local rect = Effects[heartEffect].Rects[1]
        local heart = NewSprite(heartEffect, clip, 11)
        -- Drawn big enough to cover the burst's purple heart
        heart.Size = UDim2.fromScale(rect[3] / TILE_PIXELS / BoardConfig.SIZE * HEART_SCALE, rect[4] / TILE_PIXELS / BoardConfig.SIZE * HEART_SCALE)
        heart.Position = ToBoardPosition(column, row)
    end

    local holdTime = hold or IMPACT_HOLD
    local half = isRealTime and holdTime / 2 or SpeedController.Scale(holdTime / 2)
    task.wait(half)
    SetFrame(impact, "OblivionImpact", 2)
    task.wait(half)
    clip:Destroy()
end

-- Red's orb flies from the King to the board's edge, laying a dust trail behind it that slowly dissipates
-- fx.IntoOrb: it ends on a Max orb, which swallows it; Oblivion waits for it to get there
local function PlayRepulsion(fx)
    local from, to = fx.From, fx.To
    local deltaX, deltaY = to.Column - from.Column, to.Row - from.Row
    local length = math.sqrt(deltaX * deltaX + deltaY * deltaY)
    if length == 0 then return end

    local directionX, directionY = deltaX / length, deltaY / length
    -- Screen rotation for sprites drawn flying up (rows count up the board, Rotation turns clockwise)
    local rotation = math.deg(math.atan2(directionX, directionY))
    local myFlight = nil

    if fx.IntoOrb then
        myFlight = {Done = false, Waiters = {}}
        flight = myFlight
    end

    local function Arrive()
        if not myFlight then return end

        myFlight.Done = true
        if flight == myFlight then
            flight = nil
        end

        for _, waiter in ipairs(myFlight.Waiters) do
            task.spawn(waiter)
        end
    end

    local ball = NewBoardSprite("RedOrb", from.Column, from.Row)
    ball.ZIndex = 9

    local dropped = 0
    local startTime = time()
    local connection = nil

    connection = RunService.RenderStepped:Connect(function()
        -- Real time, not Game Speed: the server times Oblivion off the orb's flight
        local travelled = math.min((time() - startTime) * BALL_SPEED, length)
        ball.Position = ToBoardPosition(from.Column + directionX * travelled, from.Row + directionY * travelled)

        -- Dust is laid all the way from the King to where the orb stops
        while dropped * TRAIL_STEP <= travelled do
            local distance = dropped * TRAIL_STEP
            DropDust("RepulsionWake", from.Column + directionX * distance, from.Row + directionY * distance, rotation)
            dropped += 1
        end

        if travelled < length then return end

        connection:Disconnect()

        if fx.IntoOrb then
            ball:Destroy()
            Arrive()
        else
            -- Where it stops, the dust splits and peels back along both sides
            DropDust("RepulsionFront", to.Column, to.Row, rotation)
            FadeAndDestroy(ball, 0.15)
        end
    end)
end

--OBLIVION--

-- Red meets blue on the orb: they spiral together into purple, the board drops to black and white for a long,
-- slow impact frame, then the blast fills the whole board
local function PlayOblivion(fx)
    -- Red has to reach blue first: the orb stays until the Repulsion ball is swallowed by it
    if flight and not flight.Done then
        table.insert(flight.Waiters, function()
            PlayOblivion(fx)
        end)
        return
    end

    local center = fx.Center
    SetOrb(nil)

    local merge = NewBoardSprite("OblivionMerge", center.Column, center.Row)

    Play(merge, "OblivionMerge", false, function()
        merge:Destroy()

        -- A long beat of black and white for suspense, then the whole board goes up
        PlayImpact(center.Column, center.Row, nil, OBLIVION_HOLD, true)

        local clip = Instance.new("Frame")
        clip.Name = "OblivionClip"
        clip.BackgroundTransparency = 1
        clip.Size = UDim2.fromScale(1, 1)
        clip.ClipsDescendants = true
        clip.ZIndex = 9
        clip.Interactable = false
        clip.Parent = GetLayer()

        local explosion = NewSprite("OblivionExplosion", clip, 9)
        -- Drawn twice the board's size around the orb so it covers the board wherever the orb is
        explosion.Size = UDim2.fromScale(2.2, 2.2)
        explosion.Position = ToBoardPosition(center.Column, center.Row)
        local frames = #Effects.OblivionExplosion.Rects
        local fadeAt = math.floor(frames * EXPLOSION_FADE_FROM)

        task.delay(Effects.OblivionExplosion.FrameTime * fadeAt, function()
            if explosion.Parent then
                TweenService:Create(explosion, TweenInfo.new(Effects.OblivionExplosion.FrameTime * (frames - fadeAt)), {ImageTransparency = 1}):Play()
            end
        end)

        Play(explosion, "OblivionExplosion", false, function()
            clip:Destroy()
        end, nil, true)
    end, nil, true)
end

--COGNITIVE OVERLOAD--

local function Tween(instance, duration, goals, style)
    local tween = TweenService:Create(instance, TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goals)
    tween:Play()
    return tween
end

-- Covers the whole screen, cropping the sides or top so the art keeps its shape
local function NewScreenSprite(effectName, parent, zIndex)
    local image = NewSprite(effectName, parent, zIndex)
    image.Size = UDim2.fromScale(1, 1)
    image.Position = UDim2.fromScale(0.5, 0.5)
    image.ScaleType = Enum.ScaleType.Crop

    return image
end

-- A square sprite centered on the screen, sized by the screen's height
local function NewCenterSprite(effectName, parent, zIndex, height)
    local image = NewSprite(effectName, parent, zIndex)
    image.Position = UDim2.fromScale(0.5, 0.5)
    image.Size = UDim2.fromScale(height, height)
    image.SizeConstraint = Enum.SizeConstraint.RelativeYY

    return image
end

-- Shakes a centered sprite in small random steps until it's gone
local function Jitter(image)
    task.spawn(function()
        while image.Parent do
            image.Position = UDim2.fromScale(0.5 + (math.random() * 2 - 1) * JITTER, 0.5 + (math.random() * 2 - 1) * JITTER)
            task.wait(JITTER_TIME)
        end
    end)
end

-- The eyes pop in and open, hold, then stretch out sideways past the screen's edges and vanish
local function PopEyes(root)
    local eyeRect = Effects.OverloadEyeLeft.Rects[1]
    local eyeHeight = EYE_WIDTH * eyeRect[4] / eyeRect[3]

    for _, side in ipairs({"Left", "Right"}) do
        local name = "OverloadEye" .. side
        local outward = side == "Left" and -1 or 1
        local eye = NewSprite(name, root, 2)
        eye.AnchorPoint = Vector2.new(0.5, 0.5)
        -- Each eye's middle sits a little inside the screen, so its outer corner is cropped
        eye.Position = UDim2.fromScale(0.5 + outward * (0.5 - EYE_WIDTH / 2 + EYE_CROP), 0.36)
        eye.Size = UDim2.fromScale(EYE_WIDTH * 0.55, eyeHeight * 0.55)
        eye.SizeConstraint = Enum.SizeConstraint.RelativeXX

        Tween(eye, OVERLOAD_EYES_POP, {Size = UDim2.fromScale(EYE_WIDTH, eyeHeight)}, Enum.EasingStyle.Back)
        Play(eye, name, false)

        task.delay(OVERLOAD_EYES_POP + OVERLOAD_EYES_HOLD, function()
            local info = TweenInfo.new(OVERLOAD_EYES_STRETCH, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            TweenService:Create(eye, info, {
                Size = UDim2.fromScale(EYE_WIDTH * 3.2, eyeHeight * 1.15),
                Position = UDim2.fromScale(0.5 + outward * 1.1, 0.36),
                ImageTransparency = 1,
            }):Play()
        end)
    end
end

-- One slash of the exit: a rotated band that is a window onto the domain, splatter and rings included, and
-- thins down to a line. Everything inside is sized in pixels so it holds still while the band closes.
local function NewExitBand(root, angle)
    local band = Instance.new("CanvasGroup")
    band.Name = "ExitBand"
    band.BackgroundTransparency = 1
    band.AnchorPoint = Vector2.new(0.5, 0.5)
    band.Position = UDim2.fromScale(0.5, 0.5)
    band.Size = UDim2.fromScale(3, 0.75)
    band.Rotation = angle
    band.ZIndex = 7
    band.Parent = root

    local screen = root.AbsoluteSize

    local nebula = NewScreenSprite("OverloadNebula", band, 1)
    -- Same zoom the domain ends on, so nothing jumps when the X takes over
    nebula.Size = UDim2.fromOffset(screen.X * 1.2, screen.Y * 1.2)

    local halo = NewSprite("OverloadHalo", band, 2)
    halo.Size = UDim2.fromOffset(screen.Y * HALO_HEIGHT, screen.Y * HALO_HEIGHT)

    local splatter = NewSprite("OverloadSplatter", band, 3)
    splatter.Size = UDim2.fromOffset(screen.Y * SPLATTER_HEIGHT, screen.Y * SPLATTER_HEIGHT)

    for _, child in ipairs({nebula, halo, splatter}) do
        child.Position = UDim2.fromScale(0.5, 0.5)
    end

    return band, {Halo = halo, Splatter = splatter, Nebula = nebula}
end

-- Plays over the whole screen for everyone in the match, never at the game's Speed setting (it's a fixed cutscene)
local function PlayOverload()
    local hud = Players.LocalPlayer.PlayerGui:FindFirstChild("GameHUD")

    local gui = Instance.new("ScreenGui")
    gui.Name = "CognitiveOverload"
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.DisplayOrder = (hud and hud.DisplayOrder or 0) + 60
    -- Layers stack by sibling, so the domain's portal covers the hand and eyes
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = Players.LocalPlayer.PlayerGui

    -- No backdrop: the board stays visible behind the hand sign and eyes
    local root = Instance.new("CanvasGroup")
    root.Name = "Root"
    root.BackgroundTransparency = 1
    root.Size = UDim2.fromScale(1, 1)
    root.GroupTransparency = 1
    root.Parent = gui

    local stops = {}

    local handRect = Effects.HandSign.Rects[1]
    local hand = NewSprite("HandSign", root, 3)
    hand.AnchorPoint = Vector2.new(0.5, 1)
    hand.Position = UDim2.fromScale(0.5, 1.02)
    hand.Size = UDim2.fromScale(HAND_HEIGHT * 1.15, HAND_HEIGHT * 1.15)
    hand.SizeConstraint = Enum.SizeConstraint.RelativeYY

    local aspect = Instance.new("UIAspectRatioConstraint")
    aspect.AspectRatio = handRect[3] / handRect[4]
    aspect.Parent = hand

    Tween(root, OVERLOAD_FADE, {GroupTransparency = 0})
    Tween(hand, OVERLOAD_DOMAIN_AT, {Size = UDim2.fromScale(HAND_HEIGHT, HAND_HEIGHT)})

    task.delay(OVERLOAD_EYES_AT, PopEyes, root)

    task.delay(OVERLOAD_DOMAIN_AT, function()
        -- The domain rushes out of the middle: a growing circle opens onto the nebula, which zooms in as it comes,
        -- and the splatter and rings burst out with it
        local screen = root.AbsoluteSize
        local reach = math.sqrt(screen.X ^ 2 + screen.Y ^ 2) * 1.05

        local portal = Instance.new("CanvasGroup")
        portal.Name = "Portal"
        portal.BackgroundTransparency = 1
        portal.AnchorPoint = Vector2.new(0.5, 0.5)
        portal.Position = UDim2.fromScale(0.5, 0.5)
        portal.Size = UDim2.fromOffset(0, 0)
        portal.ZIndex = 5
        portal.Parent = root

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0.5, 0)
        corner.Parent = portal

        local nebula = NewSprite("OverloadNebula", portal, 1)
        nebula.Position = UDim2.fromScale(0.5, 0.5)
        nebula.ScaleType = Enum.ScaleType.Crop
        nebula.Size = UDim2.fromOffset(screen.X * NEBULA_RUSH, screen.Y * NEBULA_RUSH)
        table.insert(stops, Play(nebula, "OverloadNebula", true))

        local halo = NewCenterSprite("OverloadHalo", root, 6, 0)
        local splatter = NewCenterSprite("OverloadSplatter", root, 7, 0)
        Jitter(splatter)
        Jitter(halo)

        local rush = TweenInfo.new(OVERLOAD_BURST, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        TweenService:Create(portal, rush, {Size = UDim2.fromOffset(reach, reach)}):Play()
        TweenService:Create(nebula, rush, {Size = UDim2.fromOffset(screen.X * 1.1, screen.Y * 1.1)}):Play()
        TweenService:Create(splatter, rush, {Size = UDim2.fromScale(SPLATTER_HEIGHT, SPLATTER_HEIGHT)}):Play()
        TweenService:Create(halo, TweenInfo.new(OVERLOAD_BURST * 1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = UDim2.fromScale(HALO_HEIGHT, HALO_HEIGHT)}):Play()

        task.wait(OVERLOAD_BURST)
        Tween(nebula, OVERLOAD_DOMAIN_TIME - OVERLOAD_BURST, {Size = UDim2.fromOffset(screen.X * 1.2, screen.Y * 1.2)}, Enum.EasingStyle.Linear)

        task.wait(OVERLOAD_DOMAIN_TIME)

        -- The domain slices apart into an X that spins and closes on the splatter and rings, revealing the board
        local bands = {}
        local shakers = {}
        for _, angle in ipairs(EXIT_ANGLES) do
            local band, inside = NewExitBand(root, angle)
            table.insert(bands, band)
            table.insert(shakers, inside)

            -- The domain keeps twinkling and drifting closer the whole way out
            table.insert(stops, Play(inside.Nebula, "OverloadNebula", true))
            Tween(inside.Nebula, OVERLOAD_EXIT_TIME, {Size = UDim2.fromOffset(screen.X * 1.4, screen.Y * 1.4)}, Enum.EasingStyle.Linear)
        end
        for _, child in ipairs(root:GetChildren()) do
            if child:IsA("GuiObject") and child.Name ~= "ExitBand" then
                child.Visible = false
            end
        end

        -- The X turns but what it shows doesn't: the inside is turned back every frame, and the splatter and
        -- rings keep shaking together in both slashes
        local shakeOffset = Vector2.zero
        local lastShake = 0
        local follow = RunService.RenderStepped:Connect(function()
            if time() - lastShake >= JITTER_TIME then
                lastShake = time()
                local size = root.AbsoluteSize.X * JITTER
                shakeOffset = Vector2.new((math.random() * 2 - 1) * size, (math.random() * 2 - 1) * size)
            end

            for index, band in ipairs(bands) do
                for _, child in ipairs(band:GetChildren()) do
                    child.Rotation = -band.Rotation
                end

                -- The shake is in screen space, so it's turned into the band's own space
                local angle = math.rad(-band.Rotation)
                local offset = Vector2.new(
                    shakeOffset.X * math.cos(angle) - shakeOffset.Y * math.sin(angle),
                    shakeOffset.X * math.sin(angle) + shakeOffset.Y * math.cos(angle)
                )
                local inside = shakers[index]
                inside.Halo.Position = UDim2.new(0.5, offset.X, 0.5, offset.Y)
                inside.Splatter.Position = UDim2.new(0.5, offset.X, 0.5, offset.Y)
            end
        end)

        -- The X spins the whole time but only closes at the end
        for index, band in ipairs(bands) do
            local spin = TweenInfo.new(OVERLOAD_EXIT_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
            local thin = TweenInfo.new(OVERLOAD_EXIT_TIME, Enum.EasingStyle.Quart, Enum.EasingDirection.In)
            TweenService:Create(band, spin, {Rotation = EXIT_ANGLES[index] + EXIT_SPIN}):Play()
            TweenService:Create(band, thin, {Size = UDim2.fromScale(3, 0)}):Play()
        end
        task.wait(OVERLOAD_EXIT_TIME)
        follow:Disconnect()

        for _, stop in ipairs(stops) do
            stop()
        end
        gui:Destroy()
    end)
end

--EVENTS--

local PLAYERS = {
    Singularity = PlaySingularity,
    MaxSingularity = PlayMaxSingularity,
    Repulsion = PlayRepulsion,
    Oblivion = PlayOblivion,
    Overload = PlayOverload,
    Orb = function(fx)
        -- A Max Singularity still rolling drops its orb when the lap ends, not before
        if fx.Tile and lap and not lap.Done then
            table.insert(lap.Waiters, function()
                SetOrb(fx.Tile)
            end)
            return
        end

        SetOrb(fx.Tile)
    end,
}

-- fx is the server's HonoredFx table; Kind picks the effect
function HonoredEffectsController.Play(fx)
    local play = typeof(fx) == "table" and PLAYERS[fx.Kind]
    if not play or not board then return end

    play(fx)
end

-- A new or finished match takes the orb away
function HonoredEffectsController.Clear()
    flight = nil
    lap = nil
    SetOrb(nil)

    if trailLayer then
        trailLayer:ClearAllChildren()
    end
    HonoredEffectsController.SetHandOrb(nil)

    if layer then
        layer:ClearAllChildren()
    end
end

local init = false
function HonoredEffectsController.Init(boardFrame)
    if init then return end
    init = true

    board = boardFrame
end

return HonoredEffectsController
