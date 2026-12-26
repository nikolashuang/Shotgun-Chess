local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local AnimatedSpriteClass = require(script.Parent.AnimatedSpriteClass)
local EffectSpriteClass = require(script.Parent.EffectSpriteClass)
local PieceDeaths = require(script.Parent.PieceDeaths)
local StatusClass = require(script.Parent.StatusClass)
local SpeedController = require(script.Parent.Parent.Controllers.SpeedController)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)

-- In tiles
local HOP_HEIGHT = 0.35
local BODY_BOTTOM = 0.95

local DEATH_FADE_TIME = 0.3

-- Attacks stop this many tiles short of the target's center
local LUNGE_STOP = 0.45
local LUNGE_PAUSE = 0.2
-- Siege barriers dropping into place: how high they start (tiles), the fall, and the little bounce on landing
local DROP_HEIGHT = 1.6
local DROP_TIME = 0.22
local DROP_BOUNCE = 0.12
local DROP_BOUNCE_TIME = 0.12

-- Seconds for a killed piece to fall over before it crumbles
local TOPPLE_TIME = 0.16
-- Siege co-op: a downed King stands see-through on his tile until he's revived
local DOWNED_TRANSPARENCY = 0.6
local REVIVE_COLOR = Color3.fromHex("8EE04A")
local REVIVE_FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)

-- Health bar sizes in tiles, times in seconds
local PIXEL = SpriteConfig.CELL_TILES / SpriteConfig.CELL
local BAR_WIDTH = 0.8
local BAR_HEIGHT = 4 * PIXEL
local BAR_GAP = 2 * PIXEL
local BAR_SHOW_TIME = 0.15
local BAR_HIDE_TIME = 0.3
local BAR_HIDE_DELAY = 1.5
local BAR_DRAIN_TIME = 0.25

-- Stun stars sit this far below the top of the head, the command arrow this far above the health bar, in tiles
local STUN_DROP = 2 * PIXEL
local ARROW_GAP = 2 * PIXEL
local ARROW_BOB = 3 * PIXEL
-- Bolas wrap the body this far down from the head, as a fraction of the head-to-feet height
local BOLAS_DROP = 0.55

-- One divider per point of health, like the energy bar
local TICK_COLOR = Color3.fromHex("271F29")
local TICK_TRANSPARENCY = 0.35

local OUTLINE_COLOR = Color3.fromHex("271F29")
local EMPTY_COLOR = Color3.fromHex("4A3D48")
-- Health an attack is about to take, marked white on the bar
local PREVIEW_COLOR = Color3.new(1, 1, 1)
-- Border of the health bar while a Morale shield is up
local SHIELD_COLOR = Color3.fromHex("8CD3F2")
-- A Guard Pawn's shield health: a thinner blue bar just above the health bar
local GUARD_HEIGHT = 3 * PIXEL
local GUARD_GAP = PIXEL
local GUARD_COLOR = Color3.fromHex("5AA9E6")
-- A broken shield waits for the hit to land before it shatters, but no longer than this
local GUARD_BREAK_WAIT = 1
-- The Reaper boss's Soul Bar, in the same spot; always shown
local SOUL_COLOR = Color3.fromHex("B06CFF")
-- The undead he raises burn with a purple aura
local UNDEAD_AURA_COLOR = Color3.fromHex("C77DFF")
local UNDEAD_TINT = Color3.fromHex("C9A6F2")
-- The shield's wind bubble is see-through so the piece inside still reads; pawns are shorter, so theirs is smaller
local SHIELD_TRANSPARENCY = 0.15
local SHIELD_FADE_TIME = 0.25
local SMALL_SHIELD_SCALE = 0.8
local HIDDEN_TRANSPARENCY = 0.6
-- A Prowler Rook in Stealth fades out completely; a hit makes him shine through for a moment, like paint thrown
-- over someone invisible, then he's gone again
local STEALTH_FADE_TIME = 0.4
local STEALTH_FLASH_TRANSPARENCY = 0.2
local STEALTH_FLASH_TIME = 0.6
local SMALL_PIECES = {Pawn = true, FallenPawn = true, GuardPawn = true, ScoutPawn = true, SkirmisherPawn = true, DynamiterPawn = true}
local FALLEN_PIECES = {FallenKnight = true, FallenPawn = true, FallenBishop = true, FallenRook = true}
-- The heal's ring sits this far above the bottom of its frame, so it lines up with the piece's feet
local HEAL_RING_LIFT = 5 * PIXEL
local PREVIEW_PULSE_TIME = 0.45

local HEALTH_COLORS = {
    White = Color3.fromHex("F1D4AC"),
    Black = Color3.fromHex("C8644F"),
}

-- Every rig on the board, dying ones included, until it's destroyed
local activeRigs = {}

local PieceRigClass = {}

PieceRigClass.__index = PieceRigClass

local function ToBoardPosition(column, row)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5) / BoardConfig.SIZE)
end

-- Lower rows draw on top so a piece never covers the one in front of it
local function PlaceRig(rig, column, row, lift)
    rig.Position = ToBoardPosition(column, row + (lift or 0))
    rig.ZIndex = BoardConfig.SIZE - math.round(row) + 1
end

-- Rigs share one layer so their row ordering doesn't mix with tiles, tracers or health bars
local function GetPieceLayer(board)
    local layer = board:FindFirstChild("Pieces")

    if not layer then
        layer = Instance.new("Frame")
        layer.Name = "Pieces"
        layer.BackgroundTransparency = 1
        layer.Size = UDim2.fromScale(1, 1)
        layer.ZIndex = 3
        layer.Interactable = false
        layer.Parent = board
    end

    return layer
end

