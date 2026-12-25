local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ProfileController = require(script.Parent.ProfileController)
local PartyController = require(script.Parent.PartyController)
local ScreenPages = require(script.Parent.Parent.UI.ScreenPages)
local ExpeditionRun = require(script.Parent.Expedition.ExpeditionRun)
local ExpeditionUI = require(script.Parent.Expedition.ExpeditionUI)
local RunPanel = require(script.Parent.Expedition.RunPanel)
local RestSite = require(script.Parent.Expedition.RestSite)
local ShopPanel = require(script.Parent.Expedition.ShopPanel)
local TreasureHunt = require(script.Parent.Expedition.TreasureHunt)
local MysteryPanel = require(script.Parent.Expedition.MysteryPanel)
local ResultScreen = require(script.Parent.Expedition.ResultScreen)
local ExpeditionDev = require(script.Parent.Expedition.ExpeditionDev)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)

local ExpeditionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExpeditionRemote")

local MapConfig = ExpeditionConfig.Map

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

-- Fights that start on entering, but show their panel (the ambush, or the encounter's rules) before the board
local SHOWS_BEFORE_FIGHT = {DeadmanWalking = true}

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
local partyBar = nil

local nodeTemplate = nil
local dotTemplate = nil
local legendEntryTemplate = nil

local startMatch = nil
local leaveMatch = nil

local selectedNode = nil
local nodeButtons = {}
-- Set while a battle from this screen is running, so the map comes back afterward
local isInBattle = false
-- The Act whose map was last drawn, so a new Act scrolls back to the bottom
local drawnAct = nil

-- The Expedition map: the Act's branching paper map, picking where to go next, and the panels each node opens
-- (Rest Site, Shop, Treasure Hunt, Mysteries) and their results
local ExpeditionController = {}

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
    ExpeditionUI.ClearChildren(container)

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
    for _, label in ipairs({legend.Title, info, RunPanel.GetRegionLabel()}) do
        label.FontFace = ExpeditionUI.LEGEND_FONT
    end

    legend.Title.TextColor3 = theme.Ink

    -- Entries get a paper-colored outline so they read over the paper's grain
    for _, entry in ipairs(legendList:GetChildren()) do
        if entry:IsA("Frame") then
            entry.Label.FontFace = ExpeditionUI.LEGEND_FONT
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

    local accent = ExpeditionRun.GetTheme(run).Accent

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

    -- Bosses bring their own army
    if node.Type == "Boss" then
        return string.format("%s\n%s", typeName, BossConfig.GetByClass(ExpeditionRules.GetRegion(run).BossClass).DisplayName)
    end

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
    local run = ExpeditionRun.Get()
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
    -- Touch players tap to inspect and press Confront to go, so a stray tap never starts an encounter
    isSelectedPlayable = (state == "Available" or state == "Current") and not run.PendingArtifact and not ExpeditionRun.Preview
    local isTouch = TouchInput.IsTouchDevice()
    playButton.Visible = isSelectedPlayable and isTouch

    if isSelectedPlayable then
        local action = ExpeditionRules.IsBattle(node.Type) and "fight" or state == "Current" and "return" or "enter"
        local isVote = ExpeditionRun.IsParty() and state ~= "Current"

        if isTouch then
            playButton.Label.Text = "Confront"
            info.Text ..= "\nConfront to " .. (isVote and "vote to " or "") .. action
        else
            info.Text ..= "\nClick to " .. (isVote and "vote to " or "") .. action
        end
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
    ExpeditionUI.SetIcon(icon, node.Type)
    icon.ZIndex = 5

    -- Visited nodes are circled in the route's ink, like the King marked his own map
    button.Check.Visible = state == "Cleared"
    button.Check.TextColor3 = theme.Accent
    button.Check.BackgroundTransparency = 1
    button.Check.FontFace = ExpeditionUI.LEGEND_FONT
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

        if isSelectedPlayable and not TouchInput.IsTouchDevice() then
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

--CO-OP VOTES--

-- Every party vote shown as the voter's avatar under what they voted for: a map node, or a fight-or-leave choice
local function DrawVoteIcons()
    local state = PartyController.State
    local voters = {}

    local function Add(button, userId)
        if not button then return end

        voters[button] = voters[button] or {}
        table.insert(voters[button], userId)
    end

    if state and state.Started and ExpeditionRun.IsParty() then
        for _, vote in ipairs(state.Votes) do
            local parts = string.split(vote.Key, "|")

            if parts[1] == "Enter" or parts[1] == "Fight" then
                Add(nodeButtons[parts[2]] or nodeButtons[tonumber(parts[2])], vote.UserId)

                -- A fight shown before it starts (Deadman Walking) is voted from its panel's Fight button too
                if parts[1] == "Fight" and MysteryPanel.IsVisible() then
                    Add(MysteryPanel.GetChoiceButton("Fight"), vote.UserId)
                end
            elseif parts[1] == "Choose" then
                Add(MysteryPanel.GetChoiceButton(parts[2]), vote.UserId)
            end
        end
    end

    for _, button in pairs(nodeButtons) do
        ExpeditionUI.SetVoteIcons(button, voters[button] or {}, true)
    end

    for _, button in ipairs(MysteryPanel.GetChoiceButtons()) do
        ExpeditionUI.SetVoteIcons(button, voters[button] or {}, false)
    end
end

-- Who has voted for what, and how long the rest have left; or, once someone has made their own choice on the
-- node, who the party is still waiting on
local function UpdatePartyBar()
    local state = PartyController.State
    local isShown = state ~= nil and state.Started == true and ExpeditionRun.IsParty()
    partyBar.Visible = isShown

    DrawVoteIcons()
    MysteryPanel.UpdateVoteBar(state)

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

--DRAWING--

local function DrawMap()
    local run = ExpeditionRun.Get()

    if not run then
        startView.Visible = true
        mapView.Visible = false
        header.Text = "Expedition"
        return
    end

    startView.Visible = false
    mapView.Visible = true
    header.Text = run.Mode == "Elite" and "Elite Expedition" or "Expedition"

    local theme = ExpeditionRun.GetTheme(run)
    local map = ExpeditionRules.GetMap(run)

    BuildPaper(paperLayer, 1, true)
    BuildPaper(legendPaper, 2 / 3)
    ApplyFont(theme)
    RunPanel.Update(run)

    ExpeditionUI.ClearChildren(routeLayer)
    ExpeditionUI.ClearChildren(nodeLayer)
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

    RunPanel.ShowArtifactPrompt(run)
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
        ExpeditionUI.SetIcon(entry.Icon, nodeType)
        entry.Label.Text = ExpeditionConfig.TypeNames[nodeType]
        entry.Visible = true
        entry.Parent = legendList
    end
end

--NODES--

local function StartBattle(nodeId)
    -- A party votes on the fight; the board opens for everyone through PartyFight once it's decided
    if ExpeditionRun.IsParty() then
        startMatch("Expedition", nodeId)
        return
    end

    isInBattle = true
    screen.Enabled = false
    hud.Enabled = true
    startMatch("Expedition", nodeId)
end

-- The server opened a node: each kind shows its own panel
local function OnEncounter(data)
    local run = ExpeditionRun.Get()
    if not run then return end

    selectedNode = data.Node

    if data.Kind == "Rest" then
        RestSite.Show(run, data.Node)
    elseif data.Kind == "Shop" then
        ShopPanel.Show(run, data.Node, data.Stock, data.Minsky)
    elseif data.Name == "Treasure" then
        TreasureHunt.Show(run, data.Node, data.Digs or {})
    elseif data.Fight and not SHOWS_BEFORE_FIGHT[data.Name] then
        -- Coming back to a fight already picked goes straight into it
        StartBattle(data.Node)
    else
        MysteryPanel.Show(run, data)
    end
end

local function ShowResult(summary)
    local lines = ResultScreen.GetRewardLines(summary)

    -- Battle results show over the board
    if hud.Enabled then
        ResultScreen.ShowBattle(summary, lines)
        return
    end

    -- An encounter's penalty killed the King
    if not summary.Victory then
        MysteryPanel.Hide()
        RestSite.Hide()
        TreasureHunt.Hide()
        ResultScreen.ShowNotice("Defeat", table.concat(lines, "\n"))
        return
    end

    if summary.Type == "Rest" then
        RestSite.Hide()
        ResultScreen.ShowNotice("Rest Site", RestSite.GetResultText(summary, ExpeditionRun.Get()))
    elseif summary.Type == "Shop" then
        ShopPanel.Hide()

        -- In a party, the others may still be shopping; the notice says how to go back in
        if summary.Waiting then
            ResultScreen.ShowNotice("Shop", table.concat(lines, "\n"))
        end
    elseif summary.Encounter == "Treasure" then
        TreasureHunt.ShowResult(summary, lines)
    else
        MysteryPanel.ShowResult(summary, lines)
    end
end

local function HideEncounters()
    MysteryPanel.Hide()
    RestSite.Hide()
    TreasureHunt.Hide()
    ShopPanel.Hide()
end

-- The party's fight was decided: the board opens for everyone, from wherever they are
local function OnPartyFight()
    HideEncounters()

    ScreenPages.Show(nil)

    isInBattle = true
    hud.Enabled = true
end

function ExpeditionController.Play()
    local run = ExpeditionRun.Get()
    if not run or not selectedNode then return end

    -- A fight left midway has to be finished first, from wherever the player clicks
    if run.SavedBattle and not ExpeditionRun.IsParty() then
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

-- The player accepted a party invite: whatever the run or the last fight had open is put away
function ExpeditionController.LeaveForParty()
    isInBattle = false
    HideEncounters()
    ResultScreen.Dismiss()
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

    nodeTemplate = root:WaitForChild("NodeTemplate")
    dotTemplate = root:WaitForChild("LineTemplate")

    RunPanel.Init(root)
    ShopPanel.Init(root)
    TreasureHunt.Init(root)
    RestSite.Init(playerGui)
    MysteryPanel.Init(playerGui, StartBattle)

    BuildLegend()

    ResultScreen.Init(root, hud, function(isPartyRunOver)
        leaveMatch()
        hud.Enabled = false
        menu.Enabled = true

        -- A finished co-op run has no map to go back to
        if isPartyRunOver then
            isInBattle = false
            return
        end

        ExpeditionController.ReturnToMap()
    end)

    screen:WaitForChild("BackButton").Activated:Connect(function()
        if ExpeditionRun.Preview then
            ExpeditionDev.ExitPreview()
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
            MysteryPanel.Hide()
            StartBattle(data.Node)
        elseif action == "PartyFight" then
            OnPartyFight()
        elseif action == "Dig" then
            TreasureHunt.ShowDig(data)
        elseif action == "Result" then
            ShowResult(data)
        elseif action == "Started" then
            drawnAct = nil
            selectedNode = nil
        elseif action == "Abandoned" then
            drawnAct = nil
            ResultScreen.ShowNotice("Expedition abandoned", "Your pouch and upgrades are gone.")
        end
    end)

    screen:GetPropertyChangedSignal("Enabled"):Connect(function()
        if not screen.Enabled then return end

        drawnAct = nil
        DrawMap()
    end)

    ExpeditionDev.Init(root, function()
        drawnAct = nil
        selectedNode = nil
        DrawMap()
    end)

    partyBar = root:WaitForChild("PartyBar")
    PartyController.OnChanged(UpdatePartyBar)
    ProfileController.OnChanged(UpdatePartyBar)

    -- The vote's countdown ticks while the bar is up
    task.spawn(function()
        while true do
            task.wait(0.5)

            if partyBar.Visible or MysteryPanel.IsVoteBarVisible() then
                UpdatePartyBar()
            end
        end
    end)

    canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(Redraw)
    ProfileController.OnChanged(Redraw)
end

return ExpeditionController
