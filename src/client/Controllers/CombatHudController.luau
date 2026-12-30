local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local RoninRules = require(ReplicatedStorage.Shared.Combat.RoninRules)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local GunSkins = require(ReplicatedStorage.Shared.Skins.GunSkins)
local GunPreview = require(script.Parent.Parent.UI.GunPreview)
local AmmoDial = require(script.Parent.Parent.UI.AmmoDial)
local AtlasImage = require(script.Parent.Parent.UI.AtlasImage)
local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)
local RevolverCylinder = require(script.Parent.Parent.UI.RevolverCylinder)
local UltimateGlow = require(script.Parent.Parent.UI.UltimateGlow)
local ShotgunController = require(script.Parent.ShotgunController)
local SummonPanelController = require(script.Parent.SummonPanelController)
local PieceController = require(script.Parent.PieceController)
local DisgracedEffectsController = require(script.Parent.DisgracedEffectsController)
local DisgracedEffectsConfig = require(ReplicatedStorage.Shared.Sprites.DisgracedEffectsConfig)
local HonoredSingularityConfig = require(ReplicatedStorage.Shared.Sprites.HonoredSingularityConfig)
local RoninEffectsConfig = require(ReplicatedStorage.Shared.Sprites.RoninEffectsConfig)
local SoundController = require(script.Parent.SoundController)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local RoninConfig = ClassConfig.Classes.Ronin

local ALT_MODE_NAMES = {
    Knife = "Knife Swing",
}

local DIVIDER_COLOR = Color3.fromHex("271F29")
-- Seconds into each pump sound where it slams, when the shell drops into its slot
local SHELL_LOAD_DELAY = 0.18
local SHELL_POP_TIME = 0.2
local SHELL_POP_START_SCALE = 0.4
-- A shot fired mid-reload holds the reload this long before it finishes loading
local SHOT_PAUSE = 0.55
-- Up to this many shells keep the HUD's own full-size row
local FULL_SIZE_SLUGS = 5
-- Past that, shells shrink to fit up to this many per row, wrapping onto new rows under the first
local SLUGS_PER_ROW = 7
-- Gap between slug rows, as a fraction of the slug frame's height
local SLUG_ROW_GAP = 0.08
-- Rows may spill past the slug frame into the space around the ammo bar, so they shrink less:
-- each extra row adds this much of the frame's height, up to SLUG_MAX_HEIGHT (3 rows)
local SLUG_EXTRA_ROW_HEIGHT = 0.3
local SLUG_MAX_HEIGHT = 1.6
-- Energy the planned action is about to spend
local ENERGY_PREVIEW_COLOR = Color3.fromHex("C8644F")
-- It blinks between red and the empty bar's color, so the energy looks like it's draining
local ENERGY_PREVIEW_BLINK_COLOR = Color3.fromHex("332A35")
-- Seconds per fade
local ENERGY_PREVIEW_BLINK_TIME = 0.25
-- In pixels
local DIVIDER_WIDTH = 2

-- Pieces that join the player's side and get their own health card, with the name shown above it
local COMPANIONS = {
    FallenKnight = "Fallen Knight",
}
-- Gap between companion cards, as a fraction of the turn bar's width
local COMPANION_GAP = 0.02
-- Pixels of the companion's idle sprite cropped for its portrait, like the King's head on his card
local PORTRAIT_SIZE = 12
local PORTRAIT_INSET = 10

