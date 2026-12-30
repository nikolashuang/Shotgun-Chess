local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local SpeedController = require(script.Parent.SpeedController)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)
local GunRigClass = require(script.Parent.Parent.UI.GunRigClass)
local GunEffects = require(script.Parent.Parent.UI.GunEffects)
local GunSkins = require(ReplicatedStorage.Shared.Skins.GunSkins)
local RoninEffectsConfig = require(ReplicatedStorage.Shared.Sprites.RoninEffectsConfig)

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

-- Seconds between shells when another King reloads
local ENEMY_SHELL_INTERVAL = 0.3

local board = nil
local gun = nil
-- Enemy King rig -> GunRigClass; the gun is destroyed along with the rig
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
-- The equipped shotgun's sprite; gunSprite is the Gunslinger's sidearm while one is out
local shotgunSprite = SpriteConfig.Guns.Pump
-- Gunslinger: the held revolver's or Winchester's sprite, nil while the shotgun is out; Ronin: the katana's
local sidearmSprite = nil
-- Ronins in the middle of a cut: gun rig key (or "Own") -> a token for the latest one, which keeps the katana out
local bladeHolds = {}
-- The skin the player's shotgun is drawn in (SkinConfig.Skins.Shotgun)
local gunSkin = nil
-- What the HUD shows loaded, for skins with an ammo dial
local shownAmmo, shownMaxAmmo = 1, 1
-- Hidden while something else is held in the King's hand (the Honored One's Repulsion orb)
local isGunHidden = false
local aimAngle = 0
local mode = "Normal"
-- Set while aiming a straight-line ability instead of the shotgun
local lineRange = nil
-- Set while aiming an ability with its own shape: takes the King's tile and the aim, returns its tiles and the angle to face
local tileAim = nil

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
    Revolver = Vector2.new(28, 5.5),
    Winchester = Vector2.new(42, 5),
}
local spriteMuzzles = {}
local spriteNames = {}
for name, sprite in pairs(SpriteConfig.Guns) do
    spriteMuzzles[sprite] = MUZZLES[name]
    spriteNames[sprite] = name
end

-- Board position of a held gun's barrel tip, for a King on originX, originY aiming at angle
local function GetMuzzlePosition(sprite, originX, originY, angle)
    local muzzle = spriteMuzzles[sprite]
    if not muzzle then return nil end

    local flipped = math.cos(angle) < 0
    local rect = SpriteConfig.Rects[flipped and sprite.FlippedRect or sprite.Rect]
    local grip = sprite.Grip
    local hold = GunRigClass.GetHold(sprite)
    local pixel = PIXEL * GunRigClass.GetScale(sprite)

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

local function AimGun(angle)
    if not gun then return end

    aimAngle = angle
    gun:Pose(gunSprite, angle)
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
    if lineRange or tileAim or mode == "Alt" then
        local hitTiles = nil
        local faceAngle = nil

        -- Set by aims whose damage is previewed too (the Ronin's abilities)
        local aimType = nil

        if tileAim then
            hitTiles, faceAngle, aimType = tileAim(column, row, targetX, targetY)
        elseif lineRange then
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
        end, aimType or not lineRange and not tileAim and not aimWeapon and "Knife" or nil)

        if faceAngle then
            AimGun(faceAngle)
        elseif hitTiles[1] then
            AimGun(math.atan2(hitTiles[1].Row - 0.5 - originY, hitTiles[1].Column - 0.5 - originX))
        end

        HideDots(1)
        return
    end

    local pointBlankColumn, pointBlankRow = ShotgunRules.GetPointBlankTarget(column, row, targetX, targetY, isBlockingTile)

    if pointBlankColumn and not ShotgunRules.KeepsCone(weapon) then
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

function ShotgunController.SetGunSkin(skinName)
    gunSkin = skinName

    if gun then
        gun:SetSkin(skinName)
    end
end

-- A gun's sprite by name; the Ronin's katana has a sheet of its own
local function GetSidearmSprite(spriteName)
    if spriteName == "Katana" then return RoninEffectsConfig.Katana end

    return spriteName and SpriteConfig.Guns[spriteName] or nil
end

function ShotgunController.UpdateGunSprite()
    local newSprite = bladeHolds.Own and RoninEffectsConfig.Katana or sidearmSprite or shotgunSprite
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

-- Gunslinger: spriteName is the held sidearm's gun sprite (Quickdraw's revolver, High Noon's Winchester), nil for the shotgun;
-- "Katana" for the Ronin's
function ShotgunController.SetSidearm(spriteName)
    sidearmSprite = GetSidearmSprite(spriteName)
    ShotgunController.UpdateGunSprite()
end

-- Right click switches to the shotgun's alt mode, if it has one
function ShotgunController.ToggleMode()
    if not weapon or not weapon.AltMode then return end
    -- Ability aims have no alt mode
    if lineRange or tileAim or aimWeapon then return end

    SetMode(mode == "Normal" and "Alt" or "Normal")
