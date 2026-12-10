local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local KeybindConfig = require(ReplicatedStorage.Shared.Player.KeybindConfig)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)

local actionPanel = nil
local turnController = nil
local bindings = {}
local captureCallback = nil

local InputController = {}

InputController.OnBindingsChanged = nil
-- Actions with no button on the action panel (Siege's Inventory, Repair and quick select); returns true if handled
InputController.OnExtraAction = nil

function InputController.GetKeyLabel(keyCode)
    return KeybindConfig.KeyLabels[keyCode.Name] or keyCode.Name
end

function InputController.GetBinding(action)
    return bindings[action]
end

-- Touch players have no keys, so their buttons show no key labels
local function RefreshLabels()
    local isTouch = TouchInput.IsTouchDevice()

    for action, keyCode in pairs(bindings) do
        local label = not isTouch and InputController.GetKeyLabel(keyCode) or nil

        if action == "EndTurn" then
            turnController.SetKeyLabel(label)
        else
            actionPanel.SetKeyLabel(action, label)
        end
    end

    if InputController.OnBindingsChanged then
        InputController.OnBindingsChanged()
    end
end

-- A key already bound to another action swaps over to this action's old key
function InputController.SetBinding(action, keyCode)
    if table.find(KeybindConfig.RESERVED, keyCode.Name) then return false end

    for other, otherKey in pairs(bindings) do
        if otherKey == keyCode and other ~= action then
            bindings[other] = bindings[action]
        end
    end

    bindings[action] = keyCode
    RefreshLabels()

    return true
end

function InputController.ResetBindings()
    for action, keyName in pairs(KeybindConfig.Defaults) do
        bindings[action] = Enum.KeyCode[keyName]
    end

    RefreshLabels()
end

-- Action -> Enum.KeyCode name for every action, as saved in the profile
function InputController.GetBindingNames()
    local names = {}

    for action, keyCode in pairs(bindings) do
        names[action] = keyCode.Name
    end

    return names
end

-- saved holds only the actions moved off their default key
function InputController.LoadBindings(saved)
    local savedActions = {}

    for action, keyName in pairs(KeybindConfig.Defaults) do
        local savedName = saved[action]
        local isKey, keyCode = pcall(function()
            return Enum.KeyCode[savedName]
        end)

        if savedName and isKey then
            bindings[action] = keyCode
            savedActions[action] = true
        else
            bindings[action] = Enum.KeyCode[keyName]
        end
    end

    -- A changed default can land on a key the player already gave another action;
    -- the default one then takes that action's old default key, like a swap in Settings
    for action in pairs(KeybindConfig.Defaults) do
        if savedActions[action] then continue end

        for other in pairs(savedActions) do
            if bindings[other] == bindings[action] then
                bindings[action] = Enum.KeyCode[KeybindConfig.Defaults[other]]
            end
        end
    end

    RefreshLabels()
end

-- The next key press goes to the callback instead of triggering an action
function InputController.CaptureNextKey(callback)
    captureCallback = callback
end

function InputController.CancelCapture()
    captureCallback = nil
end

local function GetAction(keyCode)
    for action, boundKey in pairs(bindings) do
        if boundKey == keyCode then return action end
    end

    return nil
end

local init = false
function InputController.Init(actionPanelController, turnControllerModule)
    if init then return end
    init = true

    actionPanel = actionPanelController
    turnController = turnControllerModule

    InputController.ResetBindings()
    TouchInput.Changed:Connect(RefreshLabels)

    UserInputService.InputBegan:Connect(function(input, processed)
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end

        if captureCallback then
            local callback = captureCallback
            captureCallback = nil
            callback(input.KeyCode)
            return
        end

        if processed then return end

        local action = GetAction(input.KeyCode)
        if not action then return end

        if action == "EndTurn" then
            turnController.EndTurn()
        elseif InputController.OnExtraAction and InputController.OnExtraAction(action) then
            return
        else
            actionPanel.ToggleAction(action)
        end
    end)
end

return InputController
