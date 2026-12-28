local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local BoardController = require(script.Parent.BoardController)
local InputController = require(script.Parent.InputController)
local ActionPanelController = require(script.Parent.ActionPanelController)
local SiegeLayoutController = require(script.Parent.SiegeLayoutController)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local LOW_TIME_COLOR = Color3.fromHex("C8644F")
local TEXT_COLOR = Color3.fromHex("E9E3D6")
local DIM_COLOR = Color3.fromHex("B9AFA6")
local TITLE_COLOR = Color3.fromHex("F1D4AC")
local PANEL_COLOR = Color3.fromHex("271F29")
local PANEL_STROKE = Color3.fromHex("9C574B")
local BUTTON_COLOR = Color3.fromHex("332A35")
local PICKED_COLOR = Color3.fromHex("4A3D48")
local FONT = Font.new("rbxasset://fonts/families/Fondamento.json")

-- The action grid inside the left panel, in its own scale: two columns, rows from below the header
local GRID_TOP = 0.085
local ROW_HEIGHT = 0.13
local ROW_GAP = 0.025
local COLUMN_WIDTH = 0.485
-- Grid order; Summon and Command only show once the King can summon. The Inventory is always open on the right
local GRID_ORDER = {"Move", "Fire", "Summon", "Command", "Reload"}
local SUMMON_ACTIONS = {Summon = true, Command = true}

-- Inside a half-width grid button: the key badge, the name and the cost, in the button's own scale
local BADGE_SIZE = UDim2.fromScale(0.17, 0.7)
local BADGE_POSITION = UDim2.fromScale(0.03, 0.15)
local NAME_POSITION = UDim2.fromScale(0.24, 0.2)
local NAME_SIZE = UDim2.fromScale(0.5, 0.6)
local COST_POSITION = UDim2.fromScale(0.74, 0.3)
local COST_SIZE = UDim2.fromScale(0.23, 0.4)

local INVENTORY_COLUMNS = 3
-- Enough for everything a King can carry; the rows past INVENTORY_ROWS squeeze the rest to fit above the details
local INVENTORY_SLOTS = 15
local INVENTORY_ROWS = 3
local INVENTORY_TOP = 0.1
local INVENTORY_HEIGHT = 0.51
-- The Relics tab's grid of square slots, with room for the biggest artifact bag
local RELIC_COLUMNS = 5
local RELIC_GAP = 0.035
-- Pixels the pointer moves before a press on an inventory slot turns into a drag
local DRAG_DISTANCE = 8

-- Siege's own layout of the game HUD: the actions in a two-column grid with the Inventory, two quick select
-- slots (Z, X) under it, the bag's count beside the shotgun, and the Inventory in the summon cards' spot on the right,
-- with a Relics tab beside it for the King's artifacts.
-- Everything it moves goes back when Siege ends
local SiegeHudController = {}

-- Set by SiegeController: picking a bought barrier to place (name), or putting it away again (nil)
SiegeHudController.OnPlace = nil
-- Set by SiegeController: Build Mode's tool changed: "Place", "Move", "Repair", "Destroy", or nil when Build Mode is off
SiegeHudController.OnBuildTool = nil

-- Build Mode's tools in their row, with what each says to do; Repair's also says what's left in the plank pile
local BUILD_TOOLS = {"Place", "Move", "Repair", "Destroy"}
local BUILD_HINTS = {
    Place = "Pick a barrier, then click or drag across tiles.",
    Move = "Click a barrier, then click where it goes.",
    Repair = "Click a damaged barrier to repair it. Plank pile: %d left.",
    Destroy = "Click or drag over barriers to take them down into Build Mode's stock.",
}

local root = nil
local actionPanel = nil
local rightPanel = nil
local abilityPanel = nil
local ammoBar = nil
local buttonsByAction: {[string]: any} = {}
local saved = {}
local isApplied = false

local quickHeader = nil
local quickSlots = {}
-- Item name in each quick select slot
local quickItems = {}

local inventoryPanel = nil
-- The panel's two tabs, what each shows, and the one picked
local inventoryTabs = {}
local tabViews = {}
local shownTab = "Inventory"
local relicSlots = {}
local relicHint = nil
local inventorySlots = {}
local detail = nil
local selectedItem = nil
local bagLabel = nil
-- On the right of the tabs: Build Mode during the intermission, and (devs only) a skip to the
-- intermission during the waves. Done sits in the same spot on Build Mode's header
local buildModeButton = nil
local devIntermissionButton = nil
local buildDoneButton = nil
-- Opens the layout templates again, under the barrier rows during the opening intermission
local layoutsButton = nil

