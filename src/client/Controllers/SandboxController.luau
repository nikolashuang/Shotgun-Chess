local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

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

-- Tool button -> the tool it picks; Refill acts straight away
local TOOLS = {PlaceButton = "Place", RemoveButton = "Remove", KingButton = "King"}

local panel = nil
local actionPanel = nil
local isActive = false
local teamIndex = 1
local pieceIndex = 2

-- Practice Sandbox tools beside the board: place any piece on either team, clear pieces, put the King anywhere
-- and refill energy, ammo, health and ultimate. A picked tool takes over board clicks instead of an action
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
        BoardRemote:FireServer("SandboxPlace", {Type = GetPieces()[pieceIndex], Team = SERVER_TEAMS[TEAMS[teamIndex]]}, column, row)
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

    for buttonName, tool in pairs(TOOLS) do
        panel:WaitForChild(buttonName).Activated:Connect(function()
            SandboxController.SetTool(SandboxController.Tool ~= tool and tool or nil)
        end)
    end

    panel:WaitForChild("RefillButton").Activated:Connect(function()
        BoardRemote:FireServer("SandboxRefill")
    end)

    Refresh()
end

return SandboxController
