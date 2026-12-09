local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local ArmoryArt = require(ReplicatedStorage.Shared.UI.ArmoryArt)
local BoardController = require(script.Parent.BoardController)
local PieceController = require(script.Parent.PieceController)
local SupplyRoomController = require(script.Parent.SupplyRoomController)
local ScreenPages = require(script.Parent.Parent.UI.ScreenPages)
local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local REPAIR_COLOR = Color3.fromHex("8EE04A")
local LOW_TIME_COLOR = Color3.fromHex("C8644F")
local TEXT_COLOR = Color3.fromHex("E9E3D6")
local PANEL_COLOR = Color3.fromHex("271F29")
local PANEL_STROKE = Color3.fromHex("9C574B")
local BUTTON_COLOR = Color3.fromHex("332A35")
local TITLE_COLOR = Color3.fromHex("F1D4AC")
local FONT = Font.new("rbxasset://fonts/families/Fondamento.json")
local ITEM_LABELS = {Bandage = "Bandage", MedicalKit = "Med Kit"}
-- Turn timers turn red with this many seconds left
local LOW_TIME = 10

-- Siege's HUD on the game board: the wave and its timers above the board, the base's health on the right, the
-- King's shells, Silver and respawns on the left, and the Repair action below the board. Also starts runs from the
-- Singleplayer screen and wires up the supply room
local SiegeController = {}

local hud = nil
local board = nil
local infoLabel = nil
local supplyLabel = nil
local baseCard = nil
local repairButton = nil
-- Item name -> its button below the board, and its row on Doctor Rook's panel
local itemButtons = {}
local doctorPanel = nil
local doctorRows = {}
local resultOverlay = nil

-- The last Siege turn state and when it arrived, for counting the timers down between updates
local state = nil
local receivedAt = 0
local isRepairing = false
local repairMarks = {}

local function FormatTime(seconds)
    seconds = math.max(math.ceil(seconds), 0)

    return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function SetShown(isShown)
    infoLabel.Visible = isShown
    supplyLabel.Visible = isShown
    baseCard.Frame.Visible = isShown
    repairButton.Visible = isShown

    for _, button in pairs(itemButtons) do
        button.Visible = isShown
    end

    if not isShown and doctorPanel then
        doctorPanel.Visible = false
    end
end

--REPAIR--

local function ClearRepairMarks()
    for _, mark in ipairs(repairMarks) do
        mark:Destroy()
    end

    repairMarks = {}
end

-- Damaged barriers the King stands beside
local function GetRepairable()
    local _, kingColumn, kingRow = BoardController.GetKing()
    local barriers = {}
    if not kingColumn then return barriers end

    for _, piece in ipairs(PieceController.GetTeamPieces("White")) do
        local rig = piece.Rig
        local isNear = BoardRules.GetDistance(kingColumn, kingRow, rig.Column, rig.Row) <= SiegeConfig.REPAIR_RANGE

        if SiegeConfig.IsBarrier(piece.Type) and isNear and rig.Health and rig.Health < rig.MaxHealth then
            table.insert(barriers, piece)
        end
    end

    return barriers
end

local function SetRepairing(isOn)
    isRepairing = isOn
    ClearRepairMarks()
    repairButton.Label.TextColor3 = isOn and REPAIR_COLOR or TEXT_COLOR

    if not isOn then return end

    for _, piece in ipairs(GetRepairable()) do
        local tile = board:FindFirstChild(BoardRules.GetTileName(piece.Rig.Column, piece.Rig.Row))

        if tile then
            local mark = Instance.new("UIStroke")
            mark.Name = "RepairMark"
            mark.Color = REPAIR_COLOR
            mark.Thickness = 3
            mark.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            mark.Parent = tile
            table.insert(repairMarks, mark)
        end
    end
end

local function OnRepairPressed()
    if not state or state.Phase ~= "PlayerTurn" then return end

    if isRepairing then
        SetRepairing(false)
        return
    end

    if #GetRepairable() == 0 then
        BoardController.ShowCall("Stand next to a damaged barrier", LOW_TIME_COLOR)
        return
    end

    if state.Energy < SiegeConfig.REPAIR_COST or state.UsedActions.Repair then
        BoardController.ShowCall(state.UsedActions.Repair and "Already repaired this turn" or "Not Enough Energy", LOW_TIME_COLOR)
        return
    end

    SetRepairing(true)