-- The latest turn state's Siege part, artifacts and phase
local siege = nil
local relics = {}
local phase = nil
-- The barrier being placed, and whether the summon cards have the Inventory's spot
local placingName = nil
local isSummoning = false

local dragging = nil

-- Build Mode's panel (in the Inventory's spot), its tool buttons and barrier rows, and the tool picked (nil when off)
local buildPanel = nil
local buildButtons = {}
local buildRows = {}
local buildTool = nil
local isBuilding = false
-- Turns Build Mode on or off; the header button that opens it is built before it's defined
local SetBuilding

local function NewText(parent, name, text, position, size, color, alignment)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.BackgroundTransparency = 1
    label.Position = position
    label.Size = size
    label.FontFace = FONT
    label.TextScaled = true
    label.TextColor3 = color or TEXT_COLOR
    label.TextXAlignment = alignment or Enum.TextXAlignment.Center
    label.Text = text
    label.Parent = parent

    return label
end

local function NewButton(parent, name, position, size)
    local newButton = Instance.new("TextButton")
    newButton.Name = name
    newButton.Text = ""
    newButton.AutoButtonColor = true
    newButton.BackgroundColor3 = BUTTON_COLOR
    newButton.BorderSizePixel = 0
    newButton.Position = position
    newButton.Size = size
    newButton.Parent = parent

    local stroke = Instance.new("UIStroke")
    stroke.Color = PANEL_STROKE
    stroke.Thickness = 2
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = newButton

    return newButton
end

local function GetItem(name)
    return SiegeConfig.GetGoods(name)
end

local function GetCount(name)
    if not siege then return 0 end

    return siege.Inventory[name] or siege.Slugs[name] or 0
end

-- Barriers are the team's, used from Build Mode rather than carried in the Inventory
local function GetBarrierCount(name)
    if not siege then return 0 end

    return siege.Barriers[name] or 0
end

-- The basics always show; everything else joins them once he carries some
local ALWAYS_SHOWN = {"Bandage", "MedicalKit"}

local function GetInventoryList()
    local list = table.clone(ALWAYS_SHOWN)

    for _, order in ipairs({SiegeConfig.ITEM_ORDER, SiegeConfig.SLUG_ORDER}) do
        for _, name in ipairs(order) do
            if GetCount(name) > 0 and not table.find(list, name) then
                table.insert(list, name)
            end
        end
    end

    return list
end

local function UseItem(name)
    if not name or not siege then return end

    local item = SiegeConfig.Items[name]
    if not item then return end

    if phase ~= "PlayerTurn" then
        BoardController.ShowCall("Only on your turn", LOW_TIME_COLOR)
        return
    end

    if GetCount(name) <= 0 then
        BoardController.ShowCall(string.format("No %ss - visit Doctor Rook", item.DisplayName), LOW_TIME_COLOR)
        return
    end

    BoardRemote:FireServer("UseItem", name)
end

--KEYS--

local function GetKeyText(action)
    if TouchInput.IsTouchDevice() then return nil end

    local keyCode = InputController.GetBinding(action)

    return keyCode and InputController.GetKeyLabel(keyCode) or nil
end

local function SetBadge(badgeButton, action)
    local text = GetKeyText(action)
    badgeButton.KeybindBadge.Visible = text ~= nil
    badgeButton.KeybindBadge.Text = text or ""
end

--GRID--

-- A grid button's badge, name and cost, sized for half the panel's width
local function FitInside(gridButton)
    gridButton.KeybindBadge.Position = BADGE_POSITION
    gridButton.KeybindBadge.Size = BADGE_SIZE
    gridButton.Label.Position = NAME_POSITION
    gridButton.Label.Size = NAME_SIZE
    gridButton.CostLabel.Position = COST_POSITION
    gridButton.CostLabel.Size = COST_SIZE
end

-- A copy of the Move button, so Siege's actions look like the rest. It has no Action attribute, so the action
-- panel's own handling leaves it alone
local function CloneAction(name, label, cost)
    local actionButton = buttonsByAction.Move:Clone()
    actionButton.Name = name .. "Button"
    actionButton:SetAttribute("Action", nil)
    actionButton.Label.Text = label
    actionButton.CostLabel.Text = cost
    actionButton.Label.TextTransparency = 0
    actionButton.Visible = false
    actionButton.Parent = actionPanel
    FitInside(actionButton)

    local stroke = actionButton:FindFirstChildOfClass("UIStroke")
    if stroke then
        stroke.Color = PANEL_STROKE
    end

    return actionButton
end

local function CanSummon()
    return siege ~= nil and #siege.Summonable > 0
end

