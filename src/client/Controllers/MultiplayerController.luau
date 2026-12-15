local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local ProgressionConfig = require(ReplicatedStorage.Shared.Player.ProgressionConfig)
local DuelConfig = require(ReplicatedStorage.Shared.Duel.DuelConfig)
local ArmoryArt = require(ReplicatedStorage.Shared.UI.ArmoryArt)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local DuelResult = require(script.Parent.Parent.UI.DuelResult)
local SingleplayerController = require(script.Parent.SingleplayerController)
local PartyController = require(script.Parent.PartyController)
local ScreenPages = require(script.Parent.Parent.UI.ScreenPages)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)

local DuelRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DuelRemote")
local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")
local BossRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BossRemote")

local TEXT_COLOR = Color3.fromHex("E9E3D6")
local MUTED_COLOR = Color3.fromHex("8A8290")
local LOCKED_COLOR = Color3.fromHex("8A8290")
local HOVER_COLOR = Color3.fromHex("F1D4AC")
local DEFAULT_COLOR = Color3.fromHex("9C574B")

-- Seconds a "Sent" or "Declined" note stays on a player's button
local NOTE_TIME = 4

local POSITION_TEXT = {
    Teammate = "Teammate",
    Rival1 = "Rival 1",
    Rival2 = "Rival 2",
}

-- Header text for each view; Back steps to the view listed as its parent
-- Duels first picks 1v1 (DuelsView) or 2v2 (TeamView)
local VIEWS = {
    Hub = {Title = "Multiplayer"},
    ModeView = {Title = "Duels", Parent = "Hub"},
    DuelsView = {Title = "1v1", Parent = "ModeView"},
    TeamView = {Title = "2v2", Parent = "ModeView"},
    ChallengeView = {Title = "Challenge", Parent = "DuelsView"},
    LobbyView = {Title = "2v2 Challenge", Parent = "TeamView"},
    PartyView = {Title = "Co-op Expedition", Parent = "Hub"},
    BossEventsView = {Title = "Boss Events", Parent = "Hub"},
}
-- The party view's header for each kind of party
local PARTY_TITLES = {Expedition = "Co-op Expedition", Siege = "Co-op Siege"}

local screen = nil
local root = nil
local menu = nil
local hud = nil
local queueCard = nil
local queueStatus = nil
local list = nil
local emptyLabel = nil
local template = nil
local invitePanel = nil
local resultOverlay = nil
local lobbyView = nil
local lobbyList = nil
local lobbyEmptyLabel = nil
local surrenderButton = nil
local teammatePanel = nil
local partyView = nil
local partyList = nil
local partyEmptyLabel = nil
local bossList = nil
local bossTemplate = nil
local bossEmptyLabel = nil
-- Whether the party's run had started at its last update, to open the map once when it starts
local wasPartyStarted = false
-- Whether the player was in a party at its last update, to open the party screen once when they join one
local wasInParty = false

local currentView = "Hub"
local isQueued = false
-- Shown under the queue card in place of the usual hint (match found, teleport failed, requeued)
local queueNote = nil
-- Player -> note text shown on their button for a moment
local notes = {}
-- The open invite: {Kind = "Challenge", From} or {Kind = "Lobby", From, Position}
local pendingInvite = nil
-- Latest 2v2 lobby from the server ({Host, Teammate, Rival1, Rival2}), nil when not in one
local lobbyState = nil
-- The empty position the host's next invite fills
local selectedPosition = "Teammate"

-- Duels (quick-match queue and direct challenges), and the start and result of every duel (Practice included)
local MultiplayerController = {}

local function IsUnlocked(player)
    return (player:GetAttribute("Level") or ProgressionConfig.START_LEVEL) >= ProgressionConfig.DUELS_UNLOCK_LEVEL
end

local function ShowView(name)
    currentView = name

    for viewName in pairs(VIEWS) do
        root[viewName].Visible = viewName == name
    end

    local party = PartyController.State
    root.Header.Text = name == "PartyView" and party and PARTY_TITLES[party.Kind] or VIEWS[name].Title
end

local function BindHover(card)
    card.MouseEnter:Connect(function()
        card.UIStroke.Color = HOVER_COLOR
    end)

    card.MouseLeave:Connect(function()
        card.UIStroke.Color = DEFAULT_COLOR
    end)
end

