local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local KeybindConfig = require(ReplicatedStorage.Shared.Player.KeybindConfig)
local SettingsConfig = require(ReplicatedStorage.Shared.Player.SettingsConfig)
local CrtController = require(script.Parent.CrtController)
local SpeedController = require(script.Parent.SpeedController)
local ProfileController = require(script.Parent.ProfileController)

local ProfileRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ProfileRemote")

local WAITING_COLOR = Color3.fromHex("F1D4AC")
local DEFAULT_COLOR = Color3.fromHex("9C574B")
-- Slider settings, each driving the SoundGroup of the same name
local VOLUMES = {"Sound", "Music"}

local input = nil
local overlay = nil
local settingsPage = nil
local keybindsPage = nil
local gameplayPage = nil
local tabs = nil
local rows = {}
local sliders = {}
local volumes = {}
local crtValue = nil
local capturingAction = nil
local draggingSlider = nil

-- Settings overlay shared by the main menu and matches, with tabs across the top: General (volumes, CRT filter),
-- Gameplay (speed, aim snap) and Keybinds
-- Every setting, keybinds included, is saved in the profile
local SettingsController = {}

local keybindsLoaded = false

local function SaveKeybinds()
    ProfileRemote:FireServer("SetKeybinds", input.GetBindingNames())
end

local function Refresh()
    for _, row in pairs(rows) do
        local action = row.Name
        local isCapturing = action == capturingAction

        row.Key.Text = isCapturing and "Press a key" or input.GetKeyLabel(input.GetBinding(action))
        row.Key.UIStroke.Color = isCapturing and WAITING_COLOR or DEFAULT_COLOR
    end
end

local function StopCapture()
    capturingAction = nil
    input.CancelCapture()
    Refresh()
end

-- Escape cancels; reserved keys are ignored
local function StartCapture(action)
    capturingAction = action
    Refresh()

    input.CaptureNextKey(function(keyCode)
        if keyCode ~= Enum.KeyCode.Escape and input.SetBinding(action, keyCode) then
            SaveKeybinds()
        end

        StopCapture()
    end)
end

local function BindKeybinds(page)
    local template = page:WaitForChild("Template")

    for i, action in ipairs(KeybindConfig.ORDER) do
        local row = template:Clone()
        row.Name = action
        row.Label.Text = KeybindConfig.DisplayNames[action]
        row.LayoutOrder = i
        row.Visible = true
        row.Parent = page.List

        row.Key.Activated:Connect(function()
            if capturingAction == action then
                StopCapture()
            else
                StartCapture(action)
            end
        end)

        table.insert(rows, row)
    end

    page:WaitForChild("ResetButton").Activated:Connect(function()
        StopCapture()
        input.ResetBindings()
        SaveKeybinds()
    end)

    -- Closing the page mid-capture shouldn't leave a key waiting
    page:GetPropertyChangedSignal("Visible"):Connect(function()
        if not page.Visible and capturingAction then
            StopCapture()
        end
    end)
end

local function ShowPage(page)
    settingsPage.Visible = page == settingsPage
    keybindsPage.Visible = page == keybindsPage
    gameplayPage.Visible = page == gameplayPage

    -- One row of tabs rides along with whichever page is open
    if not page then return end
    tabs.Parent = page

    for _, tab in ipairs(tabs:GetChildren()) do
        if tab:IsA("TextButton") then
            tab.UIStroke.Color = tab:GetAttribute("Page") == page.Name and WAITING_COLOR or DEFAULT_COLOR
        end
    end
end

local function SetVolume(name, value)
    volumes[name] = value

    local group = SoundService:FindFirstChild(name)
    if group then
        group.Volume = value
    end

    local row = sliders[name]
    row.Track.Fill.Size = UDim2.fromScale(value, 1)
    row.Track.Knob.Position = UDim2.fromScale(value, 0.5)
    row.Value.Text = tostring(math.round(value * 100))
end

local function DragSlider(name, x)
    local track = sliders[name].Track
    local value = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)

    SetVolume(name, math.round(value * 100) / 100)
end

-- Volumes save when the drag ends, not on every step
local function BindSliders()
    for _, name in ipairs(VOLUMES) do
        sliders[name] = settingsPage:WaitForChild(name)

        sliders[name].Track.InputBegan:Connect(function(inputObject)
            if inputObject.UserInputType ~= Enum.UserInputType.MouseButton1 and inputObject.UserInputType ~= Enum.UserInputType.Touch then return end

            draggingSlider = name
            DragSlider(name, inputObject.Position.X)
        end)

        SetVolume(name, SettingsConfig.DEFAULTS[name])
    end

    UserInputService.InputChanged:Connect(function(inputObject)
        if not draggingSlider then return end
        if inputObject.UserInputType ~= Enum.UserInputType.MouseMovement and inputObject.UserInputType ~= Enum.UserInputType.Touch then return end

        DragSlider(draggingSlider, inputObject.Position.X)
    end)

    UserInputService.InputEnded:Connect(function(inputObject)
        if not draggingSlider then return end
        if inputObject.UserInputType ~= Enum.UserInputType.MouseButton1 and inputObject.UserInputType ~= Enum.UserInputType.Touch then return end

        ProfileRemote:FireServer("SetSetting", draggingSlider, volumes[draggingSlider])
        draggingSlider = nil
    end)
