local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local BoardController = require(script.Parent.BoardController)
local PieceController = require(script.Parent.PieceController)
local CombatHudController = require(script.Parent.CombatHudController)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)
local AnimatedSpriteClass = require(script.Parent.Parent.UI.AnimatedSpriteClass)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local NAMES = {
    FallenKnight = "Fallen Knight",
    FallenPawn = "Fallen Pawn",
    FallenBishop = "Fallen Bishop",
    FallenRook = "Fallen Rook",
    SniperBishop = "Sniper Bishop",
    Altar = "Altar of Carnage",
}

local MOVES = {
    Pawn = "Steps forward, strikes diagonally",
    Knight = "Jumps in an L, over pieces",
    Bishop = "Slides diagonally",
    Rook = "Slides in straight lines",
    Queen = "Slides in any direction",
    King = "Steps 1 tile, fires a shotgun",
    -- Boss Events Kings that carry a scepter instead
    ScepterKing = "Steps 1 tile, swings a scepter",
    ScytheKing = "Steps 1 tile, swings a scythe",
    DaggerKing = "Steps 1 tile, strikes with daggers",
    ClawKing = "Steps 1 tile, slashes with claws",
    RiderKing = "Moves like a King and a Knight",
    FallenKnight = "Moves like a King and a Knight",
    FallenPawn = "Steps forward or 1 tile like a King",
    FallenBishop = "Slides diagonally or steps like a King",
    FallenRook = "Slides straight or steps like a King",
    Necromancer = "Slides like a Rook, raises the fallen",
    Regent = "Jumps like a Knight, rallies allies",
    GuardPawn = "Steps forward, shield blocks hits from the front",
    ArcherBishop = "Slides diagonally, snipes within 4 tiles",
    ScoutPawn = "Steps forward, hides spike traps",
    GraveKnight = "Jumps like a Knight, drags the King in",
    ProwlerRook = "Slides straight, turns invisible",
    SkirmisherPawn = "Steps to any of the 3 tiles ahead, dodges shots",
    SharpshooterKnight = "Jumps like a Knight, fires a revolver",
    DynamiterPawn = "Steps forward, throws dynamite",
    SniperBishop = "Never moves, shoots marked tiles",
    Ghost = "Up to 2 tiles straight, through walls",
    Zombie = "Steps 1 tile every other turn",
    Payload = "Moves every 2 turns",
    HeavyBarrier = "Blocks enemies; shoot through it, walk around it",
    LightBarrier = "Blocks enemies; shoot and walk through it",
    SpikedBarrier = "Blocks enemies; hitting it costs them 2 health",
    DetonateBarrier = "Blocks enemies; blows up in a 3x3 when they break it",
    BallistaBarrier = "Blocks enemies and your shots; fires 6 tiles up the board",
    Altar = "Never moves, cuts every enemy each turn",
}

-- Pixels of the idle sprite cropped for the portrait, the same head crop the health cards use
local PORTRAIT_SIZE = 12
local PORTRAIT_INSET = 10


-- Tab colors: the picked tab is filled, the others sit back
local TAB_COLORS = {
    Picked = {Fill = Color3.fromHex("9C574B"), Text = Color3.fromHex("E9E3D6")},
    Idle = {Fill = Color3.fromHex("271F29"), Text = Color3.fromHex("D49A77")},
}

-- The Ronin's shield bar sits right under the health bar, and the passive's text starts below it
local SHIELD_COLOR = Color3.fromHex("5AA9E6")
local SHIELD_BAR_Y = 0.6
local SHIELD_BAR_HEIGHT = 0.08
local SHIELD_TEXT_Y = 0.57
local SHIELD_TEXT_HEIGHT = 0.14
local SHIELD_MOVES_Y = 0.71