local function SetupCard(card, icon, onActivated)
    ArmoryArt.SetIcon(card.Art.Image, icon)
    BindHover(card)
    card.Activated:Connect(onActivated)
end

-- Duels open at a higher level than the Multiplayer screen itself
local function UpdateDuelsLock(card)
    local isUnlocked = IsUnlocked(Players.LocalPlayer)

    card.Label.Text = isUnlocked and "Duels" or "Duels [Lv " .. ProgressionConfig.DUELS_UNLOCK_LEVEL .. "]"
    card.Label.TextTransparency = isUnlocked and 0 or 0.5
    card.Art.Image.ImageColor3 = isUnlocked and Color3.new(1, 1, 1) or LOCKED_COLOR

    -- The same chains and padlock as the other locked cards, taken off once the level is reached
    local isLockShown = card.Art:FindFirstChild("Lock") ~= nil

    if not isUnlocked and not isLockShown then
        SingleplayerController.AddLock(card.Art)
    elseif isUnlocked and isLockShown then
        for name in pairs(ExpeditionArt.LockColumn) do
            card.Art[name]:Destroy()
        end
    end
end

--BOSS EVENTS--

-- The Expedition map's Boss badge stands in as the card's art
local function SetBossArt(image)
    local tile = ExpeditionArt.NODE_TILE

    image.Image = ExpeditionArt.NODE_ICONS
    image.ImageRectOffset = Vector2.new(ExpeditionArt.NodeOrder.Boss * tile, 0)
    image.ImageRectSize = Vector2.new(tile, tile)
    image.ResampleMode = Enum.ResamplerMode.Pixelated
end

-- Bosses whose event is running, plus every boss for developers to test
local function RefreshBossEvents()
    for _, child in ipairs(bossList:GetChildren()) do
        if child:IsA("GuiButton") then
            child:Destroy()
        end
    end

    local isDev = DevConfig.IsDev(Players.LocalPlayer)
    local shown = 0

    for order, name in ipairs(BossConfig.ORDER) do
        local isActive = BossConfig.IsActive(name)

        if isActive or isDev then
            local button = bossTemplate:Clone()
            button.Name = name
            button.LayoutOrder = order
            button.Label.Text = BossConfig[name].DisplayName
            button.DevTag.Visible = not isActive
            button.Visible = true
            button.Parent = bossList

            BindHover(button)
            button.Activated:Connect(function()
                BossRemote:FireServer("Fight", name)
            end)

            shown += 1
        end
    end

    bossEmptyLabel.Visible = shown == 0
end

--QUEUE--

local function UpdateQueue()
    queueCard.Label.Text = isQueued and "Searching..." or "Global Queue"
    queueStatus.Text = queueNote or (isQueued and (TouchInput.IsTouchDevice() and "Tap" or "Click") .. " again to cancel" or "")
end

local function SetQueueNote(text)
    queueNote = text
    UpdateQueue()

    task.delay(NOTE_TIME, function()
        if queueNote ~= text then return end

        queueNote = nil
        UpdateQueue()
    end)
end

--2V2 LOBBY--

local function IsInLobby(player)
    if not lobbyState then return false end
    if lobbyState.Host == player then return true end

    for position in pairs(POSITION_TEXT) do
        if lobbyState[position] == player then return true end
    end

    return false
end

local function GetLobbyButtonText(player)
    if notes[player] then return notes[player], false end
    if IsInLobby(player) then return "In Lobby", false end
    if lobbyState.Host ~= Players.LocalPlayer then return "Host invites", false end
    if lobbyState[selectedPosition] then return "Pick a slot", false end
    if not IsUnlocked(player) then return "Lv " .. ProgressionConfig.DUELS_UNLOCK_LEVEL, false end
    if player:GetAttribute("InMatch") then return "Busy", false end

    return "Invite", true
end