local function LayOutGrid()
    local shown = {}

    for _, action in ipairs(GRID_ORDER) do
        local layoutButton = buttonsByAction[action]

        if layoutButton then
            local isShown = not SUMMON_ACTIONS[action] or CanSummon()
            layoutButton.Visible = isShown

            if isShown then
                table.insert(shown, layoutButton)
            end
        end
    end

    local rows = math.ceil(#shown / 2)
    local step = ROW_HEIGHT + ROW_GAP

    for i, shownButton in ipairs(shown) do
        local column = (i - 1) % 2
        local row = (i - 1) // 2
        shownButton.Position = UDim2.fromScale(column * (1 - COLUMN_WIDTH), GRID_TOP + row * step)
        shownButton.Size = UDim2.fromScale(COLUMN_WIDTH, ROW_HEIGHT)
    end

    -- Quick select sits right under the last row
    local top = GRID_TOP + rows * step + 0.01
    quickHeader.Position = UDim2.fromScale(0, top)

    for i, slot in ipairs(quickSlots) do
        slot.Position = UDim2.fromScale((i - 1) * (1 - COLUMN_WIDTH), top + 0.08)
        slot.Size = UDim2.fromScale(COLUMN_WIDTH, ROW_HEIGHT)
    end
end

--QUICK SELECT--

local function UpdateQuickSlots()
    for i, slot in ipairs(quickSlots) do
        local name = quickItems[i]
        local item = name and GetItem(name)

        slot.Label.Text = item and item.DisplayName or "Drag an item here"
        slot.Label.TextColor3 = item and TEXT_COLOR or DIM_COLOR
        slot.CostLabel.Text = item and string.format("x%d", GetCount(name)) or ""
        SetBadge(slot, "QuickSlot" .. i)
    end
end

local function BuildQuickSlots()
    quickHeader = NewText(actionPanel, "QuickSelectHeader", "Quick select", UDim2.fromScale(0, 0), UDim2.fromScale(0.5, 0.06),
        buttonsByAction.Move.CostLabel.TextColor3, Enum.TextXAlignment.Left)
    quickHeader.Visible = false

    for i = 1, 2 do
        local slot = CloneAction("QuickSlot" .. i, "", "")
        slot.Activated:Connect(function()
            UseItem(quickItems[i])
        end)
        quickSlots[i] = slot
    end
end

--INVENTORY--

-- What the button under an item's description says, or nil for things that aren't used from here
local function GetUseText(name)
    if SiegeConfig.Items[name] then return "Use" end
    if SiegeConfig.Slugs[name] then return siege and siege.LoadSlug == name and "Load normal shells" or "Load on reload" end

    return nil
end

local function ShowDetail(name)
    selectedItem = name
    local item = name and GetItem(name)

    detail.Visible = item ~= nil
    if not item then return end

    local body = item.Description
    local turns = siege and siege.Active[name]

    if turns and #turns > 0 then
        body ..= string.format(" Active: %d (%d turns left).", #turns, math.max(table.unpack(turns)))
    end

    local useText = GetUseText(name)
    detail.Title.Text = item.DisplayName
    detail.Body.Text = body
    detail.UseButton.Visible = useText ~= nil
    detail.UseButton.Label.Text = useText or ""
end

local function SetPlacing(name)
    placingName = name

    if SiegeHudController.OnPlace then SiegeHudController.OnPlace(name) end
    if selectedItem then ShowDetail(selectedItem) end
end

local function UseSelected()
    local name = selectedItem
    if not name or not siege then return end

    if SiegeConfig.Slugs[name] then
        BoardRemote:FireServer("LoadSlug", name)
    else
        UseItem(name)
    end
end

local function UpdateInventory()
    local list = GetInventoryList()
    local step = INVENTORY_HEIGHT / math.max(math.ceil(#list / INVENTORY_COLUMNS), INVENTORY_ROWS)

    -- The last one was used up or placed
    if selectedItem and not table.find(list, selectedItem) then
        ShowDetail(nil)
    end

    for i, slot in ipairs(inventorySlots) do
        local name = list[i]
        local row = (i - 1) // INVENTORY_COLUMNS
        slot.Position = UDim2.fromScale(slot.Position.X.Scale, INVENTORY_TOP + row * step)
        slot.Size = UDim2.fromScale(slot.Size.X.Scale, step * 0.88)
        slot.Visible = name ~= nil or row < INVENTORY_ROWS
        local item = name and GetItem(name)
        local isPicked = name ~= nil and name == selectedItem

        slot:SetAttribute("Item", name)
        slot.NameLabel.Text = item and item.DisplayName or ""
        slot.NameLabel.TextColor3 = name and siege and siege.LoadSlug == name and TITLE_COLOR or TEXT_COLOR
        slot.CountLabel.Text = item and tostring(GetCount(name)) or ""
        slot.BackgroundColor3 = isPicked and PICKED_COLOR or BUTTON_COLOR
        slot:FindFirstChildOfClass("UIStroke").Color = isPicked and TITLE_COLOR or PANEL_STROKE
        slot.AutoButtonColor = item ~= nil
    end

    if selectedItem then
        ShowDetail(selectedItem)
    end
end

--RELICS--

local function SetTab(tabName)
    shownTab = tabName

    for name, tab in pairs(inventoryTabs) do
        local isPicked = name == tabName
        tab.BackgroundColor3 = isPicked and PICKED_COLOR or BUTTON_COLOR
        tab.Label.TextColor3 = isPicked and TITLE_COLOR or DIM_COLOR
        tab:FindFirstChildOfClass("UIStroke").Color = isPicked and TITLE_COLOR or PANEL_STROKE
        tabViews[name].Visible = isPicked
    end
end

-- The Hunter's Souvenir's stacks on its icon, and how far the next one is in its tooltip
local function GetSouvenirTexts()
    local souvenir = siege and siege.Souvenir
    if not souvenir then return "", nil end

    local config = ExpeditionConfig.Artifacts.Pool.HuntersSouvenir
    local badge = string.format("%d/%d", souvenir.Stacks, config.MAX_STACKS)
    local progress = string.format("%s stacks: +%d%% damage.", badge, math.round(souvenir.Stacks * config.DAMAGE * 100))

    if souvenir.Needed then
        progress ..= string.format(" %d/%d kills to the next.", souvenir.Kills, souvenir.Needed)
    end

    return badge, progress
end

-- One slot for each artifact his bag has room for, the empty ones too
local function UpdateRelics()
    local room = siege and siege.ArtifactSlots or 0
    local souvenirBadge, souvenirProgress = GetSouvenirTexts()
    ArtifactTooltip.Details.HuntersSouvenir = souvenirProgress

    for i, slot in ipairs(relicSlots) do
        slot.Visible = i <= math.max(room, #relics)
        slot:SetAttribute("Artifact", relics[i])
        ExpeditionArt.SetArtifactIcon(slot, relics[i], 0.9)
        slot.Stacks.Text = relics[i] == "HuntersSouvenir" and souvenirBadge or ""
    end

    relicHint.Text = #relics > 0 and "Hover a relic to see what it does." or "No relics yet. Minsky sells them."
end

local function BuildTabs()
    for i, name in ipairs({"Inventory", "Relics"}) do
        local tab = NewButton(inventoryPanel, name .. "Tab", UDim2.fromScale((i - 1) * 0.25, 0.005), UDim2.fromScale(0.235, 0.065))
        NewText(tab, "Label", name, UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.9, 0.76))
        tab.Activated:Connect(function()
            SetTab(name)
        end)
        inventoryTabs[name] = tab

        local tabView = Instance.new("Frame")
        tabView.Name = name .. "View"
        tabView.BackgroundTransparency = 1
        tabView.Size = UDim2.fromScale(1, 1)
        tabView.Parent = inventoryPanel
        tabViews[name] = tabView
    end
end

local function BuildRelics()
    local width = (1 - (RELIC_COLUMNS - 1) * RELIC_GAP) / RELIC_COLUMNS
    local grid = Instance.new("Frame")
    grid.Name = "Grid"
    grid.BackgroundTransparency = 1
    grid.Position = UDim2.fromScale(0, INVENTORY_TOP)
    grid.Size = UDim2.fromScale(1, 1)
    -- As tall as the panel is wide, so the slots stay square
    grid.SizeConstraint = Enum.SizeConstraint.RelativeXX
    grid.Parent = tabViews.Relics

    for i = 1, SiegeConfig.Minsky.MAX_SLOTS do
        local column, row = (i - 1) % RELIC_COLUMNS, (i - 1) // RELIC_COLUMNS
        local slot = Instance.new("Frame")
        slot.Name = "Relic" .. i
        slot.BackgroundColor3 = BUTTON_COLOR
        slot.BorderSizePixel = 0
        slot.Position = UDim2.fromScale(column * (width + RELIC_GAP), row * (width + RELIC_GAP))
        slot.Size = UDim2.fromScale(width, width)
        slot.Parent = grid

        local stroke = Instance.new("UIStroke")
        stroke.Color = PANEL_STROKE
        stroke.Thickness = 2
        stroke.Parent = slot

        -- Over the icon's lower right corner
        local stacks = NewText(slot, "Stacks", "", UDim2.fromScale(0.4, 0.62), UDim2.fromScale(0.56, 0.36), TITLE_COLOR, Enum.TextXAlignment.Right)
        stacks.TextStrokeColor3 = PANEL_COLOR
        stacks.TextStrokeTransparency = 0
        stacks.ZIndex = 2

        ArtifactTooltip.Bind(slot)
        relicSlots[i] = slot
    end

    relicHint = NewText(tabViews.Relics, "Hint", "", UDim2.fromScale(0, 0.45), UDim2.fromScale(1, 0.055), DIM_COLOR, Enum.TextXAlignment.Left)
end

-- A copy of the item's name follows the pointer while it's dragged towards a quick select slot
local function StartDrag(name)
    local ghost = NewText(root.Parent, "DraggedItem", GetItem(name).DisplayName, UDim2.fromOffset(-200, -200), UDim2.fromOffset(140, 32), TITLE_COLOR)
    ghost.AnchorPoint = Vector2.new(0.5, 0.5)
    ghost.BackgroundColor3 = PANEL_COLOR
    ghost.BackgroundTransparency = 0.1
    ghost.ZIndex = 50

    dragging.Ghost = ghost
    dragging.Started = true
end

local function ToGuiPosition(position)
    local inset = root.Parent.IgnoreGuiInset and GuiService:GetGuiInset() or Vector2.zero

    return Vector2.new(position.X, position.Y) + inset
end

-- The quick select slot under the pointer, if any
local function GetQuickSlotAt(position)
    local hits = Players.LocalPlayer.PlayerGui:GetGuiObjectsAtPosition(position.X, position.Y)

    for _, hit in ipairs(hits) do
        for i, slot in ipairs(quickSlots) do
            if hit == slot or hit:IsDescendantOf(slot) then return i end
        end
    end

    return nil
end

local function BuildInventory()
    inventoryPanel = Instance.new("Frame")
    inventoryPanel.Name = "SiegeInventory"
    inventoryPanel.BackgroundTransparency = 1
    -- Under the Abilities, where the summon cards sit (the summon panel slides itself off screen when hidden, so its
    -- own position can't be copied)
    inventoryPanel.Position = UDim2.new(abilityPanel.Position.X, rightPanel.Position.Y)
    inventoryPanel.Size = rightPanel.Size
    inventoryPanel.Visible = false
    inventoryPanel.Parent = root

    BuildTabs()
    BuildRelics()
    SetTab(shownTab)

    buildModeButton = NewButton(inventoryPanel, "BuildModeButton", UDim2.fromScale(0.52, 0.005), UDim2.fromScale(0.48, 0.065))
    NewText(buildModeButton, "Label", "Build Mode", UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.9, 0.76), TITLE_COLOR)
    buildModeButton.Visible = false
    buildModeButton.Activated:Connect(function()
        if siege and siege.isIntermission then
            SetBuilding(true)
        end
    end)

    if DevConfig.IsDev(Players.LocalPlayer) then
        devIntermissionButton = NewButton(inventoryPanel, "DevIntermission", UDim2.fromScale(0.52, 0.005), UDim2.fromScale(0.48, 0.065))
        devIntermissionButton.BackgroundColor3 = Color3.fromHex("5A2A2A")
        NewText(devIntermissionButton, "Label", "Dev: Intermission", UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.9, 0.76), Color3.fromHex("FF8A7A"))
        devIntermissionButton.Activated:Connect(function()
            BoardRemote:FireServer("SiegeDevIntermission")
        end)
    end

    local width = (1 - (INVENTORY_COLUMNS - 1) * 0.035) / INVENTORY_COLUMNS

    for i = 1, INVENTORY_SLOTS do
        local column = (i - 1) % INVENTORY_COLUMNS
        -- UpdateInventory sets the rows' height
        local slot = NewButton(tabViews.Inventory, "Slot" .. i, UDim2.fromScale(column * (width + 0.035), INVENTORY_TOP), UDim2.fromScale(width, 0.15))
        NewText(slot, "NameLabel", "", UDim2.fromScale(0.06, 0.08), UDim2.fromScale(0.88, 0.38))
        NewText(slot, "CountLabel", "", UDim2.fromScale(0.1, 0.5), UDim2.fromScale(0.8, 0.42), TITLE_COLOR)

        slot.InputBegan:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end

            local name = slot:GetAttribute("Item")
            if not name then return end

            dragging = {Item = name, From = Vector2.new(input.Position.X, input.Position.Y), Started = false}
        end)

        inventorySlots[i] = slot
    end

    detail = Instance.new("Frame")
    detail.Name = "Detail"
    detail.BackgroundColor3 = PANEL_COLOR
    detail.BorderSizePixel = 0
    detail.Position = UDim2.fromScale(0, 0.64)
    detail.Size = UDim2.fromScale(1, 0.34)
    detail.Visible = false
    detail.Parent = tabViews.Inventory

    local stroke = Instance.new("UIStroke")
    stroke.Color = PANEL_STROKE
    stroke.Thickness = 2
    stroke.Parent = detail

    NewText(detail, "Title", "", UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.9, 0.24), TEXT_COLOR, Enum.TextXAlignment.Left)
    local body = NewText(detail, "Body", "", UDim2.fromScale(0.05, 0.31), UDim2.fromScale(0.9, 0.3), DIM_COLOR, Enum.TextXAlignment.Left)
    body.TextWrapped = true
    body.TextYAlignment = Enum.TextYAlignment.Top

    local use = NewButton(detail, "UseButton", UDim2.fromScale(0.05, 0.66), UDim2.fromScale(0.9, 0.28))
    use.BackgroundColor3 = PANEL_STROKE
    use:FindFirstChildOfClass("UIStroke").Color = TITLE_COLOR
    NewText(use, "Label", "Use", UDim2.fromScale(0.1, 0.12), UDim2.fromScale(0.8, 0.76), TITLE_COLOR)
    use.Activated:Connect(UseSelected)

    -- A press that never moved far picks the slot; one dragged onto a quick select slot puts the item there
    UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end

        local position = Vector2.new(input.Position.X, input.Position.Y)
        if not dragging.Started and (position - dragging.From).Magnitude >= DRAG_DISTANCE then
            StartDrag(dragging.Item)
        end

        if dragging.Ghost then
            local point = ToGuiPosition(position)
            dragging.Ghost.Position = UDim2.fromOffset(point.X, point.Y)
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end

        local drag = dragging
        dragging = nil

        if not drag.Started then
            ShowDetail(drag.Item ~= selectedItem and drag.Item or nil)
            UpdateInventory()
            return
        end

        drag.Ghost:Destroy()

        local index = GetQuickSlotAt(input.Position)
        if not index then return end

        if not SiegeConfig.Items[drag.Item] then
            BoardController.ShowCall("Only items go in quick select", LOW_TIME_COLOR)
            return
        end

        -- The same item can't sit in both slots
        for i, name in pairs(quickItems) do
            if name == drag.Item then
                quickItems[i] = nil
            end
        end

        quickItems[index] = drag.Item
        UpdateQuickSlots()
    end)
