local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local CombatConfig = require(ReplicatedStorage.Shared.Combat.CombatConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)
local AbilitySwap = require(script.Parent.Parent.UI.AbilitySwap)

local SELECTED_COLOR = Color3.fromHex("F1D4AC")
local DEFAULT_COLOR = Color3.fromHex("9C574B")

-- Label transparency of actions already used this turn
local USED_TRANSPARENCY = 0.6

-- Only usable with a class equipped
local CLASS_ACTIONS = {"Special", "Ultimate"}

-- Touch players swap an ability's mode on its button. A swipe counts once the finger has crossed this share of the button
local SWIPE_SHARE = 0.18

-- Shares of the panel's width
local ARROW_GAP = 0.018
local ARROW_WIDTH = 0.1

-- Action -> true while it has another mode to swap to, and its arrow (or swipe hint), made when first needed
local swappable = {}
local swapMarks = {}
-- Where a finger landed on a button, and the button it has swiped, whose tap is then ignored
local swipeStart = nil
local swipedButton = nil

local buttonsByAction = {}
local selectedButton = nil
local abilityPanel = nil
-- The class ability under each class action, shown on its button and in the tooltip when hovered
local abilities = {}
local shownClass = nil
-- Number on the corner of the Special button for abilities that count something (the Ronin's Steel Thrusts), made when
-- first needed
local chargeBadge = nil
local CHARGE_FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)
local CHARGE_TEXT_COLOR = Color3.fromHex("FFF8EC")
local EMPTY_CHARGE_COLOR = Color3.fromHex("6A5D66")

local ActionPanelController = {}

ActionPanelController.SelectedAction = nil
ActionPanelController.OnSelectionChanged = nil
-- The action button under the mouse, so its energy cost can be previewed before it's picked
ActionPanelController.HoveredAction = nil
ActionPanelController.OnHoverChanged = nil
-- Called with the action a touch player wants to swap the mode of
ActionPanelController.OnSwap = nil

-- Summon costs depend on the piece, so it shows the cheapest to the dearest
local function GetCostText(action)
    if action == "Summon" then
        local lowest, highest = math.huge, 0

        for _, pieceType in ipairs(PieceConfig.SUMMONABLE) do
            lowest = math.min(lowest, PieceConfig.Cost[pieceType])
            highest = math.max(highest, PieceConfig.Cost[pieceType])
        end

        return string.format("%d-%d Energy", lowest, highest)
    end

    local cost = CombatConfig.ActionCost[action]
    if not cost then return "" end
    if cost == 0 then return "Free" end
    -- Longer commands cost more, up to a slide from one corner of the board to the other
    if action == "Command" then
        local highest = BoardRules.GetCommandCost(1, 1, BoardConfig.SIZE, BoardConfig.SIZE)
        return string.format("%d-%d Energy", cost, highest)
    end

    return cost .. " Energy"
end

local function SetHighlight(button, enabled)
    local stroke = button:FindFirstChildOfClass("UIStroke")
    if not stroke then return end

    stroke.Color = enabled and SELECTED_COLOR or DEFAULT_COLOR
end

-- Hovering the Special or Ultimate shows what the class's ability does, following the mouse
local function ShowTooltip(action)
    local ability = action and abilities[action]
    local button = action and buttonsByAction[action]

    if not ability or not button then
        ArtifactTooltip.Hide()
        return
    end

    ArtifactTooltip.ShowText(ability.Name, ability.Description, button)
end

local function Swap(action)
    if ActionPanelController.OnSwap then
        ActionPanelController.OnSwap(action)
    end
end

-- The hint sits where the key label is for keyboard players, the arrow just right of the button
local function NewSwapMark(action, button)
    local mark = button.KeybindBadge:Clone()
    mark:ClearAllChildren()
    mark.Name = "SwapHint"
    mark.Text = "<>"
    mark.BackgroundTransparency = 1
    mark.TextColor3 = SELECTED_COLOR
    mark.Parent = button

    local arrow = Instance.new("TextButton")
    arrow.Name = "SwapArrow"
    arrow.AutoButtonColor = true
    arrow.BorderSizePixel = 0
    arrow.BackgroundColor3 = button.BackgroundColor3
    arrow.FontFace = mark.FontFace
    arrow.TextScaled = true
    arrow.TextColor3 = button.KeybindBadge.TextColor3
    arrow.Text = ">"
    -- Above the Ultimate's ready glow
    arrow.ZIndex = 11
    arrow.Parent = button

    local stroke = button.UIStroke:Clone()
    stroke.Color = DEFAULT_COLOR
    stroke.Parent = arrow

    arrow.Activated:Connect(function()
        Swap(action)
    end)

    return {Hint = mark, Arrow = arrow}
end