-- Empty positions can be picked by the host; filled ones show who took them
local function RefreshLobby()
    if not lobbyView or not lobbyState then return end

    local slots = lobbyView.SlotsPanel
    local isHost = lobbyState.Host == Players.LocalPlayer

    slots.HostSlot.Label.Text = "Host: " .. lobbyState.Host.DisplayName

    for position, text in pairs(POSITION_TEXT) do
        local player = lobbyState[position]
        local slot = slots[position .. "Slot"]
        local isSelected = isHost and not player and position == selectedPosition

        slot.Label.Text = text .. ": " .. (player and player.DisplayName or "Empty")
        slot.UIStroke.Color = isSelected and HOVER_COLOR or DEFAULT_COLOR
    end

    lobbyView.PlayersPanel.Title.Text = isHost and "Invite to: " .. POSITION_TEXT[selectedPosition] or "Waiting for the host"

    for _, child in pairs(lobbyList:GetChildren()) do
        if child:IsA("Frame") then
            child:Destroy()
        end
    end

    local count = 0

    for _, player in ipairs(Players:GetPlayers()) do
        if player == Players.LocalPlayer then continue end

        count += 1

        local row = template:Clone()
        row.Name = player.Name
        row.LayoutOrder = count
        row.NameLabel.Text = player.DisplayName
        row.LevelLabel.Text = "Lv " .. (player:GetAttribute("Level") or ProgressionConfig.START_LEVEL)

        local text, canInvite = GetLobbyButtonText(player)
        local button = row.ChallengeButton
        button.Label.Text = text
        button.Label.TextColor3 = canInvite and TEXT_COLOR or MUTED_COLOR

        button.Activated:Connect(function()
            if not lobbyState or not select(2, GetLobbyButtonText(player)) then return end

            DuelRemote:FireServer("LobbyInvite", player, selectedPosition)
            notes[player] = "Sent"
            RefreshLobby()

            task.delay(NOTE_TIME, function()
                if notes[player] ~= "Sent" then return end

                notes[player] = nil
                RefreshLobby()
            end)
        end)

        row.Visible = true
        row.Parent = lobbyList
    end

    lobbyEmptyLabel.Visible = count == 0
end

local function OnLobbyState(state)
    lobbyState = state

    if not state then
        if currentView == "LobbyView" then
            ShowView("TeamView")
        end
        return
    end

    -- The host's pick moves on to the next empty position
    if state[selectedPosition] then
        for _, position in ipairs(DuelConfig.LOBBY_POSITIONS) do
            if not state[position] then
                selectedPosition = position
                break
            end
        end
    end

    if screen.Enabled and currentView ~= "LobbyView" then
        ShowView("LobbyView")
    end

    RefreshLobby()
end

--CO-OP EXPEDITION PARTY--

local function IsInParty(player)
    local state = PartyController.State
    if not state then return false end

    for _, member in ipairs(state.Members) do
        if member.UserId == player.UserId then return true end
    end

    return false
end

local function GetPartyButtonText(player)
    local state = PartyController.State

    if notes[player] then return notes[player], false end
    if IsInParty(player) then return "In Party", false end
    if not PartyController.IsHost() then return "Host invites", false end
    if #state.Members >= ExpeditionConfig.Coop.MAX_PLAYERS then return "Party full", false end
    if player:GetAttribute("InMatch") then return "Busy", false end

    return "Invite", true
end

local function RefreshParty()
    local state = PartyController.State
    if not partyView or not state then return end

    local slots = partyView.SlotsPanel
    local isHost = PartyController.IsHost()

    for index = 1, ExpeditionConfig.Coop.MAX_PLAYERS do
        local member = state.Members[index]
        local slot = slots["Member" .. index .. "Slot"]

        slot.Label.Text = member and (member.Name .. (member.IsHost and " (Host)" or "")) or "Empty"
        slot.Label.TextTransparency = member and 0 or 0.5
    end

    -- Normal or Elite is an Expedition choice; Siege has none
    slots.ModeButton.Visible = state.Kind ~= "Siege"
    slots.ModeButton.Label.Text = "Mode: " .. state.Mode
    slots.ModeButton.Label.TextColor3 = isHost and TEXT_COLOR or MUTED_COLOR
    if currentView == "PartyView" then
        root.Header.Text = PARTY_TITLES[state.Kind] or VIEWS.PartyView.Title
    end
    -- The host starts once a second player has joined; once under way, Start takes anyone back to the run
    local hasPlayers = #state.Members >= ExpeditionConfig.Coop.MIN_PLAYERS
    local canStart = state.Started or (isHost and hasPlayers)

    if state.Started or canStart then
        slots.StartButton.Label.Text = "Start"
    elseif isHost then
        slots.StartButton.Label.Text = string.format("Start (needs %d players)", ExpeditionConfig.Coop.MIN_PLAYERS)
    else
        slots.StartButton.Label.Text = "Waiting for the host"
    end

    slots.StartButton.Label.TextColor3 = canStart and TEXT_COLOR or MUTED_COLOR

    partyView.PlayersPanel.Title.Text = isHost and "Invite players" or "Only the host can invite"

    for _, child in pairs(partyList:GetChildren()) do
        if child:IsA("Frame") then
            child:Destroy()
        end
    end

    local count = 0

    for _, player in ipairs(Players:GetPlayers()) do
        if player == Players.LocalPlayer then continue end

        count += 1

        local row = template:Clone()
        row.Name = player.Name
        row.LayoutOrder = count
        row.NameLabel.Text = player.DisplayName
        row.LevelLabel.Text = "Lv " .. (player:GetAttribute("Level") or ProgressionConfig.START_LEVEL)

        local text, canInvite = GetPartyButtonText(player)
        local button = row.ChallengeButton
        button.Label.Text = text
        button.Label.TextColor3 = canInvite and TEXT_COLOR or MUTED_COLOR

        button.Activated:Connect(function()
            if not PartyController.State or not select(2, GetPartyButtonText(player)) then return end

            PartyController.Send("Invite", player)
            notes[player] = "Sent"
            RefreshParty()

            task.delay(NOTE_TIME, function()
                if notes[player] ~= "Sent" then return end

                notes[player] = nil
                RefreshParty()
            end)
        end)

        row.Visible = true
        row.Parent = partyList
    end

    partyEmptyLabel.Visible = count == 0