local function GetBarLayer(board)
    local layer = board:FindFirstChild("HealthBars")

    if not layer then
        layer = Instance.new("Frame")
        layer.Name = "HealthBars"
        layer.BackgroundTransparency = 1
        layer.Size = UDim2.fromScale(1, 1)
        layer.ZIndex = 6
        layer.Interactable = false
        layer.Parent = board
    end

    return layer
end

-- The Altar is drawn in cells several times the pieces' size, centered on the tiles it covers
local function GetCellScale(pieceType)
    local sheet = AnimatedSpriteClass.GetSheet(pieceType)
    return sheet and sheet.CELL_SCALE or 1
end

local function GetBodyBottom(pieceType)
    return BODY_BOTTOM + (GetCellScale(pieceType) - 1) / 2
end

-- Height of the top of the sprite's head inside the rig, in tiles from the rig's top
local function GetHeadTop(pieceType)
    local standIn = PieceConfig.SpriteStandIns[pieceType]
    local sheet = AnimatedSpriteClass.GetSheet(pieceType)
    local headRow = sheet and sheet.HeadRows[pieceType] or SpriteConfig.HeadRows[standIn and standIn.Sprite or pieceType]

    local scale = GetCellScale(pieceType)
    return GetBodyBottom(pieceType) - SpriteConfig.CELL_TILES * (scale - headRow / SpriteConfig.CELL)
end

-- Distance from the tile center up to just above the sprite's head, in tiles
local function GetBarOffset(pieceType)
    return GetHeadTop(pieceType) - 0.5 - BAR_GAP - BAR_HEIGHT / 2
end

-- outfit is the class a King is dressed in, or nil for the classic look
function PieceRigClass.new(board, pieceType, team, outfit)
    local self = setmetatable({}, PieceRigClass)

    self.Rig = Instance.new("Frame")
    self.Rig.Name = team .. pieceType
    self.Rig.BackgroundTransparency = 1
    self.Rig.AnchorPoint = Vector2.new(0.5, 0.5)
    self.Rig.Size = UDim2.fromScale(1 / BoardConfig.SIZE, 1 / BoardConfig.SIZE)
    self.Rig.ZIndex = 3
    self.Rig.Interactable = false
    self.Rig.Parent = GetPieceLayer(board)

    self.Sprite = AnimatedSpriteClass.new(pieceType, self.Rig, team, outfit)
    self.Sprite.Image.AnchorPoint = Vector2.new(0.5, 1)
    self.Sprite.Image.Position = UDim2.fromScale(0.5, GetBodyBottom(pieceType))
    local cellTiles = SpriteConfig.CELL_TILES * GetCellScale(pieceType)
    self.Sprite.Image.Size = UDim2.fromScale(cellTiles, cellTiles)
    self.Sprite.Image.ZIndex = 3

    self.Column = nil
    self.Row = nil
    self.HopConnection = nil
    self.TiltConnection = nil

    self.PieceType = pieceType
    -- In tiles, how far up its mount the piece sits (the Gunslinger boss on his horse)
    self.SeatLift = 0

    self.MaxHealth = nil
    self.Health = nil
    self.HideToken = 0
    self.isHovered = false
    self.PreviewDamage = 0
    self.Shield = 0

    self.StunEffect = nil
    self.ArrowEffect = nil
    self.MarkEffect = nil
    self.AuraEffect = nil
    self.ShieldEffect = nil

    -- The Fallen Knight and his army burn with a blue-green aura drawn behind their sprites
    if FALLEN_PIECES[pieceType] then
        self:AddAura()
    end

    self:CreateHealthBar(board, pieceType, team)
    self.Status = StatusClass.new(self.Rig, GetBarLayer(board))
    self:CreateArrow()

    activeRigs[self] = true

    return self
end

function PieceRigClass.GetRigs()
    return table.clone(activeRigs)
end

function PieceRigClass:AddAura(color)
    local aura = EffectSpriteClass.new("Aura", self.Rig)
    -- Pawns are shorter, so theirs is smaller
    local scale = SMALL_PIECES[self.PieceType] and 0.75 or 1
    aura.Image.Size = UDim2.fromScale(aura.Width * scale, aura.Height * scale)
    aura.Image.ZIndex = 2
    aura.Image.ImageColor3 = color or Color3.new(1, 1, 1)
    -- See-through so the piece itself still reads in front of it
    aura.Image.ImageTransparency = 0.65
    aura.BasePosition = UDim2.fromScale(0.5, BODY_BOTTOM - aura.Height * scale / 2)

    self.AuraEffect = aura
end

function PieceRigClass:SetUndead()
    if self.AuraEffect then return end

    self:AddAura(UNDEAD_AURA_COLOR)
    self.Sprite.Image.ImageColor3 = UNDEAD_TINT
end

