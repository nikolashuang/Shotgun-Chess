local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ArmoryArt = require(ReplicatedStorage.Shared.UI.ArmoryArt)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local AtlasImage = require(script.Parent.Parent.UI.AtlasImage)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ProfileController = require(script.Parent.ProfileController)
local PartyController = require(script.Parent.PartyController)
local ScreenPages = require(script.Parent.Parent.UI.ScreenPages)
local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)

local ExpeditionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExpeditionRemote")

local HIGHLIGHT_COLOR = Color3.fromHex("F1D4AC")
local LOCKED_TEXT_COLOR = Color3.fromHex("7A6E73")

local MapConfig = ExpeditionConfig.Map
local MysteryConfig = ExpeditionConfig.Mystery
local TreasureConfig = MysteryConfig.Treasure

local ACT_NAMES = {"Act I", "Act II", "Act III"}

-- Map canvas height compared to the visible window
local CANVAS_HEIGHT = 2.8
-- Canvas heights of layer 1 and the Boss, and the columns' spread across the paper
local BOTTOM_Y = 0.93
local BOSS_Y = 0.07
local LEFT_X = 0.16
local RIGHT_X = 0.84
-- Seeded wobble so routes don't look ruled
local JITTER_X = 0.035
local JITTER_Y = 0.012

-- Node size as a share of the paper's width
local NODE_SIZE = 0.105
local BOSS_NODE_SIZE = 0.18
local SELECTED_SCALE = 1.18
local PULSE_SCALE = 1.1
local PULSE_TIME = 0.6
-- Locked nodes and unwalked routes fade into the paper; visited badges are dimmed
local LOCKED_COLOR = Color3.fromRGB(190, 190, 190)
local CLEARED_COLOR = Color3.fromRGB(150, 150, 150)
-- Nodes the King can still reach stay clear; the rest of the map fades back
local OPEN_COLOR = Color3.fromRGB(230, 230, 230)
local OPEN_TRANSPARENCY = 0.1
local FAR_TRANSPARENCY = 0.6

-- Route line thickness and the gap left before each badge, in pixels; walked routes are drawn bolder and solid,
-- routes still ahead are dashed, and routes out of reach are thin and faint
local PATH_THICKNESS = 3
local WALKED_THICKNESS = 5
local FAR_THICKNESS = 2
local LIT_THICKNESS = 4
local PATH_GAP = 3
local DASH_LENGTH = 9
local DASH_GAP = 6
local ROUTE_TRANSPARENCY = 0.1
local FAR_ROUTE_TRANSPARENCY = 0.7

-- Treasure Hunt: tiles the next dig would uncover light up under the shovel
local DIG_PREVIEW_COLOR = Color3.fromHex("F1D4AC")
local DIG_PREVIEW_TRANSPARENCY = 0.55

local REST_TEXT = {
    Rest = "You rest by the fire and recover %d health.",
    GunMaintenance = "You service your shotgun. +%d ammo capacity.",
}

-- Ammo a Gun Maintenance adds for the run's shotgun (the Double Barrel gets enough for a whole shot)
local function GetMaintenanceAmmo(shotgunName)
    local restConfig = ExpeditionConfig.Rest

    return restConfig.AmmoByShotgun[shotgunName] or restConfig.AMMO
end

-- Encounter panels: title, body, and choices left to right as {Choice, Label, Note, Extra}
local ENCOUNTER_TEXT = {
    Gunsmith = {
        Title = "Wandering Gunsmith",
        Body = "A mysterious gunsmith offers to upgrade your weapon.",
        Choices = {
            {"Upgrade", string.format("Upgrade (%d Silver)", MysteryConfig.Gunsmith.COST), "+1 shotgun damage, fall-off included"},
            {"Leave", "Leave", ""},
        },
    },
    Ambush = {
        Title = "Ambush!",
        Body = "Enemy pieces burst out of hiding and surround you.",
        Choices = {
            {"Challenge", "Fight", "Start surrounded in the middle of the board"},
            {"Endure", "Break Through", string.format("Take %d damage and keep walking", MysteryConfig.Ambush.DAMAGE)},
        },
    },
    Altar = {
        Title = "Queen's Altar",
        Body = "An altar to a fallen Queen asks for an offering.",
        Choices = {
            {"Blood", "Blood Offering", string.format("-%d health, +%d max health", MysteryConfig.Altar.BLOOD_COST, MysteryConfig.Altar.BLOOD_HEALTH)},
            {"Royal", "Royal Sacrifice", string.format("-%d health, +%d shotgun damage", MysteryConfig.Altar.ROYAL_COST, MysteryConfig.Altar.ROYAL_DAMAGE)},
            {"Leave", "Leave", ""},
        },
    },
    Barracks = {
        Title = "Abandoned Barracks",
        Body = "The King finds an abandoned barracks still stocked with weapons and armor.",
        Choices = {
            {"Armor", "Reinforced Armor", string.format("+%d max health for every summoned piece", MysteryConfig.Barracks.HEALTH)},
            {"Weapons", "Weapons Training", string.format("+%d damage for every summoned piece", MysteryConfig.Barracks.DAMAGE)},
        },
    },
    Doctor = {
        Title = "Wandering Doctor",
        Body = "A wandering doctor offers the King treatment.",
        Choices = {
            {"Treatment", "Treatment", "Restore health to full"},
            {"Vitality", "Vitality", string.format("+%d max health and +%d health", MysteryConfig.Doctor.VITALITY, MysteryConfig.Doctor.VITALITY)},
        },
    },
    HolyRook = {
        Title = "Statue of a Holy Rook",
        Body = "A weathered statue offers one of two blessings.",
        Choices = {
            {"Power", "Blessing of Power", string.format("Start battles with %d Ultimate charge, -%d max health", MysteryConfig.HolyRook.POWER_CHARGE, MysteryConfig.HolyRook.POWER_HEALTH)},
            {"Vitality", "Blessing of Vitality", string.format("Heal %d after every battle, -%d max energy", MysteryConfig.HolyRook.VITALITY_HEAL, MysteryConfig.HolyRook.VITALITY_ENERGY)},
            {"Leave", "Leave", ""},
        },
    },
    Gambler = {
        Title = "Gambler",
        Body = "A suspicious stranger offers to double your coin. Or take it.",
        Choices = {
            {"Wager", string.format("Wager %d Gold", MysteryConfig.Gambler.WAGER), "From your pouch. 50% double, 50% lose", "Gold"},
            {"Wager", string.format("Wager %d Silver", MysteryConfig.Gambler.WAGER), "50% double, 50% lose", "Silver"},
            {"Leave", "Walk Away", ""},
        },
    },
    DeadmanWalking = {
        Title = "Deadman Walking",
        Body = "Two Sniper Bishops watch the cliff path. Reach the far end, and stay off the red tiles: they're shot next turn. When they pin you down, step back or stun a sniper.",
        Choices = {
            {"Fight", "Cross the Cliff", "Summoned Rooks and Queens can stun a sniper"},
        },
    },
    DangerousPayload = {
        Title = "Dangerous Payload",
        Body = "Escort the payload up the board. It rolls one row every 2 turns while Rooks and Bishops hunt it.",
        Choices = {
            {"Challenge", "Escort the Payload", "Lose the payload and the reward is lost"},
            {"Leave", "Abandon it", string.format("Lose %d pouch Gold", ExpeditionConfig.Exclusives.DangerousPayload.LEAVE_GOLD)},
        },
    },
    HauntedMansion = {
        Title = "Haunted Mansion",
        Body = "A dark mansion haunted by Ghosts and Zombies. Treasure waits in its halls for anyone who reaches the far door.",
        Choices = {
            {"Challenge", "Enter the Mansion", "Ghosts drift through walls, Zombies are slow"},
            {"Leave", "Continue walking", ""},
        },
    },
    FallenKnight = {
        Title = "Fallen Knight",
        Body = "Loyalty keeps him on his dead King's throne, but that could change...",
        Choices = {
            {"Challenge", "Challenge the Knight", "He and his army fight to the end"},
            {"Leave", "Continue walking", ""},
        },
    },
}

local MAX_CHOICES = 4
-- Fights that start on entering, but show their panel (the ambush, or the encounter's rules) before the board
local SHOWS_BEFORE_FIGHT = {DeadmanWalking = true}
-- Every choice's note shares one text size, this share of a choice button's height, and wraps onto two lines
local NOTE_TEXT_SCALE = 0.3
-- Screen height of a Mystery's text once it shows what the choice did, taller than the prompt so it reads bigger
local RESULT_BODY_HEIGHT = 0.12

-- The King's face from the sprite atlas, as on the combat HUD's health card
local PORTRAIT_SIZE = 12
local PORTRAIT_INSET = 10
-- Cream fill split by notches in the bar's color, like the King's health on the board
local HEALTH_FILL_COLOR = Color3.fromHex("F1D4AC")
local HEALTH_DIVIDER_COLOR = Color3.fromHex("171219")

local LEGEND_FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)

local hud = nil
local menu = nil
local screen = nil
local singleplayer = nil
local header = nil

local startView = nil
local mapView = nil
local scroll = nil
local canvas = nil
local paperLayer = nil
local routeLayer = nil
-- "from>to" -> {Frames, Color, Transparency, Thickness, IsLit}, and the nodes the King can still reach
local routeLines = {}
local reachable = {}
local nodeLayer = nil
local legend = nil
local legendList = nil
local legendPaper = nil
local info = nil
local rewards = nil
local playButton = nil
-- Whether the node last shown on the play card can be entered (or voted for) by clicking it
local isSelectedPlayable = false
-- A co-op run just ended (won or lost) in battle; Continue takes the party back to the main menu
local isPartyRunOver = false
local runPanel = nil
local artifactPrompt = nil
local resultLoot = nil
local isLootTaken = false
local noticePanel = nil
local abandonPanel = nil
local shopPanel = nil

local restPanel = nil
local restFire = nil
local mysteryPanel = nil
local mysteryBackground = nil
-- Each animated encounter character's image, by encounter name
local mysteryAnimations = {}
local eyeGlow = nil
local mysteryFade = nil
local treasurePanel = nil
local treasureGrid = nil
local tileTemplate = nil
local treasureTiles = {}
local previewTiles = {}

local nodeTemplate = nil
local dotTemplate = nil
local legendEntryTemplate = nil

local resultOverlay = nil
local resultTitle = nil
local resultRewards = nil
local partyBar = nil
-- The vote countdown on the Mystery screen, for Mysteries the party votes on (fight or walk away)
local mysteryVoteBar = nil