end

-- The Inventory is always open; summoning borrows its spot for the cards and gives it back, and Build Mode takes it
-- while it's on
local function UpdateRightSide()
    inventoryPanel.Visible = not isSummoning and not isBuilding
    buildPanel.Visible = isBuilding and not isSummoning
    rightPanel.Visible = isSummoning
end

--BUILD MODE--

local function UpdateBuildPanel()
    for tool, toolButton in pairs(buildButtons) do
        local isPicked = tool == buildTool
        toolButton.BackgroundColor3 = isPicked and PICKED_COLOR or BUTTON_COLOR
        toolButton:FindFirstChildOfClass("UIStroke").Color = isPicked and TITLE_COLOR or PANEL_STROKE
    end

    local buildHint = buildTool and BUILD_HINTS[buildTool] or "Pick a tool."
    if buildTool == "Repair" then
        buildHint = string.format(buildHint, siege and siege.TeamMaterials or 0)
    end
    buildPanel.Hint.Text = buildHint

    for i, row in ipairs(buildRows) do
        local name = SiegeConfig.Markel.BARRIER_ORDER[i]
        local count = GetBarrierCount(name)
        local isPicked = placingName == name
        row.Visible = buildTool == "Place"
        row.CountLabel.Text = tostring(count)
        row.BackgroundColor3 = isPicked and PICKED_COLOR or BUTTON_COLOR
        row:FindFirstChildOfClass("UIStroke").Color = isPicked and TITLE_COLOR or PANEL_STROKE
        row.AutoButtonColor = count > 0
        row.NameLabel.TextTransparency = count > 0 and 0 or 0.55
        row.CountLabel.TextTransparency = count > 0 and 0 or 0.55
    end

    local hasBarriers = false
    for _, name in ipairs(SiegeConfig.Markel.BARRIER_ORDER) do
        if GetBarrierCount(name) > 0 then
            hasBarriers = true
        end
    end
    buildPanel.Empty.Visible = buildTool == "Place" and not hasBarriers
