local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BanditEffectsConfig = require(ReplicatedStorage.Shared.Sprites.BanditEffectsConfig)
local BanditSprites = require(script.Parent.Parent.UI.BanditSprites)
local PieceController = require(script.Parent.PieceController)
local SoundController = require(script.Parent.SoundController)
local SpeedController = require(script.Parent.SpeedController)

local TILE_PIXELS = BanditEffectsConfig.TILE_PIXELS

-- Smoke drifts over the pieces but under their health bars; attacks play over both
local SMOKE_Z = 5
local LAYER_Z = 8

-- See-through enough that pieces inside still show
local SMOKE_TRANSPARENCY = 0.45
local SMOKE_FADE_TIME = 0.5
-- Bombs go off one after another
local BOMB_STAGGER = 0.14

-- In tiles, from a tile's center up to the middle of a body
local BODY_LIFT = 0.35
-- How far along its line a stab is centered
local STAB_REACH = 1.7
local SLASH_REACH = 0.9

-- Degrees he leans into a swing, and seconds to straighten up
local LEAN = 18
local LEAN_TIME = 0.35
local THROW_TIME = 0.17
local DASH_DELAY = 0.1
local DASH_TIME = 0.14
-- Seconds an attack holds the attacker in place before he walks off
local ATTACK_TIME = 0.45

local CHAIN_THROW_TIME = 0.5
-- Swung out from his side: how far round from the King it starts, and how long the chain is there, in tiles
local THROW_SWEEP = math.rad(150)
local THROW_START = 0.6
-- Share of the throw the chain's end runs behind his hand, so it whips round last, and how far the middle has run past
-- the King when it does (a share of the chain's length)
local THROW_LAG = 0.5
local THROW_BOW = 0.14
-- The chain's end whipping round the King before he's swung
local CHAIN_WRAP_TIME = 0.3
local SWING_TIME = 0.6
-- The chain slackening once the King is let go, then snaking back to the Bandit's hand
local CHAIN_RETURN_TIME = 0.42
-- How much of that it spends coming off him
local UNWRAP_SHARE = 0.5

-- Tiles between the centers of two links
local LINK_SPACING = 5 / TILE_PIXELS
-- Made up front, enough for the longest throw and its loosened coils
local LINK_COUNT = 64
-- Links out of sight wait off the board: hiding one shows a frame before the others have moved, which would leave gaps
local PARKED = UDim2.fromScale(-9, -9)
-- Points the chain's curve is measured at before the links are strung along it
local CURVE_STEPS = 24
-- Waves running down it on the way back: tiles to either side, how many fit along it, and how many pass a second
local WAVE_HEIGHT = 0.3
local WAVE_COUNT = 1.4
local WAVE_SPEED = 3.2
-- Dragging the King, the middle runs ahead of him, as a share of the chain's length: more the faster it turns, on a
-- spring, so it settles as he slows
local BOW_PER_SPEED = 0.045
local BOW_MAX = 0.32
local BOW_STIFFNESS = 320
local BOW_DAMPING = 13
local BOW_STEP = 1 / 120

-- The coils round the King's body, in tiles: how far the top one sits above BODY_LIFT, their width and flatness, the drop
-- from one to the next, and how wide the loose end flies as it goes round
local WRAP_ANGLE = math.rad(1500)
local WRAP_TOP = 0.04
local WRAP_RADIUS = 0.34
local WRAP_SQUASH = 0.24
local WRAP_PITCH = 0.16
local WRAP_LOOSE = 0.3
local WRAP_STEPS = 96
-- Links past this (the sine of their angle) are round the back, hidden by his body
local WRAP_BEHIND = -0.2
-- The chain still shows this far round him where it arrives, so it never stops short of his body
local WRAP_ENTRY = math.rad(50)

-- The number over whoever was hit; clones show theirs just the same
local NUMBER_FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)
local NUMBER_COLOR = Color3.fromHex("FF5A52")
local NUMBER_STROKE = Color3.fromHex("271F29")
local NUMBER_SIZE = 0.62
local NUMBER_LIFT = 0.55
local NUMBER_RISE = 0.5
local NUMBER_TIME = 0.9