end

-- The run starting takes every member to the Expedition map, wherever they were (outside a match); a Siege party's
-- run goes straight to the board (SiegeController)
local function OpenPartyRun()
    if hud.Enabled then return end
    local state = PartyController.State
    if state and state.Kind == "Siege" then return end

    ScreenPages.Show("ExpeditionScreen")
end

-- Joining a party (making one, or accepting an invite) takes the player to its screen from wherever they are
local function OpenPartyView()
    if hud.Enabled then return end

    ScreenPages.Show("MultiplayerScreen")
    ShowView("PartyView")
end

local function OnPartyState(state)
    local isStarted = state ~= nil and state.Started == true
    local isJoining = state ~= nil and not wasInParty

    if isStarted and not wasPartyStarted then
        OpenPartyRun()
    elseif isJoining and not isStarted then
        OpenPartyView()
    end

    wasPartyStarted = isStarted
    wasInParty = state ~= nil

    if not state then
        if currentView == "PartyView" then
            ShowView("Hub")
        end
        return
    end

    if screen.Enabled and currentView ~= "PartyView" and not isStarted then
        ShowView("PartyView")
    end

    RefreshParty()
end

--CHALLENGES--

local function GetButtonText(player)
    if notes[player] then return notes[player], false end
    if not IsUnlocked(player) then return "Lv " .. ProgressionConfig.DUELS_UNLOCK_LEVEL, false end
    if player:GetAttribute("InMatch") then return "Busy", false end

    return "Challenge", true
end

local function SetNote(player, text)
    notes[player] = text
    MultiplayerController.Refresh()

    task.delay(NOTE_TIME, function()
        if notes[player] ~= text then return end

        notes[player] = nil
        MultiplayerController.Refresh()
    end)
end

function MultiplayerController.Refresh()
    RefreshLobby()
    RefreshParty()

    if not list then return end

    for _, child in pairs(list:GetChildren()) do
        if child:IsA("Frame") then
            child:Destroy()
        end
    end

    local count = 0

    for _, player in ipairs(Players:GetPlayers()) do
        if player == Players.LocalPlayer then continue end

        count += 1

        local row = template:Clone()
        row.Name = player.Name
        row.LayoutOrder = count
        row.NameLabel.Text = player.DisplayName
        row.LevelLabel.Text = "Lv " .. (player:GetAttribute("Level") or ProgressionConfig.START_LEVEL)

        local text, canChallenge = GetButtonText(player)
        local button = row.ChallengeButton
        button.Label.Text = text
        button.Label.TextColor3 = canChallenge and TEXT_COLOR or MUTED_COLOR

        button.Activated:Connect(function()
            if not select(2, GetButtonText(player)) then return end

            DuelRemote:FireServer("Challenge", player)
            SetNote(player, "Sent")
        end)

        row.Visible = true
        row.Parent = list
    end

    emptyLabel.Visible = count == 0