function PieceRigClass:CreateHealthBar(board, pieceType, team)
    self.HealthBar = Instance.new("CanvasGroup")
    self.HealthBar.Name = self.Rig.Name .. "Health"
    self.HealthBar.AnchorPoint = Vector2.new(0.5, 0.5)
    self.HealthBar.Size = UDim2.fromScale(BAR_WIDTH / BoardConfig.SIZE, BAR_HEIGHT / BoardConfig.SIZE)
    self.HealthBar.BackgroundColor3 = OUTLINE_COLOR
    self.HealthBar.BorderSizePixel = 0
    self.HealthBar.GroupTransparency = 1
    self.HealthBar.Interactable = false
    self.HealthBar.Parent = GetBarLayer(board)

    local inset = PIXEL / BAR_WIDTH

    local track = Instance.new("Frame")
    track.Name = "Track"
    track.BackgroundColor3 = EMPTY_COLOR
    track.BorderSizePixel = 0
    track.Position = UDim2.fromScale(inset, PIXEL / BAR_HEIGHT)
    track.Size = UDim2.fromScale(1 - inset * 2, 1 - PIXEL * 2 / BAR_HEIGHT)
    track.Parent = self.HealthBar

    self.HealthFill = Instance.new("Frame")
    self.HealthFill.Name = "Fill"
    self.HealthFill.BackgroundColor3 = HEALTH_COLORS[team]
    self.HealthFill.BorderSizePixel = 0
    self.HealthFill.Size = UDim2.fromScale(1, 1)
    self.HealthFill.Parent = track

    self.DamagePreview = Instance.new("Frame")
    self.DamagePreview.Name = "DamagePreview"
    self.DamagePreview.BackgroundColor3 = PREVIEW_COLOR
    self.DamagePreview.BorderSizePixel = 0
    self.DamagePreview.Visible = false
    self.DamagePreview.ZIndex = 2
    self.DamagePreview.Parent = track

    TweenService:Create(self.DamagePreview, TweenInfo.new(PREVIEW_PULSE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
        BackgroundTransparency = 0.45,
    }):Play()

    self.HealthTrack = track
    self.TickCount = 0

    local barOffset = UDim2.fromScale(0, -GetBarOffset(pieceType) / BoardConfig.SIZE)

    if pieceType == "GuardPawn" then
        self:CreateGuardBar(board)
    end

    self.Rig:GetPropertyChangedSignal("Position"):Connect(function()
        self.HealthBar.Position = self.Rig.Position - barOffset - UDim2.fromScale(0, self.SeatLift / BoardConfig.SIZE)

        if self.GuardBar then
            self.GuardBar.Position = self.HealthBar.Position - UDim2.fromScale(0, (BAR_HEIGHT / 2 + GUARD_GAP + GUARD_HEIGHT / 2) / BoardConfig.SIZE)
        end

        self:PlaceSoulBar()
        self:PlaceStatus()
    end)
end

-- On top of whichever bars the piece has
function PieceRigClass:PlaceStatus()
    local barTop = BAR_HEIGHT / 2

    if self.GuardBar or self.SoulBar then
        barTop += GUARD_GAP + GUARD_HEIGHT
    end

    self.Status:Place(self.HealthBar.Position - UDim2.fromScale(0, barTop / BoardConfig.SIZE))
end

-- turns has the turns left of each status; a new one brings the bar up so it's seen landing
function PieceRigClass:SetStatus(turns, isSilent)
    self:PlaceStatus()

    if self.Status:Set(turns, isSilent) then
        self:ShowHealth()
        self:HideHealth()
    end

    self:PlaceArrow()
end

function PieceRigClass:PlaceSoulBar()
    if not self.SoulBar then return end

    self.SoulBar.Position = self.HealthBar.Position - UDim2.fromScale(0, (BAR_HEIGHT / 2 + GUARD_GAP + GUARD_HEIGHT / 2) / BoardConfig.SIZE)
end

function PieceRigClass:SetSoulBar(points, maxPoints)
    local inset = PIXEL / BAR_WIDTH

    if not self.SoulBar then
        self.SoulBar = Instance.new("Frame")
        self.SoulBar.Name = self.Rig.Name .. "Souls"
        self.SoulBar.AnchorPoint = Vector2.new(0.5, 0.5)
        self.SoulBar.Size = UDim2.fromScale(BAR_WIDTH / BoardConfig.SIZE, GUARD_HEIGHT / BoardConfig.SIZE)
        self.SoulBar.BackgroundColor3 = OUTLINE_COLOR
        self.SoulBar.BorderSizePixel = 0
        self.SoulBar.Interactable = false
        self.SoulBar.Parent = self.HealthBar.Parent

        local soulTrack = Instance.new("Frame")
        soulTrack.Name = "Track"
        soulTrack.BackgroundColor3 = EMPTY_COLOR
        soulTrack.BorderSizePixel = 0
        soulTrack.Position = UDim2.fromScale(inset, PIXEL / GUARD_HEIGHT)
        soulTrack.Size = UDim2.fromScale(1 - inset * 2, 1 - PIXEL * 2 / GUARD_HEIGHT)
        soulTrack.Parent = self.SoulBar

        self.SoulFill = Instance.new("Frame")
        self.SoulFill.Name = "Fill"
        self.SoulFill.BackgroundColor3 = SOUL_COLOR
        self.SoulFill.BorderSizePixel = 0
        self.SoulFill.Size = UDim2.fromScale(0, 1)
        self.SoulFill.Parent = soulTrack

        self:PlaceSoulBar()
        self:PlaceStatus()
    end

    local soulFill = UDim2.fromScale(math.clamp(points / maxPoints, 0, 1), 1)
    TweenService:Create(self.SoulFill, TweenInfo.new(SpeedController.Scale(BAR_DRAIN_TIME)), {Size = soulFill}):Play()
end

function PieceRigClass:RemoveSoulBar()
    if not self.SoulBar then return end

    self.SoulBar:Destroy()
    self.SoulBar = nil
end