end

-- Takes the board click while Repair is on
local function OnTileClick(column, row)
    if not isRepairing then return false end

    for _, piece in ipairs(GetRepairable()) do
        if piece.Rig.Column == column and piece.Rig.Row == row then
            BoardRemote:FireServer("Repair", piece.Id)
        end
    end

    SetRepairing(false)

    return true
end

--ITEMS--

local function NewText(parent, name, text, position, size, color)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.BackgroundTransparency = 1
    label.Position = position
    label.Size = size
    label.FontFace = FONT
    label.TextScaled = true
    label.TextColor3 = color or TEXT_COLOR
    label.Text = text
    label.Parent = parent

    return label
end

local function NewButton(parent, name, position, size)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Text = ""
    button.AutoButtonColor = true
    button.BackgroundColor3 = BUTTON_COLOR
    button.BorderSizePixel = 0
    button.Position = position
    button.Size = size
    button.Parent = parent

    local stroke = Instance.new("UIStroke")
    stroke.Color = PANEL_STROKE
    stroke.Thickness = 2
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = button

    return button
end

-- Doctor Rook's panel beside him in the supply room: one row per item, clicked to take one into the inventory
local function BuildDoctorPanel()
    local art = SupplyRoomController.GetArt()

    doctorPanel = Instance.new("Frame")
    doctorPanel.Name = "DoctorPanel"
    doctorPanel.AnchorPoint = Vector2.new(1, 0)
    doctorPanel.Position = UDim2.fromScale(0.72, 0.26)
    doctorPanel.Size = UDim2.fromScale(0.36, 0.34)
    doctorPanel.BackgroundColor3 = PANEL_COLOR
    doctorPanel.BorderSizePixel = 0
    doctorPanel.ZIndex = 10
    doctorPanel.Visible = false
    -- Clicks on the panel stop here instead of reaching the room's hotspots underneath
    doctorPanel.Active = true
    doctorPanel.Parent = art

    local stroke = Instance.new("UIStroke")
    stroke.Color = PANEL_STROKE
    stroke.Thickness = 3
    stroke.Parent = doctorPanel

    NewText(doctorPanel, "Title", "Doctor Rook", UDim2.fromScale(0.05, 0.04), UDim2.fromScale(0.7, 0.2), TITLE_COLOR)

    local close = NewButton(doctorPanel, "CloseButton", UDim2.fromScale(0.85, 0.05), UDim2.fromScale(0.11, 0.18))
    NewText(close, "Label", "X", UDim2.fromScale(0.15, 0.1), UDim2.fromScale(0.7, 0.8))
    close.Activated:Connect(function()
        doctorPanel.Visible = false
    end)

    for i, name in ipairs(SiegeConfig.ITEM_ORDER) do
        local row = NewButton(doctorPanel, name .. "Row", UDim2.fromScale(0.05, 0.3 + (i - 1) * 0.33), UDim2.fromScale(0.9, 0.28))
        NewText(row, "Label", "", UDim2.fromScale(0.04, 0.15), UDim2.fromScale(0.92, 0.7))
        row.Activated:Connect(function()
            BoardRemote:FireServer("Supply", name)
        end)
        doctorRows[name] = row
    end

    for _, child in ipairs(doctorPanel:GetDescendants()) do
        if child:IsA("GuiObject") then
            child.ZIndex = 11
        end
    end
end