local function RefreshSwaps()
    local isTouch = TouchInput.IsTouchDevice()

    for swapAction, swapButton in pairs(buttonsByAction) do
        local canSwap = isTouch and swappable[swapAction] == true

        if canSwap and not swapMarks[swapAction] then
            swapMarks[swapAction] = NewSwapMark(swapAction, swapButton)
        end

        local marks = swapMarks[swapAction]
        if marks then
            marks.Hint.Visible = canSwap and AbilitySwap.Mode == "Swipe"
            marks.Arrow.Visible = canSwap and AbilitySwap.Mode == "Arrow"

            -- Sized off the panel, so it's as wide next to a half-width button
            local buttonWidth = swapButton.Size.X.Scale
            marks.Arrow.Position = UDim2.fromScale(1 + ARROW_GAP / buttonWidth, 0)
            marks.Arrow.Size = UDim2.fromScale(ARROW_WIDTH / buttonWidth, 1)
        end
    end
end

-- swaps has the actions with another mode right now
function ActionPanelController.SetSwaps(swaps)
    swappable = swaps
    RefreshSwaps()
end

local function BindSwipe(action, button)
    button.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.Touch then return end

        swipedButton = nil
        swipeStart = input.Position
    end)

    button.InputChanged:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.Touch or not swipeStart then return end
        if not swappable[action] or AbilitySwap.Mode ~= "Swipe" then return end

        local moved = input.Position - swipeStart
        if math.abs(moved.X) < button.AbsoluteSize.X * SWIPE_SHARE or math.abs(moved.X) < math.abs(moved.Y) then return end

        -- One swap per swipe
        swipeStart = nil
        swipedButton = button
        Swap(action)
    end)

    button.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch then
            swipeStart = nil
        end
    end)
end

local init = false
function ActionPanelController.Init()
    if init then return end
    init = true

    local root = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD"):WaitForChild("Root")
    abilityPanel = root:WaitForChild("AbilityPanel")

    for _, panel in ipairs({root:WaitForChild("ActionPanel"), abilityPanel}) do
        for _, button in pairs(panel:GetChildren()) do
            if not button:IsA("TextButton") then continue end

            buttonsByAction[button:GetAttribute("Action")] = button

            local costLabel = button:FindFirstChild("CostLabel")
            if costLabel then
                costLabel.Text = GetCostText(button:GetAttribute("Action"))
            end

            button.Activated:Connect(function()
                -- Lifting the finger after a swipe isn't a tap
                if swipedButton == button then
                    swipedButton = nil
                    return
                end

                ActionPanelController.Select(button)
            end)

            local action = button:GetAttribute("Action")
            BindSwipe(action, button)

            button.MouseEnter:Connect(function()
                ActionPanelController.HoveredAction = action
                ShowTooltip(action)
                if ActionPanelController.OnHoverChanged then ActionPanelController.OnHoverChanged() end
            end)

            button.MouseLeave:Connect(function()
                if ActionPanelController.HoveredAction ~= action then return end

                ActionPanelController.HoveredAction = nil
                ArtifactTooltip.Hide(button)
                if ActionPanelController.OnHoverChanged then ActionPanelController.OnHoverChanged() end
            end)
        end
    end

    TouchInput.Changed:Connect(RefreshSwaps)
    AbilitySwap.Changed:Connect(RefreshSwaps)
end

function ActionPanelController.Select(button)
    if selectedButton then
        SetHighlight(selectedButton, false)
    end

    if selectedButton == button then
        selectedButton = nil
        ActionPanelController.SelectedAction = nil
    else
        selectedButton = button
        ActionPanelController.SelectedAction = button:GetAttribute("Action")
        SetHighlight(button, true)
    end

    if ActionPanelController.OnSelectionChanged then
        ActionPanelController.OnSelectionChanged()
    end
end

function ActionPanelController.ClearSelection()
    if not selectedButton then return end

    ActionPanelController.Select(selectedButton)
end

-- Selects without toggling off an action that is already selected
function ActionPanelController.SelectAction(action)
    local button = buttonsByAction[action]
    if not button or not button.Visible then return end
    if selectedButton == button then return end

    ActionPanelController.Select(button)
end

function ActionPanelController.ToggleAction(action)
    local button = buttonsByAction[action]
    if not button or not button.Visible then return end

    ActionPanelController.Select(button)
end

-- Some classes' specials cost more than the default
function ActionPanelController.SetSpecialCost(cost)
    local button = buttonsByAction.Special
    local costLabel = button and button:FindFirstChild("CostLabel")

    if costLabel then
        costLabel.Text = cost .. " Energy"
    end
end

