local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local EffectSpriteClass = require(script.Parent.Parent.UI.EffectSpriteClass)
local PieceController = require(script.Parent.PieceController)
local SoundController = require(script.Parent.SoundController)
local SpeedController = require(script.Parent.SpeedController)

-- In tiles
-- Souls float a little above their tile's center; absorbed ones fly into the Reaper's body, this far above his tile's center
local SOUL_LIFT = 0.15
local ABSORB_LIFT = 0.42
local SOUL_BOB = 0.06
-- Hovered soul's name, in tiles; it sits just above the floating soul
local NAME_LIFT = 0.6
local NAME_WIDTH = 2.8
local NAME_HEIGHT = 0.42
local NAME_FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)
local NAME_COLOR = Color3.fromHex("F1D4AC")
local NAME_STROKE_COLOR = Color3.fromHex("271F29")
-- The rival Reaper's souls burn red so they can't be mistaken for your own
local RIVAL_SOUL_COLOR = Color3.fromHex("FF4A3A")
-- A soul two or more Reapers can take, first come first served
local SHARED_SOUL_COLOR = Color3.fromHex("B06CFF")
local BOLT_RISE = 0.7
local TRAP_RISE = 0.9
-- Raises the snap from the tile center onto the trapped piece's body
local TRAP_SNAP_LIFT = 0.35

-- In seconds
local FADE_TIME = 0.35
-- Absorbed souls set off one after another, swing out on an arc and dive into their Reaper, speeding up as they go
local ABSORB_TIME = 0.55
local ABSORB_STAGGER = 0.09
local BOLT_TIME = 0.8
local BOLT_STAGGER = 0.15
local BOLAS_FLIGHT_TIME = 0.35
-- Waits for an enemy's hop to land before its trap snaps
local TRAP_SNAP_DELAY = 0.25
local TRAP_HOLD_TIME = 0.15
local TRAP_FADE_TIME = 1

-- In tiles: how high and how far sideways an absorbed soul's arc swings
local ABSORB_ARC = 1.1
local ABSORB_SWING = 0.6
-- An absorbed soul shrinks to this share of its size and fades over the last part of its flight
local ABSORB_END_SCALE = 0.45
local ABSORB_FADE_FROM = 0.7

-- See-through enough that pieces inside still show
local SMOKE_TRANSPARENCY = 0.4

-- Dynamite blast areas are tinted red until they go off
local BLAST_COLOR = Color3.fromHex("D9544D")
local BLAST_TRANSPARENCY = 0.6
local BLAST_PULSE_TIME = 0.6
-- The explosion covers the whole blast area, then fades
local EXPLOSION_FADE_TIME = 0.3

local board = nil
local layers = {}
local souls = {}
local traps = {}
local smoke = nil
-- Lit dynamite: {Sticks = list of {Id, Column, Row}, Blast = radius, Visuals = instances and effects to clear}
local dynamite = {Sticks = {}, Blast = 1, Visuals = {}}
local getKingTile = nil
-- When the last absorbed soul reaches its Reaper, so the heal can wait for it
local absorbEndsAt = 0

-- Board-level effects that aren't tied to one piece: souls, traps, smoke, energy pickups and bolas throws
local BoardEffectsController = {}

local function ToBoardPosition(column, row)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5) / BoardConfig.SIZE)
end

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

-- Effect sized in tiles at the pieces' pixel scale, centered on a tile (offset is in tiles, up is negative)
local function NewEffect(effectName, layer, column, row, offsetY)
    local effect = EffectSpriteClass.new(effectName, layer)
    effect.Image.Size = UDim2.fromScale(effect.Width / BoardConfig.SIZE, effect.Height / BoardConfig.SIZE)
    effect.BasePosition = ToBoardPosition(column, row) + UDim2.fromScale(0, (offsetY or 0) / BoardConfig.SIZE)

    return effect
end

-- EffectSpriteClass sets Position every frame from BasePosition, so motion moves the base instead
local function GlideTo(effect, target, duration, onDone)
    local from = effect.BasePosition
    local startTime = time()

    task.spawn(function()
        while time() - startTime < duration do
            local alpha = (time() - startTime) / duration
            effect.BasePosition = from:Lerp(target, 1 - (1 - alpha) ^ 2)
            task.wait()
        end

        effect.BasePosition = target

        if onDone then
            onDone()
        end
    end)
end

