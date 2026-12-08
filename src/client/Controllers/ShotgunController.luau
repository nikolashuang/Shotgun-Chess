local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local SpeedController = require(script.Parent.SpeedController)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)

local HIT_COLOR = Color3.fromHex("C8644F")
local TRACER_COLOR = Color3.fromHex("FFF4C8")

-- Sizes and speeds in tiles
local PIXEL = SpriteConfig.CELL_TILES / SpriteConfig.CELL
local DOT_SPACING = 0.2
local TICK_LENGTH = 2
local PELLET_SPEED = 45
local TRACER_LENGTH = 0.8
local TRACER_THICKNESS = PIXEL
local MUZZLE_OFFSET = 0.45
local HIT_FLASH_TIME = 0.2

local PREVIEW_TRANSPARENCY = 0.8

-- Touch aiming: pixels a finger can wander and still count as a tap, and how far ahead a fresh aim starts
local TAP_DISTANCE = 12
local DEFAULT_TOUCH_AIM = 3
-- Double Tap to Fire (a mobile setting): the second tap has to land this soon and this close to the first
local DOUBLE_TAP_TIME = 0.35
local DOUBLE_TAP_DISTANCE = 40

-- Gun pivot is a square this many tiles wide, centered on the King's hand
local GUN_PIVOT_TILES = 2
local GUN_HOLD = Vector2.new(0.7, 0.53)
-- Shotguns sit closer in against the King's body than the revolver
local SHOTGUN_HOLD = Vector2.new(0.55, 0.55)
-- Held shotguns are drawn smaller than the sprite's pixel scale; the revolver keeps full size
local SHOTGUN_SCALE = 0.8
local GUN_KICK = 0.12
local GUN_KICK_TIME = 0.15

local board = nil
local gunPivot = nil
local gunImage = nil
-- Enemy King rig -> {Pivot, Image}; the gun is destroyed along with the rig
local enemyGuns = setmetatable({}, {__mode = "k"})
local getKingPosition = nil
local isBlockingTile = nil
local active = false
local arcDots = {}
local previewTiles = {}
local lastPreviewKey = nil

local weapon = nil
-- Another weapon's aim and hitbox to preview instead of the shotgun's (Hunting Strike's bolas)
local aimWeapon = nil
local gunSprite = SpriteConfig.Guns.Pump
-- The equipped shotgun's sprite; gunSprite is the revolver while Fan the Hammer is aimed or firing
local shotgunSprite = SpriteConfig.Guns.Pump
local isRevolverAimed = false
-- Hidden while something else is held in the King's hand (the Honored One's Repulsion orb)
local isGunHidden = false
local isRevolverFiring = false
local revolverToken = 0
local aimAngle = 0
local mode = "Normal"
-- Set while aiming a straight-line ability instead of the shotgun
local lineRange = nil

-- On touch the finger's board position stands in for the mouse
local touchAimX, touchAimY = nil, nil
local touchInput = nil
local touchStart = nil
local touchColumn, touchRow = nil, nil
local hasLeftKing = false
-- With Double Tap to Fire on, lifting a finger only aims; the last lone tap, to pair with a second one
local isDoubleTapFire = false
local lastTapTime = 0
local lastTapPosition = nil

local ShotgunController = {}

ShotgunController.OnModeChanged = nil
-- Called with the shotgun's hit tiles and shot type whenever its preview changes; nil once it's cleared
-- Ability aims (Fan the Hammer, bolas) don't report
ShotgunController.OnPreviewChanged = nil
-- Touch aiming callbacks: the finger moved onto a tile, let go after a drag (fire), or came back onto the King (cancel)
ShotgunController.OnTouchMoved = nil
ShotgunController.OnTouchReleased = nil
ShotgunController.OnTouchCancelled = nil

local function ToBoardUDim(x, y)
    return UDim2.fromScale(x / BoardConfig.SIZE, 1 - y / BoardConfig.SIZE)
end

local function SetRect(image, rectName, parentTiles, scale)
    local rect = SpriteConfig.Rects[rectName]
    local pixel = PIXEL * (scale or 1)

    image.ImageRectOffset = Vector2.new(rect[1], rect[2])
    image.ImageRectSize = Vector2.new(rect[3], rect[4])
    image.Size = UDim2.fromScale(rect[3] * pixel / parentTiles, rect[4] * pixel / parentTiles)