end

function ShotgunController.SetLineAim(range)
    if lineRange == range then return end

    lineRange = range
    ClearPreviewTiles()
end

-- getTiles must be the same function from call to call while the aim doesn't change
function ShotgunController.SetTileAim(getTiles)
    if tileAim == getTiles then return end

    tileAim = getTiles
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

function ShotgunController.AttachGun(rig)
    gun = GunRigClass.new(rig, gunSprite, gunSkin)
    gun:SetAmmo(shownAmmo, shownMaxAmmo)
    gun:SetVisible(not isGunHidden)
    AimGun(aimAngle)
end

-- The frame centered on the King's hand, which turns with the aim; nil before the King is placed
function ShotgunController.GetGunPivot()
    return gun and gun.Pivot
end

function ShotgunController.SetGunHidden(isHidden)
    isGunHidden = isHidden

    if gun then
        gun:SetVisible(not isHidden)
    end
end

-- Enemy Kings hold their shotgun pointed at the player's king until they fire
-- shotgunName picks the sprite (a duel rival's own shotgun) and skinName its skin; campaign Kings use ENEMY_KING, unskinned
function ShotgunController.AttachEnemyGun(rig, column, row, shotgunName, skinName)
    local sprite = SpriteConfig.Guns[shotgunName] or SpriteConfig.Guns[ShotgunConfig.ENEMY_KING]
    local enemyGun = GunRigClass.new(rig, sprite, skinName)
    enemyGun.ShotgunSprite = sprite
    enemyGuns[rig] = enemyGun

    local angle = math.pi
    local kingColumn, kingRow = getKingPosition()

    if kingColumn then
        angle = math.atan2(kingRow - row, kingColumn - column)
    end

    enemyGun:Pose(sprite, angle)
end

-- Puts what another King should be holding in his hands
local function PoseEnemyGun(rig)
    local enemyGun = enemyGuns[rig]
    if not enemyGun then return end

    local heldSprite = bladeHolds[rig] and RoninEffectsConfig.Katana or enemyGun.SidearmSprite or enemyGun.ShotgunSprite
    enemyGun:Pose(heldSprite, enemyGun.Angle or math.pi)
end

-- Another Gunslinger's revolver or Winchester, or a Ronin's katana, in his hands (spriteName), nil for his shotgun
function ShotgunController.SetEnemySidearm(rig, spriteName)
    local enemyGun = enemyGuns[rig]
    if not enemyGun then return end

    enemyGun.SidearmSprite = GetSidearmSprite(spriteName)
    PoseEnemyGun(rig)
end

-- Keeps a Ronin's katana out for a cut, however soon his Special is deselected, then calls onDone; rig is another King's
-- (nil for the player's own)
function ShotgunController.HoldBlade(seconds, rig, onDone)
    local key = rig or "Own"
    local token = {}
    bladeHolds[key] = token

    local function Redraw()
        if rig then
            PoseEnemyGun(rig)
        else
            ShotgunController.UpdateGunSprite()
        end
    end

    Redraw()

    task.delay(seconds, function()
        if bladeHolds[key] ~= token then return end

        bladeHolds[key] = nil
        Redraw()
        onDone()
    end)
end

function ShotgunController.IsBladeOut(rig)
    if not rig then return gunSprite == RoninEffectsConfig.Katana end

    return enemyGuns[rig] ~= nil and enemyGuns[rig].Sprite == RoninEffectsConfig.Katana
end

-- A Ronin's katana cutting toward an angle; motion is "Swing" or "Thrust", and rig another King's (nil for the player's own)
function ShotgunController.PlayBlade(motion, angle, rig)
    local blade = gun

    if rig then
        blade = enemyGuns[rig]
    end
    if not blade or not blade.Sprite.IsBlade then return end

    if rig then
        blade:Pose(blade.Sprite, angle)
    else
        AimGun(angle)
    end

    blade[motion](blade)
end

-- The player's own reload, paced by the reload's pumps: BeginReload, LoadShell per shell, then EndReload
function ShotgunController.BeginReload()
    if gun then
        gun:BeginReload()
    end
end

function ShotgunController.LoadShell()
    if gun then
        gun:LoadShell()
    end
end

function ShotgunController.EndReload()
    if gun then
        gun:EndReload()
    end
end

-- The player's own ammo as the HUD counts it, shell by shell through a reload
function ShotgunController.SetAmmo(ammo, maxAmmo)
    shownAmmo, shownMaxAmmo = ammo, maxAmmo

    if gun then
        gun:SetAmmo(ammo, maxAmmo)
    end
end

-- The sound a skin's reload is cranked with; the pump goes quiet for it
function ShotgunController.GetCrankSound()
    local sounds = GunSkins.GetSounds(spriteNames[gunSprite], gunSkin)

    return sounds and sounds.Crank
end

-- Another King's ammo; while he's reloading, his dial climbs with the shells instead of jumping
function ShotgunController.SetEnemyAmmo(rig, ammo, maxAmmo)
    local enemyGun = enemyGuns[rig]
    if not enemyGun then return end

    enemyGun.LoadedAmmo = ammo
    if enemyGun.isReloading then
        enemyGun.MaxAmmo = maxAmmo
        return
    end

    enemyGun:SetAmmo(ammo, maxAmmo)
end

-- Another King (a duel rival or teammate) reloading shells
function ShotgunController.PlayEnemyReload(rig, shells)
    local enemyGun = enemyGuns[rig]
    if not enemyGun then return end

    enemyGun:BeginReload()

    task.spawn(function()
        for _ = 1, shells do
            if not enemyGun.isReloading then return end
            enemyGun:LoadShell()
            enemyGun:SetAmmo(math.min(enemyGun.Ammo + 1, enemyGun.LoadedAmmo or enemyGun.MaxAmmo), enemyGun.MaxAmmo)
            task.wait(SpeedController.Scale(ENEMY_SHELL_INTERVAL))
        end
        enemyGun:EndReload()
        enemyGun:SetAmmo(enemyGun.LoadedAmmo or enemyGun.MaxAmmo, enemyGun.MaxAmmo)
    end)
end

-- How the held gun's skin fires; rig is another King's, nil for the player's own. nil for a plain gun, or no gun at all
local function GetEffects(rig)
    if rig then
        local otherGun = enemyGuns[rig]
        return otherGun and GunSkins.GetEffects(spriteNames[otherGun.Sprite], otherGun.SkinName)
    end
    if isGunHidden then return nil end

    return GunSkins.GetEffects(spriteNames[gunSprite], gunSkin)
end

-- The skin's own firing sound, for SoundController.PlayShot
function ShotgunController.GetFireSound(rig)
    local effects = GetEffects(rig)

    return effects and effects.FireSound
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

-- Points an enemy King's gun at the pellets and fires it; returns the barrel tip
local function FireEnemyGun(rig, originX, originY, pellets, isSwing)
    local enemyGun = enemyGuns[rig]
    if not enemyGun then return nil end

    local angle = GetShotAngle(originX, originY, pellets)
    enemyGun:Pose(enemyGun.Sprite, angle)
    enemyGun:Fire(not isSwing)

    return GetMuzzlePosition(enemyGun.Sprite, originX, originY, angle)
end

-- originColumn and originRow fire from another tile (enemy Kings, whose rig is shooterRig); otherwise the shot comes from the player's king
-- isSwing is the Knife Shotty's slash, which doesn't rack the slide
function ShotgunController.PlayShot(pellets, hitTiles, onTileReached, originColumn, originRow, shooterRig, isSwing)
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
            if gun then
                AimGun(angle)
                muzzleX, muzzleY = GetMuzzlePosition(gunSprite, originX, originY, angle)
            end
        elseif shooterRig then
            muzzleX, muzzleY = FireEnemyGun(shooterRig, originX, originY, pellets, isSwing)
        end
    end
    if isOwnShot and gun then
        gun:Fire(not isSwing)
    end

    local effects = muzzleX and not isSwing and GetEffects(shooterRig) or nil
    if effects then
        GunEffects.PlayMuzzle(effects, muzzleX, muzzleY, GetShotAngle(originX, originY, pellets))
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

            if effects then
                GunEffects.TintTracer(effects, tracer)

                task.delay(math.max(length - startOffset, 0) / (PELLET_SPEED * SpeedController.Speed), function()
                    -- The match may have ended, taking the tracer with it
                    if not tracer.Parent then return end
                    GunEffects.PlayImpact(effects, target.X, target.Y, math.atan2(deltaY, deltaX))
                end)
            end

            table.insert(tracers, {
                Frame = tracer,
                DirectionX = deltaX / length,
                DirectionY = deltaY / length,
                Length = length,
                Projectile = effects and GunEffects.NewProjectile(effects, board) or nil,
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
                if tracer.Projectile then
                    tracer.Projectile.Visible = false
                end
            else
                isFlying = true

                local middle = (head + tail) / 2
                tracer.Frame.Position = ToBoardUDim(startX + tracer.DirectionX * middle, startY + tracer.DirectionY * middle)
                tracer.Frame.Size = UDim2.fromScale((head - tail) / BoardConfig.SIZE, TRACER_THICKNESS / BoardConfig.SIZE)
                tracer.Frame.Visible = true

                if tracer.Projectile then
                    tracer.Projectile.Position = ToBoardUDim(startX + tracer.DirectionX * head, startY + tracer.DirectionY * head)
                    tracer.Projectile.Rotation = (time() - startTime) * effects.Projectile.Spin
                    tracer.Projectile.Visible = true
                end
            end
        end

        if isFlying then return end

        connection:Disconnect()

        for _, tracer in pairs(tracers) do
            tracer.Frame:Destroy()
            if tracer.Projectile then
                tracer.Projectile:Destroy()
            end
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
    GunEffects.Init(boardFrame)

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