-- No ticks on this one; it fades in and out with the health bar
function PieceRigClass:CreateGuardBar(board)
    self.GuardBar = Instance.new("CanvasGroup")
    self.GuardBar.Name = self.Rig.Name .. "Guard"
    self.GuardBar.AnchorPoint = Vector2.new(0.5, 0.5)
    self.GuardBar.Size = UDim2.fromScale(BAR_WIDTH / BoardConfig.SIZE, GUARD_HEIGHT / BoardConfig.SIZE)
    self.GuardBar.BackgroundColor3 = OUTLINE_COLOR
    self.GuardBar.BorderSizePixel = 0
    self.GuardBar.GroupTransparency = 1
    self.GuardBar.Interactable = false
    self.GuardBar.Parent = GetBarLayer(board)

    local inset = PIXEL / BAR_WIDTH

    local guardTrack = Instance.new("Frame")
    guardTrack.Name = "Track"
    guardTrack.BackgroundColor3 = EMPTY_COLOR
    guardTrack.BorderSizePixel = 0
    guardTrack.Position = UDim2.fromScale(inset, PIXEL / GUARD_HEIGHT)
    guardTrack.Size = UDim2.fromScale(1 - inset * 2, 1 - PIXEL * 2 / GUARD_HEIGHT)
    guardTrack.Parent = self.GuardBar

    self.GuardFill = Instance.new("Frame")
    self.GuardFill.Name = "Fill"
    self.GuardFill.BackgroundColor3 = GUARD_COLOR
    self.GuardFill.BorderSizePixel = 0
    self.GuardFill.Size = UDim2.fromScale(1, 1)
    self.GuardFill.Parent = guardTrack

    self.GuardPreview = Instance.new("Frame")
    self.GuardPreview.Name = "DamagePreview"
    self.GuardPreview.BackgroundColor3 = PREVIEW_COLOR
    self.GuardPreview.BorderSizePixel = 0
    self.GuardPreview.Visible = false
    self.GuardPreview.ZIndex = 2
    self.GuardPreview.Parent = guardTrack

    TweenService:Create(self.GuardPreview, TweenInfo.new(PREVIEW_PULSE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
        BackgroundTransparency = 0.45,
    }):Play()

    self.GuardShield = PieceConfig.GuardPawn.SHIELD
    self.GuardPreviewDamage = 0
end

-- Marks the slice of the shield an attack is about to take; 0 hides it
function PieceRigClass:SetGuardPreview(damage)
    if not self.GuardBar then return end

    local wasGuardShown = self.GuardPreviewDamage > 0
    self.GuardPreviewDamage = damage

    local maxShield = PieceConfig.GuardPawn.SHIELD
    local guardLost = math.min(damage, self.GuardShield)

    self.GuardPreview.Visible = guardLost > 0

    if guardLost > 0 then
        self.GuardPreview.Position = UDim2.fromScale((self.GuardShield - guardLost) / maxShield, 0)
        self.GuardPreview.Size = UDim2.fromScale(guardLost / maxShield, 1)
    end

    if damage > 0 and not wasGuardShown then
        self:ShowHealth()
    elseif damage <= 0 and wasGuardShown then
        self:HideHealth()
    end
end