-- Fades the effect out (optionally drifting to target) and destroys it
local function FadeAndDestroy(effect, target, duration)
    duration = SpeedController.Scale(duration or FADE_TIME)

    TweenService:Create(effect.Image, TweenInfo.new(duration), {ImageTransparency = 1}):Play()
    GlideTo(effect, target or effect.BasePosition, duration, function()
        effect:Destroy()
    end)
end

--SOULS--

-- The killed piece's name, shown over its soul while the tile is hovered, so players can tell what Assimilate
-- would give them
local function NewNameLabel(soul)
    local label = Instance.new("TextLabel")
    label.Name = "SoulName"
    label.BackgroundTransparency = 1
    -- "FallenKnight" reads "Fallen Knight"
    label.Text = (soul.Type:gsub("(%l)(%u)", "%1 %2"))
    label.FontFace = NAME_FONT
    label.TextScaled = true
    label.TextColor3 = soul.IsShared and SHARED_SOUL_COLOR or soul.IsRival and RIVAL_SOUL_COLOR or NAME_COLOR
    label.TextStrokeColor3 = NAME_STROKE_COLOR
    label.TextStrokeTransparency = 0
    label.AnchorPoint = Vector2.new(0.5, 1)
    label.Size = UDim2.fromScale(NAME_WIDTH / BoardConfig.SIZE, NAME_HEIGHT / BoardConfig.SIZE)
    label.Position = ToBoardPosition(soul.Column, soul.Row) - UDim2.fromScale(0, NAME_LIFT / BoardConfig.SIZE)
    label.Visible = false
    label.Interactable = false
    label.Parent = GetLayer("SoulNames", 8)

    return label
end

-- isRival marks a soul belonging to an enemy Reaper (red); isTeammate one this player can't use that isn't an
-- enemy's (a co-op teammate's); isShared one any Reaper on the board can take (purple)
function BoardEffectsController.AddSoul(id, pieceType, column, row, isRival, isTeammate, isShared)
    local soul = {Id = id, Type = pieceType, Column = column, Row = row, IsRival = isRival == true, IsShared = isShared == true}
    soul.IsOwn = not soul.IsRival and isTeammate ~= true

    soul.NameLabel = NewNameLabel(soul)
    soul.Effect = NewEffect("Soul", GetLayer("Souls", 2), column, row, -SOUL_LIFT)
    soul.Effect.Image.AnchorPoint = Vector2.new(0.5, 0.5)

    if soul.IsShared then
        soul.Effect.Image.ImageColor3 = SHARED_SOUL_COLOR
    elseif soul.IsRival then
        soul.Effect.Image.ImageColor3 = RIVAL_SOUL_COLOR
    end
    soul.Effect.BobHeight = SOUL_BOB / BoardConfig.SIZE

    souls[id] = soul
end

-- Flies an absorbed soul along a curve through control into target, shrinking and fading at the end
local function AbsorbSoul(effect, control, target, duration)
    local from = effect.BasePosition
    local baseSize = effect.Image.Size
    local startTime = time()

    task.spawn(function()
        while time() - startTime < duration do
            local alpha = (time() - startTime) / duration
            local t = alpha ^ 1.6
            local scale = 1 - (1 - ABSORB_END_SCALE) * alpha

            effect.BasePosition = from:Lerp(control, t):Lerp(control:Lerp(target, t), t)
            effect.Image.Size = UDim2.fromScale(baseSize.X.Scale * scale, baseSize.Y.Scale * scale)
            effect.Image.ImageTransparency = math.clamp((alpha - ABSORB_FADE_FROM) / (1 - ABSORB_FADE_FROM), 0, 1)

            task.wait()
        end

        effect:Destroy()
    end)
end

-- Absorbed souls fly into the Reaper on that tile (your own King if none is given); used ones just fade
function BoardEffectsController.RemoveSouls(ids, isAbsorbed, targetColumn, targetRow)
    if not targetColumn then
        targetColumn, targetRow = getKingTile()
    end

    local flight = SpeedController.Scale(ABSORB_TIME)
    local stagger = SpeedController.Scale(ABSORB_STAGGER)
    local count = 0

    for _, id in ipairs(ids) do
        local soul = souls[id]

        if soul then
            souls[id] = nil
            soul.NameLabel:Destroy()

            if isAbsorbed and targetColumn then
                -- Into the Reaper's body rather than his feet
                local target = ToBoardPosition(targetColumn, targetRow) - UDim2.fromScale(0, ABSORB_LIFT / BoardConfig.SIZE)
                local from = soul.Effect.BasePosition
                -- Every other soul swings out the other way, so a handful fan out instead of sharing one path
                local side = count % 2 == 0 and 1 or -1
                local control = from:Lerp(target, 0.5)
                    + UDim2.fromScale(side * ABSORB_SWING / BoardConfig.SIZE, -ABSORB_ARC / BoardConfig.SIZE)

                soul.Effect.BobHeight = 0

                task.delay(count * stagger, AbsorbSoul, soul.Effect, control, target, flight)
                count += 1
            else
                FadeAndDestroy(soul.Effect)
            end
        end
    end

    if count > 0 then
        absorbEndsAt = math.max(absorbEndsAt, time() + (count - 1) * stagger + flight)
    end