local fireLabel = nil
local ammoBar = nil
-- The Disgraced One's hand and energy orbs, shown in place of the gun icon and shells; made the first time he plays
local slashHand, orbRow = nil, nil
local orbList, orbGrid = nil, nil
-- Whose hand the HUD shows: "Slash" (Disgraced One), "Singularity" (Honored One) or nil for the gun
local handLook = nil
-- The Honored One's open hand with Singularity swirling over it; his ammo is the same cursed energy as the Disgraced
-- One's, whose hand is NewHud's default
local HAND_LOOKS = {
    Singularity = {Config = HonoredSingularityConfig, Hand = "SingularityHand", OrbConfig = DisgracedEffectsConfig, Orb = "EnergyOrb", Sound = "Channel"},
}
local orbs = {}
-- Set by the Channel just made, until the turn state that refills the orbs
local isChanneling = false
local gunIcon = nil
local slugFrame = nil
-- The HUD's single-row layout, swapped for slugGrid when the slugs need more than one row
local slugList = nil
local slugGrid = nil
-- The slug frame's size in the HUD; it stretches to the ammo bar's edge while the slugs are in rows
local slugFrameSize = nil
local slugs = {}
local ammo = 0
-- While a reload plays out, the shells loaded so far
local reload = nil
local chargeFill = nil
local chargeText = nil
local ultimateGlow = nil
-- The same glow on the Special, while the Ronin's Tempered Wind is ready
local specialGlow = nil
local ultimateCostLabel = nil
-- The Ultimate's cost text while a loaded Winchester shows Equip instead, put back once it's emptied
local ultimateCostText = nil
local energyFill = nil
local energyBar = nil
local energyCount = nil
local energyPreview = nil
local energyPreviewBlink = nil
local energy, maxEnergy = 0, 1
local previewCost = 0
local dividerCount = 0
local shotgunName = nil
local className = nil
-- Gunslinger: the revolver's (Quickdraw) or Winchester's (High Noon) config while its ability is selected, else nil.
-- The revolver's bullets show in its cylinder in place of the shells (a Reload pops them back in), the Winchester's as rifle rounds
local drawnSidearm = nil
local revolverCylinder = nil
-- Takes the shells' place for skins with a dial of their own (Clockwork)
local ammoDial = nil
local isLoadingCylinder = false
-- The gun the HUD icon shows (SpriteConfig.Guns name), and the last turn state, for redrawing when Quickdraw comes out
local iconGun = nil
local iconSkin = nil
local lastState = nil
-- Draws the gun's tooltip again while it's hovered, so its damage follows upgrades; nil when it isn't
local hoveredTooltip = nil
-- What each slot of the ammo row shows: shotgun shells, or rifle rounds while High Noon's Winchester is out
local SHELL_RECTS = {Full = "ShellFull", Empty = "ShellEmpty"}
local RIFLE_ROUND_RECTS = {Full = "RifleRoundFull", Empty = "RifleRoundEmpty"}
local slugRects = SHELL_RECTS
-- The rifle rounds are long, so their row stands taller than the shells' (share of the ammo bar's height)
local RIFLE_ROUND_HEIGHT = 1.15
local kingCard = nil
local kingMaxHealth = 1
local companionTemplate = nil
-- Duels only: the rival King's health on the right of the turn bar
local rivalCard = nil
-- Companion piece id -> its health card (and the health it last showed), in the order they joined
local companionCards = {}
local companionOrder = {}

local CombatHudController = {}

local function UpdateFireLabel(mode)
    local weapon = ShotgunRules.GetWeapon(shotgunName, className)
    if not weapon then return end

    if weapon.IsSlash or weapon.IsSingularity then
        fireLabel.Text = weapon.DisplayName
    elseif mode == "Alt" and weapon.AltMode then
        fireLabel.Text = ALT_MODE_NAMES[weapon.AltMode]
    else
        fireLabel.Text = "Shoot"
    end
end

-- The whole shot's damage at that range as it is right now, worked out like MatchClass:Fire: upgrades and buffs add to
-- each blast, then Siege's dolls and the Hunter's Souvenir scale it
local function GetShotDamage(weapon, distance)
    local shotDamage = ShotgunRules.GetHitDamage(weapon, "Shot", distance)
    if not lastState then return shotDamage end

    local bonus = (lastState.DamageBonus or 0) + (lastState.NextShotBonus or 0)

    shotDamage += bonus * weapon.Blasts
    -- Unyielding
    shotDamage = ShotgunRules.BoostDamage(shotDamage, lastState.KingDamageScale)
    -- Wanderer's Path
    if className == "Ronin" and lastState.Ability then
        shotDamage = RoninRules.ScaleDamage(shotDamage, lastState.Ability.IsWandering)
    end

    return ShotgunRules.ScaleDamage(shotDamage, lastState.ShotScale)
end