local board = nil
local layer = nil
local smokeLayer = nil
local getKing = nil
-- Smoke images on the board now
local smokes = {}
-- Piece id -> when it's done with its attack and can be moved
local busyUntil = {}

-- The Bandit King boss's attacks and abilities (the server's BanditFx events), drawn from art/BanditEffects.blend. His
-- clones send the same events, so nothing here tells them apart
local BanditEffectsController = {}

local function ToBoardPosition(column, row, lift)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5 + (lift or 0)) / BoardConfig.SIZE)
end

local function NewLayer(name, zIndex)
    local newLayer = Instance.new("Frame")
    newLayer.Name = name
    newLayer.BackgroundTransparency = 1
    newLayer.Size = UDim2.fromScale(1, 1)
    newLayer.ZIndex = zIndex
    newLayer.Interactable = false
    newLayer.Parent = board

    return newLayer
end

local function PlayAt(effectName, column, row, lift, rotation)
    return BanditSprites.PlayOnce(effectName, layer, ToBoardPosition(column, row, lift), 1 / BoardConfig.SIZE, LAYER_Z, rotation)
end

-- Calls back once the piece is done attacking
local function WhenFree(id, callback)
    local wait = (busyUntil[id] or 0) - time()

    if wait <= 0 then
        callback()
    else
        task.delay(wait, callback)
    end
end

local function GetRigAt(column, row)
    local kingRig, kingColumn, kingRow = getKing()
    if kingRig and column == kingColumn and row == kingRow then return kingRig end

    local piece = PieceController.GetAt(column, row)
    return piece and piece.Rig
end