local startMatch = nil
local leaveMatch = nil

local selectedNode = nil
local nodeButtons = {}
-- The encounter shown in the mystery panel, and the node it belongs to
local encounterName = nil
local encounterNode = nil
local isEncounterBusy = false
local isDigging = false
-- Set while a battle from this screen is running, so the map comes back afterward
local isInBattle = false
-- The Act whose map was last drawn, so a new Act scrolls back to the bottom
local drawnAct = nil

-- Dev map browser: a stand-in run that shows one region's map without touching the real run
local devBar = nil
local devMapsButton = nil
local devEncountersButton = nil
local previewRun = nil
local previewRegions = {}
local previewIndex = 1

local ExpeditionController = {}

local function GetRun()
    return previewRun or ProfileController.Data.Expedition
end

-- The run keeps the loadout equipped when it started, whatever the Armory has now
local function GetRunLoadout(run)
    local player = Players.LocalPlayer

    return run and run.Shotgun or player:GetAttribute("Shotgun"), run and run.Class or player:GetAttribute("Class")
end

-- In a co-op party every choice on the map is a vote; the server starts fights for everyone once one wins
local function IsParty()
    return ProfileController.Data ~= nil and ProfileController.Data.InParty == true and not previewRun
end

local function GetTheme(run)
    return ExpeditionArt.Themes[run.Regions[run.Act]]
end

local function ClearChildren(container)
    for _, child in pairs(container:GetChildren()) do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end
end