end

-- Seconds until the last absorbed soul reaches its Reaper, 0 once they all have
function BoardEffectsController.GetAbsorbWait()
    return math.max(absorbEndsAt - time(), 0)
end

function BoardEffectsController.GetSouls()
    return souls
end

-- Names every soul on the hovered tile (anyone's); nil hides them all
function BoardEffectsController.SetHoveredTile(column, row)
    for _, soul in pairs(souls) do
        soul.NameLabel.Visible = soul.Column == column and soul.Row == row
    end
end

-- Your own souls only; a rival's or teammate's can't be assimilated
function BoardEffectsController.GetSoulAt(column, row)
    for _, soul in pairs(souls) do
        if soul.Column == column and soul.Row == row and soul.IsOwn then return soul end
    end

    return nil
end

--TRAPS--

function BoardEffectsController.AddTraps(placed)
    for _, trap in ipairs(placed) do
        local effect = NewEffect("Trap", GetLayer("Ground", 2), trap.Column, trap.Row)
        traps[trap.Id] = {Id = trap.Id, Column = trap.Column, Row = trap.Row, Effect = effect}
    end
end

-- The jaws clamp shut over the enemy, then the trap floats up and fades away
function BoardEffectsController.SpringTrap(trapId, pieceId, health)
    local trap = traps[trapId]
    traps[trapId] = nil

    task.delay(SpeedController.Scale(TRAP_SNAP_DELAY), function()
        PieceController.ApplyDamage(pieceId, health)

        if not trap then return end

        trap.Effect:Destroy()
        SoundController.Play("TrapSnap")

        local snap = NewEffect("TrapSnap", GetLayer("Overhead", 7), trap.Column, trap.Row, -TRAP_SNAP_LIFT)
        snap:PlayOnce(function()
            task.delay(SpeedController.Scale(TRAP_HOLD_TIME), function()
                FadeAndDestroy(snap, snap.BasePosition - UDim2.fromScale(0, TRAP_RISE / BoardConfig.SIZE), TRAP_FADE_TIME)
            end)
        end)
    end)
end

function BoardEffectsController.GetTrapAt(column, row)
    for _, trap in pairs(traps) do
        if trap.Column == column and trap.Row == row then return trap end
    end

    return nil
end

--SMOKE--

-- radius is in tiles from the center; nil column clears the cloud
function BoardEffectsController.SetSmoke(column, row, radius)
    if smoke then
        FadeAndDestroy(smoke)
        smoke = nil
    end

    if not column then return end

    local size = (radius * 2 + 1) / BoardConfig.SIZE

    smoke = EffectSpriteClass.new("Smoke", GetLayer("Smoke", 5))
    smoke.Image.Size = UDim2.fromScale(size, size)
    smoke.Image.ImageTransparency = SMOKE_TRANSPARENCY
    smoke.BasePosition = ToBoardPosition(column, row)
end

--DYNAMITE--

local function ClearDynamiteVisuals()
    for _, visual in ipairs(dynamite.Visuals) do
        visual:Destroy()
    end

    dynamite.Visuals = {}
end

-- Every tile a lit stick will blow up is tinted, and the sticks themselves sit on their tiles with their fuses lit
function BoardEffectsController.SetDynamite(sticks, blast)
    ClearDynamiteVisuals()

    dynamite.Sticks = sticks or {}
    dynamite.Blast = blast or dynamite.Blast

    local marked = {}
    local ground = GetLayer("Ground", 2)

    for _, stick in ipairs(dynamite.Sticks) do
        for column = stick.Column - dynamite.Blast, stick.Column + dynamite.Blast do
            for row = stick.Row - dynamite.Blast, stick.Row + dynamite.Blast do
                local key = column * 100 + row
                local isOnBoard = column >= 1 and column <= BoardConfig.SIZE and row >= 1 and row <= BoardConfig.SIZE

                if isOnBoard and not marked[key] then
                    marked[key] = true

                    local tint = Instance.new("Frame")
                    tint.Name = "BlastTile"
                    tint.AnchorPoint = Vector2.new(0.5, 0.5)
                    tint.Position = ToBoardPosition(column, row)
                    tint.Size = UDim2.fromScale(1 / BoardConfig.SIZE, 1 / BoardConfig.SIZE)
                    tint.BackgroundColor3 = BLAST_COLOR
                    tint.BackgroundTransparency = BLAST_TRANSPARENCY
                    tint.BorderSizePixel = 0
                    tint.Interactable = false
                    tint.Parent = ground

                    TweenService:Create(tint, TweenInfo.new(BLAST_PULSE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
                        BackgroundTransparency = (1 + BLAST_TRANSPARENCY) / 2,
                    }):Play()

                    table.insert(dynamite.Visuals, tint)
                end
            end
        end
    end

    for _, stick in ipairs(dynamite.Sticks) do
        table.insert(dynamite.Visuals, NewEffect("Dynamite", GetLayer("Ground", 2), stick.Column, stick.Row))
    end
end

-- Each exploding stick fills its blast area with fire that quickly fades
function BoardEffectsController.ExplodeDynamite(sticks, blast)
    local size = (blast * 2 + 1) / BoardConfig.SIZE

    for _, stick in ipairs(sticks) do
        local explosion = EffectSpriteClass.new("Explosion", GetLayer("Overhead", 7))
        explosion.Image.Size = UDim2.fromScale(size, size)
        explosion.BasePosition = ToBoardPosition(stick.Column, stick.Row)

        explosion:PlayOnce(function()
            FadeAndDestroy(explosion, nil, EXPLOSION_FADE_TIME)
        end)
    end
end

-- The King can't step into a blast area from outside one
function BoardEffectsController.IsBlastTile(column, row)
    for _, stick in ipairs(dynamite.Sticks) do
        if math.max(math.abs(stick.Column - column), math.abs(stick.Row - row)) <= dynamite.Blast then return true end
    end

    return false
end

--ENERGY AND BOLAS--

-- One bolt per energy floats up from where it dropped
function BoardEffectsController.ShowEnergy(column, row, amount)
    for i = 1, amount do
        task.delay(SpeedController.Scale((i - 1) * BOLT_STAGGER), function()
            local bolt = NewEffect("Bolt", GetLayer("Overhead", 7), column, row, -0.3)
            FadeAndDestroy(bolt, bolt.BasePosition - UDim2.fromScale(0, BOLT_RISE / BoardConfig.SIZE), BOLT_TIME)
        end)
    end
end

-- A spinning bolas from one tile to another, then onDone if there is one
function BoardEffectsController.FlyBolas(fromColumn, fromRow, column, row, onDone)
    SoundController.Play("RopeWhoosh")

    local bolas = NewEffect("Bolas", GetLayer("Overhead", 7), fromColumn, fromRow, -0.4)
    local target = ToBoardPosition(column, row) - UDim2.fromScale(0, 0.4 / BoardConfig.SIZE)

    GlideTo(bolas, target, SpeedController.Scale(BOLAS_FLIGHT_TIME), function()
        bolas:Destroy()

        if onDone then
            onDone()
        end
    end)
end

-- A spinning bolas flies from the king to the piece, which is then shown tied up
function BoardEffectsController.ThrowBolas(pieceId, fromColumn, fromRow)
    local piece = PieceController.Get(pieceId)
    local kingColumn, kingRow = fromColumn, fromRow

    if not kingColumn then
        kingColumn, kingRow = getKingTile()
    end

    if not piece or not kingColumn then
        PieceController.SetStunned(pieceId, true, "Bolas")
        return
    end

    BoardEffectsController.FlyBolas(kingColumn, kingRow, piece.Rig.Column, piece.Rig.Row, function()
        PieceController.SetStunned(pieceId, true, "Bolas")
    end)
end

function BoardEffectsController.Clear()
    for _, soul in pairs(souls) do
        soul.NameLabel:Destroy()
        soul.Effect:Destroy()
    end

    for _, trap in pairs(traps) do
        trap.Effect:Destroy()
    end

    if smoke then
        smoke:Destroy()
    end

    ClearDynamiteVisuals()
    dynamite.Sticks = {}

    souls = {}
    traps = {}
    smoke = nil
end

local init = false
function BoardEffectsController.Init(boardFrame, kingTileGetter)
    if init then return end
    init = true

    board = boardFrame
    getKingTile = kingTileGetter
end

return BoardEffectsController