end

-- Both arrows flip the filter since it only has two states
local function BindCrt()
    local row = settingsPage:WaitForChild("Crt")
    crtValue = row:WaitForChild("Value")

    local function Toggle()
        CrtController.SetEnabled(not CrtController.isEnabled)
        ProfileRemote:FireServer("SetSetting", "CRT", CrtController.isEnabled)
    end

    row:WaitForChild("Previous").Activated:Connect(Toggle)
    row:WaitForChild("Next").Activated:Connect(Toggle)

    local function RefreshCrt(isEnabled)
        crtValue.Text = isEnabled and "On" or "Off"
    end

    CrtController.OnChanged(RefreshCrt)
    RefreshCrt(CrtController.isEnabled)
end

-- Arrows step through the speed options and wrap around
local function BindSpeed()
    local row = gameplayPage:WaitForChild("Speed")
    local value = row:WaitForChild("Value")
    local options = SettingsConfig.OPTIONS.Speed

    local function Step(direction)
        local index = table.find(options, SpeedController.Mode) or 1
        local mode = options[(index - 1 + direction) % #options + 1]

        SpeedController.SetMode(mode)
        ProfileRemote:FireServer("SetSetting", "Speed", mode)
    end

    row:WaitForChild("Previous").Activated:Connect(function()
        Step(-1)
    end)
    row:WaitForChild("Next").Activated:Connect(function()
        Step(1)
    end)

    local function RefreshSpeed(mode)
        value.Text = mode
    end

    SpeedController.OnChanged(RefreshSpeed)
    RefreshSpeed(SpeedController.Mode)
end

-- The server keeps the same player attribute, which is what shots are worked out from
local function BindAimSnap()
    local row = gameplayPage:WaitForChild("AimSnap")
    local value = row:WaitForChild("Value")
    local player = Players.LocalPlayer

    local function Toggle()
        local isOn = player:GetAttribute("AimSnap") == false
        player:SetAttribute("AimSnap", isOn)
        ProfileRemote:FireServer("SetSetting", "AimSnap", isOn)
    end

    row:WaitForChild("Previous").Activated:Connect(Toggle)
    row:WaitForChild("Next").Activated:Connect(Toggle)

    local function RefreshAimSnap()
        value.Text = player:GetAttribute("AimSnap") == false and "Off" or "On"
    end

    player:GetAttributeChangedSignal("AimSnap"):Connect(RefreshAimSnap)
    RefreshAimSnap()
end

function SettingsController.Open()
    ShowPage(settingsPage)
    overlay.Enabled = true
end

function SettingsController.Close()
    overlay.Enabled = false
    ShowPage(nil)
end

local init = false
function SettingsController.Init(inputController)
    if init then return end
    init = true

    input = inputController

    overlay = Players.LocalPlayer.PlayerGui:WaitForChild("SettingsOverlay")
    settingsPage = overlay:WaitForChild("SettingsPage")
    keybindsPage = overlay:WaitForChild("KeybindsPage")
    gameplayPage = overlay:WaitForChild("GameplayPage")

    BindKeybinds(keybindsPage)
    BindSliders()
    BindCrt()
    BindSpeed()
    BindAimSnap()

    for _, page in ipairs({settingsPage, gameplayPage, keybindsPage}) do
        page:WaitForChild("CloseButton").Activated:Connect(SettingsController.Close)
    end

    tabs = settingsPage:WaitForChild("Tabs")

    for tabName, page in pairs({General = settingsPage, Gameplay = gameplayPage, Keybinds = keybindsPage}) do
        local tab = tabs:WaitForChild(tabName)
        tab:SetAttribute("Page", page.Name)
        tab.Activated:Connect(function()
            ShowPage(page)
        end)
    end

    input.OnBindingsChanged = Refresh
    Refresh()

    -- Saved choices arrive with the profile
    ProfileController.OnChanged(function()
        local saved = ProfileController.Data.Settings

        -- Only the first profile sets the keys, so a later sync can't undo a rebind still on its way to the server
        if not keybindsLoaded and ProfileController.Data.Keybinds then
            keybindsLoaded = true
            input.LoadBindings(ProfileController.Data.Keybinds)
        end

        if saved.CRT ~= nil and saved.CRT ~= CrtController.isEnabled then
            CrtController.SetEnabled(saved.CRT)
        end

        if saved.Speed and saved.Speed ~= SpeedController.Mode then
            SpeedController.SetMode(saved.Speed)
        end

        for _, name in ipairs(VOLUMES) do
            if typeof(saved[name]) == "number" then
                SetVolume(name, saved[name])
            end
        end
    end)
end

return SettingsController
