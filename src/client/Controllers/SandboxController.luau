local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Combat.CombatConfig)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local SELECTED_COLOR = Color3.fromHex("F1D4AC")
local DEFAULT_COLOR = Color3.fromHex("9C574B")

-- What each team can place, in picker order (the server checks the same lists)
local PIECES = {
    Enemy = {
        "Pawn", "Knight", "Bishop", "Rook", "Queen", "King",
        "FallenPawn", "FallenKnight", "FallenBishop", "FallenRook",
        "Necromancer", "Regent", "Ghost", "Zombie",
        "GuardPawn", "ArcherBishop", "ScoutPawn",
        "GraveKnight", "ProwlerRook", "SkirmisherPawn", "SharpshooterKnight", "DynamiterPawn",
    },
    Ally = {"Pawn", "Knight", "Bishop", "Rook", "Queen"},
}
local TEAMS = {"Enemy", "Ally"}
local SERVER_TEAMS = {Enemy = "Black", Ally = "White"}

-- "MonarchBoss" and so on, after the regular pieces
local BOSSES = {}
for _, bossName in ipairs(BossConfig.ORDER) do
    BOSSES[bossName .. "Boss"] = bossName
    table.insert(PIECES.Enemy, bossName .. "Boss")
end

-- Tool button -> the tool it picks; Refill acts straight away
local TOOLS = {PlaceButton = "Place", RemoveButton = "Remove", KingButton = "King", HealthButton = "Health"}

-- What the health arrows add or take away; any number can be typed in between them
local HEALTH_STEP = 5

local panel = nil
local actionPanel = nil
local isActive = false
local teamIndex = 1
local pieceIndex = 2
local health = 35

-- Practice Sandbox tools beside the board: place any piece on either team (dummy bosses included), clear pieces, set
-- anyone's health, put the King anywhere and refill energy, ammo, health and ultimate. A picked tool takes over board clicks instead of an action
local SandboxController = {}

SandboxController.Tool = nil
-- Redraws the board's tile highlights when the tool changes
SandboxController.OnToolChanged = nil

local function GetPieces()
    return PIECES[TEAMS[teamIndex]]
end

local function Refresh()
    local team = TEAMS[teamIndex]
    local pieceType = GetPieces()[pieceIndex]

    panel.TeamPicker.Value.Text = team
    -- "FallenKnight" reads "Fallen Knight"
    panel.PiecePicker.Value.Text = (pieceType:gsub("(%l)(%u)", "%1 %2"))

    panel.HealthPicker.Value.Text = health
    panel.HealthPicker.Visible = SandboxController.Tool == "Health"

    for buttonName, tool in pairs(TOOLS) do
        panel[buttonName].UIStroke.Color = SandboxController.Tool == tool and SELECTED_COLOR or DEFAULT_COLOR
    end

    -- The Summon cards slide into the same spot, so the tools step aside while Summon is picked
    panel.Visible = isActive and actionPanel.SelectedAction ~= "Summon"
end

function SandboxController.SetTool(tool)
    SandboxController.Tool = tool

    if tool then
        actionPanel.ClearSelection()
    end

    Refresh()

    if SandboxController.OnToolChanged then
        SandboxController.OnToolChanged()
    end
end

-- From each TurnState: only a Sandbox match shows the tools
function SandboxController.SetActive(active)
    isActive = active == true

    if not isActive then
        SandboxController.Tool = nil
    end

    Refresh()
end

-- Picking an action puts the tool down
function SandboxController.OnActionSelected()
    if actionPanel.SelectedAction then
        SandboxController.Tool = nil
    end

    Refresh()
end

-- Returns true when a tool used the click
function SandboxController.HandleClick(column, row)
    local tool = SandboxController.Tool
    if not isActive or not tool then return false end

    if tool == "Place" then
        local pieceType = GetPieces()[pieceIndex]
        local bossName = BOSSES[pieceType]

        BoardRemote:FireServer("SandboxPlace", {Type = bossName and "King" or pieceType, Team = SERVER_TEAMS[TEAMS[teamIndex]], Boss = bossName}, column, row)
    elseif tool == "Health" then
        BoardRemote:FireServer("SandboxHealth", column, row, health)
    elseif tool == "Remove" then
        BoardRemote:FireServer("SandboxRemove", column, row)
    elseif tool == "King" then
        BoardRemote:FireServer("SandboxKing", column, row)
    end

    return true