-- Hovering the gun icon explains what the equipped shotgun does, with its damage, range and ammo as they are now
local function ShowGunTooltip()
    local shown = drawnSidearm
    if shown == RoninConfig.Katana then
        ArtifactTooltip.ShowText(shown.DisplayName, "Drawn for Tempered Wind and Steel Thrust.", gunIcon)
        return
    end

    if shown then
        local sidearmDamage = ShotgunRules.ScaleDamage(ShotgunRules.BoostDamage(shown.Damage + (lastState.DamageBonus or 0), lastState.KingDamageScale), lastState.AbilityScale)
        local body = string.format("Fires down one of 8 directions, through every enemy (-2 damage for each one passed).\n\nAmmo %d   Range %d   Damage %g", shown.Bullets, shown.Range, sidearmDamage)
        ArtifactTooltip.ShowText(shown.DisplayName, body, gunIcon)
        return
    end

    local weapon = ShotgunRules.GetWeapon(shotgunName, nil, lastState and lastState.ShotgunTuning)
    if not weapon then return end

    local damage = string.format("%g-%g", GetShotDamage(weapon, ShotgunConfig.MIN_RANGE), GetShotDamage(weapon, weapon.MaxRange))
    if weapon.Blasts > 1 then
        damage ..= " per shot"
    end

    local body = string.format("%s\n\nAmmo %d   Range %d   Damage %s", weapon.Description, lastState and lastState.MaxAmmo or weapon.MaxAmmo, weapon.MaxRange, damage)
    ArtifactTooltip.ShowText(weapon.DisplayName, body, gunIcon)
end

local function ShowSlashTooltip()
    local weapon = ShotgunRules.GetWeapon(shotgunName, className)
    local effect = weapon.IsSingularity and "Pulls the enemies in its spread 1 tile closer. A kill leaves an orb; Repulsion through it sets off Oblivion." or "Cuts through everything in its spread."
    local body = string.format("%s Each one spends 1 of your %d energy; Channel to bring it all back.\n\nEnergy %d   Range %d   Damage %g", effect, weapon.MaxAmmo, weapon.MaxAmmo, weapon.MaxRange, GetShotDamage(weapon, ShotgunConfig.MIN_RANGE))
    ArtifactTooltip.ShowText(weapon.DisplayName, body, slashHand)
end