-- Artifacts change what the King's step and commands cost
function ActionPanelController.SetCosts(moveCost, commandTilesPerEnergy, fireCost)
    local moveLabel = buttonsByAction.Move and buttonsByAction.Move:FindFirstChild("CostLabel")
    if moveLabel and moveCost then
        moveLabel.Text = moveCost == 0 and "Free" or moveCost .. " Energy"
    end

    local fireLabel = buttonsByAction.Fire and buttonsByAction.Fire:FindFirstChild("CostLabel")
    if fireLabel and fireCost then
        fireLabel.Text = fireCost == 0 and "Free" or fireCost .. " Energy"
    end

    local commandLabel = buttonsByAction.Command and buttonsByAction.Command:FindFirstChild("CostLabel")
    if commandLabel then
        local highest = BoardRules.GetCommandCost(1, 1, BoardConfig.SIZE, BoardConfig.SIZE, commandTilesPerEnergy)
        local lowest = CombatConfig.ActionCost.Command
        commandLabel.Text = highest > lowest and string.format("%d-%d Energy", lowest, highest) or lowest .. " Energy"
    end
end

-- The Special and Ultimate buttons are named after the class's abilities
function ActionPanelController.SetClass(className)
    if className == shownClass then return end
    shownClass = className

    for _, action in ipairs(CLASS_ACTIONS) do
        local name, description = ClassConfig.GetAbility(className, action)
        description = description and AbilitySwap.GetText(description)
        abilities[action] = name and {Name = name, Description = description} or nil

        local button = buttonsByAction[action]
        local label = button and button:FindFirstChild("Label")

        if label then
            label.Text = name or action
        end
    end

    if ActionPanelController.HoveredAction then
        ShowTooltip(ActionPanelController.HoveredAction)
    end
end

-- Renames one class action's button (a Special with two modes shows the one in use)
function ActionPanelController.SetAbilityLabel(action, name, description)
    abilities[action] = {Name = name, Description = AbilitySwap.GetText(description)}

    local button = buttonsByAction[action]
    local label = button and button:FindFirstChild("Label")

    if label then
        label.Text = name
    end

    if ActionPanelController.HoveredAction == action then
        ShowTooltip(action)
    end
end

local function GetChargeBadge()
    if chargeBadge then return chargeBadge end

    chargeBadge = Instance.new("TextLabel")
    chargeBadge.Name = "ChargeBadge"
    chargeBadge.AnchorPoint = Vector2.new(0.5, 0.5)
    chargeBadge.Position = UDim2.fromScale(1, 0.02)
    chargeBadge.Size = UDim2.fromScale(0.48, 0.48)
    chargeBadge.SizeConstraint = Enum.SizeConstraint.RelativeYY
    chargeBadge.BorderSizePixel = 0
    chargeBadge.FontFace = CHARGE_FONT
    chargeBadge.TextScaled = true
    chargeBadge.TextColor3 = CHARGE_TEXT_COLOR
    -- Above the swap arrow beside the button
    chargeBadge.ZIndex = 12
    chargeBadge.Interactable = false

    local stroke = Instance.new("UIStroke")
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Color = SELECTED_COLOR
    stroke.Thickness = 2
    stroke.Parent = chargeBadge
    chargeBadge.Parent = buttonsByAction.Special

    return chargeBadge
end

-- What the Special is counting, or nil when it isn't
function ActionPanelController.SetSpecialCount(count)
    if not count and not chargeBadge then return end

    local badge = GetChargeBadge()
    badge.Visible = count ~= nil
    if not count then return end

    badge.Text = tostring(count)
    badge.BackgroundColor3 = count > 0 and DEFAULT_COLOR or EMPTY_CHARGE_COLOR
end

-- Renames an action to suit the class (the Disgraced One channels instead of reloading)
function ActionPanelController.SetActionLabel(action, text)
    local button = buttonsByAction[action]
    local label = button and button:FindFirstChild("Label")

    if label then
        label.Text = text
    end
end

-- A king with no class only has normal turns and summons, so class actions are hidden
function ActionPanelController.SetClassActionsVisible(isVisible)
    for _, action in ipairs(CLASS_ACTIONS) do
        local button = buttonsByAction[action]

        if button then
            if not isVisible and selectedButton == button then
                ActionPanelController.Select(button)
            end

            button.Visible = isVisible
        end
    end

    abilityPanel.Visible = isVisible
end

-- Each action can be used once per turn, so used ones are faded out
function ActionPanelController.SetUsedActions(usedActions)
    for action, button in pairs(buttonsByAction) do
        local label = button:FindFirstChild("Label")

        if label then
            label.TextTransparency = usedActions[action] and USED_TRANSPARENCY or 0
        end
    end
end

-- nil hides the badge (touch players)
function ActionPanelController.SetKeyLabel(action, text)
    local button = buttonsByAction[action]
    if not button then return end

    button.KeybindBadge.Visible = text ~= nil
    button.KeybindBadge.Text = text or ""
end

return ActionPanelController
