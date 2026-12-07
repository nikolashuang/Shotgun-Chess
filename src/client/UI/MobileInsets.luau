local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local TouchInput = require(script.Parent.TouchInput)

-- How much of Roblox's top bar height the screens drop below for touch players
-- Its buttons only cover the top left corner, so the screens can tuck a little under the bar
local TOP_GAP = 0.6

-- Each screen's content frames, which drop below Roblox's top bar buttons for touch players
-- Roots also stretch from 16:9 out to the full width; backgrounds sit outside them and already fill the screen
local SCREENS = {
    GameHUD = {"Root"},
    MainMenu = {"Root"},
    ExpeditionScreen = {"Root"},
    SingleplayerScreen = {"Root"},
    MultiplayerScreen = {"Root"},
    ArmoryScreen = {"Root"},
    ShopScreen = {"Root"},
    SettingsOverlay = {"SettingsPage", "KeybindsPage", "GameplayPage"},
    PatchNotesOverlay = {"Page"},
}

-- Frames moved for touch players, by their path inside the screen
-- Expedition: the legend and info card ride up the right column, so the info card clears the Settings and Menu buttons
local TOUCH_POSITIONS = {
    ExpeditionScreen = {
        -- Just under the dev buttons in the top right
        ["Root.MapView.Legend"] = UDim2.fromScale(0.715, 0.11),
        ["Root.MapView.InfoBar"] = UDim2.fromScale(0.71, 0.5),
    },
}

-- Frames that must stay their shape when a Root stretches; pictures are kept automatically
-- Whole pieces of art built from several layers lock as one, so their layers can't drift apart (the Expedition map)
local SHAPED_FRAMES = {BoardFrame = true, Sheet = true, Shadow = true, Legend = true}

local MobileInsets = {}

-- Content frame -> {Position, Size, Constraint, Locks, Added} from before the touch layout
local originals = {}
-- Frame moved by TOUCH_POSITIONS -> its own Position
local movedFrom = {}

local function IsShaped(gui, content)
    if not gui:IsA("GuiObject") then return false end
    if gui:FindFirstChildOfClass("UIAspectRatioConstraint") then return false end

    if not SHAPED_FRAMES[gui.Name] then
        if not (gui:IsA("ImageLabel") or gui:IsA("ImageButton")) then return false end
        -- Sliced and tiled panel art is meant to stretch
        if gui.ScaleType == Enum.ScaleType.Slice or gui.ScaleType == Enum.ScaleType.Tile then return false end
    end

    -- Anything inside a shape-kept frame (the board, a portrait) already scales with it
    local parent = gui.Parent
    while parent and parent ~= content do
        if parent:FindFirstChildOfClass("UIAspectRatioConstraint") then return false end
        parent = parent.Parent
    end

    return true
end

-- stretch divides out how much wider the Root already is than 16:9, for pictures made after it stretched
local function Lock(gui, locks, stretch)
    if gui.AbsoluteSize.Y <= 0 then return end

    local lock = Instance.new("UIAspectRatioConstraint")
    lock.Name = "MobileShapeLock"
    lock.AspectRatio = gui.AbsoluteSize.X / gui.AbsoluteSize.Y / stretch
    lock.Parent = gui
    table.insert(locks, lock)
end

-- Pins every picture to the shape it has at 16:9, so stretching the Root only spreads things out
local function LockShapes(content)
    local locks = {}

    for _, gui in ipairs(content:GetDescendants()) do
        if IsShaped(gui, content) then
            Lock(gui, locks, 1)
        end
    end

    return locks
end

local function SetTouchLayout(content, isTouch)
    local original = originals[content]

    if not isTouch then
        if not original then return end

        content.Position = original.Position
        content.Size = original.Size
        if original.Constraint then
            original.Constraint.Parent = content
        end
        for _, lock in ipairs(original.Locks) do
            lock:Destroy()
        end
        if original.Added then
            original.Added:Disconnect()
        end

        originals[content] = nil
        return
    end

    if original then return end

    local gap = math.floor(GuiService:GetGuiInset().Y * TOP_GAP)
    local constraint = content:FindFirstChildOfClass("UIAspectRatioConstraint")
    original = {Position = content.Position, Size = content.Size, Constraint = constraint, Locks = {}}
    originals[content] = original

    content.Position = original.Position + UDim2.fromOffset(0, gap / 2)
    content.Size = original.Size - UDim2.fromOffset(0, gap)

    -- Only screens wider than the Root's shape stretch; tablets closer to 4:3 keep their bars top and bottom
    local viewport = workspace.CurrentCamera.ViewportSize
    if constraint and viewport.X / (viewport.Y - gap) > constraint.AspectRatio then
        -- Shapes are measured once the screen has been laid out at 16:9
        while content.AbsoluteSize.Y <= 0 do
            RunService.RenderStepped:Wait()
        end

        original.Locks = LockShapes(content)
        constraint.Parent = nil

        -- Pictures made later (map nodes, shop rows) get locked once they've been laid out
        original.Added = content.DescendantAdded:Connect(function(gui)
            task.spawn(function()
                RunService.RenderStepped:Wait()
                if originals[content] ~= original or not gui.Parent or not IsShaped(gui, content) then return end

                local stretch = content.AbsoluteSize.X / content.AbsoluteSize.Y / constraint.AspectRatio
                Lock(gui, original.Locks, stretch)
            end)
        end)
    end
end

local function FindPath(gui, path)
    local current = gui

    for name in string.gmatch(path, "[^%.]+") do
        current = current and current:FindFirstChild(name)
    end

    return current
end

local function ApplyScreen(gui, contentNames)
    local isTouch = TouchInput.IsTouchDevice()

    for path, position in pairs(TOUCH_POSITIONS[gui.Name] or {}) do
        local frame = FindPath(gui, path)

        if frame then
            if isTouch and not movedFrom[frame] then
                movedFrom[frame] = frame.Position
                frame.Position = position
            elseif not isTouch and movedFrom[frame] then
                frame.Position = movedFrom[frame]
                movedFrom[frame] = nil
            end
        end
    end

    for _, name in ipairs(contentNames) do
        local content = gui:FindFirstChild(name)

        if content then
            SetTouchLayout(content, isTouch)
        end
    end
end

function MobileInsets.Init()
    local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

    for name, contentNames in pairs(SCREENS) do
        -- The duel place doesn't have every screen
        task.spawn(function()
            local gui = playerGui:WaitForChild(name, 10)
            if not gui then return end

            ApplyScreen(gui, contentNames)
            TouchInput.Changed:Connect(function()
                ApplyScreen(gui, contentNames)
            end)
        end)
    end
end

return MobileInsets