end

local function NewSprite(name, rectName, zIndex, parentTiles)
    local image = Instance.new("ImageLabel")
    image.Name = name
    image.BackgroundTransparency = 1
    image.Image = SpriteConfig.ASSET_ID
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.ZIndex = zIndex
    image.Interactable = false
    SetRect(image, rectName, parentTiles)
    return image
end

local function GetDot(index)
    local dot = arcDots[index]

    if not dot then
        dot = NewSprite("ArcDot", "ArcDot", 4, BoardConfig.SIZE)
        dot.Parent = board
        arcDots[index] = dot
    end

    return dot
end

local function GetTileMark(tile)
    local mark = tile:FindFirstChild("TileMark")

    if not mark then
        mark = NewSprite("TileMark", "TileMark", 2, 1)
        mark.Position = UDim2.fromScale(0.5, 0.5)
        mark.Size = UDim2.fromScale(1, 1)
        mark.Parent = tile
    end

    return mark
end

-- Barrel tip of each gun, in pixels inside its sprite; shots leave from here
local MUZZLES = {
    Pump = Vector2.new(38, 7),
    DoubleBarrel = Vector2.new(32, 6),
    BuckBarrel = Vector2.new(42, 5),
    LongBarrel = Vector2.new(52, 6.5),
    KnifeShotty = Vector2.new(32, 5),
    Revolver = Vector2.new(18, 3.5),
}
local spriteMuzzles = {}
for name, sprite in pairs(SpriteConfig.Guns) do
    spriteMuzzles[sprite] = MUZZLES[name]
end

local function GetGunScale(sprite)
    return sprite == SpriteConfig.Guns.Revolver and 1 or SHOTGUN_SCALE
end

local function GetGunHold(sprite)
    return sprite == SpriteConfig.Guns.Revolver and GUN_HOLD or SHOTGUN_HOLD
end

-- Board position of a held gun's barrel tip, for a King on originX, originY aiming at angle
local function GetMuzzlePosition(sprite, originX, originY, angle)
    local muzzle = spriteMuzzles[sprite]
    if not muzzle then return nil end

    local flipped = math.cos(angle) < 0
    local rect = SpriteConfig.Rects[flipped and sprite.FlippedRect or sprite.Rect]
    local grip = sprite.Grip
    local hold = GetGunHold(sprite)
    local pixel = PIXEL * GetGunScale(sprite)

    -- Sprite pixels run down; the board runs up, and the flipped sprite is mirrored top to bottom
    local alongX = (muzzle.X - grip.X) * pixel
    local alongY = (grip.Y - muzzle.Y) * pixel
    if flipped then
        alongY = -alongY
    end

    local handX = originX - 0.5 + (flipped and 1 - hold.X or hold.X)
    local handY = originY + 0.5 - hold.Y
    local cos, sin = math.cos(angle), math.sin(angle)

    return handX + alongX * cos - alongY * sin, handY + alongX * sin + alongY * cos
end

local function PoseGun(pivot, image, sprite, angle)
    -- Use the flipped sprite when aiming left so the gun is never upside down
    local flipped = math.cos(angle) < 0
    local rectName = flipped and sprite.FlippedRect or sprite.Rect
    local rect = SpriteConfig.Rects[rectName]
    local grip = sprite.Grip
    local gripY = flipped and rect[4] - grip.Y or grip.Y

    SetRect(image, rectName, GUN_PIVOT_TILES, GetGunScale(sprite))
    image.AnchorPoint = Vector2.new(grip.X / rect[3], gripY / rect[4])

    local hold = GetGunHold(sprite)
    pivot.Position = UDim2.fromScale(flipped and 1 - hold.X or hold.X, hold.Y)
    pivot.Rotation = -math.deg(angle)
end

local function AimGun(angle)
    if not gunImage then return end

    aimAngle = angle
    PoseGun(gunPivot, gunImage, gunSprite, angle)
end

local function HideDots(fromIndex)
    for i = fromIndex, #arcDots do
        arcDots[i].Visible = false
    end
end

local function GetTile(column, row)
    return board:FindFirstChild(BoardRules.GetTileName(column, row))
