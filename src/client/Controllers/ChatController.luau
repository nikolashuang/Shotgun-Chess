local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

local TutorialController = require(script.Parent.TutorialController)

local ChatRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ChatRemote")

-- Messages kept per conversation
local MAX_MESSAGES = 100
-- Roblox's own limit on a chat message
local MAX_LENGTH = 200
-- Message text height as a fraction of the panel's height
local TEXT_SCALE = 0.055

local DEFAULT_COLOR = Color3.fromRGB(156, 87, 75)
local OWN_BUBBLE_COLOR = Color3.fromRGB(110, 62, 56)
local OTHER_BUBBLE_COLOR = Color3.fromRGB(51, 42, 53)
local NAME_COLOR = Color3.fromRGB(241, 212, 172)
-- Avatar and username sizes next to someone else's message, against the message text size
local AVATAR_SCALE = 2.4
local AVATAR_GAP = 6
local NAME_SCALE = 0.85
-- Widest a message bubble gets, as a fraction of the message list's width
local BUBBLE_WIDTH = 0.78
local SELECTED_COLOR = Color3.fromRGB(212, 154, 119)

-- Unread badges run down the Chat tab's left edge, centered on it so they sit half on the tab whether it's tucked in
-- or out: where the first sits and the gap between them (fractions of its height)
local BADGE_OFFSET = 0
local BADGE_START = 0.15
local BADGE_SPACING = 0.27
-- Gap between the Chat tab and the chat box beside it
local PANEL_GAP = 8
-- The Chat tab hides off the right edge with only its "Chat" text (sitting at its left tip) poking out, plus this
-- many pixels past the text, and slides fully out on hover or while the chat box is open
local TAB_PEEK_PADDING = 3
local TAB_TWEEN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
-- Unread badges' glow rings pulse out and back
local GLOW_TWEEN = TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

local NO_TEAM_HINT = "You're not on a team.\nTeam chat works with your co-op party or your teammate in a match."

local player = Players.LocalPlayer

local panel = nil
local chatButton = nil
-- One badge per kind of chat on the Chat button: All (red), DMs (orange), Team (green)
local allBadge = nil
local dmBadge = nil
local teamBadge = nil
-- While the tab is tucked in, one plain red dot stands in for all three
local anyBadge = nil
local tabs = nil
local title = nil
local backButton = nil
local messageList = nil
local messageTemplate = nil
local playerList = nil
local playerTemplate = nil
local hint = nil
local input = nil

local allChannel = nil
local teamChannel = nil
-- Other player's UserId -> our DM channel with them, and back
local dmChannelOf = {}
local dmUserOf = {}

-- Conversation key ("All", "Team", "DM<UserId>") -> {{Text, IsSystem}}
local conversations = {}
local unread = {}

-- The open tab ("All", "Team" or "DMs") and, inside DMs, the open conversation's UserId
local isHovered = false

local currentTab = "All"
local currentDM = nil

-- The custom chat box: a button in the bottom right opens it, with All, Team and DMs tabs on top of Roblox's
-- TextChatService (which filters every message); the server sets up the Team and DM channels
local ChatController = {}

local function EscapeRichText(text)
    return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function GetOpenKey()
    if not panel.Visible then return nil end

    if currentTab == "DMs" then
        return currentDM and "DM" .. currentDM or nil
    end

    return currentTab
end