-- Up to FULL_SIZE_SLUGS slugs (or orbs) keep the HUD's own row; past that they shrink into rows of SLUGS_PER_ROW
-- that use the ammo bar's width up to its right edge
-- size overrides the row's usual size while it fits on one row (the taller rifle rounds)
local function LayoutAmmo(frame, list, grid, items, size)
    if #items <= FULL_SIZE_SLUGS then
        grid.Parent = nil
        list.Parent = frame
        frame.Size = size or slugFrameSize
        return
    end

    list.Parent = nil
    grid.Parent = frame

    local rows = math.ceil(#items / SLUGS_PER_ROW)
    local barWidth = ammoBar.AbsoluteSize.X
    if barWidth == 0 then return end

    local width = ammoBar.AbsolutePosition.X + barWidth - frame.AbsolutePosition.X
    frame.Size = UDim2.new(width / barWidth, 0, slugFrameSize.Y.Scale, slugFrameSize.Y.Offset)

    local frameSize = frame.AbsoluteSize
    -- Same gap between shells as the HUD's own row
    local columnGap = slugList.Padding.Scale * barWidth * slugFrameSize.X.Scale + slugList.Padding.Offset
    local rowGap = frameSize.Y * SLUG_ROW_GAP
    local aspect = items[1].UIAspectRatioConstraint.AspectRatio

    local totalHeight = frameSize.Y * math.min(1 + SLUG_EXTRA_ROW_HEIGHT * (rows - 1), SLUG_MAX_HEIGHT)
    local fitHeight = (totalHeight - rowGap * (rows - 1)) / rows
    local fitWidth = (width - columnGap * (SLUGS_PER_ROW - 1)) / SLUGS_PER_ROW
    local cellHeight = math.min(fitHeight, fitWidth / aspect)

    grid.CellSize = UDim2.fromOffset(cellHeight * aspect, cellHeight)
    grid.CellPadding = UDim2.fromOffset(columnGap, rowGap)
end

local function LayoutSlugs()
    LayoutAmmo(slugFrame, slugList, slugGrid, slugs, slugRects == RIFLE_ROUND_RECTS and UDim2.new(slugFrameSize.X.Scale, 0, RIFLE_ROUND_HEIGHT, 0) or nil)
end

local function LayoutOrbs()
    if orbRow and orbRow.Visible then
        LayoutAmmo(orbRow, orbList, orbGrid, orbs)
    end
end

-- The dev classes' hand and energy take the gun icon's and shells' place; a different class's look is built afresh
local function ShowSlashHud(weapon)
    local look = weapon.IsSlash and "Slash" or weapon.IsSingularity and "Singularity" or nil
    local isSlash = look ~= nil

    if slashHand and handLook ~= look then
        ArtifactTooltip.Hide(slashHand)
        slashHand:Destroy()
        orbRow:Destroy()
        slashHand, orbRow = nil, nil
        hoveredTooltip = nil
    end
    handLook = look

    if isSlash and not slashHand then
        slashHand, orbRow = DisgracedEffectsController.NewHud(ammoBar, HAND_LOOKS[look])
        orbList = orbRow.UIListLayout
        orbGrid = slugGrid:Clone()
        -- The row only knows its place once the hand beside it is laid out
        orbRow:GetPropertyChangedSignal("AbsolutePosition"):Connect(LayoutOrbs)
        slashHand.MouseEnter:Connect(function()
            hoveredTooltip = ShowSlashTooltip
            ShowSlashTooltip()
        end)
        slashHand.MouseLeave:Connect(function()
            hoveredTooltip = nil
            ArtifactTooltip.Hide(slashHand)
        end)
    end

    gunIcon.Visible = not isSlash
    slugFrame.Visible = not isSlash

    if slashHand then
        slashHand.Visible = isSlash
        orbRow.Visible = isSlash
    end
end

local function DrawSlugs()
    local loaded = reload and reload.Loaded or ammo

    for i, slug in ipairs(slugs) do
        AtlasImage.SetRect(slug, i <= loaded and slugRects.Full or slugRects.Empty)
    end

    -- Skins with an ammo dial, in the King's hands and on the icon; the Winchester's rounds aren't the shotgun's
    if slugRects == SHELL_RECTS then
        ShotgunController.SetAmmo(loaded, #slugs)
        GunPreview.SetAmmo(gunIcon, loaded, #slugs)
        ammoDial:SetAmmo(loaded, #slugs)
    end
end

local function PopSlug(slug)
    local scale = slug:FindFirstChildOfClass("UIScale")
    if not scale then
        scale = Instance.new("UIScale")
        scale.Parent = slug
    end

    scale.Scale = SHELL_POP_START_SCALE
    TweenService:Create(scale, TweenInfo.new(SHELL_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
end

local function FinishReloadIfDone()
    if reload.Loaded >= reload.Target and reload.Pending == 0 then
        reload = nil
        ShotgunController.EndReload()
    end
end

-- Sent before the new turn state; shells load into the HUD one per pump instead of appearing all at once
local function OnReloaded()
    -- Channel has no shells to pump; the orbs light up with the new turn state
    if slashHand and slashHand.Visible then
        isChanneling = true
        return
    end

    -- The revolver's bullets drop into the spinning cylinder with the new turn state: the cock, then the spin
    if revolverCylinder:IsVisible() then
        isLoadingCylinder = true
        SoundController.Play("RevolverCock")
        task.delay(RevolverCylinder.RELOAD_DELAY, SoundController.Play, "RevolverSpin")
        return
    end

    local thisReload = {Loaded = ammo, Target = #slugs, Pending = 0}
    reload = thisReload
    ShotgunController.BeginReload()

    thisReload.Pumps = SoundController.PlayReload(#slugs - ammo, function()
        thisReload.Pending += 1
        if reload == thisReload then
            ShotgunController.LoadShell()
        end

        -- The shell drops in on the pump's slam; time spent paused doesn't count
        local waited = 0
        while waited < SHELL_LOAD_DELAY do
            local delta = task.wait()
            if not thisReload.Pumps.IsPaused() then
                waited += delta
            end
        end

        thisReload.Pending -= 1
        if reload ~= thisReload then return end

        if thisReload.Loaded < thisReload.Target then
            thisReload.Loaded += 1
            if slugs[thisReload.Loaded] then
                PopSlug(slugs[thisReload.Loaded])
            end
        end

        FinishReloadIfDone()
        DrawSlugs()
    end, ShotgunController.GetCrankSound() ~= nil)
end

-- Shooting mid-reload spends shells already loaded, pauses for the shot, then loads the rest
local function OnShotDuringReload()
    local spent = reload.Target - ammo
    reload.Target = ammo
    reload.Loaded = math.max(reload.Loaded - spent, 0)
    reload.Pumps.Remaining = math.max(reload.Target - reload.Loaded - reload.Pending, 0)
    reload.Pumps.Pause(SHOT_PAUSE)

    FinishReloadIfDone()
end

-- One slug per shell in the magazine, spent shells show as empty slots
local function UpdateAmmo(newAmmo, maxAmmo)
    ammo = newAmmo

    while #slugs < maxAmmo do
        local slug = AtlasImage.New("Slug", "ShellFull")
        slug.UIAspectRatioConstraint.DominantAxis = Enum.DominantAxis.Height
        slug.LayoutOrder = #slugs + 1
        slug.Parent = slugFrame
        table.insert(slugs, slug)
    end

    while #slugs > maxAmmo do
        table.remove(slugs):Destroy()
    end
    LayoutSlugs()

    -- The Winchester's rounds aren't the shotgun's shells, so they can't cut a reload short
    if reload and ammo < reload.Target and slugRects == SHELL_RECTS then
        OnShotDuringReload()
    end
    DrawSlugs()
end

-- Divider lines split a bar into one segment per point
local function DrawDividers(bar, fill, count, width)
    for _, child in pairs(bar:GetChildren()) do
        if child.Name == "Divider" then
            child:Destroy()
        end
    end

    for i = 1, count - 1 do
        local divider = Instance.new("Frame")
        divider.Name = "Divider"
        divider.BorderSizePixel = 0
        divider.BackgroundColor3 = DIVIDER_COLOR
        divider.AnchorPoint = Vector2.new(0.5, 0)
        divider.Position = UDim2.fromScale(i / count, 0)
        divider.Size = UDim2.new(0, width, 1, 0)
        divider.ZIndex = fill.ZIndex + 1
        divider.Parent = bar
    end
end

-- The last segments of the fill turn white, as many as the planned action costs
local function DrawEnergyPreview()
    local cost = math.min(previewCost, energy)
    local wasVisible = energyPreview.Visible

    energyPreview.Visible = cost > 0

    if cost <= 0 then
        energyPreviewBlink:Cancel()
        return
    end

    -- Restart from solid white whenever it appears
    if not wasVisible then
        energyPreview.BackgroundColor3 = ENERGY_PREVIEW_COLOR
        energyPreviewBlink:Play()
    end

    energyPreview.Position = UDim2.fromScale((energy - cost) / energy, 0)
    energyPreview.Size = UDim2.fromScale(cost / energy, 1)
end

local function UpdateEnergy(newEnergy, newMaxEnergy)
    energy, maxEnergy = newEnergy, newMaxEnergy

    if dividerCount ~= maxEnergy then
        DrawDividers(energyBar, energyFill, maxEnergy, DIVIDER_WIDTH)
        dividerCount = maxEnergy
    end

    energyFill.Size = UDim2.fromScale(energy / maxEnergy, 1)
    energyCount.Text = string.format("%d/%d", energy, maxEnergy)
    SummonPanelController.SetEnergy(energy)
    DrawEnergyPreview()
end

function CombatHudController.SetEnergyPreview(cost)
    previewCost = cost
    DrawEnergyPreview()
end

local function Update(state)
    lastState = state
    shotgunName = state.Shotgun
    local gunslinger = ClassConfig.Classes.Gunslinger
    local hasSidearm = state.Class == "Gunslinger" or state.Class == "Ronin"
    local drawn = hasSidearm and state.Ability and drawnSidearm or nil
    local isKatanaOut = drawn == RoninConfig.Katana

    local newIconGun = drawn and drawn.Sprite or shotgunName
    if newIconGun ~= iconGun or state.GunSkin ~= iconSkin then
        iconGun = newIconGun
        iconSkin = state.GunSkin
        if isKatanaOut then
            GunPreview.Clear(gunIcon)
            AtlasImage.SetRect(gunIcon, nil, {AssetId = RoninEffectsConfig.ASSET_ID, Rect = RoninEffectsConfig.Effects.KatanaSet.Rects[1]})
        else
            GunPreview.Set(gunIcon, iconGun, iconSkin)
        end
    end

    className = state.Class
    ShowSlashHud(ShotgunRules.GetWeapon(shotgunName, className))

    UpdateFireLabel(ShotgunController.GetMode())

    slugRects = drawn == gunslinger.HighNoon and RIFLE_ROUND_RECTS or SHELL_RECTS
    revolverCylinder:SetVisible(drawn == gunslinger.Quickdraw)

    local isShotgunOut = not drawn and slugFrame.Visible
    local skinRig = isShotgunOut and GunSkins.GetRig(shotgunName, state.GunSkin) or nil
    ammoDial:Show(skinRig and skinRig.HudDial and skinRig or nil)
    if ammoDial:IsVisible() then
        slugFrame.Visible = false
    end

    if drawn == gunslinger.HighNoon then
        -- An empty Winchester is loaded on its first shot
        local bullets = state.Ability.RifleBullets
        UpdateAmmo(bullets > 0 and bullets or drawn.Bullets, drawn.Bullets)
    else
        UpdateAmmo(state.Ammo, state.MaxAmmo)
    end

    if drawn == gunslinger.Quickdraw or isKatanaOut then
        slugFrame.Visible = false
    end
    if state.Class == "Gunslinger" and state.Ability then
        revolverCylinder:Set(state.Ability.RevolverBullets, isLoadingCylinder)
    end
    isLoadingCylinder = false

    if slashHand and slashHand.Visible then
        orbs = DisgracedEffectsController.SetHudOrbs(orbRow, state.Ammo, state.MaxAmmo, isChanneling)
        LayoutOrbs()
    end
    isChanneling = false
    UpdateEnergy(state.Energy, state.MaxEnergy)

    chargeFill.Size = UDim2.fromScale(state.UltimateCharge / state.MaxUltimateCharge, 1)
    chargeText.Text = string.format("%d/%d", state.UltimateCharge, state.MaxUltimateCharge)

    -- High Noon (Gunslinger): while the Winchester has bullets it stays lit, and shows whether it's in his hands
    local isRifleLoaded = state.Class == "Gunslinger" and state.Ability ~= nil and state.Ability.RifleBullets > 0
    local isCharged = state.UltimateCharge >= state.MaxUltimateCharge
    ultimateGlow:Set(state.Class ~= nil and (isCharged or isRifleLoaded), not isCharged)
    local isWindReady = state.Class == "Ronin" and state.Ability ~= nil and RoninRules.GetSpecialMode(state.Ability.Thrusts) == "TemperedWind"
    specialGlow:Set(isWindReady, false)
    if isRifleLoaded then
        ultimateCostText = ultimateCostText or ultimateCostLabel.Text
        ultimateCostLabel.Text = drawn == gunslinger.HighNoon and "Equipped" or "Equip"
    elseif ultimateCostText then
        ultimateCostLabel.Text = ultimateCostText
        ultimateCostText = nil
    end

    CombatHudController.SetKingHealth(state.KingHealth, state.KingMaxHealth)

    -- Duels are the matches with clocks
    if rivalCard then
        rivalCard.Frame.Visible = state.Clock ~= nil
    end

    if hoveredTooltip then
        hoveredTooltip()
    end
end

-- Gunslinger: sidearm is Quickdraw's or High Noon's config while that ability is selected (its gun is out), else nil;
-- Ronin: his Katana config
function CombatHudController.SetDrawnSidearm(sidearm)
    if sidearm == drawnSidearm then return end

    drawnSidearm = sidearm
    if lastState then
        Update(lastState)
    end
end

-- A portrait card's health text and bar
function CombatHudController.NewHealthCard(frame)
    local bar = frame:WaitForChild("HealthBar")

    return {
        Frame = frame,
        Text = frame:WaitForChild("HealthText"),
        Bar = bar,
        Fill = bar:WaitForChild("Fill"),
    }
end

function CombatHudController.DrawHealthCard(card, health, maxHealth)
    -- Revolver hits deal half points
    local shown = health % 1 == 0 and string.format("%d", health) or string.format("%.1f", health)

    card.Fill.Size = UDim2.fromScale(math.clamp(health / maxHealth, 0, 1), 1)
    card.Text.Text = string.format("%s/%d", shown, maxHealth)
end

-- The king portrait's health beside the turn bar; maxHealth can be left out after the first call
function CombatHudController.SetKingHealth(health, maxHealth)
    if not kingCard then return end

    kingMaxHealth = maxHealth or kingMaxHealth
    CombatHudController.DrawHealthCard(kingCard, health, kingMaxHealth)
end

--COMPANIONS--

-- Cards line up to the right of the King's card, one per companion
local function PlaceCompanionCards()
    local step = companionTemplate.Size.X.Scale + COMPANION_GAP

    for i, id in ipairs(companionOrder) do
        local frame = companionCards[id].Frame
        frame.Position = UDim2.new(companionTemplate.Position.X.Scale + (i - 1) * step, 0, companionTemplate.Position.Y.Scale, 0)
    end
end

local function AddCompanion(id, pieceType)
    local frame = companionTemplate:Clone()
    frame.Name = "Companion" .. id
    frame.Caption.Text = COMPANIONS[pieceType]

    local portrait = frame.PortraitFrame.Portrait
    portrait.Image = SpriteConfig.ASSET_ID
    portrait.ImageRectOffset = Vector2.new(
        SpriteConfig.Columns[pieceType] + PORTRAIT_INSET,
        SpriteConfig.Pieces[pieceType].Idle + SpriteConfig.HeadRows[pieceType]
    )
    portrait.ImageRectSize = Vector2.new(PORTRAIT_SIZE, PORTRAIT_SIZE)

    frame.Visible = true
    frame.Parent = companionTemplate.Parent

    companionCards[id] = CombatHudController.NewHealthCard(frame)
    table.insert(companionOrder, id)
    PlaceCompanionCards()
end

local function RemoveCompanion(id)
    companionCards[id].Frame:Destroy()
    companionCards[id] = nil
    table.remove(companionOrder, table.find(companionOrder, id))
    PlaceCompanionCards()
end

local function ClearCompanions()
    for _, id in ipairs(table.clone(companionOrder)) do
        RemoveCompanion(id)
    end
end

-- Follows each companion's board health, so every way it can be hurt or healed shows up; a card goes once its piece dies
local function UpdateCompanions()
    for _, id in ipairs(table.clone(companionOrder)) do
        local card = companionCards[id]
        local piece = PieceController.Get(id)

        if not piece then
            RemoveCompanion(id)
            continue
        end

        local health, maxHealth = piece.Rig.Health, piece.Rig.MaxHealth
        if health and maxHealth and card.Shown ~= health then
            card.Shown = health
            CombatHudController.DrawHealthCard(card, health, maxHealth)
        end
    end
end

--RIVAL--

local function GetRivalKing()
    for _, piece in ipairs(PieceController.GetTeamPieces("Black")) do
        if piece.Type == "King" then return piece end
    end

    return nil
end

-- Follows the rival King's board health like the companion cards; a dead King leaves the board, so it drops to 0
local function UpdateRival()
    if not rivalCard or not rivalCard.Frame.Visible then return end

    local piece = GetRivalKing()
    local health = piece and piece.Rig.Health or 0
    local maxHealth = piece and piece.Rig.MaxHealth or rivalCard.MaxHealth

    if not maxHealth or rivalCard.Shown == health then return end

    rivalCard.Shown = health
    rivalCard.MaxHealth = maxHealth
    CombatHudController.DrawHealthCard(rivalCard, health, maxHealth)
end

local init = false
function CombatHudController.Init()
    if init then return end
    init = true

    local hud = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD")
    local root = hud:WaitForChild("Root")
    local actionPanel = root:WaitForChild("ActionPanel")
    local ultimateButton = root:WaitForChild("AbilityPanel"):WaitForChild("UltimateButton")
    ammoBar = root:WaitForChild("AmmoBar")
    local energyPanel = root:WaitForChild("EnergyPanel")

    fireLabel = actionPanel:WaitForChild("FireButton"):WaitForChild("Label")
    gunIcon = ammoBar:WaitForChild("GunIcon")
    gunIcon.MouseEnter:Connect(function()
        hoveredTooltip = ShowGunTooltip
        ShowGunTooltip()
    end)
    gunIcon.MouseLeave:Connect(function()
        hoveredTooltip = nil
        ArtifactTooltip.Hide(gunIcon)
    end)
    slugFrame = ammoBar:WaitForChild("Slugs")
    slugList = slugFrame:WaitForChild("UIListLayout")
    slugFrameSize = slugFrame.Size
    revolverCylinder = RevolverCylinder.new(ammoBar, slugFrame.LayoutOrder)
    ammoDial = AmmoDial.new(ammoBar, slugFrame.LayoutOrder)
    slugGrid = Instance.new("UIGridLayout")
    slugGrid.FillDirection = Enum.FillDirection.Horizontal
    slugGrid.FillDirectionMaxCells = SLUGS_PER_ROW
    slugGrid.HorizontalAlignment = Enum.HorizontalAlignment.Left
    slugGrid.VerticalAlignment = Enum.VerticalAlignment.Center
    slugGrid.SortOrder = Enum.SortOrder.LayoutOrder
    -- Cell sizes are in pixels, so they follow the screen size
    ammoBar:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if #slugs > 0 then
            LayoutSlugs()
        end
        LayoutOrbs()
    end)
    chargeFill = ultimateButton:WaitForChild("ChargeBar"):WaitForChild("ChargeFill")
    chargeText = ultimateButton:WaitForChild("ChargeText")
    ultimateCostLabel = ultimateButton:WaitForChild("CostLabel")
    ultimateGlow = UltimateGlow.new(ultimateButton)
    specialGlow = UltimateGlow.new(ultimateButton.Parent:WaitForChild("SpecialButton"))
    energyBar = energyPanel:WaitForChild("EnergyBar")
    energyFill = energyBar:WaitForChild("Fill")
    energyCount = energyPanel:WaitForChild("EnergyCount")

    -- Inside the fill so it sits on the filled part and under the dividers
    energyPreview = Instance.new("Frame")
    energyPreview.Name = "Preview"
    energyPreview.BorderSizePixel = 0
    energyPreview.BackgroundColor3 = ENERGY_PREVIEW_COLOR
    energyPreview.Visible = false
    energyPreview.Parent = energyFill

    local blinkInfo = TweenInfo.new(ENERGY_PREVIEW_BLINK_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
    energyPreviewBlink = TweenService:Create(energyPreview, blinkInfo, {BackgroundColor3 = ENERGY_PREVIEW_BLINK_COLOR})

    -- The King's health moved into the info card; HUDs that haven't been updated yet (the Duels place) still have it here
    local kingFrame = root:WaitForChild("TurnBar"):FindFirstChild("KingHealth")
    if kingFrame then
        kingCard = CombatHudController.NewHealthCard(kingFrame)
    end

    companionTemplate = root.TurnBar:WaitForChild("CompanionHealth")
    companionTemplate.Visible = false

    -- Missing from HUDs that haven't been updated yet (the Duels place)
    local rivalFrame = root.TurnBar:FindFirstChild("RivalHealth")
    if rivalFrame then
        rivalCard = CombatHudController.NewHealthCard(rivalFrame)
        rivalFrame.Visible = false
        -- Follows the atlas when it's re-uploaded
        rivalFrame.PortraitFrame.Portrait.Image = SpriteConfig.ASSET_ID
    end

    ShotgunController.OnModeChanged = UpdateFireLabel

    BoardRemote.OnClientEvent:Connect(function(action, ...)
        if action == "TurnState" then
            Update(...)
        elseif action == "Reloaded" then
            OnReloaded()
        elseif action == "MatchStarted" then
            if reload then
                reload.Pumps.Remaining = 0
                reload = nil
                ShotgunController.EndReload()
            end
            ClearCompanions()

            if rivalCard then
                rivalCard.Shown = nil
                rivalCard.MaxHealth = nil
            end
        elseif action == "PieceAdded" then
            local id, pieceType, team = ...
            if team == "White" and COMPANIONS[pieceType] then
                AddCompanion(id, pieceType)
            end
        end
    end)

    RunService.Heartbeat:Connect(UpdateCompanions)
    RunService.Heartbeat:Connect(UpdateRival)
end

return CombatHudController