end

local function ClearPreviewTiles()
    for _, tile in pairs(previewTiles) do
        tile.Overlay.Visible = false
        GetTileMark(tile).Visible = false
    end

    previewTiles = {}

    if lastPreviewKey and ShotgunController.OnPreviewChanged then
        ShotgunController.OnPreviewChanged(nil)
    end

    lastPreviewKey = nil
end

-- Hit tiles are only recalculated when the preview key changes
-- shotType is set for shotgun shots so their damage can be previewed
local function UpdatePreviewTiles(previewKey, getHitTiles, shotType)
    if previewKey == lastPreviewKey then return end

    ClearPreviewTiles()
    lastPreviewKey = previewKey

    local hitTiles = getHitTiles()

    if shotType and ShotgunController.OnPreviewChanged then
        ShotgunController.OnPreviewChanged(hitTiles, shotType)
    end

    for _, target in pairs(hitTiles) do
        local tile = GetTile(target.Column, target.Row)

        if tile then
            tile.Overlay.BackgroundColor3 = HIT_COLOR
            tile.Overlay.BackgroundTransparency = PREVIEW_TRANSPARENCY
            tile.Overlay.Visible = true
            GetTileMark(tile).Visible = true
            table.insert(previewTiles, tile)
        end
    end
end

-- Touch positions come in as Vector3s
local function ScreenToBoard(position)
    local relative = (Vector2.new(position.X, position.Y) - board.AbsolutePosition) / board.AbsoluteSize

    return relative.X * BoardConfig.SIZE, (1 - relative.Y) * BoardConfig.SIZE
end

function ShotgunController.GetMouseBoardPosition()
    if touchAimX then
        return touchAimX, touchAimY
    end

    local inset = GuiService:GetGuiInset()
    local mouse = UserInputService:GetMouseLocation() - inset
    local relative = (mouse - board.AbsolutePosition) / board.AbsoluteSize

    return relative.X * BoardConfig.SIZE, (1 - relative.Y) * BoardConfig.SIZE
end

local function DrawArc()
    local weapon = aimWeapon or weapon
    local mode = aimWeapon and "Normal" or mode
    local column, row = getKingPosition()
    if not column then
        HideDots(1)
        ClearPreviewTiles()
        return
    end

    local originX, originY = ShotgunRules.GetKingOrigin(column, row)
    local targetX, targetY = ShotgunController.GetMouseBoardPosition()
    local angle, radius = ShotgunRules.GetAim(originX, originY, targetX, targetY, weapon)

    if not angle then
        HideDots(1)
        ClearPreviewTiles()
        return
    end

    -- Line abilities and knife swings only preview their tiles
    if lineRange or mode == "Alt" then
        local hitTiles = nil

        if lineRange then
            hitTiles = select(2, ShotgunRules.GetPreciseShot(column, row, targetX, targetY, lineRange))
        else
            hitTiles = select(2, ShotgunRules.GetFireResult(column, row, targetX, targetY, weapon, mode, isBlockingTile))
        end

        hitTiles = hitTiles or {}

        local tileNames = {}
        for _, target in pairs(hitTiles) do
            table.insert(tileNames, BoardRules.GetTileName(target.Column, target.Row))
        end

        UpdatePreviewTiles(table.concat(tileNames, ","), function()
            return hitTiles
        end, not lineRange and not aimWeapon and "Knife" or nil)

        if hitTiles[1] then
            AimGun(math.atan2(hitTiles[1].Row - 0.5 - originY, hitTiles[1].Column - 0.5 - originX))
        end

        HideDots(1)
        return
    end

    local pointBlankColumn, pointBlankRow = ShotgunRules.GetPointBlankTarget(column, row, targetX, targetY, isBlockingTile)

    if pointBlankColumn then
        local pointBlankAngle = math.atan2(pointBlankRow - 0.5 - originY, pointBlankColumn - 0.5 - originX)

        UpdatePreviewTiles("PointBlank" .. BoardRules.GetTileName(pointBlankColumn, pointBlankRow), function()
            return select(2, ShotgunRules.GetFireResult(column, row, targetX, targetY, weapon, "Normal", isBlockingTile))
        end, not aimWeapon and "PointBlank" or nil)
        AimGun(pointBlankAngle)
        HideDots(1)
        return
    end

    local previewKey = string.format("%d,%d,%.3f,%.2f", column, row, angle, radius)

    UpdatePreviewTiles(previewKey, function()
        local isBlocking = not weapon.Pierces and isBlockingTile or nil
        return select(2, ShotgunRules.GetShot(originX, originY, angle, radius, isBlocking, weapon))
    end, not aimWeapon and "Spread" or nil)
    AimGun(angle)

    local halfArc = math.rad(weapon.ArcDegrees) / 2
    local count = math.max(2, math.ceil(radius * halfArc * 2 / DOT_SPACING))
    local index = 0

    local function PlaceDot(dotAngle, dotRadius, rectName)
        index += 1
        local dot = GetDot(index)
        SetRect(dot, rectName, BoardConfig.SIZE)
        dot.Position = ToBoardUDim(originX + math.cos(dotAngle) * dotRadius, originY + math.sin(dotAngle) * dotRadius)
        dot.Visible = true
    end

    for i = 0, count do
        PlaceDot(angle - halfArc + halfArc * 2 * i / count, radius, "ArcDot")
    end

    for _, edgeAngle in pairs({angle - halfArc, angle + halfArc}) do
        for step = -TICK_LENGTH, TICK_LENGTH do
            if step ~= 0 then
                PlaceDot(edgeAngle, radius + step * DOT_SPACING * 0.8, "ArcEdge")
            end
        end
    end

    HideDots(index + 1)