end

local function HideInvite()
    pendingInvite = nil
    invitePanel.Visible = false
end

-- Invites only pop up outside of matches; a newer one replaces the last
local function ShowInvite(invite)
    if hud.Enabled then return end

    pendingInvite = invite

    if invite.Kind == "Lobby" then
        invitePanel.Message.Text = string.format("%s invites you to a 2v2 as %s!", invite.From.DisplayName, POSITION_TEXT[invite.Position])
    elseif invite.Kind == "Party" then
        invitePanel.Message.Text = string.format("%s invites you to a co-op %s!", invite.From, invite.PartyKind or "Expedition")
    else
        invitePanel.Message.Text = invite.From.DisplayName .. " challenges you to a duel!"
    end

    invitePanel.Visible = true

    task.delay(DuelConfig.CHALLENGE_TIMEOUT, function()
        if pendingInvite ~= invite then return end

        HideInvite()
    end)
end

local function Respond(isAccepted)
    if not pendingInvite then return end

    if pendingInvite.Kind == "Lobby" then
        DuelRemote:FireServer("LobbyRespond", pendingInvite.From, isAccepted)
    elseif pendingInvite.Kind == "Party" then
        PartyController.Send(isAccepted and "Accept" or "Decline")
    else
        DuelRemote:FireServer("Respond", pendingInvite.From, isAccepted)
    end

    HideInvite()
end

--2V2 MATCH--

local function OnTurnState(state)
    local isShown = state.TeamDuel and state.Phase ~= "Over" and not state.IsOut
    surrenderButton.Visible = isShown == true

    if not isShown then
        teammatePanel.Visible = false
    end
end

local function Surrender()
    BoardRemote:FireServer("Surrender")
    surrenderButton.Label.Text = "Waiting for teammate"
    teammatePanel.Visible = false
end

--MATCHES--

-- Whichever screen the player was on, the duel takes over
local function OnDuelStarted()
    HideInvite()
    isQueued = false
    UpdateQueue()
    lobbyState = nil
    surrenderButton.Label.Text = "Surrender"
    teammatePanel.Visible = false

    ScreenPages.Show(nil)
    hud.Enabled = true
end

-- Uses the match result panel; its Continue button returns to the main menu
local function ShowResult(summary)
    if not hud.Enabled then return end

    DuelResult.Show(resultOverlay, summary)
end

-- Back steps out one view at a time, then back to the main menu
local function Back()
    local parent = VIEWS[currentView].Parent

    if currentView == "LobbyView" then
        DuelRemote:FireServer("LeaveLobby")
    end

    if parent then
        ShowView(parent)
        return
    end

    screen.Enabled = false
    menu.Enabled = true
end

