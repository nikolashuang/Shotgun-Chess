local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local PLAYER_COLOR = Color3.fromHex("E9E3D6")
local ENEMY_COLOR = Color3.fromHex("C8644F")
local READY_COLOR = Color3.fromHex("F1D4AC")
local DISABLED_COLOR = Color3.fromHex("9C574B")

-- Duel clocks turn red below this many seconds
local LOW_CLOCK = 30

-- Co-op and 2v2: avatars of teammates who ended their turn, in the co-op vote icons' style
local ENDED_ICON_STROKE = Color3.fromHex("F1D4AC")
local ENDED_ICON_FILL = Color3.fromHex("332A35")

local turnLabel = nil
local endTurnButton = nil
local clockLabel = nil
local isMyTurn = false
-- Co-op and 2v2: this player ended their turn but the team is still going, so the button takes it back
local canResume = false
local keyText = nil
-- Row of avatars under End Turn and the UserIds it shows, so it's only rebuilt when they change
local endedRow = nil
local shownEnded = ""

-- Duel clocks as last sent by the server, and when they arrived; nil outside duels
local clocks = nil

local TurnController = {}

local function FormatClock(seconds)
    seconds = math.max(math.ceil(seconds), 0)

    return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- Only the clock of the player whose turn it is runs
local function UpdateClock()
    if not clocks then return end

    local elapsed = time() - clocks.ReceivedAt
    local mine = clocks.Mine - (clocks.Phase == "PlayerTurn" and elapsed or 0)
    local enemy = clocks.Enemy - (clocks.Phase == "EnemyTurn" and elapsed or 0)

    clockLabel.Text = string.format("You %s   |   Rival %s", FormatClock(mine), FormatClock(enemy))
    clockLabel.TextColor3 = (isMyTurn and mine <= LOW_CLOCK) and ENEMY_COLOR or PLAYER_COLOR
end

local function UpdateButtonLabel()
    local text = canResume and "Undo End Turn" or "End Turn"
    endTurnButton.Label.Text = keyText and string.format("%s [%s]", text, keyText) or text
end

local function BuildEndedRow()
    endedRow = Instance.new("Frame")
    endedRow.Name = "EndedTurnIcons"
    endedRow.BackgroundTransparency = 1
    -- Centered on the button's bottom edge, half on the button and half below it, so it stays on screen
    endedRow.AnchorPoint = Vector2.new(0.5, 0.5)
    endedRow.Position = UDim2.fromScale(0.5, 1)
    endedRow.Size = UDim2.fromScale(1, 0.6)
    endedRow.ZIndex = endTurnButton.ZIndex + 1
    endedRow.Interactable = false

    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 6)
    layout.Parent = endedRow

    endedRow.Parent = endTurnButton
end

-- Shows who on the team has ended their turn; a take-back drops them off again
local function SetEndedPlayers(userIds)
    userIds = userIds or {}

    local key = table.concat(userIds, ",")
    if key == shownEnded then return end
    shownEnded = key

    for _, child in ipairs(endedRow:GetChildren()) do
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
        icon.BackgroundColor3 = ENDED_ICON_FILL
        icon.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48", userId)
        icon.ZIndex = endedRow.ZIndex

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0.5, 0)
        corner.Parent = icon

        local stroke = Instance.new("UIStroke")
        stroke.Color = ENDED_ICON_STROKE
        stroke.Thickness = 1.5
        stroke.Parent = icon

        icon.Parent = endedRow
    end
end

local function Update(state)
    isMyTurn = state.Phase == "PlayerTurn"
    canResume = state.CanResume == true

    if state.Clock then
        clocks = {Mine = state.Clock, Enemy = state.EnemyClock, Phase = state.Phase, ReceivedAt = time()}
    else
        clocks = nil
    end

    clockLabel.Visible = clocks ~= nil
    UpdateClock()

    if isMyTurn then
        local held = state.KingCrippled and " - Crippled" or state.KingRooted and " - Rooted" or ""
        turnLabel.Text = string.format("Turn %d%s", state.Turn, held)
        turnLabel.TextColor3 = PLAYER_COLOR
    elseif state.Phase == "Stunned" then
        turnLabel.Text = "Stunned - Turn Skipped"
        turnLabel.TextColor3 = ENEMY_COLOR
    elseif state.Phase == "Countdown" then
        turnLabel.Text = "Starting in " .. state.Countdown
        turnLabel.TextColor3 = READY_COLOR
    elseif state.Phase == "Over" then
        turnLabel.Text = "Match Over"
        turnLabel.TextColor3 = READY_COLOR
    elseif canResume then
        turnLabel.Text = "Waiting for your team"
        turnLabel.TextColor3 = READY_COLOR
    else
        turnLabel.Text = clocks and "Opponent's Turn" or "Enemy Turn"

        -- Warns a stunned player that their next turn will be skipped
        if state.KingStunned then
            turnLabel.Text ..= " - You're Stunned"
        end
        turnLabel.TextColor3 = ENEMY_COLOR
    end

    SetEndedPlayers(state.EndedTurn)

    local isUsable = isMyTurn or canResume
    endTurnButton.UIStroke.Color = isUsable and READY_COLOR or DISABLED_COLOR
    endTurnButton.Label.TextTransparency = isUsable and 0 or 0.6
    UpdateButtonLabel()
end

function TurnController.SetKeyLabel(text)
    keyText = text
    UpdateButtonLabel()
end

-- The same button and key end the turn, or take back an ended one while teammates are still going
function TurnController.EndTurn()
    if canResume then
        BoardRemote:FireServer("ResumeTurn")
        return
    end

    if not isMyTurn then return end

    BoardRemote:FireServer("EndTurn")
end

local init = false
function TurnController.Init()
    if init then return end
    init = true

    local hud = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD")
    local turnBar = hud:WaitForChild("Root"):WaitForChild("TurnBar")

    turnLabel = turnBar:WaitForChild("TurnLabel")
    endTurnButton = turnBar:WaitForChild("EndTurnButton")
    -- Centered in the turn bar; the Duels place's HUD may still have it on the root
    clockLabel = turnBar:FindFirstChild("DuelClock") or hud.Root:WaitForChild("DuelClock")

    endTurnButton.Activated:Connect(TurnController.EndTurn)
    BuildEndedRow()
    RunService.Heartbeat:Connect(UpdateClock)

    BoardRemote.OnClientEvent:Connect(function(action, state)
        if action ~= "TurnState" then return end

        Update(state)
    end)
end

return TurnController