end

local function FlashTile(column, row)
    local tile = GetTile(column, row)
    if not tile then return end

    local flash = Instance.new("Frame")
    flash.Name = "HitFlash"
    flash.BorderSizePixel = 0
    flash.Size = UDim2.fromScale(1, 1)
    flash.BackgroundColor3 = HIT_COLOR
    flash.BackgroundTransparency = 0.25
    flash.ZIndex = 2
    flash.Parent = tile

    task.delay(SpeedController.Scale(HIT_FLASH_TIME), function()
        flash:Destroy()
    end)
end

local function SetMode(newMode)
    if mode == newMode then return end

    mode = newMode
    ClearPreviewTiles()

    if ShotgunController.OnModeChanged then
        ShotgunController.OnModeChanged(mode)
    end
end

function ShotgunController.GetMode()
    return mode
end

function ShotgunController.GetWeapon()
    return weapon
end

-- tuning {Range, Arc} is the Expedition's Handcrafted Scope
function ShotgunController.SetWeapon(shotgunName, className, tuning)
    local newWeapon = ShotgunRules.GetWeapon(shotgunName, className, tuning)
    if newWeapon == weapon then return end

    weapon = newWeapon
    shotgunSprite = SpriteConfig.Guns[shotgunName]

    ClearPreviewTiles()
    ShotgunController.UpdateGunSprite()
end

function ShotgunController.UpdateGunSprite()
    local newSprite = (isRevolverAimed or isRevolverFiring) and SpriteConfig.Guns.Revolver or shotgunSprite
    if newSprite == gunSprite then return end

    gunSprite = newSprite
    AimGun(aimAngle)
end