local function Tween(instance, time, goal, style, direction)
    local tween = TweenService:Create(instance, TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
    tween:Play()

    return tween
end

local function SetIcon(image, nodeType)
    local tile = ExpeditionArt.NODE_TILE

    image.Image = ExpeditionArt.NODE_ICONS
    image.ImageRectOffset = Vector2.new(ExpeditionArt.NodeOrder[nodeType] * tile, 0)
    image.ImageRectSize = Vector2.new(tile, tile)
    image.ResampleMode = Enum.ResamplerMode.Pixelated
end

--PAPER--

local function NewPaperPiece(parent, name, image, zIndex)
    local piece = Instance.new("ImageLabel")
    piece.Name = name
    piece.BackgroundTransparency = 1
    piece.Image = image
    piece.ScaleType = Enum.ScaleType.Tile
    piece.ResampleMode = Enum.ResamplerMode.Pixelated
    piece.ZIndex = zIndex
    piece.Parent = parent

    return piece
end

-- Lays the parchment over the container, the same plain paper in every region (no trims, Dec 1 2026). The map (isMap)
-- gets the tall parchment it scrolls through; anything else gets the single page. scale shrinks the page's edges for
-- small slips like the legend
local function BuildPaper(container, scale, isMap)
    ClearChildren(container)

    if isMap then
        local total = 0
        for _, piece in ipairs(ExpeditionArt.PARCHMENT_TALL) do
            total += piece.Height
        end

        local top = 0
        for i, piece in ipairs(ExpeditionArt.PARCHMENT_TALL) do
            local part = NewPaperPiece(container, "Parchment" .. i, piece.Image, 1)
            part.ScaleType = Enum.ScaleType.Stretch
            part.ResampleMode = Enum.ResamplerMode.Default
            part.Position = UDim2.fromScale(0, top / total)
            part.Size = UDim2.fromScale(1, piece.Height / total)
            top += piece.Height
        end
    else
        local parchment = NewPaperPiece(container, "Parchment", ExpeditionArt.PARCHMENT, 1)
        parchment.Size = UDim2.fromScale(1, 1)
        parchment.ScaleType = Enum.ScaleType.Slice
        parchment.SliceCenter = ExpeditionArt.PARCHMENT_SLICE
        parchment.SliceScale = ExpeditionArt.PARCHMENT_SLICE_SCALE * scale
        -- Painted, not pixel art, and shown smaller than it was drawn
        parchment.ResampleMode = Enum.ResamplerMode.Default
    end
end

local function ApplyFont(theme)
    for _, label in ipairs({legend.Title, info, runPanel.Region}) do
        label.FontFace = LEGEND_FONT
    end

    legend.Title.TextColor3 = theme.Ink

    -- Entries get a paper-colored outline so they read over the paper's grain
    for _, entry in ipairs(legendList:GetChildren()) do
        if entry:IsA("Frame") then
            entry.Label.FontFace = LEGEND_FONT
            entry.Label.TextColor3 = theme.Ink
            entry.Label.TextStrokeColor3 = theme.Paper
            entry.Label.TextStrokeTransparency = 0.2
        end
    end
end

--MAP--

-- Canvas position of a node: layer 1 at the bottom, the Boss at the top, columns spread across with a wobble
local function GetNodePosition(run, nodeId, node)
    if node.Type == "Boss" then
        return {0.5, BOSS_Y}
    end

    local random = Random.new(run.Seeds[run.Act] + node.Layer * 31 + node.Column * 7)
    local layerShare = (node.Layer - 1) / MapConfig.LAYERS
    local columnShare = (node.Column - 1) / (MapConfig.WIDTH - 1)

    return {
        LEFT_X + (RIGHT_X - LEFT_X) * columnShare + (random:NextNumber() * 2 - 1) * JITTER_X,
        BOTTOM_Y - (BOTTOM_Y - BOSS_Y - 0.06) * layerShare + (random:NextNumber() * 2 - 1) * JITTER_Y,
    }
end

local function GetNodeSize(node)
    return node.Type == "Boss" and BOSS_NODE_SIZE or NODE_SIZE
end

-- A line of ink between two nodes, stopping short of each badge so it reads as leading into it; dashed lines are
-- split into evenly spaced dashes. fromSize and toSize are the badges' sizes as a share of the paper's width
-- Returns the line's frames
local function DrawPath(from, to, fromSize, toSize, color, transparency, thickness, isDashed)
    local size = canvas.AbsoluteSize
    local x0, y0 = from[1] * size.X, from[2] * size.Y
    local x1, y1 = to[1] * size.X, to[2] * size.Y
    local dx, dy = x1 - x0, y1 - y0
    local length = math.sqrt(dx * dx + dy * dy)
    if length == 0 then return {} end

    -- Trim both ends back to the badge rims plus a small gap
    local startGap = fromSize * size.X / 2 + PATH_GAP
    local endGap = toSize * size.X / 2 + PATH_GAP
    local visible = length - startGap - endGap
    if visible <= 0 then return {} end

    local dash = isDashed and math.min(DASH_LENGTH, visible) or visible
    local step = dash + (isDashed and DASH_GAP or 0)
    local count = isDashed and math.max(math.floor((visible + DASH_GAP) / step), 1) or 1
    -- Dashes are centred on the line so both ends look the same
    local offset = startGap + (visible - (count * step - (step - dash))) / 2

    local frames = {}

    for i = 0, count - 1 do
        local share = (offset + i * step + dash / 2) / length

        local line = dotTemplate:Clone()
        line.AnchorPoint = Vector2.new(0.5, 0.5)
        line.Position = UDim2.fromOffset(x0 + dx * share, y0 + dy * share)
        line.Size = UDim2.fromOffset(dash, thickness)
        line.Rotation = math.deg(math.atan2(dy, dx))
        line.BorderSizePixel = 0
        line.BackgroundColor3 = color
        line.BackgroundTransparency = transparency
        line.ZIndex = 4
        line.Visible = true
        line.Parent = routeLayer

        table.insert(frames, line)
    end

    return frames
end

-- Nodes the King can still get to from where he stands (his own node included), or from every start before his first step
local function GetReachable(run, map)
    local current = ExpeditionRules.GetCurrentNode(run)
    local queue = current and {current} or table.clone(map.Starts)
    local found = {}

    for _, nodeId in ipairs(queue) do
        found[nodeId] = true
    end

    while #queue > 0 do
        for _, link in ipairs(map.Nodes[table.remove(queue)].Links) do
            if not found[link] then
                found[link] = true
                table.insert(queue, link)
            end
        end
    end

    return found
end

local function SetLineStyle(entry, color, transparency, thickness)
    for _, line in ipairs(entry.Frames) do
        line.BackgroundColor3 = color
        line.BackgroundTransparency = transparency
        line.Size = UDim2.fromOffset(line.Size.X.Offset, thickness)
    end
end

-- Hovering a node inks every route from the King's place through it up to the Boss, so a plan can be traced at a glance
local function HighlightRoutes(run, nodeId)
    for _, entry in pairs(routeLines) do
        if entry.IsLit then
            entry.IsLit = false
            SetLineStyle(entry, entry.Color, entry.Transparency, entry.Thickness)
        end
    end

    if not reachable[nodeId] then return end

    local map = ExpeditionRules.GetMap(run)
    local before = {[nodeId] = true}
    local after = {[nodeId] = true}
    local queue = {nodeId}

    while #queue > 0 do
        for _, parentId in ipairs(map.Nodes[table.remove(queue)].Parents) do
            if reachable[parentId] and not before[parentId] then
                before[parentId] = true
                table.insert(queue, parentId)
            end
        end
    end

    queue = {nodeId}

    while #queue > 0 do
        for _, link in ipairs(map.Nodes[table.remove(queue)].Links) do
            if not after[link] then
                after[link] = true
                table.insert(queue, link)
            end
        end
    end

    local accent = GetTheme(run).Accent

    for key, entry in pairs(routeLines) do
        local fromId, toId = string.match(key, "^(.-)>(.+)$")

        if (before[fromId] and before[toId]) or (after[fromId] and after[toId]) then
            entry.IsLit = true
            SetLineStyle(entry, accent, 0, LIT_THICKNESS)
        end
    end
end

local function FormatNode(run, node)
    local typeName = ExpeditionConfig.TypeNames[node.Type]

    if ExpeditionRules.IsBattle(node.Type) then
        local points = ExpeditionRules.GetPoints(run, node.Type)
        local text = string.format("%s\n%d point army", typeName, points)

        if node.Type == "Elite" then
            text ..= "\nDrops an Artifact"
        end

        return text
    end

    if node.Type == "Rest" then
        return typeName .. (run.Mode == "Normal" and "\nCheckpoint" or "\nNo checkpoints in Elite")
    end

    if node.Type == "Shop" then return typeName .. "\nArtifacts for Silver" end

    return typeName .. "\nSomething waits down this road..."
end

local function SelectNode(nodeId)
    local run = GetRun()
    if not run then return end

    if selectedNode and nodeButtons[selectedNode] then
        nodeButtons[selectedNode].Icon.UIScale.Scale = 1
    end

    selectedNode = nodeId
    if not nodeButtons[nodeId] then return end

    nodeButtons[nodeId].Icon.UIScale.Scale = SELECTED_SCALE
    HighlightRoutes(run, nodeId)

    local node = ExpeditionRules.GetNode(run, nodeId)
    local state = ExpeditionRules.GetNodeState(run, nodeId)
    local text = FormatNode(run, node)

    if state == "Locked" then
        text ..= "\nOut of reach"
    elseif state == "Cleared" then
        text ..= "\nVisited"
    end

    info.Text = text

    -- Battles show what they pay as icons under the text
    rewards.Visible = ExpeditionRules.IsBattle(node.Type)
    if rewards.Visible then
        local gold, exp, silver = ExpeditionRules.GetReward(run, node.Type)
        rewards.Gold.Amount.Text = tostring(gold)
        rewards.Silver.Amount.Text = tostring(silver)
        rewards.Exp.Amount.Text = tostring(exp)
    end
    -- Clicking the node itself goes in (or votes for it), so the play card only says what a click does
    isSelectedPlayable = (state == "Available" or state == "Current") and not run.PendingArtifact and not previewRun
    playButton.Visible = false

    if isSelectedPlayable then
        local action = ExpeditionRules.IsBattle(node.Type) and "fight" or state == "Current" and "return" or "enter"
        local isVote = IsParty() and state ~= "Current"

        info.Text ..= "\nClick to " .. (isVote and "vote to " or "") .. action
    end
end

local function NewNodeButton(run, theme, nodeId, node, state)
    local position = GetNodePosition(run, nodeId, node)
    local size = GetNodeSize(node)

    local button = nodeTemplate:Clone()
    button.Name = nodeId
    button.AnchorPoint = Vector2.new(0.5, 0.5)
    button.Position = UDim2.fromScale(position[1], position[2])
    -- Both sides measured off the paper's width, so badges stay round on the tall canvas
    button.SizeConstraint = Enum.SizeConstraint.RelativeXX
    button.Size = UDim2.fromScale(size, size)
    button.ZIndex = 5

    local icon = button.Icon
    SetIcon(icon, node.Type)
    icon.ZIndex = 5

    -- Visited nodes are circled in the route's ink, like the King marked his own map
    button.Check.Visible = state == "Cleared"
    button.Check.TextColor3 = theme.Accent
    button.Check.BackgroundTransparency = 1
    button.Check.FontFace = LEGEND_FONT
    button.Check.ZIndex = 6

    if state == "Locked" then
        icon.ImageTransparency = reachable[nodeId] and OPEN_TRANSPARENCY or FAR_TRANSPARENCY
        icon.ImageColor3 = reachable[nodeId] and OPEN_COLOR or LOCKED_COLOR
    elseif state == "Cleared" then
        icon.ImageColor3 = CLEARED_COLOR
    else
        local tweenInfo = TweenInfo.new(PULSE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
        TweenService:Create(button.PulseScale, tweenInfo, {Scale = PULSE_SCALE}):Play()
    end

    button.Visible = true
    button.Parent = nodeLayer

    -- Hovering a node shows what it is; clicking an open one goes straight in, or casts the party's vote for it
    button.MouseEnter:Connect(function()
        SelectNode(nodeId)
    end)

    button.Activated:Connect(function()
        SelectNode(nodeId)

        if isSelectedPlayable then
            ExpeditionController.Play()
        end
    end)

    nodeButtons[nodeId] = button

    return position
end

-- Keeps the King's place on the map in view; a fresh Act starts at the bottom
local function ScrollToCurrent(run)
    local windowHeight = scroll.AbsoluteWindowSize.Y
    local canvasHeight = scroll.AbsoluteCanvasSize.Y
    local maxScroll = math.max(canvasHeight - windowHeight, 0)
    local current = ExpeditionRules.GetCurrentNode(run)

    if not current then
        scroll.CanvasPosition = Vector2.new(0, maxScroll)
        return
    end

    local position = GetNodePosition(run, current, ExpeditionRules.GetNode(run, current))
    local target = position[2] * canvasHeight - windowHeight * 0.7

    scroll.CanvasPosition = Vector2.new(0, math.clamp(target, 0, maxScroll))
end

-- The King's health beside his portrait, the bar split into one segment per point of max health
local function DrawKingCard(run)
    local card = runPanel.KingCard
    local bar = card.HealthBar

    card.HealthText.Text = string.format("Health %d/%d", run.Health, run.MaxHealth)
    -- The class the King has equipped for the run's fights
    local classText = card:FindFirstChild("ClassText")
    if classText then
        local _, className = GetRunLoadout(run)
        classText.Text = "Class: " .. ClassConfig.GetDisplayName(className)
    end
    bar.Fill.Size = UDim2.fromScale(math.clamp(run.Health / run.MaxHealth, 0, 1), 1)
    bar.Fill.BackgroundColor3 = HEALTH_FILL_COLOR

    if bar:GetAttribute("Dividers") == run.MaxHealth then return end
    bar:SetAttribute("Dividers", run.MaxHealth)

    for _, child in ipairs(bar:GetChildren()) do
        if child.Name == "Divider" then
            child:Destroy()
        end
    end

    for i = 1, run.MaxHealth - 1 do
        local divider = Instance.new("Frame")
        divider.Name = "Divider"
        divider.BorderSizePixel = 0
        divider.BackgroundColor3 = HEALTH_DIVIDER_COLOR
        divider.AnchorPoint = Vector2.new(0.5, 0)
        divider.Position = UDim2.fromScale(i / run.MaxHealth, 0)
        divider.Size = UDim2.new(0, 1, 1, 0)
        divider.ZIndex = bar.Fill.ZIndex + 1
        divider.Parent = bar
    end
end

local function FormatDamage(value)
    return value % 1 == 0 and string.format("%d", value) or string.format("%.1f", value)
end

-- The equipped shotgun's damage at each tile of range, close to far, with the run's bonus in it and shown after
local function DrawShotgunRow(run, upgrades)
    local shotgunName = GetRunLoadout(run)
    if not ShotgunRules.GetWeapon(shotgunName) then
        shotgunName = ShotgunConfig.STARTER
    end

    local weapon = ShotgunRules.GetWeapon(shotgunName)
    local damages = {}

    for distance = ShotgunConfig.MIN_RANGE, weapon.MaxRange do
        table.insert(damages, FormatDamage(ShotgunRules.GetDamage(distance, weapon) * weapon.Blasts + upgrades.Damage))
    end

    local row = runPanel.Shotgun
    AtlasImage.SetRect(row.Icon, SpriteConfig.Guns[shotgunName].Rect)
    row.Amount.Text = string.format("%s dmg (%+d)", table.concat(damages, " / "), upgrades.Damage)
end

local function UpdateRunPanel(run)
    local region = ExpeditionRules.GetRegion(run)
    local upgrades = run.Upgrades

    runPanel.Region.Text = string.format("%s  -  %s", ACT_NAMES[run.Act], region.DisplayName)
    runPanel.Mode.Text = (IsParty() and "Co-op " or "") .. (run.Mode == "Elite" and "Elite Expedition" or "Expedition")
    -- Abandoning a party's run means leaving the party
    runPanel.AbandonButton.Label.Text = IsParty() and "Leave Party" or "Abandon"

    DrawKingCard(run)
    runPanel.Silver.Amount.Text = string.format("%d Silver", run.Silver)

    DrawShotgunRow(run, upgrades)
    runPanel.Summons.Amount.Text = string.format("Summons %+d HP  %+d dmg", upgrades.SummonHealth, upgrades.SummonDamage)

    local lines = {}

    if upgrades.Ammo > 0 then
        table.insert(lines, string.format("+%d Gun Maintenance", upgrades.Ammo))
    end

    if upgrades.StartCharge > 0 then
        table.insert(lines, string.format("Start with %d Ultimate", upgrades.StartCharge))
    end

    if upgrades.HealAfterBattle > 0 then
        table.insert(lines, string.format("Heal %d after battles", upgrades.HealAfterBattle))
    end

    if upgrades.Energy < 0 then
        table.insert(lines, string.format("%d max energy", upgrades.Energy))
    end

    if run.Companion then
        table.insert(lines, string.format("Fallen Knight %d/%d", run.Companion.Health, run.Companion.MaxHealth))
    end

    if run.HasCheckpoint then
        table.insert(lines, "Checkpoint saved")
    end

    runPanel.Stats.Text = table.concat(lines, "  ·  ")

    runPanel.Artifacts.Text = string.format("Artifacts %d/%d", #run.Artifacts, ExpeditionConfig.Artifacts.MAX)

    -- One slot per Artifact the run can hold, showing its icon (the name only if it has no icon yet)
    for i = 1, ExpeditionConfig.Artifacts.MAX do
        local slot = runPanel.ArtifactSlots["Slot" .. i]
        local name = run.Artifacts[i]
        local artifact = name and ExpeditionConfig.Artifacts.Pool[name]
        local hasIcon = ExpeditionArt.SetArtifactIcon(slot, name)

        slot.Title.Text = (name and not hasIcon) and (artifact and artifact.DisplayName or name) or ""
        slot.BackgroundTransparency = name and 0 or 0.5
        slot:SetAttribute("Artifact", name)
    end

    local pouch = runPanel.Pouch
    pouch.Gold.Text = string.format("%d Gold", run.Gold)
    pouch.Exp.Text = string.format("%d XP", run.Exp)
end

local function ShowArtifactPrompt(run)
    artifactPrompt.Visible = run.PendingArtifact ~= nil
    if not run.PendingArtifact then return end

    local artifact = ExpeditionConfig.Artifacts.Pool[run.PendingArtifact]
    artifactPrompt.Body.Text = string.format("You found %s, but your Artifacts are full. Replace one, or leave it behind.",
        artifact and artifact.DisplayName or run.PendingArtifact)

    local slots = artifactPrompt.Slots

    for i = 1, ExpeditionConfig.Artifacts.MAX do
        local slot = slots["Slot" .. i]
        local name = run.Artifacts[i]
        local held = name and ExpeditionConfig.Artifacts.Pool[name]

        slot.Visible = name ~= nil
        local hasIcon = ExpeditionArt.SetArtifactIcon(slot, name)
        slot.Label.Text = hasIcon and "" or (held and held.DisplayName or (name or ""))
        slot:SetAttribute("Artifact", name)
    end
end

--BUTTON HOVER--

local HOVER_SCALE = 1.06
local HOVER_TIME = 0.12

-- Encounter buttons grow and light their border on hover, like the camp's cards; a locked choice stays still
local function AddHover(button)
    local scale = button:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
    scale.Parent = button
    button.AutoButtonColor = false

    local stroke = button:FindFirstChildOfClass("UIStroke")
    local strokeColor = stroke and stroke.Color

    local function SetHovered(isHovered)
        TweenService:Create(scale, TweenInfo.new(HOVER_TIME), {Scale = isHovered and HOVER_SCALE or 1}):Play()

        if stroke then
            stroke.Color = isHovered and HIGHLIGHT_COLOR or strokeColor
        end
    end

    button.MouseEnter:Connect(function()
        if button:GetAttribute("Enabled") == false then return end
        SetHovered(true)
    end)
    button.MouseLeave:Connect(function()
        SetHovered(false)
    end)
    button.Activated:Connect(function()
        SetHovered(false)
    end)
    -- A button hidden mid-hover never gets its MouseLeave
    button:GetPropertyChangedSignal("Visible"):Connect(function()
        if not button.Visible then
            scale.Scale = 1
            if stroke then stroke.Color = strokeColor end
        end
    end)
end

--CO-OP VOTE ICONS--

local VOTE_ICON_STROKE = Color3.fromHex("F1D4AC")
local VOTE_ICON_FILL = Color3.fromHex("332A35")

-- A row of voters' avatar headshots hung under a map node or a Mystery choice; an empty list takes it down
local function SetVoteIcons(button, userIds, isNode)
    local row = button:FindFirstChild("VoteIcons")

    if #userIds == 0 then
        if row then
            row:Destroy()
        end
        return
    end

    if not row then
        row = Instance.new("Frame")
        row.Name = "VoteIcons"
        row.BackgroundTransparency = 1
        -- Under a map node; above a choice button, whose note sits underneath it
        row.AnchorPoint = Vector2.new(0.5, isNode and 0 or 1)
        row.Position = UDim2.fromScale(0.5, isNode and 1.02 or -0.06)
        row.Size = isNode and UDim2.fromScale(2.6, 0.62) or UDim2.fromScale(1, 0.55)
        row.ZIndex = button.ZIndex + 2
        row.Interactable = false

        local layout = Instance.new("UIListLayout")
        layout.FillDirection = Enum.FillDirection.Horizontal
        layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Padding = UDim.new(0.02, 0)
        layout.Parent = row

        row.Parent = button
    end

    for _, child in ipairs(row:GetChildren()) do
        if child:IsA("ImageLabel") then
            child:Destroy()
        end
    end

    for index, userId in ipairs(userIds) do
        local icon = Instance.new("ImageLabel")
        icon.Name = tostring(userId)
        icon.LayoutOrder = index
        icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
        icon.Size = UDim2.fromScale(1, 1)
        icon.BackgroundColor3 = VOTE_ICON_FILL
        icon.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48", userId)
        icon.ZIndex = row.ZIndex

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0.5, 0)
        corner.Parent = icon

        local stroke = Instance.new("UIStroke")
        stroke.Color = VOTE_ICON_STROKE
        stroke.Thickness = 1.5
        stroke.Parent = icon

        icon.Parent = row
    end
end

-- Every party vote shown as the voter's avatar under what they voted for: a map node, or a fight-or-leave choice
local function DrawVoteIcons()
    local state = PartyController.State
    local voters = {}

    local function Add(button, userId)
        if not button then return end

        voters[button] = voters[button] or {}
        table.insert(voters[button], userId)
    end

    local function GetChoiceButton(choice)
        for i = 1, MAX_CHOICES do
            local button = mysteryPanel.Choices:FindFirstChild("Choice" .. i)

            if button and button.Visible and button:GetAttribute("Choice") == choice then return button end
        end

        return nil
    end

    if state and state.Started and IsParty() then
        for _, vote in ipairs(state.Votes) do
            local parts = string.split(vote.Key, "|")

            if parts[1] == "Enter" or parts[1] == "Fight" then
                Add(nodeButtons[parts[2]] or nodeButtons[tonumber(parts[2])], vote.UserId)

                -- A fight shown before it starts (Deadman Walking) is voted from its panel's Fight button too
                if parts[1] == "Fight" and mysteryPanel.Visible then
                    Add(GetChoiceButton("Fight"), vote.UserId)
                end
            elseif parts[1] == "Choose" then
                Add(GetChoiceButton(parts[2]), vote.UserId)
            end
        end
    end

    for _, button in pairs(nodeButtons) do
        SetVoteIcons(button, voters[button] or {}, true)
    end

    for i = 1, MAX_CHOICES do
        local button = mysteryPanel.Choices:FindFirstChild("Choice" .. i)

        if button then
            SetVoteIcons(button, voters[button] or {}, false)
        end
    end
end

local function DrawMap()
    local run = GetRun()

    if not run then
        startView.Visible = true
        mapView.Visible = false
        header.Text = "Expedition"
        return
    end

    startView.Visible = false
    mapView.Visible = true
    header.Text = run.Mode == "Elite" and "Elite Expedition" or "Expedition"

    local theme = GetTheme(run)
    local map = ExpeditionRules.GetMap(run)

    BuildPaper(paperLayer, 1, true)
    BuildPaper(legendPaper, 2 / 3)
    ApplyFont(theme)
    UpdateRunPanel(run)

    ClearChildren(routeLayer)
    ClearChildren(nodeLayer)
    nodeButtons = {}
    routeLines = {}
    reachable = GetReachable(run, map)

    local positions = {}

    for nodeId, node in pairs(map.Nodes) do
        positions[nodeId] = NewNodeButton(run, theme, nodeId, node, ExpeditionRules.GetNodeState(run, nodeId))
    end

    for nodeId, node in pairs(map.Nodes) do
        for _, link in ipairs(node.Links) do
            -- The route walked this Act is inked in solid, routes still ahead are dashed, the rest fade back
            local fromIndex = table.find(run.Path, nodeId)
            local isWalked = fromIndex ~= nil and run.Path[fromIndex + 1] == link
            local isAhead = reachable[nodeId] and reachable[link]

            local color = isWalked and theme.Accent or theme.Ink
            local transparency = isWalked and 0 or isAhead and ROUTE_TRANSPARENCY or FAR_ROUTE_TRANSPARENCY
            local thickness = isWalked and WALKED_THICKNESS or isAhead and PATH_THICKNESS or FAR_THICKNESS

            routeLines[nodeId .. ">" .. link] = {
                Frames = DrawPath(positions[nodeId], positions[link], GetNodeSize(node), GetNodeSize(map.Nodes[link]),
                    color, transparency, thickness, not isWalked),
                Color = color,
                Transparency = transparency,
                Thickness = thickness,
            }
        end
    end

    if drawnAct ~= run.Act then
        drawnAct = run.Act
        selectedNode = nil
        task.defer(ScrollToCurrent, run)
    end

    if selectedNode and map.Nodes[selectedNode] then
        SelectNode(selectedNode)
    else
        selectedNode = nil
        info.Text = "Pick a node to travel to"
        rewards.Visible = false
        playButton.Visible = false
    end

    ShowArtifactPrompt(run)
    DrawVoteIcons()
end

local function Redraw()
    if not screen.Enabled then return end

    DrawMap()
end

local function BuildLegend()
    for i, nodeType in ipairs(ExpeditionArt.LEGEND_ORDER) do
        local entry = legendEntryTemplate:Clone()
        entry.Name = nodeType
        entry.LayoutOrder = i
        SetIcon(entry.Icon, nodeType)
        entry.Label.Text = ExpeditionConfig.TypeNames[nodeType]
        entry.Visible = true
        entry.Parent = legendList
    end
end

--BATTLES--

local function StartBattle(nodeId)
    -- A party votes on the fight; the board opens for everyone through PartyFight once it's decided
    if IsParty() then
        startMatch("Expedition", nodeId)
        return
    end

    isInBattle = true
    screen.Enabled = false
    hud.Enabled = true
    startMatch("Expedition", nodeId)
end

--REST--

-- The campfire plays its frames while the Rest Site is open; the Fallen Knight sits by the fire once he has joined
local function ShowRest(run, nodeId)
    local row = ExpeditionArt.RestFireRow[run.Companion and "Knight" or "Party"]
    local frameSize = ExpeditionArt.REST_FIRE_FRAME

    encounterNode = nodeId
    restPanel.Health.Text = string.format("Health %d/%d", run.Health, run.MaxHealth)
    restPanel.Subtitle.Text = run.Mode == "Normal" and "Choosing saves a checkpoint here" or "Elite Expeditions have no checkpoints"

    -- Rest heals a share of the health the King is missing, not of his max health
    local healShare = ExpeditionConfig.Rest.HEAL_MISSING
    if ExpeditionRules.HasArtifact(run, "KingsPillow") then
        healShare += ExpeditionConfig.Artifacts.Pool.KingsPillow.HEAL_MISSING
    end

    local choices = restPanel.Choices
    choices.Rest.Description.Text = string.format("Heal %d%% of your missing health", math.round(healShare * 100))
    choices.GunMaintenance.Label.Text = "Gun Maintenance"
    choices.GunMaintenance.Description.Text = string.format("+%d ammo capacity", GetMaintenanceAmmo((GetRunLoadout(GetRun()))))
    restPanel.Visible = true

    task.spawn(function()
        local frame = 0

        while restPanel.Visible do
            local column = frame % ExpeditionArt.REST_FIRE_COLUMNS
            local line = row + frame // ExpeditionArt.REST_FIRE_COLUMNS
            restFire.ImageRectOffset = Vector2.new(column * frameSize.X, line * frameSize.Y)

            frame = (frame + 1) % ExpeditionArt.REST_FIRE_FRAMES
            task.wait(ExpeditionArt.REST_FIRE_TIME)
        end
    end)
end

--TREASURE--

local function SetSprite(tile, name)
    local size = ExpeditionArt.TREASURE_SPRITE_SIZE
    tile.Sprite.ImageRectOffset = Vector2.new(ExpeditionArt.TREASURE_SPRITES[name] * size, 0)
    tile.Sprite.Visible = true
end

-- Each dig leaves a crater over its whole area, centered on the dug tile; the board clips it at the edges
local function MarkDug(column, row)
    local size = TreasureConfig.SIZE
    local span = TreasureConfig.DIG_SIZE

    local crater = Instance.new("ImageLabel")
    crater.Name = "Crater"
    crater.Image = ExpeditionArt.TREASURE_CRATER
    crater.ResampleMode = Enum.ResamplerMode.Pixelated
    crater.BackgroundTransparency = 1
    crater.AnchorPoint = Vector2.new(0.5, 0.5)
    crater.Position = UDim2.fromScale((column - 0.5) / size, (size - row + 0.5) / size)
    crater.Size = UDim2.fromScale(span / size, span / size)
    crater.ZIndex = tileTemplate.ZIndex - 1
    crater.Interactable = false
    crater.Parent = treasureGrid
end

local function SetDigPreview(column, row)
    for _, tile in ipairs(previewTiles) do
        tile.BackgroundTransparency = 1
    end
    previewTiles = {}

    if not column then return end

    for _, position in ipairs(ExpeditionRules.GetDigTiles(column, row)) do
        local tile = treasureTiles[position[1] .. "," .. position[2]]
        tile.BackgroundTransparency = DIG_PREVIEW_TRANSPARENCY
        table.insert(previewTiles, tile)
    end
end

local function SetDigsLeft(digsLeft)
    treasurePanel.Digs.Text = digsLeft == 1 and "1 dig left" or (digsLeft .. " digs left")
end

-- Row 1 is drawn at the bottom, like the battle board
local function ShowTreasure(run, nodeId, digs)
    encounterNode = nodeId
    ClearChildren(treasureGrid)
    treasureTiles = {}
    previewTiles = {}

    local size = TreasureConfig.SIZE

    local ground = Instance.new("ImageLabel")
    ground.Name = "Ground"
    ground.Image = ExpeditionArt.TREASURE_BOARDS[run.Regions[run.Act]]
    ground.ResampleMode = Enum.ResamplerMode.Pixelated
    ground.BackgroundTransparency = 1
    ground.Size = UDim2.fromScale(1, 1)
    -- Grid lines are drawn on the art, so a smaller board crops whole tiles off the top and right
    local tilePixels = ExpeditionArt.TREASURE_BOARD_TILE_PIXELS
    ground.ImageRectOffset = Vector2.new(0, (ExpeditionArt.TREASURE_BOARD_TILES - size) * tilePixels)
    ground.ImageRectSize = Vector2.one * size * tilePixels
    ground.ZIndex = tileTemplate.ZIndex - 2
    ground.Parent = treasureGrid
    treasureGrid.ClipsDescendants = true

    for column = 1, size do
        for row = 1, size do
            local tile = tileTemplate:Clone()
            tile.Name = column .. "," .. row
            tile.Position = UDim2.fromScale((column - 1) / size, (size - row) / size)
            tile.Size = UDim2.fromScale(1 / size, 1 / size)
            tile.BackgroundColor3 = DIG_PREVIEW_COLOR
            tile.BackgroundTransparency = 1
            tile.BorderSizePixel = 0
            tile.Visible = true

            local sprite = Instance.new("ImageLabel")
            sprite.Name = "Sprite"
            sprite.Image = ExpeditionArt.TREASURE_SPRITE_SHEET
            sprite.ImageRectSize = Vector2.one * ExpeditionArt.TREASURE_SPRITE_SIZE
            sprite.ResampleMode = Enum.ResamplerMode.Pixelated
            sprite.BackgroundTransparency = 1
            sprite.Size = UDim2.fromScale(1, 1)
            sprite.ZIndex = tile.ZIndex
            sprite.Interactable = false
            sprite.Visible = false
            sprite.Parent = tile
            tile.Parent = treasureGrid

            tile.Activated:Connect(function()
                if isDigging or treasurePanel.CloseButton.Visible then return end

                isDigging = true
                ExpeditionRemote:FireServer("Dig", encounterNode, column, row)
            end)

            treasureTiles[tile.Name] = tile
        end
    end

    for _, dug in ipairs(digs) do
        MarkDug(dug[1], dug[2])
    end

    SetDigsLeft(TreasureConfig.DIGS - #digs)
    treasurePanel.Message.Text = string.format("Pick a tile to dig. Each dig uncovers a %dx%d area.", TreasureConfig.DIG_SIZE, TreasureConfig.DIG_SIZE)
    treasurePanel.CloseButton.Visible = false
    treasurePanel.Visible = true
    isDigging = false
end

local function ShowDig(result)
    isDigging = false
    MarkDug(result.Column, result.Row)
    SetDigsLeft(result.DigsLeft)

    if not result.Done then
        treasurePanel.Message.Text = "Nothing here. Keep digging."
        return
    end

    SetDigPreview(nil)
    SetSprite(treasureTiles[result.TreasureColumn .. "," .. result.TreasureRow], "Chest")
end

--SHOP--

local function ShowShop(run, nodeId, stock, isMinsky)
    encounterNode = nodeId
    shopPanel.Title.Text = isMinsky and "Minsky's Market" or "Shop"
    shopPanel.Silver.Text = string.format("%d Silver", run.Silver)

    local items = shopPanel.Items
    stock = stock or {}

    for i = 1, ExpeditionConfig.Shop.INVENTORY_SIZE do
        local card = items["Item" .. i]
        local item = stock[i]

        card.Visible = item ~= nil

        if item then
            local artifact = ExpeditionConfig.Artifacts.Pool[item.Name]
            card.Title.Text = artifact and artifact.DisplayName or item.Name
            card.Body.Text = artifact and artifact.Description or ""

            -- The icon sits under the name and the description moves down to make room for it
            local hasIcon = ExpeditionArt.SetArtifactIcon(card, item.Name, 0.2)
            card.Icon.Position = UDim2.fromScale(0.5, 0.29)
            card.Body.Position = UDim2.fromScale(0.08, hasIcon and 0.4 or 0.22)
            card.Body.Size = UDim2.fromScale(0.84, hasIcon and 0.36 or 0.5)
            card.BuyButton.Label.Text = item.Sold and "Sold" or string.format("%d Silver", item.Price)
            card.BuyButton:SetAttribute("Enabled", not item.Sold and run.Silver >= item.Price)
            card.BuyButton.Label.TextColor3 = (not item.Sold and run.Silver >= item.Price) and HIGHLIGHT_COLOR or LOCKED_TEXT_COLOR
        end
    end

    -- Everything worth selling is already in the run's Artifacts
    shopPanel.Empty.Text = "The shelves are bare. You already carry everything they had."
    shopPanel.Empty.Visible = #stock == 0
    shopPanel.Visible = true
end

--ENCOUNTERS--

-- Transparency, then how long it holds, as the Fallen Knight's eye flickers on like he's waking up
local EYE_FLICKER = {{0.4, 0.06}, {1, 0.14}, {0.6, 0.06}, {1, 0.3}}
local EYE_WAKE_HOLD = 1.4

local function PlayEyeGlow()
    eyeGlow.ImageTransparency = 1
    task.wait(0.4)

    for _, step in ipairs(EYE_FLICKER) do
        eyeGlow.ImageTransparency = step[1]
        task.wait(step[2])
    end

    Tween(eyeGlow, 0.35, {ImageTransparency = 0})
    task.wait(0.35 + EYE_WAKE_HOLD)

    Tween(mysteryFade, 0.5, {BackgroundTransparency = 0})
    task.wait(0.5)
end

local function ShowEncounter(run, data)
    local text = ENCOUNTER_TEXT[data.Name]
    if not text then return end

    encounterName = data.Name
    encounterNode = data.Node
    isEncounterBusy = false

    mysteryBackground.Image = ExpeditionArt.MysteryBackgrounds[data.Name] or ExpeditionArt.FALLBACK_BACKGROUND
    mysteryPanel.Title.Text = text.Title
    mysteryPanel.Body.Text = text.Body
    mysteryPanel.Body.Size = UDim2.new(mysteryPanel.Body.Size.X, UDim.new(mysteryPanel.Body:GetAttribute("PromptHeight") or mysteryPanel.Body.Size.Y.Scale, 0))
    mysteryPanel.Health.Text = string.format("Health %d/%d    %d Silver", run.Health, run.MaxHealth, run.Silver)
    mysteryPanel.CloseButton.Visible = false
    mysteryPanel.Choices.Visible = true
    mysteryFade.BackgroundTransparency = 1
    eyeGlow.ImageTransparency = 1
    for name, label in pairs(mysteryAnimations) do
        label.Visible = name == data.Name
    end

    for i = 1, MAX_CHOICES do
        local button = mysteryPanel.Choices["Choice" .. i]
        local choice = text.Choices[i]

        button.Visible = choice ~= nil

        if choice then
            -- An ambush's fight is already decided by the server
            local canChoose, reason = true, nil

            if choice[1] ~= "Fight" then
                canChoose, reason = ExpeditionRules.CanChoose(run, data.Name, choice[1], choice[4])
            end

            button.Label.Text = choice[2]
            button.Label.TextColor3 = canChoose and HIGHLIGHT_COLOR or LOCKED_TEXT_COLOR
            button:SetAttribute("Choice", choice[1])
            button:SetAttribute("Extra", choice[4])
            button:SetAttribute("Enabled", canChoose == true)
            button.Note.Text = canChoose and choice[3] or (reason or "")
        end
    end

    mysteryPanel.Visible = true

    local animation = ExpeditionArt.MysteryAnimations[data.Name]

    if animation then
        local label = mysteryAnimations[data.Name]

        task.spawn(function()
            local frame = 0
            local size = animation.Frame

            while mysteryPanel.Visible and encounterName == data.Name do
                label.ImageRectOffset = Vector2.new(frame % animation.Columns * size.X, frame // animation.Columns * size.Y)
                frame = (frame + 1) % animation.Frames
                task.wait(animation.Time)
            end
        end)
    end
end

local function ChooseEncounter(index)
    local button = mysteryPanel.Choices["Choice" .. index]
    if not button:GetAttribute("Enabled") or mysteryPanel.CloseButton.Visible or isEncounterBusy then return end

    local choice = button:GetAttribute("Choice")

    if choice == "Fight" then
        mysteryPanel.Visible = false
        StartBattle(encounterNode)
        return
    end

    -- A party votes on whether to fight; the vote can still change, so the panel stays as it is until one wins
    if IsParty() and ExpeditionConfig.Coop.VOTED_ENCOUNTERS[encounterName] then
        ExpeditionRemote:FireServer("Choose", encounterNode, choice, button:GetAttribute("Extra"))
        return
    end

    if choice == "Challenge" then
        isEncounterBusy = true
        mysteryPanel.Choices.Visible = false

        -- The Fallen Knight wakes before his fight
        if encounterName == "FallenKnight" then
            PlayEyeGlow()
        end
    end

    ExpeditionRemote:FireServer("Choose", encounterNode, choice, button:GetAttribute("Extra"))
end

-- What an encounter choice did, shown in its panel before it closes
local function DescribeEncounter(summary)
    local name = summary.Encounter
    local choice = summary.Choice

    if name == "Gunsmith" then
        return choice == "Upgrade" and "Your shotgun hits harder. +1 damage." or "You leave the gunsmith behind."
    elseif name == "Altar" then
        if choice == "Blood" then return "The altar drinks your blood. +2 max health." end
        if choice == "Royal" then return "The altar accepts your sacrifice. +2 shotgun damage." end
        return "You walk away from the altar."
    elseif name == "Barracks" then
        return choice == "Armor" and "Your pieces will march in reinforced armor." or "Your pieces will strike harder."
    elseif name == "Doctor" then
        return choice == "Treatment" and "The doctor patches you up. Health restored." or "The doctor's tonic leaves you stronger."
    elseif name == "HolyRook" then
        if choice == "Leave" then return "You leave the statue untouched." end
        return choice == "Power" and "Power surges through you, at a cost." or "A calm settles over you, at a cost."
    elseif name == "Gambler" then
        if choice == "Wager" then
            return summary.Won and string.format("You win! +%d %s.", summary.Wager, summary.Currency) or string.format("You lose %d %s.", summary.Wager, summary.Currency)
        end
        return "You walk away with your coin."
    elseif name == "FallenKnight" then
        return "You walk on, leaving the Knight to his throne."
    elseif name == "HauntedMansion" then
        return "You leave the mansion to its ghosts."
    elseif name == "DangerousPayload" then
        return string.format("You leave the payload to the hunters. -%d Gold.", summary.LostGold or 0)
    elseif name == "Ambush" then
        return string.format("You break through the ambush. -%d health.", MysteryConfig.Ambush.DAMAGE)
    end

    return ""
end

--RESULTS--

local function GetRewardLines(summary)
    local lines = {}

    if summary.Failed then
        table.insert(lines, "The payload was destroyed. No reward.")
    elseif summary.Victory then
        if summary.Gold > 0 or summary.Exp > 0 or summary.Silver > 0 then
            table.insert(lines, string.format("+%d Gold  +%d XP  +%d Silver", summary.Gold, summary.Exp, summary.Silver))
        end

        if summary.Companion then
            table.insert(lines, "The Fallen Knight joins your Expedition")
        end

        if summary.Artifact then
            local artifact = ExpeditionConfig.Artifacts.Pool[summary.Artifact]
            table.insert(lines, "Artifact found: " .. (artifact and artifact.DisplayName or summary.Artifact))
        end

        if summary.ExpeditionComplete then
            table.insert(lines, string.format("Expedition complete! Pouch opened: +%d Gold  +%d XP", summary.PaidGold, summary.PaidExp))
        elseif summary.ActComplete then
            table.insert(lines, string.format("%s complete. Next: %s", ACT_NAMES[summary.Act], ExpeditionConfig.Regions[summary.NextRegion].DisplayName))
        end
    elseif summary.Checkpoint then
        table.insert(lines, "Back to your last Rest Site")
    else
        table.insert(lines, "Expedition lost. Everything in the pouch is gone.")
    end

    -- A co-op party moves on once everyone has made their own choice here
    if summary.Waiting then
        table.insert(lines, "Waiting for the rest of the party.")

        if summary.Type == "Shop" then
            table.insert(lines, "Click the Shop on the map to go back in.")
        end
    end

    return lines
end

--LOOT--

-- The Rewards text shrinks to make room for an Elite's drop
local LOOT_REWARDS_HEIGHT = 0.08
local rewardsHeight = nil

local function SetLootTaken(isTaken)
    isLootTaken = isTaken
    resultLoot.TakeButton.Label.Text = isTaken and "Taken" or "Take"
    resultLoot.TakeButton:SetAttribute("Enabled", not isTaken)
end

-- An Elite's Artifact waits on the result screen: take it, or leave it behind by continuing
local function ShowLoot(summary)
    local name = summary.Loot
    resultLoot.Visible = name ~= nil
    resultRewards.Size = UDim2.new(resultRewards.Size.X, UDim.new(name and LOOT_REWARDS_HEIGHT or rewardsHeight, 0))
    if not name then return end

    local artifact = ExpeditionConfig.Artifacts.Pool[name]
    resultLoot.Item:SetAttribute("Artifact", name)
    ExpeditionArt.SetArtifactIcon(resultLoot.Item, name)
    resultLoot.Title.Text = artifact and artifact.DisplayName or name
    resultLoot.Hint.Text = summary.LootFull and "Artifacts full: taking it swaps one out" or "Hover to read it"
    SetLootTaken(false)
end

local function ShowNotice(title, body)
    noticePanel.Title.Text = title
    noticePanel.Body.Text = body
    noticePanel.Visible = true
end

local function ShowResult(summary)
    local lines = GetRewardLines(summary)

    -- Battle results show over the board
    if hud.Enabled then
        isPartyRunOver = IsParty() and (summary.ExpeditionComplete or not summary.Victory and not summary.Checkpoint)
        resultTitle.Text = summary.Failed and "Payload Lost" or summary.Victory and "Victory!" or "Defeat"
        resultRewards.Text = table.concat(lines, "\n")
        ShowLoot(summary)
        resultOverlay.Visible = true
        return
    end

    -- An encounter's penalty killed the King
    if not summary.Victory then
        mysteryPanel.Visible = false
        restPanel.Visible = false
        treasurePanel.Visible = false
        ShowNotice("Defeat", table.concat(lines, "\n"))
        return
    end

    if summary.Type == "Rest" then
        restPanel.Visible = false
        local text = string.format(REST_TEXT[summary.Choice], summary.Choice == "Rest" and (summary.Healed or 0) or GetMaintenanceAmmo((GetRunLoadout(GetRun()))))
        ShowNotice("Rest Site", text .. (summary.Checkpoint and "\nCheckpoint saved." or ""))
    elseif summary.Type == "Shop" then
        shopPanel.Visible = false

        -- In a party, the others may still be shopping; the notice says how to go back in
        if summary.Waiting then
            ShowNotice("Shop", table.concat(lines, "\n"))
        end
    elseif summary.Encounter == "Treasure" then
        local title = summary.Found and "Treasure found!" or "No luck. A few coins for your trouble."
        treasurePanel.Message.Text = title .. "\n" .. table.concat(lines, "\n")
        treasurePanel.CloseButton.Visible = true
    else
        local body = mysteryPanel.Body
        if not body:GetAttribute("PromptHeight") then
            body:SetAttribute("PromptHeight", body.Size.Y.Scale)
        end
        body.Size = UDim2.new(body.Size.X, UDim.new(RESULT_BODY_HEIGHT, 0))
        body.Text = DescribeEncounter(summary) .. "\n" .. table.concat(lines, "\n")
        mysteryPanel.Choices.Visible = false
        mysteryPanel.CloseButton.Visible = true
    end
end

local function OnEncounter(data)
    local run = GetRun()
    if not run then return end

    selectedNode = data.Node

    if data.Kind == "Rest" then
        ShowRest(run, data.Node)
    elseif data.Kind == "Shop" then
        ShowShop(run, data.Node, data.Stock, data.Minsky)
    elseif data.Name == "Treasure" then
        ShowTreasure(run, data.Node, data.Digs or {})
    elseif data.Fight and not SHOWS_BEFORE_FIGHT[data.Name] then
        -- Coming back to a fight already picked goes straight into it
        StartBattle(data.Node)
    else
        ShowEncounter(run, data)
    end
end

local function ShowPreview(seed)
    local region = previewRegions[previewIndex]
    local act = ExpeditionConfig.Regions[region].Act

    previewRun = ExpeditionRules.NewRun("Normal", Random.new(seed))
    previewRun.Act = act
    previewRun.Regions[act] = region
    previewRun.Seeds[act] = seed
    previewRun.Points = ExpeditionRules.GetStartPoints("Normal", act)

    devBar.Region.Text = ExpeditionConfig.Regions[region].DisplayName
    devBar.Visible = true
    devMapsButton.Visible = false
    devEncountersButton.Visible = false
    runPanel.AbandonButton.Visible = false

    drawnAct = nil
    selectedNode = nil
    DrawMap()
end

local function ExitPreview()
    if not previewRun then return end

    previewRun = nil
    devBar.Visible = false
    devMapsButton.Visible = true
    devEncountersButton.Visible = true
    runPanel.AbandonButton.Visible = true

    drawnAct = nil
    selectedNode = nil
    DrawMap()
end

local function NewPreviewSeed()
    return Random.new():NextInteger(1, 2 ^ 30)
end

local function InitDevMaps(root)
    devMapsButton = root:WaitForChild("DevMapsButton")
    devBar = root:WaitForChild("MapView"):WaitForChild("DevBar")

    if not DevConfig.IsDev(Players.LocalPlayer) then
        devMapsButton:Destroy()
        devBar:Destroy()
        devMapsButton = nil
        devBar = nil
        return
    end

    for _, actConfig in ipairs(ExpeditionConfig.Acts) do
        for _, region in ipairs(actConfig.Pool) do
            table.insert(previewRegions, region)
        end
    end

    devMapsButton.Visible = true

    devMapsButton.Activated:Connect(function()
        ShowPreview(NewPreviewSeed())
    end)

    devBar.PrevButton.Activated:Connect(function()
        previewIndex = (previewIndex - 2) % #previewRegions + 1
        ShowPreview(NewPreviewSeed())
    end)

    devBar.NextButton.Activated:Connect(function()
        previewIndex = previewIndex % #previewRegions + 1
        ShowPreview(NewPreviewSeed())
    end)

    devBar.RerollButton.Activated:Connect(function()
        ShowPreview(NewPreviewSeed())
    end)

    devBar.ExitButton.Activated:Connect(ExitPreview)
end

-- Every encounter the dev panel can open, in order: {name sent to the server, label, what kind it is}
local function GetDevEncounters()
    local encounters = {
        {"Battle", "Battle", "Battle"},
        {"Elite", "Elite Battle", "Battle"},
        {"Boss", "Boss Battle", "Battle (region's Boss)"},
    }

    for _, name in ipairs(MysteryConfig.ENCOUNTERS) do
        local text = ENCOUNTER_TEXT[name]
        table.insert(encounters, {name, text and text.Title or "Treasure Hunt", "Mystery"})
    end

    local regional = {}

    for name, exclusive in pairs(ExpeditionConfig.Exclusives) do
        local region = ExpeditionConfig.Regions[exclusive.Region]
        table.insert(regional, {name, ENCOUNTER_TEXT[name].Title, "Regional: " .. region.DisplayName, region.Act})
    end

    table.sort(regional, function(a, b)
        if a[4] ~= b[4] then return a[4] < b[4] end
        return a[2] < b[2]
    end)

    table.move(regional, 1, #regional, #encounters + 1, encounters)
    table.insert(encounters, {"Rest", "Rest Site", "Rest"})
    table.insert(encounters, {"Shop", "Shop", "Shop"})
    table.insert(encounters, {"MinskyMarket", "Minsky's Market", "Shop"})

    return encounters
end

-- Dev only: opens any encounter straight away on the run's next node, for playtesting
local function InitDevEncounters(root)
    devEncountersButton = root:WaitForChild("DevEncountersButton")
    local panel = root:WaitForChild("DevEncountersPanel")

    if not DevConfig.IsDev(Players.LocalPlayer) then
        devEncountersButton:Destroy()
        panel:Destroy()
        devEncountersButton = nil
        return
    end

    local list = panel:WaitForChild("List")
    local template = panel:WaitForChild("EncounterTemplate")

    for order, encounter in ipairs(GetDevEncounters()) do
        local button = template:Clone()
        button.Name = encounter[1]
        button.LayoutOrder = order
        button.Label.Text = encounter[2]
        button.Kind.Text = encounter[3]
        button.Visible = true
        button.Parent = list

        button.Activated:Connect(function()
            panel.Visible = false

            if not GetRun() then
                ShowNotice("Dev Encounters", "Start an Expedition first.")
                return
            end

            ExpeditionRemote:FireServer("DevOpen", encounter[1])
        end)
    end

    devEncountersButton.Visible = true

    devEncountersButton.Activated:Connect(function()
        panel.Visible = not panel.Visible
    end)

    panel:WaitForChild("CloseButton").Activated:Connect(function()
        panel.Visible = false
    end)
end

-- Treasure Hunt: a shovel follows the mouse over the dig board in place of the system cursor
local function InitShovelCursor(screen)
    local shovel = Instance.new("ImageLabel")
    shovel.Name = "ShovelCursor"
    shovel.Image = ExpeditionArt.SHOVEL_CURSOR
    shovel.ResampleMode = Enum.ResamplerMode.Pixelated
    shovel.BackgroundTransparency = 1
    shovel.Size = UDim2.fromOffset(ExpeditionArt.SHOVEL_SIZE, ExpeditionArt.SHOVEL_SIZE)
    shovel.AnchorPoint = ExpeditionArt.SHOVEL_TIP
    shovel.ZIndex = 100
    shovel.Interactable = false
    shovel.Visible = false
    shovel.Parent = screen

    local hoveredDig = nil

    RunService.RenderStepped:Connect(function()
        -- The shovel is placed from the screen's own corner, while AbsolutePosition is measured below the top bar
        local inset = screen.IgnoreGuiInset and Vector2.zero or GuiService:GetGuiInset()
        local mouse = UserInputService:GetMouseLocation() - inset
        local corner = treasureGrid.AbsolutePosition - screen.AbsolutePosition
        local size = treasureGrid.AbsoluteSize

        local isOver = screen.Enabled and treasurePanel.Visible
            and mouse.X >= corner.X and mouse.X <= corner.X + size.X
            and mouse.Y >= corner.Y and mouse.Y <= corner.Y + size.Y

        if isOver ~= shovel.Visible then
            shovel.Visible = isOver
            UserInputService.MouseIconEnabled = not isOver
        end

        local column, row = nil, nil

        if isOver then
            shovel.Position = UDim2.fromOffset(mouse.X, mouse.Y)

            if not isDigging and not treasurePanel.CloseButton.Visible then
                local size = TreasureConfig.SIZE
                local scale = (mouse - corner) / treasureGrid.AbsoluteSize
                column = math.clamp(math.floor(scale.X * size) + 1, 1, size)
                row = math.clamp(size - math.floor(scale.Y * size), 1, size)
            end
        end

        local hovered = column and (column .. "," .. row)
        if hovered ~= hoveredDig then
            hoveredDig = hovered
            SetDigPreview(column, row)
        end
    end)
end

--CO-OP VOTES--

-- Who has voted for what, and how long the rest have left; or, once someone has made their own choice on the
-- node, who the party is still waiting on
-- The Mystery screen covers the map, so a fight-or-walk-away vote shows its own countdown there
local function UpdateMysteryVoteBar(state)
    if not mysteryVoteBar then return end

    local isVote = state ~= nil and state.Started == true and IsParty() and mysteryPanel.Visible
        and not mysteryPanel.CloseButton.Visible and ExpeditionConfig.Coop.VOTED_ENCOUNTERS[encounterName] == true
    mysteryVoteBar.Visible = isVote

    if not isVote then return end

    local left = state.VoteEnds and math.max(math.ceil(state.VoteEnds - workspace:GetServerTimeNow()), 0)
    mysteryVoteBar.Title.Text = left and string.format("Party vote - %ds left", left) or "Party vote"
    mysteryVoteBar.Votes.Text = string.format("%d of %d voted", #state.Votes, #state.Members)
end

local function UpdatePartyBar()
    local state = PartyController.State
    local isShown = state ~= nil and state.Started == true and IsParty()
    partyBar.Visible = isShown

    DrawVoteIcons()
    UpdateMysteryVoteBar(state)

    if not isShown then return end

    if state.Waiting and #state.Waiting > 0 then
        partyBar.Title.Text = "Waiting for the party"
        partyBar.Votes.Text = "Still choosing: " .. table.concat(state.Waiting, ", ")
        return
    end

    -- Who voted for what shows as avatars under each node or choice; the bar just counts
    partyBar.Votes.Text = string.format("%d of %d voted", #state.Votes, #state.Members)

    local left = state.VoteEnds and math.max(math.ceil(state.VoteEnds - workspace:GetServerTimeNow()), 0)
    partyBar.Title.Text = left and string.format("Party vote - %ds left", left) or "Party vote"
end

-- The party's fight was decided: the board opens for everyone, from wherever they are
local function OnPartyFight()
    mysteryPanel.Visible = false
    restPanel.Visible = false
    treasurePanel.Visible = false
    shopPanel.Visible = false

    ScreenPages.Show(nil)

    isInBattle = true
    hud.Enabled = true
end

function ExpeditionController.Play()
    local run = GetRun()
    if not run or not selectedNode then return end

    -- A fight left midway has to be finished first, from wherever the player clicks
    if run.SavedBattle and not IsParty() then
        StartBattle(run.SavedBattle.Node)
        return
    end

    local node = ExpeditionRules.GetNode(run, selectedNode)
    if not node then return end

    if ExpeditionRules.IsBattle(node.Type) then
        StartBattle(selectedNode)
        return
    end

    ExpeditionRemote:FireServer("Enter", selectedNode)
end

-- Leaving a battle through the in-game Menu goes to the main menu; the run stays saved for later
function ExpeditionController.LeaveBattle()
    isInBattle = false
end

-- Brings the player back to the map after a battle from it
function ExpeditionController.ReturnToMap()
    if not isInBattle then return end

    isInBattle = false
    menu.Enabled = false
    screen.Enabled = true
end

local init = false
function ExpeditionController.Init(startMatchCallback, leaveMatchCallback)
    if init then return end
    init = true

    startMatch = startMatchCallback
    leaveMatch = leaveMatchCallback

    local playerGui = Players.LocalPlayer.PlayerGui
    menu = playerGui:WaitForChild("MainMenu")
    hud = playerGui:WaitForChild("GameHUD")
    screen = playerGui:WaitForChild("ExpeditionScreen")
    singleplayer = playerGui:WaitForChild("SingleplayerScreen")

    local root = screen:WaitForChild("Root")
    header = root:WaitForChild("Header")

    startView = root:WaitForChild("StartView")

    for _, mode in ipairs(ExpeditionConfig.MODES) do
        startView:WaitForChild(mode .. "Card").Activated:Connect(function()
            ExpeditionRemote:FireServer("Start", mode)
        end)
    end

    mapView = root:WaitForChild("MapView")

    local sheet = mapView:WaitForChild("Sheet")
    scroll = sheet:WaitForChild("Scroll")
    scroll.CanvasSize = UDim2.fromScale(0, CANVAS_HEIGHT)
    canvas = scroll:WaitForChild("Canvas")
    paperLayer = canvas:WaitForChild("Paper")
    routeLayer = canvas:WaitForChild("Routes")
    nodeLayer = canvas:WaitForChild("Nodes")

    legend = mapView:WaitForChild("Legend")
    legendPaper = legend:WaitForChild("Paper")
    legendList = legend:WaitForChild("List")
    legendEntryTemplate = legend:WaitForChild("EntryTemplate")

    local infoBar = mapView:WaitForChild("InfoBar")
    info = infoBar:WaitForChild("Info")
    rewards = infoBar:WaitForChild("Rewards")
    playButton = infoBar:WaitForChild("PlayButton")
    playButton.Activated:Connect(ExpeditionController.Play)

    runPanel = mapView:WaitForChild("RunPanel")
    ArmoryArt.SetIcon(runPanel:WaitForChild("Pouch"):WaitForChild("Icon"), "Pouch")

    -- A white Pawn stands for the run's summons
    local summonIcon = runPanel:WaitForChild("Summons"):WaitForChild("Icon")
    summonIcon.Image = SpriteConfig.ASSET_ID
    summonIcon.ImageRectOffset = Vector2.new(SpriteConfig.Teams.White, SpriteConfig.Pieces.Pawn.Idle)
    summonIcon.ImageRectSize = Vector2.new(SpriteConfig.CELL, SpriteConfig.CELL)
    summonIcon.ResampleMode = Enum.ResamplerMode.Pixelated
    runPanel:WaitForChild("Shotgun")

    local portrait = runPanel:WaitForChild("KingCard"):WaitForChild("PortraitFrame"):WaitForChild("Portrait")
    portrait.Image = SpriteConfig.ASSET_ID
    portrait.ImageRectOffset = Vector2.new(SpriteConfig.Teams.White + PORTRAIT_INSET,
        SpriteConfig.Pieces.King.Idle + SpriteConfig.HeadRows.King)
    portrait.ImageRectSize = Vector2.new(PORTRAIT_SIZE, PORTRAIT_SIZE)

    abandonPanel = root:WaitForChild("AbandonPanel")

    runPanel:WaitForChild("AbandonButton").Activated:Connect(function()
        abandonPanel.Visible = true
    end)

    abandonPanel:WaitForChild("ConfirmButton").Activated:Connect(function()
        abandonPanel.Visible = false
        ExpeditionRemote:FireServer("Abandon")
    end)

    abandonPanel:WaitForChild("CancelButton").Activated:Connect(function()
        abandonPanel.Visible = false
    end)

    noticePanel = root:WaitForChild("NoticePanel")
    noticePanel:WaitForChild("CloseButton").Activated:Connect(function()
        noticePanel.Visible = false
    end)

    artifactPrompt = root:WaitForChild("ArtifactPrompt")

    for i = 1, ExpeditionConfig.Artifacts.MAX do
        local promptSlot = artifactPrompt:WaitForChild("Slots"):WaitForChild("Slot" .. i)

        promptSlot.Activated:Connect(function()
            ArtifactTooltip.Hide()
            ExpeditionRemote:FireServer("Artifact", "Replace", i)
        end)

        ArtifactTooltip.Bind(promptSlot)
        AddHover(promptSlot)
        ArtifactTooltip.Bind(runPanel:WaitForChild("ArtifactSlots"):WaitForChild("Slot" .. i))
    end

    artifactPrompt:WaitForChild("DeclineButton").Activated:Connect(function()
        ExpeditionRemote:FireServer("Artifact", "Decline")
    end)
    AddHover(artifactPrompt.DeclineButton)

    shopPanel = root:WaitForChild("ShopPanel")

    for i = 1, ExpeditionConfig.Shop.INVENTORY_SIZE do
        local buyButton = shopPanel:WaitForChild("Items"):WaitForChild("Item" .. i):WaitForChild("BuyButton")

        buyButton.Activated:Connect(function()
            if not buyButton:GetAttribute("Enabled") then return end
            ExpeditionRemote:FireServer("Buy", encounterNode, i)
        end)
        AddHover(buyButton)
    end

    shopPanel:WaitForChild("LeaveButton").Activated:Connect(function()
        ExpeditionRemote:FireServer("LeaveShop", encounterNode)
    end)
    AddHover(shopPanel.LeaveButton)

    treasurePanel = root:WaitForChild("TreasurePanel")
    treasureGrid = treasurePanel:WaitForChild("Grid")
    tileTemplate = treasurePanel:WaitForChild("TileTemplate")

    treasurePanel:WaitForChild("CloseButton").Activated:Connect(function()
        treasurePanel.Visible = false
    end)
    AddHover(treasurePanel.CloseButton)

    InitShovelCursor(root.Parent)

    nodeTemplate = root:WaitForChild("NodeTemplate")
    dotTemplate = root:WaitForChild("LineTemplate")

    -- Rest Site
    restPanel = playerGui:WaitForChild("RestScreen"):WaitForChild("Root")

    -- The camp covers the whole screen and keeps its shape, cropping whichever edges overflow
    local restScene = restPanel:WaitForChild("Scene")

    local function FitRestScene()
        local size = restPanel.AbsoluteSize
        local width = math.max(size.X, size.Y * ExpeditionArt.REST_ASPECT)
        restScene.Size = UDim2.fromOffset(width, width / ExpeditionArt.REST_ASPECT)
    end

    restPanel:GetPropertyChangedSignal("AbsoluteSize"):Connect(FitRestScene)
    FitRestScene()

    restScene:WaitForChild("Background").Image = ExpeditionArt.REST_BACKGROUND
    restFire = restScene:WaitForChild("Fire")
    restFire.Image = ExpeditionArt.REST_FIRE
    restFire.ImageRectSize = ExpeditionArt.REST_FIRE_FRAME
    local fireRect = ExpeditionArt.REST_FIRE_RECT
    restFire.Position = UDim2.fromScale(fireRect[1], fireRect[2])
    restFire.Size = UDim2.fromScale(fireRect[3], fireRect[4])

    local restChoices = restPanel:WaitForChild("Choices")

    for choice in pairs(REST_TEXT) do
        local card = restChoices:WaitForChild(choice)
        card.Image = ExpeditionArt.REST_CARDS
        card.ImageRectSize = ExpeditionArt.REST_CARD_SIZE
        card.ImageRectOffset = Vector2.new(ExpeditionArt.RestCardOrder[choice] * ExpeditionArt.REST_CARD_SIZE.X, 0)

        local cardScale = card:WaitForChild("UIScale")
        card.MouseEnter:Connect(function()
            TweenService:Create(cardScale, TweenInfo.new(0.12), {Scale = 1.06}):Play()
        end)
        card.MouseLeave:Connect(function()
            TweenService:Create(cardScale, TweenInfo.new(0.12), {Scale = 1}):Play()
        end)

        card.Activated:Connect(function()
            cardScale.Scale = 1
            ExpeditionRemote:FireServer("Choose", encounterNode, choice)
        end)
    end

    restPanel:WaitForChild("CloseButton").Activated:Connect(function()
        restPanel.Visible = false
    end)
    AddHover(restPanel.CloseButton)

    -- Mystery encounters
    mysteryPanel = playerGui:WaitForChild("MysteryScreen"):WaitForChild("Root")

    -- Like the camp, each encounter's art covers the whole screen and keeps its shape
    local mysteryScene = mysteryPanel:WaitForChild("Scene")

    local function FitMysteryScene()
        local size = mysteryPanel.AbsoluteSize
        local width = math.max(size.X, size.Y * ExpeditionArt.MYSTERY_ASPECT)
        mysteryScene.Size = UDim2.fromOffset(width, width / ExpeditionArt.MYSTERY_ASPECT)
    end

    mysteryPanel:GetPropertyChangedSignal("AbsoluteSize"):Connect(FitMysteryScene)
    FitMysteryScene()

    mysteryBackground = mysteryScene:WaitForChild("Background")
    for name, animation in pairs(ExpeditionArt.MysteryAnimations) do
        local label = mysteryScene:WaitForChild(name)
        label.Image = animation.Sheet
        label.ImageRectSize = animation.Frame
        label.Position = UDim2.fromScale(animation.Rect[1], animation.Rect[2])
        label.Size = UDim2.fromScale(animation.Rect[3], animation.Rect[4])
        mysteryAnimations[name] = label
    end

    eyeGlow = mysteryScene:WaitForChild("EyeGlow")
    eyeGlow.Image = ExpeditionArt.EYE_WAKE
    local eyeRect = ExpeditionArt.EYE_RECT
    eyeGlow.Position = UDim2.fromScale(eyeRect[1], eyeRect[2])
    eyeGlow.Size = UDim2.fromScale(eyeRect[3], eyeRect[4])
    mysteryFade = mysteryPanel:WaitForChild("Fade")

    local choices = mysteryPanel:WaitForChild("Choices")

    for i = 1, MAX_CHOICES do
        local choiceButton = choices:WaitForChild("Choice" .. i)

        choiceButton.Activated:Connect(function()
            ChooseEncounter(i)
        end)
        AddHover(choiceButton)
    end

    local function SizeNotes()
        local textSize = math.floor(choices.Choice1.AbsoluteSize.Y * NOTE_TEXT_SCALE)

        for i = 1, MAX_CHOICES do
            choices["Choice" .. i].Note.TextSize = textSize
        end
    end

    choices:GetPropertyChangedSignal("AbsoluteSize"):Connect(SizeNotes)
    SizeNotes()

    mysteryPanel:WaitForChild("CloseButton").Activated:Connect(function()
        mysteryPanel.Visible = false
    end)
    AddHover(mysteryPanel.CloseButton)

    BuildLegend()

    resultOverlay = hud:WaitForChild("ResultOverlay")
    local resultPanel = resultOverlay:WaitForChild("ResultPanel")
    resultTitle = resultPanel:WaitForChild("Title")
    resultRewards = resultPanel:WaitForChild("Rewards")
    rewardsHeight = resultRewards.Size.Y.Scale

    resultLoot = resultPanel:WaitForChild("Loot")
    resultLoot.Visible = false
    ArtifactTooltip.Bind(resultLoot:WaitForChild("Item"))
    AddHover(resultLoot.Item)

    resultLoot:WaitForChild("TakeButton").Activated:Connect(function()
        if isLootTaken then return end

        SetLootTaken(true)
        ExpeditionRemote:FireServer("Loot", "Take")
    end)
    AddHover(resultLoot.TakeButton)

    resultPanel:WaitForChild("ContinueButton").Activated:Connect(function()
        -- Continuing without taking the Elite's drop leaves it behind
        if resultLoot.Visible and not isLootTaken then
            ExpeditionRemote:FireServer("Loot", "Leave")
        end

        resultLoot.Visible = false
        resultOverlay.Visible = false
        leaveMatch()
        hud.Enabled = false
        menu.Enabled = true

        -- A finished co-op run has no map to go back to
        if isPartyRunOver then
            isPartyRunOver = false
            isInBattle = false
            return
        end

        ExpeditionController.ReturnToMap()
    end)

    screen:WaitForChild("BackButton").Activated:Connect(function()
        if previewRun then
            ExitPreview()
        end

        screen.Enabled = false

        -- A co-op party's map was opened from the Multiplayer screen
        if PartyController.State then
            playerGui.MultiplayerScreen.Enabled = true
        else
            singleplayer.Enabled = true
        end
    end)

    ExpeditionRemote.OnClientEvent:Connect(function(action, data)
        if action == "Encounter" then
            OnEncounter(data)
        elseif action == "EncounterFight" then
            mysteryPanel.Visible = false
            StartBattle(data.Node)
        elseif action == "PartyFight" then
            OnPartyFight()
        elseif action == "Dig" then
            ShowDig(data)
        elseif action == "Result" then
            ShowResult(data)
        elseif action == "Started" then
            drawnAct = nil
            selectedNode = nil
        elseif action == "Abandoned" then
            drawnAct = nil
            ShowNotice("Expedition abandoned", "Your pouch and upgrades are gone.")
        end
    end)

    screen:GetPropertyChangedSignal("Enabled"):Connect(function()
        if not screen.Enabled then return end

        drawnAct = nil
        DrawMap()
    end)

    InitDevMaps(root)
    InitDevEncounters(root)

    partyBar = root:WaitForChild("PartyBar")
    mysteryVoteBar = mysteryPanel:FindFirstChild("VoteBar")
    PartyController.OnChanged(UpdatePartyBar)
    ProfileController.OnChanged(UpdatePartyBar)

    -- The vote's countdown ticks while the bar is up
    task.spawn(function()
        while true do
            task.wait(0.5)

            if partyBar.Visible or (mysteryVoteBar and mysteryVoteBar.Visible) then
                UpdatePartyBar()
            end
        end
    end)

    canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(Redraw)
    ProfileController.OnChanged(Redraw)
end

return ExpeditionController