-- Inventory buttons below the board, between the turn count and Repair
local function BuildItemButtons(turnBar, template)
    for i, name in ipairs(SiegeConfig.ITEM_ORDER) do
        local item = SiegeConfig.Items[name]
        local button = template:Clone()
        button.Name = name .. "Button"
        button.Position = UDim2.new(0.2 + (i - 1) * 0.18, 0, template.Position.Y.Scale, template.Position.Y.Offset)
        button.Size = UDim2.new(0.16, 0, template.Size.Y.Scale, template.Size.Y.Offset)
        button.Visible = false
        button.Parent = turnBar
        itemButtons[name] = button

        button.Activated:Connect(function()
            if not state or state.Phase ~= "PlayerTurn" then return end

            if state.Siege.Inventory[name] <= 0 then
                BoardController.ShowCall(string.format("No %ss - visit Doctor Rook", item.DisplayName), LOW_TIME_COLOR)
                return
            end

            BoardRemote:FireServer("UseItem", name)
        end)
        button.MouseEnter:Connect(function()
            ArtifactTooltip.ShowText(item.DisplayName, item.Description, button)
        end)
        button.MouseLeave:Connect(function()
            ArtifactTooltip.Hide(button)
        end)
    end
end

--HUD--

local function UpdateText()
    if not state then return end

    local siege = state.Siege
    local elapsed = time() - receivedAt
    local parts = {string.format("Wave %d", siege.Wave), string.format("Next wave %s", FormatTime(siege.WaveIn - elapsed))}
    local turnLeft = siege.TurnLeft and siege.TurnLeft - elapsed

    if turnLeft then
        table.insert(parts, string.format("Turn %s", FormatTime(turnLeft)))
    end

    infoLabel.Text = table.concat(parts, "   ")
    infoLabel.TextColor3 = turnLeft and turnLeft <= LOW_TIME and LOW_TIME_COLOR or TEXT_COLOR

    supplyLabel.Text = string.format("Bag %d/%d   Shells %d\nSilver %d   Respawns %d", siege.Bag, SiegeConfig.BAG_SIZE, siege.Shells, siege.Silver, siege.Respawns)

    SupplyRoomController.SetStatus(string.format("Bag %d/%d   Team shells %d%s", siege.Bag, SiegeConfig.BAG_SIZE,
        siege.Shells, turnLeft and string.format("   Turn %s", FormatTime(turnLeft)) or "   Enemy turn"))
end

local function OnTurnState(turnState)
    if not turnState.Siege then
        state = nil
        SetShown(false)
        return
    end

    state = turnState
    receivedAt = time()
    SetShown(true)

    local siege = turnState.Siege
    baseCard.Fill.Size = UDim2.fromScale(math.clamp(siege.BaseHealth / siege.BaseMaxHealth, 0, 1), 1)
    baseCard.Text.Text = string.format("%d/%d", siege.BaseHealth, siege.BaseMaxHealth)

    repairButton.Visible = turnState.Phase ~= "Over"

    for name, button in pairs(itemButtons) do
        button.Label.Text = string.format("%s (%d)", ITEM_LABELS[name], siege.Inventory[name])
        button.Visible = turnState.Phase ~= "Over"
    end

    for name, row in pairs(doctorRows) do
        local item = SiegeConfig.Items[name]
        row.Label.Text = string.format("%s   %d in stock   You carry %d/%d", item.DisplayName, siege.Stock[name] or 0, siege.Inventory[name], item.MAX_CARRIED)
    end

    if isRepairing and turnState.Phase ~= "PlayerTurn" then
        SetRepairing(false)
    end

    UpdateText()
end

local function ShowResult(summary)
    local panel = resultOverlay.ResultPanel
    local waves = summary.Held == 1 and "1 wave" or string.format("%d waves", summary.Held)

    panel.Title.Text = "Siege Over"
    panel.Rewards.Text = table.concat({
        summary.Reason,
        string.format("Held for %s", waves),
        string.format("+%d Gold", summary.Gold),
        string.format("+%d XP", summary.Exp),
    }, "\n")
    panel.ContinueButton.Visible = true
    resultOverlay.Visible = true
    SupplyRoomController.Reset()
end

-- A copy of a Studio HUD element, so Siege's own pieces of HUD match the rest
local function CloneLabel(template, name, position, size)
    local label = template:Clone()
    label.Name = name
    label.Position = position
    label.Size = size
    label.Visible = false
    label.Parent = template.Parent

    return label
end

--START--