end

local function SetBuildTool(tool)
    buildTool = tool

    if tool ~= "Place" and placingName then
        SetPlacing(nil)
    end

    UpdateBuildPanel()
    if SiegeHudController.OnBuildTool then SiegeHudController.OnBuildTool(isBuilding and tool or nil) end
end

function SetBuilding(isOn)
    if isOn == isBuilding then return end
    isBuilding = isOn

    if isOn then
        ActionPanelController.ClearSelection()
    end

    UpdateRightSide()
    SetBuildTool(isOn and "Place" or nil)
end

local function BuildBuildPanel()
    buildPanel = Instance.new("Frame")
    buildPanel.Name = "SiegeBuild"
    buildPanel.BackgroundTransparency = 1
    buildPanel.Position = inventoryPanel.Position
    buildPanel.Size = inventoryPanel.Size
    buildPanel.Visible = false
    buildPanel.Parent = root

    local header = rightPanel.SummonHeader:Clone()
    header.Name = "BuildHeader"
    header.Text = "Build Mode"
    header.Parent = buildPanel

    buildDoneButton = NewButton(buildPanel, "DoneButton", UDim2.fromScale(0.52, 0.005), UDim2.fromScale(0.48, 0.065))
    buildDoneButton.BackgroundColor3 = PANEL_STROKE
    buildDoneButton:FindFirstChildOfClass("UIStroke").Color = TITLE_COLOR
    NewText(buildDoneButton, "Label", "Done", UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.9, 0.76), TITLE_COLOR)
    buildDoneButton.Activated:Connect(function()
        SetBuilding(false)
    end)

    local width = (1 - (#BUILD_TOOLS - 1) * 0.035) / #BUILD_TOOLS

    for i, tool in ipairs(BUILD_TOOLS) do
        local toolButton = NewButton(buildPanel, tool .. "Tool", UDim2.fromScale((i - 1) * (width + 0.035), INVENTORY_TOP), UDim2.fromScale(width, 0.1))
        NewText(toolButton, "Label", tool, UDim2.fromScale(0.08, 0.15), UDim2.fromScale(0.84, 0.7), TEXT_COLOR)
        toolButton.Activated:Connect(function()
            SetBuildTool(tool)
        end)
        buildButtons[tool] = toolButton
    end

    local hint = NewText(buildPanel, "Hint", "", UDim2.fromScale(0, INVENTORY_TOP + 0.12), UDim2.fromScale(1, 0.08), DIM_COLOR, Enum.TextXAlignment.Left)
    hint.TextWrapped = true

    local top = INVENTORY_TOP + 0.22
    local step = 0.1

    for i, name in ipairs(SiegeConfig.Markel.BARRIER_ORDER) do
        local row = NewButton(buildPanel, name .. "Row", UDim2.fromScale(0, top + (i - 1) * step), UDim2.fromScale(1, step - 0.015))
        NewText(row, "NameLabel", GetItem(name).DisplayName, UDim2.fromScale(0.05, 0.18), UDim2.fromScale(0.7, 0.64), TEXT_COLOR, Enum.TextXAlignment.Left)
        NewText(row, "CountLabel", "", UDim2.fromScale(0.75, 0.18), UDim2.fromScale(0.2, 0.64), TITLE_COLOR, Enum.TextXAlignment.Right)

        row.Activated:Connect(function()
            if GetBarrierCount(name) <= 0 then
                BoardController.ShowCall("Buy barriers from Markel", LOW_TIME_COLOR)
                return
            end

            SetPlacing(placingName ~= name and name or nil)
            UpdateBuildPanel()
        end)
        buildRows[i] = row
    end

    local empty = NewText(buildPanel, "Empty", "No barriers yet. Markel sells them.", UDim2.fromScale(0, top + #SiegeConfig.Markel.BARRIER_ORDER * step), UDim2.fromScale(1, 0.06), DIM_COLOR)
    empty.Visible = false

    layoutsButton = NewButton(buildPanel, "LayoutsButton", UDim2.fromScale(0, top + #SiegeConfig.Markel.BARRIER_ORDER * step + 0.08), UDim2.fromScale(1, step - 0.015))
    NewText(layoutsButton, "Label", "Layouts", UDim2.fromScale(0.05, 0.18), UDim2.fromScale(0.9, 0.64), TITLE_COLOR)
    layoutsButton.Visible = false
    layoutsButton.Activated:Connect(SiegeLayoutController.Show)
end

function SiegeHudController.IsBuilding()
    return isBuilding
end

-- Build Mode's tool and the barrier picked to place, nil without one (the Siege tutorial's highlights follow them)
function SiegeHudController.GetBuildTool()
    return isBuilding and buildTool or nil
end

function SiegeHudController.GetPlacing()
    return placingName
end

function SiegeHudController.StopBuilding()
    if isBuilding then
        SetBuilding(false)
    end
end

--APPLY--

local function Save(object, properties)
    if saved[object] then return end

    local values = {}
    for _, property in ipairs(properties) do
        values[property] = object[property]
    end
    saved[object] = values
end

local function Restore()
    for object, values in pairs(saved) do
        for property, value in pairs(values) do
            object[property] = value
        end
    end

    saved = {}
end

local function SetExtrasVisible(isVisible)
    quickHeader.Visible = isVisible
    bagLabel.Visible = isVisible

    for _, slot in ipairs(quickSlots) do
        slot.Visible = isVisible
    end

    if not isVisible then
        inventoryPanel.Visible = false
        buildPanel.Visible = false
    end
end

-- Siege on: the grid layout, the Inventory in the summon cards' spot. Siege off: everything back as it was
function SiegeHudController.Apply(isSiege)
    if isSiege == isApplied then return end
    isApplied = isSiege

    if isSiege then
        for _, action in ipairs(GRID_ORDER) do
            local savedButton = buttonsByAction[action]
            if savedButton and savedButton:GetAttribute("Action") then
                Save(savedButton, {"Position", "Size", "Visible"})
                Save(savedButton.KeybindBadge, {"Position", "Size"})
                Save(savedButton.Label, {"Position", "Size"})
                Save(savedButton.CostLabel, {"Position", "Size"})
                FitInside(savedButton)
            end
        end
        Save(rightPanel, {"Visible"})

        SetExtrasVisible(true)
        UpdateRightSide()
        SiegeHudController.Update()
    else
        dragging = nil
        isSummoning = false
        placingName = nil
        if isBuilding and SiegeHudController.OnBuildTool then
            SiegeHudController.OnBuildTool(nil)
        end
        isBuilding = false
        buildTool = nil
        SetExtrasVisible(false)
        SetTab("Inventory")
        ArtifactTooltip.Details.HuntersSouvenir = nil
        Restore()
    end
end

-- Stops placing (the last barrier is up, or the intermission is over)
function SiegeHudController.StopPlacing()
    if placingName then
        SetPlacing(nil)
        if isBuilding then
            UpdateBuildPanel()
        end
    end
end

function SiegeHudController.Update(turnState)
    if turnState then
        siege = turnState.Siege
        phase = turnState.Phase
        relics = turnState.Artifacts or {}
    end

    if not isApplied then return end

    -- Build Mode is only for the intermission
    if isBuilding and not (siege and siege.isIntermission) then
        SetBuilding(false)
    end

    UpdateRightSide()

    LayOutGrid()
    if isBuilding then
        UpdateBuildPanel()
    end
    buildModeButton.Visible = siege ~= nil and siege.isIntermission
    layoutsButton.Visible = SiegeLayoutController.CanPick()
    if devIntermissionButton then
        devIntermissionButton.Visible = siege ~= nil and not siege.isIntermission
    end
    UpdateQuickSlots()
    UpdateInventory()
    UpdateRelics()

    if siege then
        local text = string.format("Bag %d/%d", siege.Bag, siege.BagSize)

        -- The slugs in the next shot, and the ones the next reload loads
        for name in pairs(siege.NextSlugs or {}) do
            text ..= string.format("   %s loaded", name)
        end
        if siege.LoadSlug then
            text ..= string.format("   Reload: %s %d", siege.LoadSlug, siege.Slugs[siege.LoadSlug] or 0)
        end

        bagLabel.Text = text
    end
end

local init = false
function SiegeHudController.Init()
    if init then return end
    init = true

    root = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD"):WaitForChild("Root")
    actionPanel = root:WaitForChild("ActionPanel")
    rightPanel = root:WaitForChild("RightPanel")
    abilityPanel = root:WaitForChild("AbilityPanel")

    for _, child in ipairs(actionPanel:GetChildren()) do
        local action = child:IsA("TextButton") and child:GetAttribute("Action")
        if action then
            buttonsByAction[action] = child
        end
    end

    BuildQuickSlots()
    BuildInventory()
    BuildBuildPanel()

    -- The bag's count sits just above the shotgun and its loaded shells, which fill their own bar
    ammoBar = root:WaitForChild("AmmoBar")
    bagLabel = NewText(root, "SiegeBag", "", UDim2.new(ammoBar.Position.X, ammoBar.Position.Y - UDim.new(0.035, 0)),
        UDim2.new(ammoBar.Size.X, UDim.new(0.032, 0)), TEXT_COLOR, Enum.TextXAlignment.Left)
    bagLabel.Visible = false

    RunService.Heartbeat:Connect(function()
        if not isApplied then return end

        local isPicked = ActionPanelController.SelectedAction == "Summon"
        if isPicked == isSummoning then return end

        isSummoning = isPicked
        UpdateRightSide()
    end)

    -- Siege's keys; outside Siege they do nothing
    InputController.OnExtraAction = function(action)
        if not isApplied then return false end

        if action == "QuickSlot1" then
            UseItem(quickItems[1])
        elseif action == "QuickSlot2" then
            UseItem(quickItems[2])
        else
            return false
        end

        return true
    end
end

return SiegeHudController