end

-- Arrows wrap around the options
local function BindPicker(picker, onStep)
    picker:WaitForChild("LeftButton").Activated:Connect(function()
        onStep(-1)
        Refresh()
    end)

    picker:WaitForChild("RightButton").Activated:Connect(function()
        onStep(1)
        Refresh()
    end)
end

local function SetHealth(amount)
    health = math.clamp(math.round(amount), 1, CombatConfig.SANDBOX_MAX_HEALTH)
end

-- The Set Health tool and its prompt, a number that can be typed over, which only shows under the buttons while the tool
-- is picked. Both are copied from the ones already in the panel, and the buttons go two to a row to make room
local function BuildHealth()
    local picker = panel:WaitForChild("PiecePicker"):Clone()
    picker.Name = "HealthPicker"
    picker.Position = UDim2.fromScale(0, 0.85)
    picker.Visible = false
    picker:WaitForChild("NameLabel").Text = "Set to"

    local label = picker:WaitForChild("Value")
    local box = Instance.new("TextBox")
    box.Name = "Value"
    box.AnchorPoint = label.AnchorPoint
    box.Position = label.Position
    box.Size = label.Size
    box.BackgroundTransparency = 1
    box.FontFace = label.FontFace
    box.TextColor3 = label.TextColor3
    box.TextScaled = true
    box.ClearTextOnFocus = true
    label:Destroy()
    box.Parent = picker
    picker.Parent = panel

    box.FocusLost:Connect(function()
        local typed = tonumber(box.Text)
        -- Not a number, "nan" included
        if typed and typed == typed then
            SetHealth(typed)
        end
        Refresh()
    end)

    local button = panel:WaitForChild("RemoveButton"):Clone()
    button.Name = "HealthButton"
    button:WaitForChild("Label").Text = "Set Health"
    button.Parent = panel

    local rows = {{"PlaceButton", "RemoveButton"}, {"HealthButton", "KingButton"}, {"RefillButton"}}

    for row, names in ipairs(rows) do
        for index, name in ipairs(names) do
            local rowButton = panel:WaitForChild(name)
            rowButton.Position = UDim2.fromScale((index - 1) * 0.515, 0.36 + (row - 1) * 0.155)
            rowButton.Size = UDim2.fromScale(#names == 1 and 1 or 0.485, 0.135)
        end
    end
end

local init = false
function SandboxController.Init(actionPanelController)
    if init then return end
    init = true

    actionPanel = actionPanelController
    panel = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD"):WaitForChild("Root"):WaitForChild("SandboxPanel")

    BindPicker(panel:WaitForChild("TeamPicker"), function(step)
        local pieceType = GetPieces()[pieceIndex]
        teamIndex = (teamIndex - 1 + step) % #TEAMS + 1
        -- Keep the same piece if the other team has it
        pieceIndex = table.find(GetPieces(), pieceType) or 1
    end)

    BindPicker(panel:WaitForChild("PiecePicker"), function(step)
        pieceIndex = (pieceIndex - 1 + step) % #GetPieces() + 1
    end)

    BuildHealth()

    BindPicker(panel.HealthPicker, function(step)
        SetHealth(health + step * HEALTH_STEP)
    end)

    for buttonName, tool in pairs(TOOLS) do
        panel:WaitForChild(buttonName).Activated:Connect(function()
            SandboxController.SetTool(SandboxController.Tool ~= tool and tool or nil)

            -- Ready to type; on touch that would bring the keyboard up over the board
            if SandboxController.Tool == "Health" and not UserInputService.TouchEnabled then
                panel.HealthPicker.Value:CaptureFocus()
            end
        end)
    end

    panel:WaitForChild("RefillButton").Activated:Connect(function()
        BoardRemote:FireServer("SandboxRefill")
    end)

    Refresh()
end

return SandboxController