function SiegeController.Start()
    ScreenPages.Show(nil)
    hud.Enabled = true
    BoardRemote:FireServer("StartMatch", "Siege")
end

local init = false
function SiegeController.Init()
    if init then return end
    init = true

    hud = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD")
    resultOverlay = hud:WaitForChild("ResultOverlay")

    local root = hud:WaitForChild("Root")
    local turnBar = root:WaitForChild("TurnBar")
    board = root:WaitForChild("BoardFrame"):WaitForChild("Board")

    -- The duel clock's spot above the board
    local clock = turnBar:WaitForChild("DuelClock")
    infoLabel = CloneLabel(clock, "SiegeInfo", clock.Position, clock.Size)
    infoLabel.Size = UDim2.fromScale(0.44, clock.Size.Y.Scale)
    infoLabel.TextScaled = true

    -- The companion card's spot on the left, two lines
    local companion = turnBar:WaitForChild("CompanionHealth")
    supplyLabel = CloneLabel(clock, "SiegeSupplies", UDim2.fromScale(0, 0.5), UDim2.fromScale(0.26, 0.9))
    supplyLabel.AnchorPoint = Vector2.new(0, 0.5)
    supplyLabel.TextXAlignment = Enum.TextXAlignment.Left
    supplyLabel.Position = UDim2.fromScale(companion.Position.X.Scale, 0.55)

    -- The rival's health card on the right, as the base's
    local baseFrame = turnBar:WaitForChild("RivalHealth"):Clone()
    baseFrame.Name = "BaseHealth"
    baseFrame.Caption.Text = "Base"
    baseFrame.Visible = false
    baseFrame.Parent = turnBar
    ArmoryArt.SetIcon(baseFrame.PortraitFrame.Portrait, "Siege")

    -- One tick per point would be 200 ticks, so the base's bar is a plain fill
    local bar = baseFrame:WaitForChild("HealthBar")
    for _, child in ipairs(bar:GetChildren()) do
        if child.Name ~= "Fill" and child:IsA("GuiObject") then
            child:Destroy()
        end
    end

    baseCard = {Frame = baseFrame, Text = baseFrame:WaitForChild("HealthText"), Fill = bar:WaitForChild("Fill")}

    -- Between the turn count and End Turn, below the board
    local endTurn = turnBar:WaitForChild("EndTurnButton")
    repairButton = endTurn:Clone()
    repairButton.Name = "RepairButton"
    repairButton.Position = UDim2.new(0.56, 0, endTurn.Position.Y.Scale, endTurn.Position.Y.Offset)
    repairButton.Size = UDim2.new(0.16, 0, endTurn.Size.Y.Scale, endTurn.Size.Y.Offset)
    repairButton.Label.Text = string.format("Repair (%d)", SiegeConfig.REPAIR_COST)
    repairButton.Visible = false
    repairButton.Parent = turnBar
    repairButton.Activated:Connect(OnRepairPressed)

    BuildItemButtons(turnBar, repairButton)
    BuildDoctorPanel()

    BoardController.OnTileClick = OnTileClick

    SupplyRoomController.OnAmmoCabinet = function()
        BoardRemote:FireServer("Supply", "Ammo")
    end
    SupplyRoomController.OnDoctorRook = function()
        doctorPanel.Visible = not doctorPanel.Visible
    end

    BoardRemote.OnClientEvent:Connect(function(action, ...)
        if action == "TurnState" then
            OnTurnState(...)
        elseif action == "MatchStarted" then
            state = nil
            SetRepairing(false)
            SetShown(false)
            SupplyRoomController.Reset()
        elseif action == "SiegeCall" then
            BoardController.ShowCall((...))
        elseif action == "PieceRepaired" then
            PieceController.Heal(...)
        elseif action == "SupplyRoom" then
            SupplyRoomController.Open()
        elseif action == "SiegeResult" then
            ShowResult(...)
        end
    end)

    local lastSecond = 0
    RunService.Heartbeat:Connect(function()
        if not state then return end

        local second = math.floor(time())
        if second == lastSecond then return end

        lastSecond = second
        UpdateText()
    end)
end

return SiegeController