local card = nil
local tabs = {}
local tabRow = nil
local surrenderView = nil
local surrenderButton = nil
local profileView = nil
local profileTitle = nil
local profileMoves = nil
-- The moves line's own size; a King's passive also takes the damage line's space so it stays readable
local movesSize = nil
local profileDamage = nil
local portrait = nil
local portraitCrown = nil
local healthCard = nil
-- Fills up as Wanderer's Path gets its shield back; only on the player's own Ronin
local shieldBar = nil
local shieldText = nil
local movesPosition = nil
local artifactRow = nil
-- "Pieces" shows a piece's profile (the King's until another is hovered),
-- "Surrender" turns the card into the Surrender button (only while a duel offers it)
local view = "Pieces"
-- What the card is showing: hovering a piece flips it to "Pieces" without changing the picked tab
local shownView = nil
local state = nil
local shownKey = nil

-- The HUD's info card under the energy bar
local InfoCardController = {}

local function FormatNumber(value)
    return value % 1 == 0 and string.format("%d", value) or string.format("%.1f", value)
end

-- Damage at each tile of range, close to far, as the server works it out
local function GetGunDamage(shotgunName, className, bonus, tuning)
    local weapon = ShotgunRules.GetWeapon(shotgunName, className, tuning)
    if not weapon then return "" end

    local damages = {}

    for distance = ShotgunConfig.MIN_RANGE, weapon.MaxRange do
        table.insert(damages, FormatNumber(ShotgunRules.GetDamage(distance, weapon) * weapon.Blasts + bonus))
    end

    local text = string.format("%s: %s", weapon.DisplayName, table.concat(damages, " / "))

    if weapon.Knife then
        text ..= string.format("  Knife %s", FormatNumber(weapon.Knife.Damage + bonus))
    end

    return text
end

local function GetClassName(className)
    return ClassConfig.GetDisplayName(className)
end

-- Kings show their class's passive (the class is already in their name); nil for a King with no class
local function GetClassLine(className)
    local class = ClassConfig.Classes[className or ""]
    local name, description = ClassConfig.GetAbility(className, class and class.ShortPassive and "ShortPassive" or "Passive")
    if not name then return nil end

    return string.format("%s: %s", name, description)
end

local function GetPlayerKing()
    local rig = BoardController.GetKing()
    if not rig then return nil end

    return {
        Key = "PlayerKing",
        Rig = rig,
        Type = "King",
        -- The player knows what their own King can do
        HideMoves = true,
        Name = state and state.Class and string.format("%s King", GetClassName(state.Class)) or "King",
        Class = GetClassLine(state and state.Class),
        ShieldCooldown = state and state.Class == "Ronin" and state.Ability and state.Ability.ShieldCooldown or nil,
        -- Hovering the gun on the HUD explains it instead
        Damage = "",
    }
end

-- The Gunslinger boss's two guns, with the bullets he has left before he has to reload
local function GetSidearmLine(ammo, scale)
    local guns = ClassConfig.Classes.Gunslinger
    local revolver, rifle = guns.Quickdraw, guns.HighNoon
    local gunDamage = BossConfig.Gunslinger.GUN_DAMAGE

    return string.format("Revolver %d dmg (%d/%d), Rifle %d dmg (%d/%d)",
        BossConfig.Scale(gunDamage.Revolver, scale), ammo and ammo.Revolver or revolver.Bullets, revolver.Bullets,
        BossConfig.Scale(gunDamage.Rifle, scale), ammo and ammo.Rifle or rifle.Bullets, rifle.Bullets)
end