local function GetUnreadTotal(prefix)
    local total = 0

    for key, count in pairs(unread) do
        if not prefix or key:sub(1, #prefix) == prefix then
            total += count
        end
    end

    return total
end

local function IsTabOut()
    return isHovered or panel.Visible
end

local function SetBadge(badge, count)
    badge.Visible = count > 0 and IsTabOut()
    badge.Count.Text = count > 99 and "99+" or tostring(count)
end

local function UpdateBadges()
    local tabCounts = {All = unread.All or 0, Team = unread.Team or 0, DMs = GetUnreadTotal("DM")}

    SetBadge(allBadge, tabCounts.All)
    SetBadge(dmBadge, tabCounts.DMs)
    SetBadge(teamBadge, tabCounts.Team)
    anyBadge.Visible = not IsTabOut() and tabCounts.All + tabCounts.DMs + tabCounts.Team > 0

    -- Shown badges line up from the button's top left corner with no gaps
    local slot = 0
    for _, badge in ipairs({allBadge, dmBadge, teamBadge}) do
        if badge.Visible then
            badge.Position = UDim2.fromScale(BADGE_OFFSET, BADGE_START + slot * BADGE_SPACING)
            slot += 1
        end
    end

    for tabName, count in pairs(tabCounts) do
        local tab = tabs:FindFirstChild(tabName)

        if tab then
            tab.Text = count > 0 and string.format("%s (%d)", tab:GetAttribute("Label"), count) or tab:GetAttribute("Label")
        end
    end
end

local function GetTextSize()
    return math.max(12, math.floor(panel.AbsoluteSize.Y * TEXT_SCALE))
end

-- One row of the conversation, group chat style: the player's own messages in bubbles on the right, everyone
-- else's on the left under their name, and notices from the game centered with no bubble
local function AddMessageLabel(entry, order)
    local row = Instance.new("Frame")
    row.Name = "Message"
    row.BackgroundTransparency = 1
    row.Size = UDim2.fromScale(1, 0)
    row.AutomaticSize = Enum.AutomaticSize.Y
    row.LayoutOrder = order

    local rowLayout = Instance.new("UIListLayout")
    rowLayout.FillDirection = Enum.FillDirection.Horizontal
    rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
    rowLayout.HorizontalAlignment = entry.IsSystem and Enum.HorizontalAlignment.Center
        or entry.IsOwn and Enum.HorizontalAlignment.Right
        or Enum.HorizontalAlignment.Left
    rowLayout.Parent = row

    local bubble = messageTemplate:Clone()
    bubble.Name = "Bubble"
    bubble.Text = entry.Text
    bubble.TextTransparency = entry.IsSystem and 0.35 or 0
    local textSize = GetTextSize()

    bubble.TextXAlignment = entry.IsSystem and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
    bubble.TextSize = textSize
    bubble.Size = UDim2.new()
    bubble.AutomaticSize = Enum.AutomaticSize.XY
    bubble.Visible = true

    local avatarSize = math.floor(textSize * AVATAR_SCALE)
    local maxWidth = messageList.AbsoluteWindowSize.X * BUBBLE_WIDTH
    if entry.Author then
        maxWidth -= avatarSize + AVATAR_GAP
    end

    local widthLimit = Instance.new("UISizeConstraint")
    widthLimit.MaxSize = Vector2.new(math.max(maxWidth, textSize * 4), math.huge)
    widthLimit.Parent = bubble

    if not entry.IsSystem then
        bubble.BackgroundTransparency = 0
        bubble.BackgroundColor3 = entry.IsOwn and OWN_BUBBLE_COLOR or OTHER_BUBBLE_COLOR

        local padding = Instance.new("UIPadding")
        padding.PaddingTop = UDim.new(0, 4)
        padding.PaddingBottom = UDim.new(0, 4)
        padding.PaddingLeft = UDim.new(0, 8)
        padding.PaddingRight = UDim.new(0, 8)
        padding.Parent = bubble

        local outline = Instance.new("UIStroke")
        outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        outline.Color = DEFAULT_COLOR
        outline.Thickness = 1
        outline.Parent = bubble
    end

    if not entry.Author then
        bubble.Parent = row
        row.Parent = messageList
        return
    end

    -- Someone else's message: their avatar on the left, their username over the bubble
    rowLayout.Padding = UDim.new(0, AVATAR_GAP)
    rowLayout.VerticalAlignment = Enum.VerticalAlignment.Top

    local avatar = Instance.new("ImageLabel")
    avatar.Name = "Avatar"
    avatar.BackgroundColor3 = OTHER_BUBBLE_COLOR
    avatar.BorderSizePixel = 0
    avatar.Size = UDim2.fromOffset(avatarSize, avatarSize)
    avatar.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48", entry.Author.UserId)
    avatar.LayoutOrder = 1

    local avatarOutline = Instance.new("UIStroke")
    avatarOutline.Color = DEFAULT_COLOR
    avatarOutline.Thickness = 1
    avatarOutline.Parent = avatar
    avatar.Parent = row

    local column = Instance.new("Frame")
    column.Name = "Column"
    column.BackgroundTransparency = 1
    column.AutomaticSize = Enum.AutomaticSize.XY
    column.Size = UDim2.new()
    column.LayoutOrder = 2

    local columnLayout = Instance.new("UIListLayout")
    columnLayout.Padding = UDim.new(0, 2)
    columnLayout.SortOrder = Enum.SortOrder.LayoutOrder
    columnLayout.Parent = column

    local nameLabel = messageTemplate:Clone()
    nameLabel.Name = "Username"
    nameLabel.Text = EscapeRichText(entry.Author.Name)
    nameLabel.TextColor3 = NAME_COLOR
    nameLabel.TextSize = math.floor(textSize * NAME_SCALE)
    nameLabel.FontFace = Font.new(messageTemplate.FontFace.Family, Enum.FontWeight.Bold)
    nameLabel.Size = UDim2.new()
    nameLabel.AutomaticSize = Enum.AutomaticSize.XY
    nameLabel.TextWrapped = false
    nameLabel.LayoutOrder = 1
    nameLabel.Visible = true
    nameLabel.Parent = column

    bubble.LayoutOrder = 2
    bubble.Parent = column
    column.Parent = row
    row.Parent = messageList
end

local function ScrollToBottom()
    task.defer(function()
        messageList.CanvasPosition = Vector2.new(0, math.max(0, messageList.AbsoluteCanvasSize.Y - messageList.AbsoluteWindowSize.Y))
    end)
end

local function ClearList(list)
    for _, child in ipairs(list:GetChildren()) do
        if child:IsA("GuiObject") and child ~= messageTemplate and child ~= playerTemplate then
            child:Destroy()
        end
    end
end

local function GetDisplayName(userId)
    local other = Players:GetPlayerByUserId(userId)

    return other and other.DisplayName or "Player"
end

local function RefreshPlayerList()
    ClearList(playerList)

    local others = {}
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= player then
            table.insert(others, other)
        end
    end

    table.sort(others, function(a, b)
        local unreadA = unread["DM" .. a.UserId] or 0
        local unreadB = unread["DM" .. b.UserId] or 0
        if unreadA ~= unreadB then return unreadA > unreadB end
        return a.DisplayName:lower() < b.DisplayName:lower()
    end)

    for order, other in ipairs(others) do
        local count = unread["DM" .. other.UserId] or 0
        local row = playerTemplate:Clone()
        row.Name = "Player"
        row.Text = count > 0 and string.format("%s (%d)", other.DisplayName, count) or other.DisplayName
        row.LayoutOrder = order
        row.Visible = true
        row.Parent = playerList

        row.Activated:Connect(function()
            ChatController.OpenDM(other.UserId)
        end)
    end

    if #others == 0 then
        hint.Text = "No one else is in this server."
        hint.Visible = true
    end
end

-- Draws whatever the open tab shows: a conversation, or the DMs player list
local function Refresh()
    local isPlayerList = currentTab == "DMs" and not currentDM
    local isNoTeam = currentTab == "Team" and player:GetAttribute("ChatTeam") == nil

    for _, tab in ipairs(tabs:GetChildren()) do
        if tab:IsA("TextButton") then
            tab.UIStroke.Color = tab.Name == currentTab and SELECTED_COLOR or DEFAULT_COLOR
        end
    end

    backButton.Visible = currentDM ~= nil and currentTab == "DMs"
    hint.Visible = false
    messageList.Visible = not isPlayerList and not isNoTeam
    playerList.Visible = isPlayerList
    input.Parent.Visible = not isPlayerList and not isNoTeam

    if currentTab == "All" then
        title.Text = "All Chat"
    elseif currentTab == "Team" then
        title.Text = "Team Chat"
    elseif currentDM then
        title.Text = GetDisplayName(currentDM)
    else
        title.Text = "Direct Messages"
    end

    if isNoTeam then
        hint.Text = NO_TEAM_HINT
        hint.Visible = true
        return
    end

    if isPlayerList then
        RefreshPlayerList()
        return
    end

    local key = GetOpenKey()
    unread[key] = nil
    UpdateBadges()

    ClearList(messageList)
    for order, entry in ipairs(conversations[key] or {}) do
        AddMessageLabel(entry, order)
    end

    ScrollToBottom()
end

-- isOwn: the player's own messages sit on the right and never count as unread
-- author: {UserId, Name} of whoever sent someone else's message, for their avatar and username
local function AddEntry(key, text, isSystem, isOwn, author)
    local list = conversations[key]
    if not list then
        list = {}
        conversations[key] = list
    end

    local entry = {Text = text, IsSystem = isSystem, IsOwn = isOwn, Author = author}
    table.insert(list, entry)

    if #list > MAX_MESSAGES then
        table.remove(list, 1)
    end

    if GetOpenKey() == key then
        if #list >= MAX_MESSAGES then
            Refresh()
        else
            AddMessageLabel(entry, #list)
            ScrollToBottom()
        end
        return
    end

    if not isSystem and not isOwn then
        unread[key] = (unread[key] or 0) + 1
        UpdateBadges()

        if currentTab == "DMs" and not currentDM and panel.Visible then
            RefreshPlayerList()
        end
    end
end

local function GetConversationKey(channel)
    if channel == allChannel then return "All" end
    if channel == teamChannel then return "Team" end

    local userId = dmUserOf[channel]

    return userId and "DM" .. userId or nil
end

local function TrackDMChannel(channel)
    if not channel:IsA("TextChannel") or not channel.Name:match("^ShotgunDM_") then return end

    local userA = channel:GetAttribute("UserA")
    local userB = channel:GetAttribute("UserB")
    local otherId = userA == player.UserId and userB or userA
    if not otherId then return end

    dmChannelOf[otherId] = channel
    dmUserOf[channel] = otherId

    channel.AncestryChanged:Connect(function()
        if channel.Parent then return end

        dmChannelOf[otherId] = nil
        dmUserOf[channel] = nil
    end)
end

local function OnMessage(message)
    local key = GetConversationKey(message.TextChannel)
    if not key then return end

    local source = message.TextSource
    if not source then return end

    if message.Status ~= Enum.TextChatMessageStatus.Success then
        if source.UserId == player.UserId then
            AddEntry(key, "Your message couldn't be sent.", true)
        end
        return
    end

    local isOwn = source.UserId == player.UserId
    local author = Players:GetPlayerByUserId(source.UserId)

    -- Only other people's messages show who sent them
    local authorInfo = nil
    if not isOwn then
        authorInfo = {UserId = source.UserId, Name = author and author.Name or "Player"}
    end

    AddEntry(key, message.Text, false, isOwn, authorInfo)
end

local function GetOpenChannel()
    if currentTab == "All" then return allChannel end
    if currentTab == "Team" then return teamChannel end

    return currentDM and dmChannelOf[currentDM] or nil
end

local function Send()
    local text = input.Text:match("^%s*(.-)%s*$")
    input.Text = ""
    if text == "" then return end

    local channel = GetOpenChannel()
    if not channel then return end

    task.spawn(function()
        local isSent = pcall(function()
            channel:SendAsync(text)
        end)

        if not isSent then
            local key = GetOpenKey()
            if key then
                AddEntry(key, "Your message couldn't be sent.", true)
            end
        end
    end)
end

local function ShowTab(tabName)
    currentTab = tabName
    currentDM = nil
    Refresh()
end

-- The chat box opens beside the Chat tab on the screen's edge, bottoms lined up
local function PlacePanel()
    panel.Position = UDim2.new(1, -chatButton.AbsoluteSize.X - PANEL_GAP, chatButton.Position.Y.Scale, chatButton.Position.Y.Offset)
end

-- How much of the tucked tab shows: up to the right edge of its sideways "Chat" text, plus padding
local function GetTabPeek()
    local label = chatButton.Label
    local labelCenter = label.AbsolutePosition.X + label.AbsoluteSize.X / 2 - chatButton.AbsolutePosition.X
    -- The label is turned 90 degrees, so the text's height runs across the tab
    local textRight = labelCenter + label.TextBounds.Y / 2

    return math.min(math.ceil(textRight + TAB_PEEK_PADDING), chatButton.AbsoluteSize.X)
end

local function GetTabPosition(isOut)
    local hiddenOffset = isOut and 0 or chatButton.AbsoluteSize.X - GetTabPeek()

    return UDim2.new(1, hiddenOffset, chatButton.Position.Y.Scale, chatButton.Position.Y.Offset)
end

local function SlideTab(isInstant)
    local target = GetTabPosition(IsTabOut())
    UpdateBadges()

    if isInstant then
        chatButton.Position = target
    else
        TweenService:Create(chatButton, TAB_TWEEN, {Position = target}):Play()
    end
end

function ChatController.Open()
    PlacePanel()
    panel.Visible = true
    SlideTab()
    Refresh()
end

function ChatController.Close()
    panel.Visible = false
    input:ReleaseFocus()
    SlideTab()
end

-- Opens the conversation with a player, asking the server for the channel the first time
function ChatController.OpenDM(userId)
    currentTab = "DMs"
    currentDM = userId

    if not dmChannelOf[userId] then
        ChatRemote:FireServer("OpenDM", userId)
    end

    Refresh()
end

-- The chat stays hidden through the session's opening (studio logo, curtains, first-time tutorial) and shows up
-- once the player reaches the main menu with no tutorial curtains left over it; it stays up after that
local function RevealAtMenu(gui)
    local playerGui = player.PlayerGui
    local menu = playerGui:WaitForChild("MainMenu")
    local connections = {}

    local function TryReveal()
        if gui.Enabled or not menu.Enabled then return end
        -- TutorialController's curtain screens
        if playerGui:FindFirstChild("TutorialIntro") or playerGui:FindFirstChild("TutorialOutro") then return end

        gui.Enabled = true

        for _, connection in ipairs(connections) do
            connection:Disconnect()
        end
    end

    -- The menu is already up behind the opening's curtains, so nothing is checked until the opening is over
    TutorialController.OnOpeningDone(function()
        table.insert(connections, menu:GetPropertyChangedSignal("Enabled"):Connect(TryReveal))
        table.insert(connections, playerGui.ChildRemoved:Connect(TryReveal))
        TryReveal()
    end)
end

local init = false
-- isShownNow: the duel place has no main menu or opening, so its chat is up from the start
function ChatController.Init(isShownNow)
    if init then return end
    init = true

    local gui = player.PlayerGui:WaitForChild("ChatGui")
    chatButton = gui:WaitForChild("ChatButton")
    allBadge = chatButton:WaitForChild("AllUnread")
    dmBadge = chatButton:WaitForChild("DMUnread")
    teamBadge = chatButton:WaitForChild("TeamUnread")
    anyBadge = chatButton:WaitForChild("AnyUnread")

    for _, badge in ipairs({allBadge, dmBadge, teamBadge, anyBadge}) do
        local ring = badge:WaitForChild("Glow"):WaitForChild("UIStroke")
        TweenService:Create(ring, GLOW_TWEEN, {Thickness = 7, Transparency = 0.85}):Play()
    end
    panel = gui:WaitForChild("ChatPanel")
    tabs = panel:WaitForChild("Tabs")
    title = panel:WaitForChild("Title")
    backButton = panel:WaitForChild("BackButton")
    messageList = panel:WaitForChild("Messages")
    messageTemplate = messageList:WaitForChild("MessageTemplate")
    playerList = panel:WaitForChild("PlayerList")
    playerTemplate = playerList:WaitForChild("PlayerTemplate")
    hint = panel:WaitForChild("Hint")
    input = panel:WaitForChild("InputRow"):WaitForChild("Input")

    panel.Visible = false
    messageTemplate.Visible = false
    playerTemplate.Visible = false

    local channelFolder = TextChatService:WaitForChild("TextChannels")
    allChannel = channelFolder:WaitForChild("RBXGeneral")
    teamChannel = channelFolder:WaitForChild("ShotgunTeam")

    for _, existingChannel in ipairs(channelFolder:GetChildren()) do
        TrackDMChannel(existingChannel)
    end
    channelFolder.ChildAdded:Connect(TrackDMChannel)

    TextChatService.MessageReceived:Connect(OnMessage)

    ChatRemote.OnClientEvent:Connect(function(action, userId, detail)
        if action == "DMReady" then
            local readyChannel = channelFolder:WaitForChild(detail, 5)
            if readyChannel then
                TrackDMChannel(readyChannel)
            end
        elseif action == "DMFailed" then
            AddEntry("DM" .. userId, detail, true)
        end
    end)

    chatButton.Activated:Connect(function()
        if panel.Visible then
            ChatController.Close()
        else
            ChatController.Open()
        end
    end)

    panel:WaitForChild("CloseButton").Activated:Connect(ChatController.Close)

    backButton.Activated:Connect(function()
        currentDM = nil
        Refresh()
    end)

    for _, tab in ipairs(tabs:GetChildren()) do
        if tab:IsA("TextButton") then
            tab.Activated:Connect(function()
                ShowTab(tab.Name)
            end)
        end
    end

    panel:WaitForChild("InputRow"):WaitForChild("SendButton").Activated:Connect(Send)
    input:GetPropertyChangedSignal("Text"):Connect(function()
        if #input.Text > MAX_LENGTH then
            input.Text = input.Text:sub(1, MAX_LENGTH)
        end
    end)
    -- Enter sends and keeps the box focused, so the next message can be typed straight away
    input.FocusLost:Connect(function(isEnterPressed)
        if not isEnterPressed then return end

        Send()

        task.defer(function()
            if panel.Visible and input.Parent.Visible then
                input:CaptureFocus()
            end
        end)
    end)

    -- Joining or leaving a team swaps the Team tab between its messages and the hint
    player:GetAttributeChangedSignal("ChatTeam"):Connect(function()
        if panel.Visible and currentTab == "Team" then
            Refresh()
        end
    end)

    Players.PlayerAdded:Connect(function()
        if panel.Visible and currentTab == "DMs" and not currentDM then
            RefreshPlayerList()
        end
    end)

    Players.PlayerRemoving:Connect(function(other)
        unread["DM" .. other.UserId] = nil
        UpdateBadges()

        if currentDM == other.UserId then
            currentDM = nil
        end

        if panel.Visible and currentTab == "DMs" then
            Refresh()
        end
    end)

    chatButton:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        PlacePanel()
        SlideTab(true)
    end)
    -- Scaled text settles a frame after a resize, which changes how far the tucked tab pokes out
    chatButton:WaitForChild("Label"):GetPropertyChangedSignal("TextBounds"):Connect(function()
        SlideTab(true)
    end)

    chatButton.MouseEnter:Connect(function()
        isHovered = true
        SlideTab()
    end)
    chatButton.MouseLeave:Connect(function()
        isHovered = false
        SlideTab()
    end)

    panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if panel.Visible then
            Refresh()
        end
    end)

    UpdateBadges()
    SlideTab(true)

    if isShownNow then
        gui.Enabled = true
    else
        gui.Enabled = false
        RevealAtMenu(gui)
    end
end

return ChatController
