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

local turnLabel = nil
local endTurnButton = nil
local clockLabel = nil
local isMyTurn = false
-- Co-op and 2v2: this player ended their turn but the team is still going, so the button takes it back
local canResume = false
local keyText = nil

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
        turnLabel.Text = string.format("Turn %d", state.Turn)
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
    RunService.Heartbeat:Connect(UpdateClock)

    BoardRemote.OnClientEvent:Connect(function(action, state)
        if action ~= "TurnState" then return end

        Update(state)
    end)
end

return TurnController