local function GetPieceProfile(piece)
    local damage

    if piece.Type == "King" and piece.ShotgunName == "None" then
        -- Boss Events Kings hit with their own weapon (the Monarch's Royal Scepter)
        local boss = BossConfig.GetByClass(piece.ClassName)
        -- His attacks grow with the party, but not with Expedition's Acts or Siege's waves
        local scale = piece.BossScale or 1

        damage = boss and boss.Scepter and string.format("Royal Scepter: %d dmg", BossConfig.Scale(boss.Scepter.DAMAGE, scale))
            or boss and boss.Slash and string.format("Slash %d dmg, Cleave %d dmg", BossConfig.Scale(boss.Slash.DAMAGE, scale), BossConfig.Scale(boss.Cleave.DAMAGE, scale))
            or boss and boss.Stab and string.format("Stab %d dmg, Dagger Throw %d dmg", BossConfig.Scale(boss.Stab.DAMAGE, scale), BossConfig.Scale(boss.Throw.DAMAGE, scale))
            or boss and boss.Claw and string.format("Claw Slash %d dmg, Bare Fangs %d dmg", BossConfig.Scale(boss.Claw.DAMAGE, scale), BossConfig.Scale(boss.Fangs.DAMAGE, scale))
            or boss and boss.Lasso and GetSidearmLine(piece.Ammo, scale)
            or ""
    elseif piece.Type == "King" then
        damage = GetGunDamage(piece.ShotgunName or ShotgunConfig.ENEMY_KING, piece.ClassName, 0) .. " dmg"
    elseif SiegeConfig.IsBarrier(piece.Type) then
        damage = string.format("Repair in Build Mode: +%d%%", SiegeConfig.REPAIR_SHARE * 100)
    elseif piece.Type == "Altar" then
        damage = string.format("Damage %d a turn", ClassConfig.Classes.DisgracedOne.AltarOfCarnage.Damage)
    elseif piece.Type == "SniperBishop" then
        damage = string.format("Damage %d per marked tile", ExpeditionConfig.Exclusives.DeadmanWalking.SNIPER_DAMAGE)
    else
        damage = string.format("Damage %d", piece.Damage or PieceConfig.Damage[piece.Type] or 0)
    end

    local name = NAMES[piece.Type] or (piece.Type:gsub("(%l)(%u)", "%1 %2"))

    if piece.Type == "King" and piece.ClassName then
        name = string.format("%s King", GetClassName(piece.ClassName))
    end

    local class = piece.Type == "King" and GetClassLine(piece.ClassName) or nil

    -- Boss Events Kings go by their boss name and show their weapon, not the playable class's passive
    local boss = piece.Type == "King" and piece.ShotgunName == "None" and BossConfig.GetByClass(piece.ClassName)
    local moves = nil

    if boss then
        name = boss.DisplayName
        class = nil
        moves = boss.Slash and MOVES.ScytheKing or boss.Stab and MOVES.DaggerKing or boss.Claw and MOVES.ClawKing or boss.Lasso and MOVES.RiderKing or MOVES.ScepterKing
    end

    return {Key = piece.Id, Rig = piece.Rig, Type = piece.Type, Name = name, Damage = damage, Class = class, Moves = moves}
end

-- Any piece under the mouse, the player's King included
local function GetHoveredProfile()
    local tile = BoardController.GetHoveredTile()
    if not tile then return nil end

    local piece = PieceController.GetAt(tile.Column, tile.Row)
    if piece then return GetPieceProfile(piece) end

    local _, kingColumn, kingRow = BoardController.GetKing()
    if tile.Column == kingColumn and tile.Row == kingRow then return GetPlayerKing() end

    return nil
end

-- The head crop of whatever the board sprite shows, tint and class outfit included
local function SetPortrait(rig)
    local sprite = rig.Sprite
    local sheet = sprite.Sheet or SpriteConfig
    local headRow = sheet.PortraitRows and sheet.PortraitRows[sprite.PieceName] or sheet.HeadRows[sprite.PieceName] or 0

    portrait.Image = sprite.Image.Image
    portrait.ImageColor3 = sprite.Image.ImageColor3
    -- Bigger sprites (the Altar) show a bigger crop
    local scale = sprite.Cell / SpriteConfig.CELL
    portrait.ImageRectOffset = Vector2.new(sprite.TeamOffset + PORTRAIT_INSET * scale, sprite.Rows.Idle + headRow)
    portrait.ImageRectSize = Vector2.new(PORTRAIT_SIZE, PORTRAIT_SIZE) * scale
    portraitCrown.Visible = sprite.Crown ~= nil
end

-- cooldown is the turns until the shield is back, nil for Kings without one
local function ShowShieldBar(cooldown)
    shieldBar.Visible = cooldown ~= nil
    shieldText.Visible = cooldown ~= nil
    if not cooldown then return end

    local turns = ClassConfig.Classes.Ronin.WanderersPath.ShieldTurns
    shieldBar.Fill.Size = UDim2.fromScale((turns - cooldown) / turns, 1)
    shieldText.Text = cooldown <= 0 and "Shield ready" or cooldown == 1 and "1 turn" or string.format("%d turns", cooldown)
end

local function ShowProfile(profile)
    profileMoves.Size = movesSize
    profileMoves.Position = movesPosition
    ShowShieldBar(profile and profile.ShieldCooldown)

    if not profile then
        profileTitle.Text = ""
        profileMoves.Text = "Hover a piece to see it"
        profileDamage.Text = ""
        portrait.ImageTransparency = 1
        portraitCrown.Visible = false
        return
    end

    local rig = profile.Rig

    portrait.ImageTransparency = 0
    SetPortrait(rig)
    profileTitle.Text = profile.Name
    -- Kings all move alike and their class is in their name, so a King with a class shows its passive over both lines
    if profile.Class then
        if profile.ShieldCooldown then
            profileMoves.Position = UDim2.fromScale(movesPosition.X.Scale, SHIELD_MOVES_Y)
        end
        profileMoves.Size = UDim2.new(movesSize.X.Scale, movesSize.X.Offset, profileDamage.Position.Y.Scale + profileDamage.Size.Y.Scale - profileMoves.Position.Y.Scale, 0)
        profileMoves.Text = profile.Class
        profileDamage.Text = ""
    else
        -- Without a moves line, the damage moves up into its spot
        local moves = profile.Moves or not profile.HideMoves and MOVES[profile.Type] or ""
        profileMoves.Text = moves ~= "" and moves or profile.Damage
        profileDamage.Text = moves ~= "" and profile.Damage or ""
    end

    if rig.Health and rig.MaxHealth then
        CombatHudController.DrawHealthCard(healthCard, rig.Health, rig.MaxHealth)

        if (rig.Shield or 0) > 0 then
            healthCard.Text.Text ..= string.format(" +%s", FormatNumber(rig.Shield))
        end
    end
end

local function UpdateTabs()
    for name, tab in pairs(tabs) do
        local colors = name == shownView and TAB_COLORS.Picked or TAB_COLORS.Idle
        tab.BackgroundColor3 = colors.Fill
        tab.Label.TextColor3 = colors.Text
    end
end

local function SetShownView(newView)
    if shownView == newView then return end
    shownView = newView

    surrenderView.Visible = shownView == "Surrender"
    profileView.Visible = shownView == "Pieces"

    shownKey = nil
    UpdateTabs()
end

-- Redraws only when what the card shows has changed
local function Refresh()
    if not card.Visible then return end

    -- Hovering a piece shows its profile from any tab but Surrender
    local hovered = view ~= "Surrender" and GetHoveredProfile()
    SetShownView(hovered and "Pieces" or view)

    if shownView == "Surrender" then return end


    local profile = hovered or GetPlayerKing()
    local rig = profile and profile.Rig
    local key = profile and string.format("%s:%s:%s:%s:%s:%s", tostring(profile.Key), rig.Sprite.PieceName, tostring(rig.Health),
        tostring(rig.MaxHealth), tostring(rig.Shield), tostring(rig.Sprite.Outfit or rig.Sprite.Crown)) or "None"

    if key == shownKey then return end
    shownKey = key

    ShowProfile(profile)
end

local function SetView(newView)
    view = newView
    Refresh()
end

--ARTIFACTS--

-- Expedition only: the run's Artifacts sit along the bottom of the card, where the duel tabs would be. Siege shows
-- them in the Relics tab beside the Inventory (SiegeHudController)
local function UpdateArtifacts()
    if not artifactRow then return end

    local names = state and state.Artifacts or {}
    artifactRow.Visible = #names > 0 and not tabRow.Visible and not state.Siege

    for i = 1, ExpeditionConfig.Artifacts.MAX do
        local slot = artifactRow["Slot" .. i]
        local name = names[i]
        local artifact = name and ExpeditionConfig.Artifacts.Pool[name]

        slot.Visible = name ~= nil
        local hasIcon = ExpeditionArt.SetArtifactIcon(slot, name, 1)
        slot.Label.Text = hasIcon and "" or (artifact and artifact.DisplayName or (name or ""))
        slot:SetAttribute("Artifact", name)
    end
end

-- The duel controllers show the Surrender button while surrendering is allowed; its tab follows, and the card leaves
-- the tab once it goes away
local function UpdateSurrenderTab()
    -- Pieces is the only other tab, so the row only shows when there's something to switch to
    local isAvailable = surrenderButton.Visible
    tabRow.Visible = isAvailable

    if not isAvailable and view == "Surrender" then
        SetView("Pieces")
    end

    UpdateArtifacts()
end

local init = false
function InfoCardController.Init()
    if init then return end
    init = true

    local root = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD"):WaitForChild("Root")

    -- Missing from HUDs that haven't been updated yet (the Duels place)
    card = root:FindFirstChild("InfoCard")
    if not card then return end

    surrenderView = card:WaitForChild("SurrenderView")
    surrenderButton = surrenderView:WaitForChild("SurrenderButton")
    profileView = card:WaitForChild("ProfileView")
    profileTitle = profileView:WaitForChild("Title")
    profileMoves = profileView:WaitForChild("Moves")
    movesSize = profileMoves.Size
    movesPosition = profileMoves.Position
    profileDamage = profileView:WaitForChild("Damage")
    portrait = profileView:WaitForChild("PortraitFrame"):WaitForChild("Portrait")
    portraitCrown = AnimatedSpriteClass.NewCrown(portrait, PORTRAIT_SIZE)
    portraitCrown.Position = UDim2.fromScale(0.5, 0.5)
    portraitCrown.ZIndex = portrait.ZIndex
    portraitCrown.Visible = false
    healthCard = CombatHudController.NewHealthCard(profileView)

    shieldBar = healthCard.Bar:Clone()
    shieldBar.Name = "ShieldBar"
    shieldBar.Position = UDim2.fromScale(healthCard.Bar.Position.X.Scale, SHIELD_BAR_Y)
    shieldBar.Size = UDim2.fromScale(healthCard.Bar.Size.X.Scale, SHIELD_BAR_HEIGHT)
    shieldBar.Fill.BackgroundColor3 = SHIELD_COLOR
    shieldBar.Parent = profileView

    shieldText = healthCard.Text:Clone()
    shieldText.Name = "ShieldText"
    shieldText.Position = UDim2.fromScale(healthCard.Text.Position.X.Scale, SHIELD_TEXT_Y)
    shieldText.Size = UDim2.fromScale(healthCard.Text.Size.X.Scale, SHIELD_TEXT_HEIGHT)
    shieldText.TextColor3 = SHIELD_COLOR
    shieldText.Parent = profileView

    tabRow = card:WaitForChild("Tabs")

    artifactRow = card:FindFirstChild("Artifacts")

    if artifactRow then
        for i = 1, ExpeditionConfig.Artifacts.MAX do
            ArtifactTooltip.Bind(artifactRow:WaitForChild("Slot" .. i))
        end
    end

    for _, name in ipairs({"Pieces", "Surrender"}) do
        local tab = tabRow:WaitForChild(name .. "Tab")
        tabs[name] = tab
        tab.Activated:Connect(function()
            SetView(name)
        end)
    end

    surrenderButton:GetPropertyChangedSignal("Visible"):Connect(UpdateSurrenderTab)
    UpdateSurrenderTab()
    SetView("Pieces")

    BoardRemote.OnClientEvent:Connect(function(action, ...)
        if action == "TurnState" then
            state = ...
            -- Gun, class or bonuses can change mid-fight (the Altar, upgrades), so the card redraws
            shownKey = nil
            UpdateArtifacts()
        end
    end)

    RunService.Heartbeat:Connect(Refresh)
end

return InfoCardController
