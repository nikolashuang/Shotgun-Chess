local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)

local MOUSE_GAP = 16

local tooltip = nil
local owner = nil
local shownName = nil
local connection = nil

-- One tooltip for every screen, hung off the mouse while an Artifact or a HUD ability is hovered
-- Its screen sits above all other UI (only the CRT filter is drawn over it)
local ArtifactTooltip = {}

-- Artifact name -> description replacing the usual one, for modes where it works differently (Siege)
ArtifactTooltip.Descriptions = {}
-- Artifact name -> a line under its description, like the Hunter's Souvenir's stacks so far
ArtifactTooltip.Details = {}

local function GetTooltip()
    if not tooltip then
        tooltip = Players.LocalPlayer.PlayerGui:WaitForChild("ArtifactTooltipScreen"):WaitForChild("Tooltip")
    end

    return tooltip
end

-- Hidden by itself, a hidden parent, or a closed screen
local function IsShown(gui)
    local current = gui

    while current and current:IsA("GuiObject") do
        if not current.Visible then return false end
        current = current.Parent
    end

    return current ~= nil and current:IsA("LayerCollector") and current.Enabled
end

-- Down-right of the cursor, flipped to the other side near the screen's edges
local function Follow()
    if owner and (not IsShown(owner) or (shownName and owner:GetAttribute("Artifact") ~= shownName)) then
        ArtifactTooltip.Hide()
        return
    end

    local mouse = UserInputService:GetMouseLocation()
    local screenSize = tooltip.Parent.AbsoluteSize
    local size = tooltip.AbsoluteSize
    local x = mouse.X + MOUSE_GAP
    local y = mouse.Y + MOUSE_GAP

    if x + size.X > screenSize.X then x = mouse.X - MOUSE_GAP - size.X end
    if y + size.Y > screenSize.Y then y = mouse.Y - MOUSE_GAP - size.Y end

    tooltip.Position = UDim2.fromOffset(x, y)
end

function ArtifactTooltip.Show(name, gui)
    local artifact = name and ExpeditionConfig.Artifacts.Pool[name]
    GetTooltip()

    if not artifact then
        ArtifactTooltip.Hide()
        return
    end

    local text = ArtifactTooltip.Descriptions[name] or artifact.Description
    local detail = ArtifactTooltip.Details[name]

    ArtifactTooltip.ShowText(artifact.DisplayName, detail and text .. "\n\n" .. detail or text, gui)
    shownName = name
end

-- Any title and description, e.g. a class ability on the game HUD
function ArtifactTooltip.ShowText(title, body, gui)
    GetTooltip()

    owner = gui
    shownName = nil
    tooltip.Title.Text = title
    tooltip.Body.Text = body
    Follow()
    tooltip.Visible = true

    if not connection then
        connection = RunService.RenderStepped:Connect(Follow)
    end
end

-- With gui given, only hides if that's still what the tooltip is showing (sliding between slots enters the next
-- one before leaving the last)
function ArtifactTooltip.Hide(gui)
    if gui and gui ~= owner then return end

    owner = nil
    shownName = nil

    if tooltip then
        tooltip.Visible = false
    end

    if connection then
        connection:Disconnect()
        connection = nil
    end
end

-- Hovering shows whichever Artifact the gui's "Artifact" attribute names
function ArtifactTooltip.Bind(gui)
    gui.MouseEnter:Connect(function()
        ArtifactTooltip.Show(gui:GetAttribute("Artifact"), gui)
    end)

    gui.MouseLeave:Connect(function()
        ArtifactTooltip.Hide(gui)
    end)
end

return ArtifactTooltip