-- weaponName previews that weapon's normal shot instead of the shotgun's; nil goes back to the shotgun
-- tuning {Range, Width} stretches it (Singularity's longer Pump spread)
function ShotgunController.SetAimWeapon(weaponName, tuning)
    local newAim = weaponName and ShotgunRules.GetWeapon(weaponName, nil, tuning) or nil
    if newAim == aimWeapon then return end

    aimWeapon = newAim
    ClearPreviewTiles()
end

-- The Gunslinger holds a revolver while aiming Fan the Hammer
function ShotgunController.SetRevolverAimed(isAimed)
    isRevolverAimed = isAimed
    ShotgunController.UpdateGunSprite()
end

-- Keeps the revolver out for duration seconds while Fan the Hammer fires
function ShotgunController.ShowRevolver(duration)
    revolverToken += 1
    local token = revolverToken

    isRevolverFiring = true
    ShotgunController.UpdateGunSprite()

    task.delay(duration, function()
        if revolverToken ~= token then return end

        isRevolverFiring = false
        ShotgunController.UpdateGunSprite()
    end)
end

-- Right click switches to the shotgun's alt mode, if it has one
function ShotgunController.ToggleMode()
    if not weapon or not weapon.AltMode then return end
    -- Ability aims have no alt mode
    if lineRange or aimWeapon then return end

    SetMode(mode == "Normal" and "Alt" or "Normal")
end

function ShotgunController.SetLineAim(range)
    if lineRange == range then return end

    lineRange = range
    ClearPreviewTiles()
end

local function EndTouchAim()
    touchInput = nil
    touchStart = nil
end

function ShotgunController.SetActive(enabled)
    local wasActive = active
    active = enabled and weapon ~= nil

    if not active then
        HideDots(1)
        ClearPreviewTiles()
        SetMode("Normal")
        EndTouchAim()
        touchAimX, touchAimY = nil, nil
        return
    end

    -- Phones start the aim a few tiles ahead of the King until the player drags it
    if not wasActive and TouchInput.IsTouchDevice() then
        local column, row = getKingPosition()

        if column then
            local originX, originY = ShotgunRules.GetKingOrigin(column, row)
            touchAimX, touchAimY = originX, math.min(originY + DEFAULT_TOUCH_AIM, BoardConfig.SIZE - 0.5)
        end
    end
end

function ShotgunController.IsActive()
    return active
end

local function MoveTouchAim(position)
    touchAimX, touchAimY = ScreenToBoard(position)
    touchColumn = math.clamp(math.floor(touchAimX) + 1, 1, BoardConfig.SIZE)
    touchRow = math.clamp(math.floor(touchAimY) + 1, 1, BoardConfig.SIZE)

    local kingColumn, kingRow = getKingPosition()
    local isOnKing = touchColumn == kingColumn and touchRow == kingRow

    -- Dragging back onto the King puts the gun away
    if isOnKing and hasLeftKing then
        EndTouchAim()
        if ShotgunController.OnTouchCancelled then
            ShotgunController.OnTouchCancelled()
        end
        return
    end

    if not isOnKing then
        hasLeftKing = true
    end

    if ShotgunController.OnTouchMoved then
        ShotgunController.OnTouchMoved(touchColumn, touchRow)
    end
end

local function IsOverBoard(position)
    local relative = (Vector2.new(position.X, position.Y) - board.AbsolutePosition) / board.AbsoluteSize

    return relative.X >= 0 and relative.X <= 1 and relative.Y >= 0 and relative.Y <= 1
end

-- A finger landing on the board while aiming; dragging aims, letting go after a drag fires
-- Tracked only through UserInputService: a tile's own touch event hands over a different InputObject
local function BeginTouchAim(input)
    if not active or touchInput then return end
    if not IsOverBoard(input.Position) then return end

    touchInput = input
    touchStart = input.Position
    hasLeftKing = false
    MoveTouchAim(input.Position)
end

-- With Double Tap to Fire off, any tap or drag fires where the finger lifts
-- With it on, lifting only aims, and two quick taps on the same spot fire there
local function IsFireRelease(input)
    if not isDoubleTapFire then return true end

    local position = Vector2.new(input.Position.X, input.Position.Y)
    local isTap = (input.Position - touchStart).Magnitude <= TAP_DISTANCE
    local isSecondTap = isTap and lastTapPosition
        and time() - lastTapTime <= DOUBLE_TAP_TIME
        and (position - lastTapPosition).Magnitude <= DOUBLE_TAP_DISTANCE

    if isSecondTap then
        lastTapPosition = nil
        return true
    end

    lastTapTime = time()
    lastTapPosition = isTap and position or nil
    return false
end

local function ReleaseTouchAim(input)
    local kingColumn, kingRow = getKingPosition()
    local isOnKing = touchColumn == kingColumn and touchRow == kingRow
    local isFire = not isOnKing and IsFireRelease(input)

    EndTouchAim()

    if isOnKing then
        lastTapPosition = nil
        if ShotgunController.OnTouchCancelled then
            ShotgunController.OnTouchCancelled()
        end
    elseif isFire and ShotgunController.OnTouchReleased then
        ShotgunController.OnTouchReleased(touchColumn, touchRow)
    end
end

function ShotgunController.SetDoubleTapFire(isEnabled)
    isDoubleTapFire = isEnabled
    lastTapPosition = nil
end

local function NewGun(rig, sprite)
    local pivot = Instance.new("Frame")
    pivot.Name = "GunPivot"
    pivot.BackgroundTransparency = 1
    pivot.AnchorPoint = Vector2.new(0.5, 0.5)
    pivot.Size = UDim2.fromScale(GUN_PIVOT_TILES, GUN_PIVOT_TILES)
    pivot.ZIndex = 4
    pivot.Interactable = false
    pivot.Parent = rig

    local image = NewSprite("Shotgun", sprite.Rect, 4, GUN_PIVOT_TILES)
    SetRect(image, sprite.Rect, GUN_PIVOT_TILES, GetGunScale(sprite))
    image.Position = UDim2.fromScale(0.5, 0.5)
    image.Parent = pivot

    return pivot, image
end

local function KickImage(image)
    image.Position = UDim2.fromScale(0.5 - GUN_KICK / GUN_PIVOT_TILES, 0.5)

    TweenService:Create(image, TweenInfo.new(SpeedController.Scale(GUN_KICK_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Position = UDim2.fromScale(0.5, 0.5),
    }):Play()
end

function ShotgunController.AttachGun(rig)
    gunPivot, gunImage = NewGun(rig, gunSprite)
    gunImage.Visible = not isGunHidden
    AimGun(aimAngle)
end

-- The frame centered on the King's hand, which turns with the aim; nil before the King is placed
function ShotgunController.GetGunPivot()
    return gunPivot
end

function ShotgunController.SetGunHidden(isHidden)
    isGunHidden = isHidden

    if gunImage then
        gunImage.Visible = not isHidden
    end
end

-- Enemy Kings hold their shotgun pointed at the player's king until they fire
-- shotgunName picks the sprite (a duel rival's own shotgun); campaign Kings use ENEMY_KING
function ShotgunController.AttachEnemyGun(rig, column, row, shotgunName)
    local sprite = SpriteConfig.Guns[shotgunName] or SpriteConfig.Guns[ShotgunConfig.ENEMY_KING]
    local pivot, image = NewGun(rig, sprite)
    enemyGuns[rig] = {Pivot = pivot, Image = image, Sprite = sprite}

    local angle = math.pi
    local kingColumn, kingRow = getKingPosition()

    if kingColumn then
        angle = math.atan2(kingRow - row, kingColumn - column)
    end

    PoseGun(pivot, image, sprite, angle)
end

local function KickGun()
    if not gunImage then return end

    KickImage(gunImage)
end

local function NewTracer()
    local tracer = Instance.new("Frame")
    tracer.Name = "Tracer"
    tracer.BorderSizePixel = 0
    tracer.AnchorPoint = Vector2.new(0.5, 0.5)
    tracer.BackgroundColor3 = TRACER_COLOR
    tracer.ZIndex = 5
    tracer.Interactable = false
    tracer.Visible = false

    return tracer
end

-- Angle from the King to the middle of the pellets, which is where the gun points as it fires
local function GetShotAngle(originX, originY, pellets)
    local sumX, sumY = 0, 0

    for _, target in ipairs(pellets) do
        sumX += target.X
        sumY += target.Y
    end

    return math.atan2(sumY / #pellets - originY, sumX / #pellets - originX)
end

-- Points an enemy King's gun at the pellets and kicks it back; returns the barrel tip
local function FireEnemyGun(rig, originX, originY, pellets)
    local gun = enemyGuns[rig]
    if not gun then return nil end

    local angle = GetShotAngle(originX, originY, pellets)
    PoseGun(gun.Pivot, gun.Image, gun.Sprite, angle)
    KickImage(gun.Image)

    return GetMuzzlePosition(gun.Sprite, originX, originY, angle)
end

-- originColumn and originRow fire from another tile (enemy Kings, whose rig is shooterRig); otherwise the shot comes from the player's king
function ShotgunController.PlayShot(pellets, hitTiles, onTileReached, originColumn, originRow, shooterRig)
    local column, row = originColumn, originRow
    local isOwnShot = not column

    if isOwnShot then
        column, row = getKingPosition()
        if not column then return end
    end

    local originX, originY = ShotgunRules.GetKingOrigin(column, row)
    local muzzleX, muzzleY = nil, nil

    if #pellets > 0 then
        if isOwnShot then
            -- The gun swings onto the shot as it fires, so the blast leaves its barrel
            local angle = GetShotAngle(originX, originY, pellets)
            if gunImage then
                AimGun(angle)
                muzzleX, muzzleY = GetMuzzlePosition(gunSprite, originX, originY, angle)
            end
        elseif shooterRig then
            muzzleX, muzzleY = FireEnemyGun(shooterRig, originX, originY, pellets)
        end
    end
    if isOwnShot then
        KickGun()
    end

    -- Shooters without a held gun (sniper Bishops) fire from a little in front of themselves
    local startOffset = muzzleX and 0 or MUZZLE_OFFSET
    local startX, startY = muzzleX or originX, muzzleY or originY
    local tracers = {}

    for _, target in ipairs(pellets) do
        local deltaX = target.X - startX
        local deltaY = target.Y - startY
        local length = math.sqrt(deltaX * deltaX + deltaY * deltaY)

        if length > startOffset then
            local tracer = NewTracer()
            tracer.Rotation = -math.deg(math.atan2(deltaY, deltaX))
            tracer.Parent = board

            table.insert(tracers, {
                Frame = tracer,
                DirectionX = deltaX / length,
                DirectionY = deltaY / length,
                Length = length,
            })
        end
    end

    -- Every pellet leaves the muzzle on the same frame
    local startTime = time()
    local connection = nil

    connection = RunService.RenderStepped:Connect(function()
        local travelled = startOffset + (time() - startTime) * PELLET_SPEED * SpeedController.Speed
        local isFlying = false

        for _, tracer in pairs(tracers) do
            local head = math.min(travelled, tracer.Length)
            local tail = math.clamp(travelled - TRACER_LENGTH, startOffset, tracer.Length)

            if tail >= tracer.Length then
                tracer.Frame.Visible = false
            else
                isFlying = true

                local middle = (head + tail) / 2
                tracer.Frame.Position = ToBoardUDim(startX + tracer.DirectionX * middle, startY + tracer.DirectionY * middle)
                tracer.Frame.Size = UDim2.fromScale((head - tail) / BoardConfig.SIZE, TRACER_THICKNESS / BoardConfig.SIZE)
                tracer.Frame.Visible = true
            end
        end

        if isFlying then return end

        connection:Disconnect()

        for _, tracer in pairs(tracers) do
            tracer.Frame:Destroy()
        end
    end)

    -- Each tile flashes as the shot reaches it
    for _, target in pairs(hitTiles) do
        local distance = math.sqrt((target.Column - 0.5 - startX) ^ 2 + (target.Row - 0.5 - startY) ^ 2)

        task.delay(math.max(distance - startOffset, 0) / (PELLET_SPEED * SpeedController.Speed), function()
            FlashTile(target.Column, target.Row)

            if onTileReached then
                onTileReached(target.Column, target.Row)
            end
        end)
    end
end

local init = false
function ShotgunController.Init(boardFrame, kingPositionGetter, blockingTileCheck)
    if init then return end
    init = true

    board = boardFrame
    getKingPosition = kingPositionGetter
    isBlockingTile = blockingTileCheck

    RunService.RenderStepped:Connect(function()
        if active then
            DrawArc()
        end
    end)

    -- Board tiles sink mouse input, so processed isn't checked here
    UserInputService.InputBegan:Connect(function(input)
        if not active then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton2 then return end

        ShotgunController.ToggleMode()
    end)

    UserInputService.TouchStarted:Connect(BeginTouchAim)

    UserInputService.TouchMoved:Connect(function(input)
        if input ~= touchInput then return end

        MoveTouchAim(input.Position)
    end)

    UserInputService.TouchEnded:Connect(function(input)
        if input ~= touchInput then return end

        ReleaseTouchAim(input)
    end)

    -- Touchscreen laptops: moving the mouse hands the aim back to it
    UserInputService.InputChanged:Connect(function(input)
        if touchInput or not UserInputService.MouseEnabled then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement then return end

        touchAimX, touchAimY = nil, nil
    end)
end

return ShotgunController