local init = false
function MultiplayerController.Init()
    if init then return end
    init = true

    local playerGui = Players.LocalPlayer.PlayerGui
    menu = playerGui:WaitForChild("MainMenu")
    hud = playerGui:WaitForChild("GameHUD")
    screen = playerGui:WaitForChild("MultiplayerScreen")
    resultOverlay = hud:WaitForChild("ResultOverlay")

    root = screen:WaitForChild("Root")
    template = root:WaitForChild("PlayerTemplate")

    local hub = root:WaitForChild("Hub")
    local modeView = root:WaitForChild("ModeView")
    local duels = root:WaitForChild("DuelsView")
    local teamView = root:WaitForChild("TeamView")
    local challengeView = root:WaitForChild("ChallengeView")
    lobbyView = root:WaitForChild("LobbyView")
    lobbyList = lobbyView:WaitForChild("PlayersPanel"):WaitForChild("List")
    lobbyEmptyLabel = lobbyView.PlayersPanel:WaitForChild("EmptyLabel")

    queueCard = duels:WaitForChild("QueueCard")
    queueStatus = duels:WaitForChild("QueueStatus")

    local bossPanel = root:WaitForChild("BossEventsView"):WaitForChild("Panel")
    bossList = bossPanel:WaitForChild("List")
    bossTemplate = bossPanel:WaitForChild("BossTemplate")
    bossEmptyLabel = bossPanel:WaitForChild("EmptyLabel")

    local bossCard = hub:WaitForChild("BossEventsCard")
    SetBossArt(bossCard.Art.Image)
    BindHover(bossCard)
    bossCard.Activated:Connect(function()
        RefreshBossEvents()
        ShowView("BossEventsView")
    end)

    local playersPanel = challengeView:WaitForChild("PlayersPanel")
    list = playersPanel:WaitForChild("List")
    emptyLabel = playersPanel:WaitForChild("EmptyLabel")

    -- The hub has room for more multiplayer modes next to Duels
    local duelsCard = hub:WaitForChild("DuelsCard")

    SetupCard(duelsCard, "Duels", function()
        if not IsUnlocked(Players.LocalPlayer) then return end

        ShowView("ModeView")
    end)

    UpdateDuelsLock(duelsCard)
    Players.LocalPlayer:GetAttributeChangedSignal("Level"):Connect(function()
        UpdateDuelsLock(duelsCard)
    end)

    -- Co-op Expedition: up to four players run one Expedition together
    partyView = root:WaitForChild("PartyView")
    partyList = partyView:WaitForChild("PlayersPanel"):WaitForChild("List")
    partyEmptyLabel = partyView.PlayersPanel:WaitForChild("EmptyLabel")

    local expeditionCard = hub:WaitForChild("ExpeditionCard")
    SingleplayerController.SetIsland(expeditionCard.Art.Image, 0, ExpeditionArt.IslandColumn.Cliffside)
    BindHover(expeditionCard)

    expeditionCard.Activated:Connect(function()
        if PartyController.State then
            ShowView("PartyView")
            RefreshParty()
            return
        end

        PartyController.Send("Create", "Expedition")
    end)

    local partySlots = partyView:WaitForChild("SlotsPanel")

    partySlots:WaitForChild("ModeButton").Activated:Connect(function()
        local state = PartyController.State
        if not state or not PartyController.IsHost() then return end

        local modes = ExpeditionConfig.MODES
        local index = table.find(modes, state.Mode) or 1
        PartyController.Send("SetMode", modes[index % #modes + 1])
    end)

    partySlots:WaitForChild("StartButton").Activated:Connect(function()
        local state = PartyController.State

        if state and state.Started then
            OpenPartyRun()
            return
        end

        PartyController.Send("Start")
    end)

    partySlots:WaitForChild("LeaveButton").Activated:Connect(function()
        PartyController.Send("Leave")
    end)

    PartyController.OnChanged(OnPartyState)
    PartyController.OnInvited(function(hostName, kind)
        ShowInvite({Kind = "Party", From = hostName, PartyKind = kind})
    end)

    -- Co-op Siege: up to four players hold the base together, from a party like co-op Expedition's. Siege is PC only
    -- until its phone and tablet controls are worked out
    local siegeCard = hub:WaitForChild("SiegeCard")
    ArmoryArt.SetIcon(siegeCard.Art.Image, "SiegeCoop")
    if TouchInput.IsPhoneOrTablet() then
        siegeCard.Art.Image.ImageColor3 = LOCKED_COLOR
        siegeCard.Label.TextTransparency = 0.5
        SingleplayerController.AddLock(siegeCard.Art)
    else
        BindHover(siegeCard)
        siegeCard.Activated:Connect(function()
            if PartyController.State then
                ShowView("PartyView")
                RefreshParty()
                return
            end

            PartyController.Send("Create", "Siege")
        end)
    end

    SetupCard(modeView:WaitForChild("OneCard"), "Duels", function()
        ShowView("DuelsView")
    end)

    SetupCard(modeView:WaitForChild("TwoCard"), "Duels", function()
        ShowView("TeamView")
    end)

    -- The 2v2 queue isn't built yet
    local teamQueueCard = teamView:WaitForChild("QueueCard")
    ArmoryArt.SetIcon(teamQueueCard.Art.Image, "GlobalQueue")
    teamQueueCard.Art.Image.ImageColor3 = LOCKED_COLOR
    teamQueueCard.Label.TextTransparency = 0.5

    SetupCard(queueCard, "GlobalQueue", function()
        DuelRemote:FireServer(isQueued and "LeaveQueue" or "Queue")
    end)

    SetupCard(duels:WaitForChild("ChallengeCard"), "Challenge", function()
        MultiplayerController.Refresh()
        ShowView("ChallengeView")
    end)

    SetupCard(teamView:WaitForChild("ChallengeCard"), "Challenge", function()
        if lobbyState then
            ShowView("LobbyView")
            RefreshLobby()
            return
        end

        DuelRemote:FireServer("CreateLobby")
    end)

    local slots = lobbyView:WaitForChild("SlotsPanel")

    for position in pairs(POSITION_TEXT) do
        slots:WaitForChild(position .. "Slot").Activated:Connect(function()
            if not lobbyState or lobbyState.Host ~= Players.LocalPlayer then return end
            if lobbyState[position] then return end

            selectedPosition = position
            RefreshLobby()
        end)
    end

    slots:WaitForChild("LeaveButton").Activated:Connect(function()
        DuelRemote:FireServer("LeaveLobby")
    end)

    -- The button lives in the info card's Surrender tab; older HUDs still have it on the root
    local hudRoot = hud:WaitForChild("Root")
    local infoCard = hudRoot:FindFirstChild("InfoCard")
    surrenderButton = infoCard and infoCard.SurrenderView.SurrenderButton or hudRoot:WaitForChild("SurrenderButton")
    surrenderButton.Activated:Connect(Surrender)

    teammatePanel = hud:WaitForChild("TeammatePanel")
    teammatePanel:WaitForChild("FightOnButton").Activated:Connect(function()
        teammatePanel.Visible = false
    end)
    teammatePanel:WaitForChild("SurrenderButton").Activated:Connect(Surrender)

    screen:WaitForChild("BackButton").Activated:Connect(Back)

    invitePanel = playerGui:WaitForChild("DuelInvite"):WaitForChild("Panel")
    invitePanel:WaitForChild("AcceptButton").Activated:Connect(function()
        Respond(true)
    end)
    invitePanel:WaitForChild("DeclineButton").Activated:Connect(function()
        Respond(false)
    end)

    -- Opening the screen starts at the hub (or the party, while in one that hasn't set off); leaving it leaves the queue
    screen:GetPropertyChangedSignal("Enabled"):Connect(function()
        if screen.Enabled then
            local party = PartyController.State
            ShowView(party and not party.Started and "PartyView" or "Hub")

            if party then
                RefreshParty()
            end
        elseif not hud.Enabled then
            if isQueued then
                DuelRemote:FireServer("LeaveQueue")
            end

            if lobbyState then
                DuelRemote:FireServer("LeaveLobby")
            end
        end
    end)

    local function WatchPlayer(player)
        player:GetAttributeChangedSignal("Level"):Connect(MultiplayerController.Refresh)
        player:GetAttributeChangedSignal("InMatch"):Connect(MultiplayerController.Refresh)
        MultiplayerController.Refresh()
    end

    Players.PlayerAdded:Connect(WatchPlayer)
    Players.PlayerRemoving:Connect(function(player)
        notes[player] = nil

        if pendingInvite and pendingInvite.From == player then
            HideInvite()
        end

        task.defer(MultiplayerController.Refresh)
    end)

    for _, player in ipairs(Players:GetPlayers()) do
        WatchPlayer(player)
    end

    DuelRemote.OnClientEvent:Connect(function(action, ...)
        if action == "QueueState" then
            isQueued = ...
            UpdateQueue()
        elseif action == "MatchFound" then
            SetQueueNote("Match found! Joining the duel...")
        elseif action == "TeleportFailed" then
            SetQueueNote("Couldn't join the duel. Queue again to retry.")
        elseif action == "Requeued" then
            SetQueueNote("Your rival didn't arrive, so you're back in the queue.")
        elseif action == "Challenged" then
            ShowInvite({Kind = "Challenge", From = ...})
        elseif action == "ChallengeDeclined" then
            SetNote(..., "Declined")
        elseif action == "LobbyState" then
            OnLobbyState(...)
        elseif action == "LobbyInvited" then
            local host, position = ...
            ShowInvite({Kind = "Lobby", From = host, Position = position})
        elseif action == "LobbyDeclined" then
            SetNote(..., "Declined")
        elseif action == "DuelStarted" then
            OnDuelStarted()
        elseif action == "Result" then
            ShowResult(...)
        end
    end)

    BoardRemote.OnClientEvent:Connect(function(action, state)
        if action == "TurnState" then
            OnTurnState(state)
        elseif action == "TeammateLeft" then
            teammatePanel.Visible = true
        elseif action == "SurrenderVote" then
            surrenderButton.Label.Text = "Teammate wants to surrender"
        end
    end)

    ShowView("Hub")
    UpdateQueue()
end

return MultiplayerController