local function ShowNumber(hit)
    local start = ToBoardPosition(hit.Column, hit.Row, NUMBER_LIFT)

    local label = Instance.new("TextLabel")
    label.Name = "DamageNumber"
    label.BackgroundTransparency = 1
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.Position = start
    label.Size = UDim2.fromScale(NUMBER_SIZE / BoardConfig.SIZE, NUMBER_SIZE / BoardConfig.SIZE)
    label.FontFace = NUMBER_FONT
    label.Text = "-" .. hit.Damage
    label.TextScaled = true
    label.TextColor3 = NUMBER_COLOR
    label.TextStrokeColor3 = NUMBER_STROKE
    label.TextStrokeTransparency = 0
    label.ZIndex = LAYER_Z + 1
    label.Interactable = false
    label.Parent = layer

    local rise = TweenService:Create(label, TweenInfo.new(SpeedController.Scale(NUMBER_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Position = start - UDim2.fromScale(0, NUMBER_RISE / BoardConfig.SIZE),
    })
    rise.Completed:Connect(function()
        label:Destroy()
    end)
    rise:Play()
end

local function ShowHits(hits)
    for _, hit in ipairs(hits) do
        ShowNumber(hit)

        local rig = GetRigAt(hit.Column, hit.Row)
        if rig and (rig.Health or 0) > 0 then
            rig.Sprite:Play("Hit")
            SoundController.Play("PieceHurt")
        end
    end
end

local function StartAttack(fx, soundName)
    SoundController.Play(soundName)
    -- The damage comes in before the attack; ShowHits plays it as the attack lands, for the clones' harmless hits too
    SoundController.Stop("PieceHurt")
    busyUntil[fx.Id] = time() + SpeedController.Scale(ATTACK_TIME)

    local attacker = PieceController.Get(fx.Id)
    if not attacker then return end

    attacker.Rig:Tilt(fx.Aim.Column < fx.Column and -LEAN or LEAN, 0, SpeedController.Scale(LEAN_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end

--ATTACKS--

-- Drawn upward, so turned to face the tile he aimed at
local function GetFacing(fx)
    local across, up = fx.Aim.Column - fx.Column, fx.Aim.Row - fx.Row
    return across, up, math.deg(math.atan2(across, up))
end

local function PlayStab(fx)
    local across, up, rotation = GetFacing(fx)
    StartAttack(fx, "Slash")

    local image = PlayAt("Stab", fx.Column + across * STAB_REACH, fx.Row + up * STAB_REACH, 0, rotation)

    -- Three tiles on a diagonal is a longer way
    if across ~= 0 and up ~= 0 then
        image.Size = UDim2.fromScale(image.Size.X.Scale, image.Size.Y.Scale * math.sqrt(2))
    end

    ShowHits(fx.Hits)
end

local function PlayThrow(fx)
    StartAttack(fx, "DaggerThrow")

    local fromX, fromY = fx.Column - 0.5, fx.Row - 0.5
    local throwTime = SpeedController.Scale(THROW_TIME)

    for _, pellet in ipairs(fx.Pellets or {}) do
        local position = UDim2.fromScale(fromX / BoardConfig.SIZE, 1 - fromY / BoardConfig.SIZE)
        local image = BanditSprites.New("Dagger", layer, position, 1 / BoardConfig.SIZE, LAYER_Z)
        image.Rotation = math.deg(math.atan2(pellet.X - fromX, pellet.Y - fromY))

        local flight = TweenService:Create(image, TweenInfo.new(throwTime, Enum.EasingStyle.Linear), {
            Position = UDim2.fromScale(pellet.X / BoardConfig.SIZE, 1 - pellet.Y / BoardConfig.SIZE),
        })
        flight.Completed:Connect(function()
            image:Destroy()
        end)
        flight:Play()
    end

    task.delay(throwTime, function()
        if layer then
            ShowHits(fx.Hits)
        end
    end)
end

-- Slides a rig straight to a tile without a hop
local function Dash(rig, column, row, duration)
    local fromColumn, fromRow = rig.Column, rig.Row
    local startTime = time()
    rig.Column, rig.Row = column, row

    task.spawn(function()
        while rig.Rig.Parent and rig.Column == column and rig.Row == row do
            local alpha = math.min((time() - startTime) / duration, 1)
            if alpha >= 1 then
                rig:SetTile(column, row)
                return
            end

            rig:PlaceAt(fromColumn + (column - fromColumn) * alpha, fromRow + (row - fromRow) * alpha)
            RunService.RenderStepped:Wait()
        end
    end)
end

local function PlayCripple(fx)
    local across, up, rotation = GetFacing(fx)
    StartAttack(fx, "Slash")
    PlayAt("Slash", fx.Column + across * SLASH_REACH, fx.Row + up * SLASH_REACH, 0, rotation)
    ShowHits(fx.Hits)

    if not fx.Landing then return end

    task.delay(SpeedController.Scale(DASH_DELAY), function()
        local attacker = PieceController.Get(fx.Id)
        if not attacker then return end

        Dash(attacker.Rig, fx.Landing.Column, fx.Landing.Row, SpeedController.Scale(DASH_TIME))
    end)
end

--MOVING--

local function PlayStep(fx)
    WhenFree(fx.Id, function()
        PieceController.Move(fx.Id, fx.Column, fx.Row)
    end)
end

-- Puffs going up together pop once (SoundController skips repeats)
local function PlayPuff(column, row)
    PlayAt("Puff", column, row, BODY_LIFT)
    SoundController.Play("SmokePop")
end

local function PlayTeleport(fx)
    WhenFree(fx.Id, function()
        local piece = PieceController.Get(fx.Id)
        if not piece or not board then return end

        PlayPuff(piece.Rig.Column, piece.Rig.Row)
        PlayPuff(fx.Column, fx.Row)
        piece.Rig:SetTile(fx.Column, fx.Row)
    end)
end

local function PlayPuffs(tiles)
    for _, tile in ipairs(tiles) do
        PlayPuff(tile.Column, tile.Row)
    end
end

-- He's set down on his spot while the puffs cover all four; the clones arrive as pieces right after
local function PlayDoppelganger(fx)
    PlayPuffs(fx.Tiles)

    local piece = PieceController.Get(fx.Id)
    if not piece then return end

    piece.Rig:SetTile(fx.Column, fx.Row)
    piece.Rig.Sprite:Play("Hop")
end

local function PlayCloneGone(fx)
    PlayPuff(fx.Column, fx.Row)
    PieceController.Remove(fx.Id)
end

--SMOKE--

local function ClearSmoke()
    for _, image in ipairs(smokes) do
        local fade = TweenService:Create(image, TweenInfo.new(SpeedController.Scale(SMOKE_FADE_TIME)), {ImageTransparency = 1})
        fade.Completed:Connect(function()
            image:Destroy()
        end)
        fade:Play()
    end

    smokes = {}
end

local function LoopSmoke(image)
    BanditSprites.Play(image, "SmokeLoop", 1, BanditSprites.GetFrameCount("SmokeLoop"), function()
        LoopSmoke(image)
    end)
end

local function PlaySmoke(fx)
    ClearSmoke()

    for index, tile in ipairs(fx.Tiles) do
        local position = ToBoardPosition(tile.Column, tile.Row)
        local image = BanditSprites.New("SmokeBurst", smokeLayer, position, 1 / BoardConfig.SIZE, SMOKE_Z)
        image.Visible = false
        image.ImageTransparency = SMOKE_TRANSPARENCY
        table.insert(smokes, image)

        task.delay(SpeedController.Scale((index - 1) * BOMB_STAGGER), function()
            if not image.Parent then return end

            image.Visible = true
            SoundController.Play("SmokeBomb")
            BanditSprites.Play(image, "SmokeBurst", 1, BanditSprites.GetFrameCount("SmokeBurst"), function()
                LoopSmoke(image)
            end)
        end)
    end
end

--CHAIN--

-- A chain of separate links from the Bandit's hand, bending and rippling on its way to whatever its end is wrapped round
local function NewChain(column, row)
    local frame = Instance.new("Frame")
    frame.Name = "Chain"
    frame.BackgroundTransparency = 1
    frame.Size = UDim2.fromScale(1, 1)
    frame.ZIndex = LAYER_Z
    frame.Interactable = false
    frame.Parent = layer

    local links = {}

    for index = 1, LINK_COUNT do
        links[index] = BanditSprites.New(index % 2 == 0 and "LinkFlat" or "LinkEdge", frame, PARKED, 1 / BoardConfig.SIZE, 1)
    end

    return {
        Column = column,
        Row = row,
        Frame = frame,
        Links = links,
        Time = 0,
        Wave = 0,
        Bow = 0,
        BowSpeed = 0,
        Angle = nil,
    }
end

local function StepChain(chain, angle, deltaTime)
    local turned = chain.Angle and (angle - chain.Angle + math.pi) % (math.pi * 2) - math.pi or 0
    local pull = deltaTime > 0 and math.clamp(turned / deltaTime * BOW_PER_SPEED, -BOW_MAX, BOW_MAX) or 0

    chain.Angle = angle
    chain.Time += deltaTime

    -- Small fixed steps, so a slow frame can't throw the spring off
    for _ = 1, math.min(math.ceil(deltaTime / BOW_STEP), 30) do
        chain.BowSpeed += ((pull - chain.Bow) * BOW_STIFFNESS - chain.BowSpeed * BOW_DAMPING) * BOW_STEP
        chain.Bow += chain.BowSpeed * BOW_STEP
    end
end

-- A point on the coils round a King at a tile position: angle is where on him, back how far round it is from the chain's end
local function GetWrapPoint(column, row, angle, back, loose)
    local radius = WRAP_RADIUS + loose
    local height = WRAP_TOP - WRAP_PITCH * back / (math.pi * 2)

    return Vector2.new(column + math.cos(angle) * radius, row + height + math.sin(angle) * radius * WRAP_SQUASH)
end

-- from and to are the points of the chain it lies between
local function PlaceLink(link, spot, from, to, isHidden)
    if not link then return end

    link.Position = isHidden and PARKED or ToBoardPosition(spot.X, spot.Y, BODY_LIFT)
    link.Rotation = math.deg(math.atan2(from.X - to.X, from.Y - to.Y))
end

-- Strings links along the points, from the chain's end back to his hand
local function PlaceLinks(chain, points, hidden)
    local count = 0
    local nextAt = 0
    local passed = 0

    for step = 1, #points - 1 do
        local from, to = points[step], points[step + 1]
        local gap = (to - from).Magnitude

        while gap > 0 and nextAt <= passed + gap do
            count += 1
            PlaceLink(chain.Links[count], from:Lerp(to, (nextAt - passed) / gap), from, to, hidden[step])
            nextAt += LINK_SPACING
        end

        passed += gap
    end

    -- The last one is always in his hand, wherever the spacing ran out
    count += 1
    PlaceLink(chain.Links[count], points[#points], points[#points - 1], points[#points], false)

    for index = count + 1, #chain.Links do
        chain.Links[index].Position = PARKED
    end
end

-- The point on a King the chain runs to: the side facing the Bandit
local function GetMeetPoint(chain, toColumn, toRow, wound)
    local entry = math.atan2(chain.Row - toRow, chain.Column - toColumn)
    return GetWrapPoint(toColumn, toRow, entry, math.abs(wound), 0)
end

-- The chain swung at a King, thrown from 0 to 1. Each part of it follows the one nearer his hand, a little later.
-- side: 1 is counterclockwise
local function PlaceThrow(chain, toColumn, toRow, thrown, side)
    local meet = GetMeetPoint(chain, toColumn, toRow, 0)
    local across, up = meet.X - chain.Column, meet.Y - chain.Row
    local meetAngle = math.atan2(up, across)
    local fullLength = math.sqrt(across * across + up * up)
    local length = THROW_START + (fullLength - THROW_START) * TweenService:GetValue(thrown, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
    local points = {}

    chain.Bow = side * THROW_BOW * thrown ^ 2

    for step = 0, CURVE_STEPS do
        local share = 1 - step / CURVE_STEPS
        local swept = math.clamp(thrown * (1 + THROW_LAG) - THROW_LAG * share, 0, 1) ^ 2
        local angle = meetAngle - side * THROW_SWEEP * (1 - swept)
        local bow = chain.Bow * length * math.sin(share * math.pi)

        table.insert(points, Vector2.new(
            chain.Column + math.cos(angle) * length * share - math.sin(angle) * bow,
            chain.Row + math.sin(angle) * length * share + math.cos(angle) * bow
        ))
    end

    PlaceLinks(chain, points, {})
end

-- Runs the chain to a tile position, then on round the King there for wound radians: positive is counterclockwise. loose is
-- how far its end still flies out
local function PlaceChain(chain, toColumn, toRow, wound, loose, deltaTime)
    local entry = math.atan2(chain.Row - toRow, chain.Column - toColumn)
    local points, hidden = {}, {}

    if wound ~= 0 then
        for step = 0, WRAP_STEPS - 1 do
            local wrapShare = step / WRAP_STEPS
            local wrapAngle = entry + wound * (1 - wrapShare)

            table.insert(points, GetWrapPoint(toColumn, toRow, wrapAngle, math.abs(wound) * wrapShare, loose * (1 - wrapShare)))
            hidden[#points] = math.sin(wrapAngle) > WRAP_BEHIND and math.abs(wound) * (1 - wrapShare) > WRAP_ENTRY
        end
    end

    local meet = GetMeetPoint(chain, toColumn, toRow, wound)
    local across, up = meet.X - chain.Column, meet.Y - chain.Row
    local length = math.max(math.sqrt(across * across + up * up), 0.05)
    local angle = math.atan2(up, across)
    StepChain(chain, angle, deltaTime)

    -- Both ends are held; what's between them is pushed to the side
    local sideColumn, sideRow = -math.sin(angle), math.cos(angle)
    local wave = chain.Wave * math.min(length / 2, 1)

    for step = 0, CURVE_STEPS do
        local share = 1 - step / CURVE_STEPS
        local ripple = math.sin((share * WAVE_COUNT - chain.Time * WAVE_SPEED) * math.pi * 2) * wave
        local side = (chain.Bow * length + ripple) * math.sin(share * math.pi)

        table.insert(points, Vector2.new(chain.Column + across * share + sideColumn * side, chain.Row + up * share + sideRow * side))
    end

    PlaceLinks(chain, points, hidden)
end

-- Chain Reposition: the chain is swung out from the Bandit's side and wraps round the King, swings him round the Bandit
-- to his new tile, then comes off him and snakes back
function BanditEffectsController.PlaySwing(kingRig, swing)
    local fromColumn, fromRow = kingRig.Column, kingRig.Row
    kingRig.Column, kingRig.Row = swing.Column, swing.Row

    -- A King who has moved again since (a dash can come before the chain is done) is left where he went
    local function IsHeld()
        return kingRig.Rig.Parent ~= nil and kingRig.Column == swing.Column and kingRig.Row == swing.Row
    end

    -- The damage comes in before the throw; he only flinches once the chain hits
    SoundController.Stop("PieceHurt")
    if kingRig.Sprite.Anim == "Hit" then
        kingRig.Sprite:Play("Idle")
    end

    WhenFree(swing.BanditId, function()
        local bandit = PieceController.Get(swing.BanditId)

        if not bandit or not layer then
            if IsHeld() then
                kingRig:SetTile(swing.Column, swing.Row)
            end
            return
        end

        local centerColumn, centerRow = bandit.Rig.Column, bandit.Rig.Row
        local startAcross, startUp = fromColumn - centerColumn, fromRow - centerRow
        local startAngle = math.atan2(startUp, startAcross)
        local startRadius = math.sqrt(startAcross ^ 2 + startUp ^ 2)
        local endAcross, endUp = swing.Column - centerColumn, swing.Row - centerRow
        local endRadius = math.sqrt(endAcross ^ 2 + endUp ^ 2)
        local turn = math.rad(swing.Angle)
        -- Thrown from the side away from where he'll end up, and wound the same way round
        local throwSide = math.sign(turn)

        local chain = NewChain(centerColumn, centerRow)
        local throwTime = SpeedController.Scale(CHAIN_THROW_TIME)
        local wrapTime = SpeedController.Scale(CHAIN_WRAP_TIME)
        local swingTime = SpeedController.Scale(SWING_TIME)
        local returnTime = SpeedController.Scale(CHAIN_RETURN_TIME)
        local swingStart = throwTime + wrapTime
        local startTime = time()
        local lastTime = startTime
        -- He winds up leaning away from the King, or from the side the chain comes from when the King's straight up or down
        local leanFrom = startAcross ~= 0 and startAcross or math.cos(startAngle - throwSide * THROW_SWEEP)
        local windUp = leanFrom < 0 and LEAN or -LEAN
        local hasCaught = false
        local hasLanded = false

        busyUntil[swing.BanditId] = startTime + swingStart + swingTime + returnTime
        SoundController.Play("ChainThrow")

        while chain.Frame.Parent do
            local now = time()
            local elapsed = now - startTime
            -- The chain moves faster along with everything else on a faster speed setting
            local deltaTime = (now - lastTime) * SpeedController.Speed
            lastTime = now

            if elapsed < throwTime then
                local thrown = elapsed / throwTime
                PlaceThrow(chain, fromColumn, fromRow, thrown, throwSide)
                -- Furthest over about a third of the way in, and upright again as the chain hits
                bandit.Rig:SetTilt(windUp * math.sin(thrown ^ 0.6 * math.pi))
            elseif elapsed < swingStart + swingTime then
                if not kingRig.Rig.Parent then break end

                if not hasCaught then
                    hasCaught = true
                    bandit.Rig:SetTilt(0)
                    SoundController.Play("ChainCatch")

                    for _, hit in ipairs(swing.Hits) do
                        ShowNumber(hit)
                    end
                    kingRig.Sprite:Play("Hit")
                    SoundController.Play("PieceHurt")
                end

                if not IsHeld() then break end

                local wrapped = math.min((elapsed - throwTime) / wrapTime, 1)
                local swung = math.max(elapsed - swingStart, 0) / swingTime
                local eased = TweenService:GetValue(swung, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
                local angle = startAngle + turn * eased
                local radius = startRadius + (endRadius - startRadius) * eased
                local column, row = centerColumn + radius * math.cos(angle), centerRow + radius * math.sin(angle)

                kingRig:PlaceAt(column, row)

                local wound = throwSide * (WRAP_ANGLE * wrapped - math.abs(turn) * eased)
                PlaceChain(chain, column, row, wound, WRAP_LOOSE * (1 - wrapped), deltaTime)
            else
                if not hasLanded then
                    hasLanded = true

                    if IsHeld() then
                        kingRig:SetTile(swing.Column, swing.Row)
                        SoundController.Play("PieceMove")
                    end
                end

                local back = math.min((elapsed - swingStart - swingTime) / returnTime, 1)
                if back >= 1 then break end

                -- Slack once he's let go, it ripples more and more, and settles into the Bandit's hand
                chain.Wave = WAVE_HEIGHT * math.sin(back * math.pi)

                local held = math.max(1 - back / UNWRAP_SHARE, 0)
                local pulled = math.max(back - UNWRAP_SHARE, 0) / (1 - UNWRAP_SHARE)
                local out = 1 - TweenService:GetValue(pulled, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
                local wound = throwSide * (WRAP_ANGLE - math.abs(turn)) * held

                PlaceChain(chain, centerColumn + endAcross * out, centerRow + endUp * out, wound, WRAP_LOOSE * (1 - held), deltaTime)
            end

            RunService.RenderStepped:Wait()
        end

        chain.Frame:Destroy()
    end)
end

--EVENTS--

local PLAYERS = {
    Stab = PlayStab,
    ["Dagger Throw"] = PlayThrow,
    Cripple = PlayCripple,
    Step = PlayStep,
    Teleport = PlayTeleport,
    Doppelganger = PlayDoppelganger,
    ["Clone Gone"] = PlayCloneGone,
    ["Smoke Screens"] = PlaySmoke,
    ["Smoke Cleared"] = ClearSmoke,
    Backup = function(fx)
        PlayPuffs(fx.Tiles)
    end,
}

function BanditEffectsController.Play(fx)
    local play = typeof(fx) == "table" and PLAYERS[fx.Kind]
    if not play or not board then return end

    play(fx)
end

function BanditEffectsController.Clear()
    smokes = {}
    busyUntil = {}

    if layer then
        layer:ClearAllChildren()
        smokeLayer:ClearAllChildren()
    end
end

local init = false
-- getKingCallback returns the player's own King's rig, column and row
function BanditEffectsController.Init(boardFrame, getKingCallback)
    if init then return end
    init = true

    board = boardFrame
    getKing = getKingCallback
    layer = NewLayer("BanditEffects", LAYER_Z)
    smokeLayer = NewLayer("BanditSmoke", SMOKE_Z)

    -- Loaded ahead of time, since a stab is over before a fresh image would show
    task.spawn(function()
        ContentProvider:PreloadAsync({BanditSprites.GetAssetId()})
    end)
end

return BanditEffectsController