-- A broken shield leaves its bar empty and shatters; isSilent skips the shatter (a saved board's broken shields)
function PieceRigClass:SetGuardShield(amount, isSilent)
    if not self.GuardBar then return end

    local wasGuarded = self.GuardShield > 0
    self.GuardShield = amount

    if wasGuarded and amount <= 0 then
        if isSilent then
            self.Sprite:SetPiece("GuardPawnBare")
        else
            self.isGuardBreaking = true
            task.delay(SpeedController.Scale(GUARD_BREAK_WAIT), function()
                self:BreakGuardShield()
            end)
        end
    end

    local guardFill = UDim2.fromScale(math.clamp(amount / PieceConfig.GuardPawn.SHIELD, 0, 1), 1)
    TweenService:Create(self.GuardFill, TweenInfo.new(SpeedController.Scale(BAR_DRAIN_TIME)), {Size = guardFill}):Play()

    self:SetGuardPreview(self.GuardPreviewDamage)
end

-- The shield cracks, bursts and crumbles at his feet, and he fights on without it
function PieceRigClass:BreakGuardShield()
    if not self.isGuardBreaking or self.Destroyed then return end
    self.isGuardBreaking = false

    -- Already dead: his death has no shield in it
    if self.Sprite.Anim == "Death" then return end

    self.Sprite:SetPiece("GuardPawnBare")

    local shatter = EffectSpriteClass.new("GuardBreak", self.Rig)
    shatter.Image.Size = UDim2.fromScale(shatter.Width, shatter.Height)
    shatter.Image.ZIndex = 4
    -- As tall as the sprite, so standing it on the same spot lines the two shields up
    shatter.BasePosition = UDim2.fromScale(0.5, BODY_BOTTOM - shatter.Height / 2)

    shatter:PlayOnce(function()
        shatter:Destroy()
    end)
end

-- Stars circling the head while the piece is stunned, or bolas wrapped around its body (kind "Bolas")
function PieceRigClass:SetStunned(isStunned, kind)
    if self.StunEffect then
        self.StunEffect:Destroy()
        self.StunEffect = nil
    end

    if not isStunned then return end

    local headTop = GetHeadTop(self.PieceType)
    local isBolas = kind == "Bolas"

    self.StunEffect = EffectSpriteClass.new(isBolas and "BolasBound" or "Stun", self.Rig)
    self.StunEffect.Image.Size = UDim2.fromScale(self.StunEffect.Width, self.StunEffect.Height)
    self.StunEffect.Image.ZIndex = 4

    if isBolas then
        self.StunEffect.BasePosition = UDim2.fromScale(0.5, headTop - self.SeatLift + (BODY_BOTTOM - headTop) * BOLAS_DROP)
    else
        self.StunEffect.BasePosition = UDim2.fromScale(0.5, headTop - self.SeatLift + STUN_DROP)
    end
end

-- Height of an effect's center when it floats above the health bar
function PieceRigClass:GetAboveBarPosition(effect)
    local barTop = GetHeadTop(self.PieceType) - self.SeatLift - BAR_GAP - BAR_HEIGHT

    if self.GuardBar or self.SoulBar then
        barTop -= GUARD_GAP + GUARD_HEIGHT
    end

    barTop -= self.Status:GetHeight()

    return UDim2.fromScale(0.5, barTop - ARROW_GAP - effect.Height / 2)
end

-- Red X bobbing above an enemy marked by High Noon's Bounty
function PieceRigClass:SetMarked(isMarked)
    if not isMarked then
        if self.MarkEffect then
            self.MarkEffect:Destroy()
            self.MarkEffect = nil
        end
        return
    end

    if self.MarkEffect then return end

    local mark = EffectSpriteClass.new("Mark", self.Rig)
    mark.Image.Size = UDim2.fromScale(mark.Width, mark.Height)
    mark.Image.ZIndex = 4
    mark.BasePosition = self:GetAboveBarPosition(mark)
    mark.BobHeight = ARROW_BOB

    self.MarkEffect = mark
end

-- Every rig keeps one hidden arrow so hovering only toggles it; a new one could draw a frame out of place
function PieceRigClass:CreateArrow()
    local arrow = EffectSpriteClass.new("Arrow", self.Rig)

    arrow.Image.Size = UDim2.fromScale(arrow.Width, arrow.Height)
    arrow.Image.ZIndex = 4
    arrow.BasePosition = self:GetAboveBarPosition(arrow)
    arrow.BobHeight = ARROW_BOB
    arrow:SetShown(false)

    self.ArrowEffect = arrow
end

-- Spinning arrow bobbing above the health bar while the piece is chosen, hovered or targeted
-- color tints the gold sprite; nil keeps it gold
function PieceRigClass:SetArrow(isShown, color)
    local arrow = self.ArrowEffect
    if not arrow then return end

    if isShown then
        self:PlaceArrow()
        arrow.Image.ImageColor3 = color or Color3.new(1, 1, 1)
    end

    arrow:SetShown(isShown)
end

function PieceRigClass:PlaceArrow()
    local arrow = self.ArrowEffect
    arrow.BasePosition = self:GetAboveBarPosition(arrow)

    -- A bounty mark already floats there, so the arrow sits on top of it
    if self.MarkEffect then
        arrow.BasePosition -= UDim2.fromScale(0, self.MarkEffect.Height + ARROW_GAP)
    end
end

-- Draws a divider between every point of health so players can count the hits left
function PieceRigClass:DrawTicks()
    local count = math.max(math.floor(self.MaxHealth) - 1, 0)
    if count == self.TickCount then return end

    for _, child in pairs(self.HealthTrack:GetChildren()) do
        if child.Name == "Tick" then
            child:Destroy()
        end
    end

    for i = 1, count do
        local tick = Instance.new("Frame")
        tick.Name = "Tick"
        tick.BackgroundColor3 = TICK_COLOR
        tick.BackgroundTransparency = TICK_TRANSPARENCY
        tick.BorderSizePixel = 0
        tick.AnchorPoint = Vector2.new(0.5, 0)
        tick.Position = UDim2.fromScale(i / self.MaxHealth, 0)
        tick.Size = UDim2.new(0, 1, 1, 0)
        tick.ZIndex = 3
        tick.Parent = self.HealthTrack
    end

    self.TickCount = count
end

function PieceRigClass:SetHealth(health, maxHealth)
    local wasHealth = self.Health
    self.MaxHealth = maxHealth or self.MaxHealth
    self.Health = health

    -- A hit on a Prowler in Stealth shows him for a moment; one that kills him brings him back for good
    if self.isStealthed and wasHealth and health < wasHealth then
        if health <= 0 then
            self:SetStealthed(false)
        else
            self:FlashStealthed()
        end
    end
    self:DrawTicks()
    self.Sprite:SetHealthShare(health / self.MaxHealth)

    local fill = UDim2.fromScale(math.clamp(health / self.MaxHealth, 0, 1), 1)
    TweenService:Create(self.HealthFill, TweenInfo.new(SpeedController.Scale(BAR_DRAIN_TIME)), {Size = fill}):Play()

    self:SetDamagePreview(self.PreviewDamage)
end

-- Marks the slice of health an attack is about to take; 0 hides it
function PieceRigClass:SetDamagePreview(damage)
    local wasShown = self.PreviewDamage > 0
    self.PreviewDamage = damage

    local health = self.Health or 0
    local lost = math.min(damage, health)

    self.DamagePreview.Visible = lost > 0

    if lost > 0 then
        self.DamagePreview.Position = UDim2.fromScale((health - lost) / self.MaxHealth, 0)
        self.DamagePreview.Size = UDim2.fromScale(lost / self.MaxHealth, 1)
    end

    if damage > 0 and not wasShown then
        self:ShowHealth()
    elseif damage <= 0 and wasShown then
        self:HideHealth()
    end
end

-- Fades the health bar in or out
function PieceRigClass:FadeBar(isShown, duration)
    local transparency = isShown and 0 or 1
    local info = TweenInfo.new(duration)

    TweenService:Create(self.HealthBar, info, {GroupTransparency = transparency}):Play()
    self.Status:Fade(transparency, info)

    if self.GuardBar then
        TweenService:Create(self.GuardBar, info, {GroupTransparency = transparency}):Play()
    end
end

function PieceRigClass:SetOutfit(outfit)
    if self.Sprite.Outfit == outfit and not self.Sprite.Crown then return end

    self.Sprite:SetOutfit(outfit)
end

-- A shielded piece keeps its bar up, bordered in blue, and sits in a bubble of wind until the shield is gone
function PieceRigClass:SetShield(amount)
    self.Shield = amount
    self.HealthBar.BackgroundColor3 = amount > 0 and SHIELD_COLOR or OUTLINE_COLOR

    if amount > 0 then
        self:ShowHealth()
        self:ShowShieldBubble()
    else
        self:HideHealth()
        self:RemoveShieldBubble()
    end
end

function PieceRigClass:ShowShieldBubble()
    if self.ShieldEffect then return end

    local scale = SMALL_PIECES[self.PieceType] and SMALL_SHIELD_SCALE or 1
    local bubble = EffectSpriteClass.new("Shield", self.Rig)
    bubble.Image.Size = UDim2.fromScale(bubble.Width * scale, bubble.Height * scale)
    bubble.Image.ZIndex = 4
    bubble.Image.ImageTransparency = SHIELD_TRANSPARENCY
    -- Centered on the body, between the top of the head and the feet
    bubble.BasePosition = UDim2.fromScale(0.5, (GetHeadTop(self.PieceType) + BODY_BOTTOM) / 2)

    self.ShieldEffect = bubble

    -- Shields going up together play it once (SoundController skips repeats)
    SoundController.Play("Morale")
end

-- The Stealth Cloth fades a King while nothing can target him
function PieceRigClass:SetHidden(isHidden)
    local transparency = isHidden and HIDDEN_TRANSPARENCY or 0
    self.Sprite.Image.ImageTransparency = transparency

    -- His shotgun fades with him (GunRigClass)
    local gunPivot = self.Rig:FindFirstChild("GunPivot")
    if gunPivot then
        gunPivot:SetAttribute("GunTransparency", transparency)
    end
end

-- A Prowler Rook vanishes completely, health bar and all, and fades back in when his Stealth ends
function PieceRigClass:SetStealthed(isStealthed)
    if self.isStealthed == isStealthed then return end
    self.isStealthed = isStealthed

    local image = self.Sprite.Image
    local fadeTime = SpeedController.Scale(STEALTH_FADE_TIME)

    if isStealthed then
        self.isHovered = false
        self.HealthBar.Visible = false
        self.Status:SetVisible(false)

        if self.GuardBar then
            self.GuardBar.Visible = false
        end

        local fade = TweenService:Create(image, TweenInfo.new(fadeTime), {ImageTransparency = 1})
        fade.Completed:Connect(function()
            if self.isStealthed then
                self.Rig.Visible = false
            end
        end)
        fade:Play()
    else
        self.Rig.Visible = true
        self.HealthBar.Visible = true
        self.Status:SetVisible(true)

        if self.GuardBar then
            self.GuardBar.Visible = true
        end

        image.ImageTransparency = 1
        TweenService:Create(image, TweenInfo.new(fadeTime), {ImageTransparency = 0}):Play()
    end
end

function PieceRigClass:FlashStealthed()
    local image = self.Sprite.Image

    self.Rig.Visible = true
    image.ImageTransparency = STEALTH_FLASH_TRANSPARENCY

    local fade = TweenService:Create(image, TweenInfo.new(SpeedController.Scale(STEALTH_FLASH_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.In), {ImageTransparency = 1})
    fade.Completed:Connect(function()
        if self.isStealthed then
            self.Rig.Visible = false
        end
    end)
    fade:Play()
end

-- The bubble fades away when the shield breaks or runs out
function PieceRigClass:RemoveShieldBubble()
    local bubble = self.ShieldEffect
    if not bubble then return end

    self.ShieldEffect = nil

    local fade = TweenService:Create(bubble.Image, TweenInfo.new(SpeedController.Scale(SHIELD_FADE_TIME)), {ImageTransparency = 1})

    fade.Completed:Connect(function()
        bubble:Destroy()
    end)

    fade:Play()
end

-- Green ring and rising plus signs from the piece's feet. isSilent: a barrier being repaired isn't a heal
function PieceRigClass:PlayHeal(isSilent)
    if not isSilent then
        SoundController.PlayHeal()
    end

    local heal = EffectSpriteClass.new("Heal", self.Rig)
    heal.Image.Size = UDim2.fromScale(heal.Width, heal.Height)
    heal.Image.ZIndex = 4
    heal.BasePosition = UDim2.fromScale(0.5, BODY_BOTTOM + HEAL_RING_LIFT - heal.Height / 2)

    heal:PlayOnce(function()
        heal:Destroy()
    end)
end

function PieceRigClass:ShowHealth()
    self.HideToken += 1

    self:FadeBar(true, BAR_SHOW_TIME)
end

-- Fades the bar out after a delay unless it is shown again first
function PieceRigClass:HideHealth()
    self.HideToken += 1
    local token = self.HideToken

    task.delay(BAR_HIDE_DELAY, function()
        if self.HideToken ~= token then return end
        if self.isHovered or self.PreviewDamage > 0 or (self.GuardPreviewDamage or 0) > 0 or self.Shield > 0 then return end
        if not self.HealthBar.Parent then return end

        self:FadeBar(false, BAR_HIDE_TIME)
    end)
end

function PieceRigClass:SetTile(column, row)
    self.Column = column
    self.Row = row
    PlaceRig(self.Rig, column, row)

    -- The Altar's fire reaches into the row behind it, so whoever stands there is drawn over it
    local scale = GetCellScale(self.PieceType)
    if scale > 1 then
        self.Rig.ZIndex -= (scale + 1) / 2 + 1
    end
end

-- A hop or tilt cut short still finishes what it was for (a lunge's hit, a knocked over piece's death), or a killed
-- piece can be left standing on the board
local function FlushPending(callback)
    if callback then
        task.defer(callback)
    end
end

-- Draws the rig between tiles without changing its own (a Grave Knight's claw dragging the King)
function PieceRigClass:PlaceAt(column, row)
    PlaceRig(self.Rig, column, row)
end

-- Animates a hop between two board positions without changing the rig's tile
function PieceRigClass:Hop(fromColumn, fromRow, toColumn, toRow, onLanded)
    if self.HopConnection then
        self.HopConnection:Disconnect()
        self.HopConnection = nil
        FlushPending(self.HopLanded)
    end
    self.HopLanded = onLanded

    local hopAnim = SpriteConfig.Anims.Hop
    local duration = SpeedController.Scale(hopAnim.Frames * hopAnim.FrameTime)
    local startTime = time()

    self.Sprite:Play("Hop")

    self.HopConnection = RunService.RenderStepped:Connect(function()
        local alpha = math.min((time() - startTime) / duration, 1)
        local hopColumn = fromColumn + (toColumn - fromColumn) * alpha
        local hopRow = fromRow + (toRow - fromRow) * alpha

        PlaceRig(self.Rig, hopColumn, hopRow, math.sin(alpha * math.pi) * HOP_HEIGHT)

        if alpha < 1 then return end

        self.HopConnection:Disconnect()
        self.HopConnection = nil
        self.HopLanded = nil

        if onLanded then
            onLanded()
        end
    end)
end

-- Siege: a barrier falls onto its tile from above and settles with a small bounce
function PieceRigClass:Drop()
    if not self.Column then return end

    if self.HopConnection then
        self.HopConnection:Disconnect()
        self.HopConnection = nil
        FlushPending(self.HopLanded)
        self.HopLanded = nil
    end

    local fallTime = SpeedController.Scale(DROP_TIME)
    local bounceTime = SpeedController.Scale(DROP_BOUNCE_TIME)
    local startTime = time()

    PlaceRig(self.Rig, self.Column, self.Row, DROP_HEIGHT)

    self.HopConnection = RunService.RenderStepped:Connect(function()
        local elapsed = time() - startTime
        local lift = 0

        if elapsed < fallTime then
            local fall = elapsed / fallTime
            lift = DROP_HEIGHT * (1 - fall * fall)
        elseif elapsed < fallTime + bounceTime then
            lift = math.sin((elapsed - fallTime) / bounceTime * math.pi) * DROP_BOUNCE
        end

        PlaceRig(self.Rig, self.Column, self.Row, lift)

        if elapsed < fallTime + bounceTime then return end

        self.HopConnection:Disconnect()
        self.HopConnection = nil
    end)

    task.delay(fallTime, function()
        if self.Destroyed then return end

        self.Sprite:Play("Hit")
        SoundController.Play("PieceMove")
    end)
end

function PieceRigClass:HopTo(column, row)
    if not self.Column then
        self:SetTile(column, row)
        return
    end

    local fromColumn = self.Column
    local fromRow = self.Row
    self.Column = column
    self.Row = row

    -- The move sound lands with the piece
    self:Hop(fromColumn, fromRow, column, row, function()
        SoundController.Play("PieceMove")
    end)
end

-- Hops up to a target, calls onHit, then hops back to its own tile
function PieceRigClass:Lunge(column, row, onHit)
    local homeColumn = self.Column
    local homeRow = self.Row
    local deltaColumn = column - homeColumn
    local deltaRow = row - homeRow
    local length = math.sqrt(deltaColumn * deltaColumn + deltaRow * deltaRow)
    local reach = math.max(length - LUNGE_STOP, 0) / length

    local strikeColumn = homeColumn + deltaColumn * reach
    local strikeRow = homeRow + deltaRow * reach

    self:Hop(homeColumn, homeRow, strikeColumn, strikeRow, function()
        SoundController.Play("PieceAttack")
        onHit()

        task.delay(SpeedController.Scale(LUNGE_PAUSE), function()
            if not self.Rig.Parent or self.Sprite.Anim == "Death" then return end

            self:Hop(strikeColumn, strikeRow, self.Column, self.Row)
        end)
    end)
end

-- Nudges the sprite sideways (tiles), for pieces shaking in fear of the Disgraced One
function PieceRigClass:SetTremble(offset)
    self.Sprite.Image.Position = UDim2.fromScale(0.5 + offset, BODY_BOTTOM - self.SeatLift)
end

-- Raises the piece onto a mount, bars and all; the mount itself is drawn by whoever put it there
function PieceRigClass:SetSeatLift(lift)
    self.SeatLift = lift
    self.Sprite.Image.Position = UDim2.fromScale(0.5, BODY_BOTTOM - lift)
    self:PlaceArrow()

    if self.Column then
        self:SetTile(self.Column, self.Row)
    end
    self.HealthBar.Position -= UDim2.fromScale(0, lift / BoardConfig.SIZE)
    self:PlaceStatus()
end

-- Rotates the sprite around its base, positive degrees tip it to the right
function PieceRigClass:SetTilt(degrees)
    local image = self.Sprite.Image
    local angle = math.rad(degrees)
    local halfHeight = SpriteConfig.CELL_TILES / 2

    image.Rotation = degrees
    image.Position = UDim2.fromScale(0.5 + halfHeight * math.sin(angle), BODY_BOTTOM - self.SeatLift + halfHeight - halfHeight * math.cos(angle))
end

function PieceRigClass:Tilt(fromDegrees, toDegrees, duration, easingStyle, easingDirection, onFinished)
    if self.TiltConnection then
        self.TiltConnection:Disconnect()
        self.TiltConnection = nil
        FlushPending(self.TiltFinished)
    end
    self.TiltFinished = onFinished

    local startTime = time()

    self.TiltConnection = RunService.RenderStepped:Connect(function()
        local alpha = math.min((time() - startTime) / duration, 1)
        local eased = TweenService:GetValue(alpha, easingStyle, easingDirection)

        self:SetTilt(fromDegrees + (toDegrees - fromDegrees) * eased)

        if alpha < 1 then return end

        self.TiltConnection:Disconnect()
        self.TiltConnection = nil
        self.TiltFinished = nil

        if onFinished then
            onFinished()
        end
    end)
end

-- Classic chess knock over for a killed piece: falls away from the attacker, then crumbles
function PieceRigClass:KnockOver(direction)
    -- The Altar is too big to tip over, so it just crumbles
    if GetCellScale(self.PieceType) > 1 then
        self:Die()
        return
    end

    self:Tilt(0, 90 * direction, SpeedController.Scale(TOPPLE_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.In, function()
        self:Die()
    end)
end

-- Siege co-op: a fallen King turns see-through where he stands, bar hidden, until a teammate revives him
function PieceRigClass:SetDowned(isDowned)
    if (self.isDowned or false) == isDowned then return end
    self.isDowned = isDowned

    local image = self.Sprite.Image
    local info = TweenInfo.new(SpeedController.Scale(TOPPLE_TIME))
    TweenService:Create(image, info, {
        ImageTransparency = isDowned and DOWNED_TRANSPARENCY or 0,
    }):Play()

    -- He drops his shotgun while down
    local gunPivot = self.Rig:FindFirstChild("GunPivot")
    if gunPivot then
        gunPivot.Visible = not isDowned
    end

    self.HideToken += 1
    self:FadeBar(false, BAR_HIDE_TIME)
    self.Sprite:Play("Idle")

    if not isDowned then
        self:ShowRevivePrompt(false)
    end
end

-- Siege co-op: hovering a downed King writes "Revive" over his body, so players know a teammate can get him up
function PieceRigClass:ShowRevivePrompt(isShown)
    if isShown and not self.RevivePrompt then
        local prompt = Instance.new("TextLabel")
        prompt.Name = "RevivePrompt"
        prompt.BackgroundTransparency = 1
        prompt.AnchorPoint = Vector2.new(0.5, 0.5)
        prompt.Position = UDim2.fromScale(0.5, 0.5)
        prompt.Size = UDim2.fromScale(1.2, 0.35)
        prompt.Text = "Revive"
        prompt.TextScaled = true
        prompt.FontFace = REVIVE_FONT
        prompt.TextColor3 = REVIVE_COLOR
        prompt.TextStrokeColor3 = OUTLINE_COLOR
        prompt.TextStrokeTransparency = 0
        prompt.ZIndex = 50
        prompt.Interactable = false
        prompt.Parent = self.Rig
        self.RevivePrompt = prompt
    elseif not isShown and self.RevivePrompt then
        self.RevivePrompt:Destroy()
        self.RevivePrompt = nil
    end
end

function PieceRigClass:SetHovered(hovered)
    if self.isDowned then
        self:ShowRevivePrompt(hovered)
        return
    end
    if self.isStealthed then return end

    self.isHovered = hovered

    if hovered then
        self:ShowHealth()
    else
        self:HideHealth()
    end
end

-- Calls back once the rig has stopped hopping, including the hop back from a lunge
function PieceRigClass:WhenSettled(callback)
    task.spawn(function()
        local settledSince = time()

        while self.Rig.Parent and time() - settledSince < SpeedController.Scale(LUNGE_PAUSE) + 0.05 do
            if self.HopConnection then
                settledSince = time()
            end

            task.wait()
        end

        if self.Rig.Parent then
            callback()
        end
    end)
end

function PieceRigClass:FadeOut()
    self.HideToken += 1
    self:FadeBar(false, BAR_HIDE_TIME)

    local fade = TweenService:Create(self.Sprite.Image, TweenInfo.new(SpeedController.Scale(DEATH_FADE_TIME)), {ImageTransparency = 1})

    fade.Completed:Connect(function()
        self:Destroy()
    end)

    fade:Play()
end

function PieceRigClass:Die()
    self:SetStunned(false)
    self:SetArrow(false)
    self:SetMarked(false)
    self:RemoveAura()
    self:RemoveShieldBubble()
    self:RemoveSoulBar()
    self.Status:Clear()
    self.PreviewDamage = 0
    self.GuardPreviewDamage = 0

    self.HideToken += 1
    self:FadeBar(false, BAR_HIDE_TIME)

    -- Killed by a dev class: cut into a grid, warped into the blue, blown away or vaporized (PieceDeaths)
    if self.Death and PieceDeaths.Play(self, self.Death) then return end

    self.Sprite:Play("Death", function()
        self:FadeOut()
    end)
end

function PieceRigClass:RemoveAura()
    if self.AuraEffect then
        self.AuraEffect:Destroy()
        self.AuraEffect = nil
    end
end

function PieceRigClass:Destroy()
    if self.Destroyed then return end
    self.Destroyed = true
    activeRigs[self] = nil

    self:SetStunned(false)
    self:SetMarked(false)
    self:RemoveAura()
    self:RemoveSoulBar()

    if self.ShieldEffect then
        self.ShieldEffect:Destroy()
        self.ShieldEffect = nil
    end

    if self.ArrowEffect then
        self.ArrowEffect:Destroy()
        self.ArrowEffect = nil
    end

    if self.HopConnection then
        self.HopConnection:Disconnect()
        FlushPending(self.HopLanded)
    end

    if self.TiltConnection then
        self.TiltConnection:Disconnect()
    end

    self.Sprite:Destroy()
    self.Status:Destroy()
    self.HealthBar:Destroy()

    if self.GuardBar then
        self.GuardBar:Destroy()
    end

    self.Rig:Destroy()
end

return PieceRigClass
