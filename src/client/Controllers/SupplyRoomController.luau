local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local ContentProvider = game:GetService("ContentProvider")

local SiegeArt = require(ReplicatedStorage.Shared.UI.SiegeArt)
local SupplyRoomFloor = require(ReplicatedStorage.Shared.UI.SupplyRoomFloor)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local RoomKingClass = require(script.Parent.Parent.UI.RoomKingClass)
local SupplyRoomPath = require(script.Parent.Parent.UI.SupplyRoomPath)

-- The board lifts off the top of the screen as the supply room slides up from below, and the reverse on the way out
local SLIDE_TIME = 0.6
local SLIDE_INFO = TweenInfo.new(SLIDE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
-- Shown around the room where the screen isn't 16:9
local LETTERBOX_COLOR = Color3.fromHex("1E1820")
-- Devs can flip into the room mid-fight to test it until Siege sends players there
local DEV_TOGGLE_KEY = Enum.KeyCode.F6
local STATUS_FONT = Font.new("rbxasset://fonts/families/Fondamento.json")
local STATUS_COLOR = Color3.fromHex("F1D4AC")
-- The player's own things in a row along the bottom of the room: its height as a share of the room's, and each
-- entry's text width as a share of the row's. The team's shells and materials show when their piles are hovered
local STATUS_HEIGHT = 0.055
local STATUS_WIDTH = 0.46
local STATUS_ENTRIES = {
    {Name = "Shells", TextWidth = 0.125},
    {Name = "Materials", TextWidth = 0.086},
    {Name = "Silver", TextWidth = 0.13},
    {Name = "Hourglass", TextWidth = 0.188},
}
-- Hovering the team's piles: a card over the pile, its text height as a share of the room's, and the count's
-- size against the rest
local PILE_TEXT = 0.034
local PILE_COUNT_SCALE = 1.7
local PILE_COUNT_COLOR = "#FFD27A"
local PILE_BACK_COLOR = Color3.fromHex("332A35")

-- The Siege supply room: a free-movement screen where the King walks to the ammo, Doctor Rook, the plank pile, the
-- Gunsmith and the door back out. Clicking or tapping the floor walks him there; clicking a thing walks him over to
-- use it. Teammates down there at the same time walk around too
local SupplyRoomController = {}

-- Called when a player clicks the Ammo Cabinet, Doctor Rook, plank pile or Gunsmith; Siege fills these in
SupplyRoomController.OnAmmoCabinet = nil
SupplyRoomController.OnDoctorRook = nil
SupplyRoomController.OnPlankPile = nil
SupplyRoomController.OnGunsmith = nil
-- Called once the room has slid away again after leaving through the door
SupplyRoomController.OnLeft = nil
-- Called with where the player's King is walking to, so teammates can see
SupplyRoomController.OnWalk = nil
-- Called as the player's King sets off anywhere
SupplyRoomController.OnWalkStarted = nil

local hud = nil
local room = nil
local boardRoot = nil
local boardHome = nil
-- The status row's number labels by entry name, the latest status, and the hotspot whose hover box is up
local statusTexts = {}
local status = nil
local hoveredSpot = nil
local pileCard = nil
local isOpen = false
local isSliding = false
local tweens = {}
-- Doctor Rook and the Gunsmith, stepped through their sheets while the room is on screen
local animated = {}
-- The player's King, his class outfit, and teammates' Kings by user id
local ownKing = nil
local ownClass = nil
local teammates = {}
-- The hoverable things, furthest back first
local depthOrder = {}

local function CellBox(box)
    local cells = SiegeArt.SUPPLY_ROOM_CELLS
    local left, top, width, height = table.unpack(box)
    return UDim2.fromScale(left / cells.X, top / cells.Y), UDim2.fromScale(width / cells.X, height / cells.Y)
end

-- What hovering the team's piles says, from the latest status: the count, and what comes after it
local SPOT_TOOLTIPS = {
    AmmoCabinet = function()
        return status.TeamShells, "Shells Left, Click to fill your bag"
    end,
    PlankPile = function()
        return status.Pile, "Material Left, Click to carry"
    end,
}

-- The pile's count in bold and bigger than the rest, on a card over the pile
local function ShowSpotTooltip(hotspot, stand)
    if not status or not SPOT_TOOLTIPS[stand] then return end
    hoveredSpot = {Hotspot = hotspot, Stand = stand}

    local count, rest = SPOT_TOOLTIPS[stand]()
    local textSize = math.max(math.floor(room.Art.AbsoluteSize.Y * PILE_TEXT), 12)
    pileCard.Text.TextSize = textSize
    pileCard.Text.Text = string.format('<b>There are:</b>\n<b><font size="%d" color="%s">%d</font></b> <b>%s</b>',
        math.floor(textSize * PILE_COUNT_SCALE), PILE_COUNT_COLOR, count, rest)
    -- Grows away from the nearer edge of the room, so a pile by the wall doesn't push it off screen
    local left, width = hotspot.Position.X.Scale, hotspot.Size.X.Scale
    local isLeftSide = left + width / 2 < 0.5
    pileCard.AnchorPoint = Vector2.new(isLeftSide and 0 or 1, 1)
    pileCard.Position = UDim2.fromScale(isLeftSide and left or left + width, hotspot.Position.Y.Scale)
    pileCard.Visible = true
end

local function HideSpotTooltip(hotspot)
    if hoveredSpot and hoveredSpot.Hotspot ~= hotspot then return end
    hoveredSpot = nil
    pileCard.Visible = false
end

local function BuildPileCard(art)
    pileCard = Instance.new("Frame")
    pileCard.Name = "PileCard"
    pileCard.AnchorPoint = Vector2.new(0.5, 1)
    pileCard.AutomaticSize = Enum.AutomaticSize.XY
    pileCard.Size = UDim2.fromScale(0, 0)
    pileCard.BackgroundColor3 = PILE_BACK_COLOR
    pileCard.BackgroundTransparency = 0.1
    pileCard.Visible = false
    pileCard.ZIndex = 25
    pileCard.Parent = art

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = pileCard
    local padding = Instance.new("UIPadding")
    for _, side in ipairs({"PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight"}) do
        padding[side] = UDim.new(0, 10)
    end
    padding.Parent = pileCard
    local border = Instance.new("UIStroke")
    border.Color = Color3.fromHex("9C574B")
    border.Thickness = 2
    border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    border.Parent = pileCard

    local text = Instance.new("TextLabel")
    text.Name = "Text"
    text.AutomaticSize = Enum.AutomaticSize.XY
    text.Size = UDim2.fromScale(0, 0)
    text.BackgroundTransparency = 1
    text.RichText = true
    text.FontFace = STATUS_FONT
    text.TextColor3 = STATUS_COLOR
    text.TextXAlignment = Enum.TextXAlignment.Left
    text.ZIndex = 26
    text.Parent = pileCard
end

local function NewLayer(parent, name, image)
    local layer = Instance.new("ImageLabel")
    layer.Name = name
    layer.Image = image
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ResampleMode = Enum.ResamplerMode.Pixelated
    layer.Parent = parent

    return layer
end

-- Things further back are drawn under those in front, and a King between the ones behind and in front of him
local function LayerDepth(name)
    return 2 * table.find(depthOrder, name)
end

local function KingDepth(y)
    local behind = 0
    for _, name in ipairs(depthOrder) do
        if SupplyRoomFloor.DEPTHS[name] > y then
            behind += 1
        end
    end
    return 2 * behind + 1
end

-- Sends the player's King toward (x, y), telling teammates where he ends up
local function WalkOwnKing(x, y, onArrive)
    if not ownKing then return end
    if SupplyRoomController.OnWalkStarted then SupplyRoomController.OnWalkStarted() end
    ownKing:WalkTo(x, y, onArrive)

    local last = ownKing.Path[#ownKing.Path]
    if SupplyRoomController.OnWalk then
        SupplyRoomController.OnWalk(last and last[1] or ownKing.X, last and last[2] or ownKing.Y)
    end
end

-- The floor point under a spot on the screen, or nil off the room's picture
local function ScreenToFloor(position)
    local art = room:FindFirstChild("Art")
    local point = Vector2.new(position.X, position.Y)
    if hud.IgnoreGuiInset then
        point += GuiService:GetGuiInset()
    end

    local relative = (point - art.AbsolutePosition) / art.AbsoluteSize
    if relative.X < 0 or relative.X > 1 or relative.Y < 0 or relative.Y > 1 then return nil end

    local cells = SiegeArt.SUPPLY_ROOM_CELLS
    return SupplyRoomPath.FromCells(relative.X * cells.X, relative.Y * cells.Y)
end

-- A layer covering just box, showing one frame of a sheet at a time
local function NewAnimatedLayer(parent, name, sheet, box)
    local layer = NewLayer(parent, name, sheet)
    layer.Position, layer.Size = CellBox(box)
    layer.ImageRectSize = Vector2.new(box[3], box[4]) * SiegeArt.SHEET_SCALE
    table.insert(animated, layer)

    return layer
end

local function StepAnimations()
    local frame = math.floor(time() / SiegeArt.SHEET_FRAME_TIME) % SiegeArt.SHEET_FRAMES
    local column, row = frame % SiegeArt.SHEET_COLUMNS, frame // SiegeArt.SHEET_COLUMNS
    for _, layer in ipairs(animated) do
        layer.ImageRectOffset = Vector2.new(column * layer.ImageRectSize.X, row * layer.ImageRectSize.Y)
    end
end

-- The outlined version of a layer, drawn over it and hidden until hovered. It's on screen (just see-through) from the
-- start so it's loaded before the first hover, and swapping is instant
local function NewHoverTwin(layer, hoverImage)
    local twin = layer:Clone()
    twin.Name = layer.Name .. "Hover"
    twin.Image = hoverImage
    twin.ImageTransparency = 1
    twin.ZIndex = layer.ZIndex
    twin.Parent = layer.Parent

    if table.find(animated, layer) then
        table.insert(animated, twin)
    end

    return twin
end

-- An invisible button over part of the art; hovering swaps its layer to the outlined version, and clicking walks the
-- King to its stand (SupplyRoomFloor.STANDS) before using it
local function NewHotspot(art, name, box, layer, image, hoverImage, stand, onClick)
    local twin = layer and NewHoverTwin(layer, hoverImage)
    local position, size = CellBox(box)
    local hotspot = Instance.new("TextButton")
    hotspot.Name = name
    hotspot.Text = ""
    hotspot.BackgroundTransparency = 1
    hotspot.Position = position
    hotspot.Size = size
    hotspot.ZIndex = 20
    hotspot.Parent = art

    hotspot.MouseEnter:Connect(function()
        if layer then
            twin.ImageTransparency = 0
            layer.ImageTransparency = 1
        end
        ShowSpotTooltip(hotspot, stand)
    end)
    hotspot.MouseLeave:Connect(function()
        if layer then
            twin.ImageTransparency = 1
            layer.ImageTransparency = 0
        end
        HideSpotTooltip(hotspot)
    end)

    hotspot.Activated:Connect(function()
        if not isOpen or isSliding then return end
        local x, y = table.unpack(SupplyRoomFloor.STANDS[stand])
        WalkOwnKing(x, y, function()
            if isOpen and not isSliding then onClick() end
        end)
    end)
end

local function BuildRoom()
    room = Instance.new("Frame")
    room.Name = "SupplyRoom"
    room.BackgroundColor3 = LETTERBOX_COLOR
    room.BorderSizePixel = 0
    room.Size = UDim2.fromScale(1, 1)
    room.Position = UDim2.fromScale(0, 1)
    room.Visible = false
    room.ZIndex = 2
    room.Parent = hud

    local cells = SiegeArt.SUPPLY_ROOM_CELLS
    local art = NewLayer(room, "Art", SiegeArt.SUPPLY_ROOM)
    art.AnchorPoint = Vector2.new(0.5, 0.5)
    art.Position = UDim2.fromScale(0.5, 0.5)
    local aspect = Instance.new("UIAspectRatioConstraint")
    aspect.AspectRatio = cells.X / cells.Y
    aspect.Parent = art

    for name in pairs(SupplyRoomFloor.DEPTHS) do
        table.insert(depthOrder, name)
    end
    table.sort(depthOrder, function(a, b)
        return SupplyRoomFloor.DEPTHS[a] > SupplyRoomFloor.DEPTHS[b]
    end)

    local cabinet = NewLayer(art, "AmmoCabinet", SiegeArt.AMMO_CABINET)
    local doctor = NewAnimatedLayer(art, "DoctorRook", SiegeArt.DOCTOR_ROOK_SHEET, SiegeArt.DOCTOR_ROOK_BOX)
    local planks = NewLayer(art, "PlankPile", SiegeArt.PLANK_PILE)
    local gunsmith = NewAnimatedLayer(art, "Gunsmith", SiegeArt.GUNSMITH_SHEET, SiegeArt.GUNSMITH_BOX)
    for _, layer in ipairs({cabinet, doctor, planks, gunsmith}) do
        layer.ZIndex = LayerDepth(layer.Name)
    end

    NewHotspot(art, "AmmoCabinetButton", SiegeArt.AMMO_CABINET_BOX, cabinet, SiegeArt.AMMO_CABINET, SiegeArt.AMMO_CABINET_HOVER, "AmmoCabinet", function()
        if SupplyRoomController.OnAmmoCabinet then SupplyRoomController.OnAmmoCabinet() end
    end)
    NewHotspot(art, "DoctorRookButton", SiegeArt.DOCTOR_ROOK_BOX, doctor, SiegeArt.DOCTOR_ROOK_SHEET, SiegeArt.DOCTOR_ROOK_SHEET_HOVER, "DoctorRook", function()
        if SupplyRoomController.OnDoctorRook then SupplyRoomController.OnDoctorRook() end
    end)
    NewHotspot(art, "PlankPileButton", SiegeArt.PLANK_PILE_BOX, planks, SiegeArt.PLANK_PILE, SiegeArt.PLANK_PILE_HOVER, "PlankPile", function()
        if SupplyRoomController.OnPlankPile then SupplyRoomController.OnPlankPile() end
    end)
    NewHotspot(art, "GunsmithButton", SiegeArt.GUNSMITH_BOX, gunsmith, SiegeArt.GUNSMITH_SHEET, SiegeArt.GUNSMITH_SHEET_HOVER, "Gunsmith", function()
        if SupplyRoomController.OnGunsmith then SupplyRoomController.OnGunsmith() end
    end)
    -- The player's own things along the bottom of the room as icons and numbers: his shells, the materials he
    -- carries and his turn time
    local row = Instance.new("Frame")
    row.Name = "Status"
    row.AnchorPoint = Vector2.new(0.5, 1)
    row.Position = UDim2.fromScale(0.5, 0.975)
    row.Size = UDim2.fromScale(STATUS_WIDTH, STATUS_HEIGHT)
    row.BackgroundTransparency = 1
    row.ZIndex = 21
    row.Parent = art

    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Padding = UDim.new(0.025, 0)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = row

    -- The icon is as wide as the row is tall
    local cells = SiegeArt.SUPPLY_ROOM_CELLS
    local iconWidth = STATUS_HEIGHT * cells.Y / (STATUS_WIDTH * cells.X)
    for order, info in ipairs(STATUS_ENTRIES) do
        -- A blank button, so a click on it doesn't walk the King
        local entry = Instance.new("TextButton")
        entry.Name = info.Name
        entry.Text = ""
        entry.AutoButtonColor = false
        entry.LayoutOrder = order
        entry.Size = UDim2.fromScale(iconWidth + info.TextWidth, 1)
        entry.BackgroundTransparency = 1
        entry.ZIndex = 21
        entry.Parent = row

        local size = SiegeArt.SUPPLY_ICON_SIZE
        local icon = Instance.new("ImageLabel")
        icon.Name = "Icon"

        if info.Name == "Silver" then
            -- Expedition's Silver coin, as on the board
            local template = Players.LocalPlayer.PlayerGui:WaitForChild("ExpeditionScreen"):WaitForChild("Root"):WaitForChild("MapView")
                :WaitForChild("RunPanel"):WaitForChild("Silver"):WaitForChild("Icon")
            icon.Image = template.Image
            icon.ImageRectSize = template.ImageRectSize
            icon.ImageRectOffset = template.ImageRectOffset
        else
            icon.Image = SiegeArt.SUPPLY_ICONS
            icon.ImageRectSize = Vector2.new(size, size)
            icon.ImageRectOffset = Vector2.new(SiegeArt.SUPPLY_ICON_ORDER[info.Name] * size, 0)
        end
        icon.ResampleMode = Enum.ResamplerMode.Pixelated
        icon.BackgroundTransparency = 1
        icon.Size = UDim2.fromScale(iconWidth / (iconWidth + info.TextWidth), 1)
        icon.ZIndex = 21
        icon.Parent = entry

        if info.TextWidth > 0 then
            local text = Instance.new("TextLabel")
            text.Name = "Text"
            text.AnchorPoint = Vector2.new(1, 0.5)
            text.Position = UDim2.fromScale(1, 0.5)
            text.Size = UDim2.fromScale(info.TextWidth / (iconWidth + info.TextWidth) * 0.92, 0.7)
            text.BackgroundTransparency = 1
            text.FontFace = STATUS_FONT
            text.TextScaled = true
            text.TextXAlignment = Enum.TextXAlignment.Left
            text.TextColor3 = STATUS_COLOR
            text.Text = ""
            text.ZIndex = 21
            text.Parent = entry

            local stroke = Instance.new("UIStroke")
            stroke.Color = LETTERBOX_COLOR
            stroke.Thickness = 2
            stroke.Parent = text
            statusTexts[info.Name] = text
        end
    end

    NewHotspot(art, "ExitDoorButton", SiegeArt.EXIT_DOOR_BOX, nil, nil, nil, "ExitDoor", function()
        SupplyRoomController.Close()
    end)

    BuildPileCard(art)

    -- Every picture the room swaps to, loaded up front
    local images = {}
    for _, image in ipairs({SiegeArt.AMMO_CABINET_HOVER, SiegeArt.DOCTOR_ROOK_SHEET_HOVER, SiegeArt.PLANK_PILE_HOVER, SiegeArt.GUNSMITH_SHEET_HOVER}) do
        table.insert(images, image)
    end
    task.spawn(function()
        ContentProvider:PreloadAsync(images)
    end)
end

local function Slide(toRoom, done)
    isSliding = true
    room.Visible = true

    -- Measured each time, since the touch layout can move the board's Root after Init
    if toRoom then boardHome = boardRoot.Position end
    local lifted = boardHome - UDim2.fromScale(0, 1)

    local boardTween = TweenService:Create(boardRoot, SLIDE_INFO, {Position = toRoom and lifted or boardHome})
    local tween = TweenService:Create(room, SLIDE_INFO, {Position = UDim2.fromScale(0, toRoom and 0 or 1)})
    tweens = {boardTween, tween}
    tween.Completed:Once(function(state)
        if state ~= Enum.PlaybackState.Completed then return end
        isSliding = false
        room.Visible = toRoom
        boardRoot.Visible = not toRoom
        if done then done() end
    end)

    boardRoot.Visible = true
    boardTween:Play()
    tween:Play()
end

-- The room's picture, for panels that sit over it (Doctor Rook's)
function SupplyRoomController.GetArt()
    return room:FindFirstChild("Art")
end

-- newStatus: {Bag, BagSize, Materials, MaterialsMax, Pile, TeamShells, Silver, TurnLeft} (TurnLeft as text, nil on the
-- enemy's turn)
function SupplyRoomController.SetStatus(newStatus)
    status = newStatus
    if not statusTexts.Shells then return end

    statusTexts.Shells.Text = string.format("%d/%d", status.Bag, status.BagSize)
    statusTexts.Materials.Text = string.format("%d/%d", status.Materials, status.MaterialsMax)
    statusTexts.Hourglass.Text = status.TurnLeft or "Enemy turn"
    statusTexts.Silver.Text = tostring(status.Silver or 0)
    if hoveredSpot then
        ShowSpotTooltip(hoveredSpot.Hotspot, hoveredSpot.Stand)
    end
end

function SupplyRoomController.IsOpen()
    return isOpen
end

-- others are teammates already in the room: {userId, class, x, y}
function SupplyRoomController.Open(others)
    if isOpen or isSliding then return end
    isOpen = true

    local x, y = table.unpack(SupplyRoomFloor.ARRIVE)
    if ownKing then
        ownKing:SetClass(ownClass)
        ownKing:Teleport(x, y)
    else
        ownKing = RoomKingClass.new(SupplyRoomController.GetArt(), ownClass, x, y, KingDepth)
    end
    for _, other in ipairs(others or {}) do
        SupplyRoomController.ShowTeammate(table.unpack(other))
    end

    Slide(true)
end

-- The player's class, for his King's outfit in the room
function SupplyRoomController.SetClass(className)
    ownClass = className
    if ownKing then ownKing:SetClass(className) end
end

-- A teammate's King coming in through the door, or already in the room as the player arrives
function SupplyRoomController.ShowTeammate(userId, className, x, y)
    local king = teammates[userId]
    if king then
        king:SetClass(className)
        king:Teleport(x, y)
    else
        teammates[userId] = RoomKingClass.new(SupplyRoomController.GetArt(), className, x, y, KingDepth)
    end
end

function SupplyRoomController.WalkTeammate(userId, x, y)
    local king = teammates[userId]
    if king then king:WalkTo(x, y) end
end

function SupplyRoomController.RemoveTeammate(userId)
    local king = teammates[userId]
    if king then
        king:Destroy()
        teammates[userId] = nil
    end
end

function SupplyRoomController.Close()
    if not isOpen or isSliding then return end
    isOpen = false
    Slide(false, SupplyRoomController.OnLeft)
end

-- Snaps back to the board without sliding, for when the match ends while the player is in the room
function SupplyRoomController.Reset()
    -- Teammates' Kings belong to this match, whether or not the player was in the room
    for userId in pairs(teammates) do
        SupplyRoomController.RemoveTeammate(userId)
    end
    if not room or not (isOpen or isSliding) then return end
    for _, tween in ipairs(tweens) do
        tween:Cancel()
    end
    isOpen, isSliding = false, false
    room.Position = UDim2.fromScale(0, 1)
    room.Visible = false
    boardRoot.Position = boardHome
    boardRoot.Visible = true
end

local init = false
function SupplyRoomController.Init()
    if init then return end
    init = true

    local player = Players.LocalPlayer
    hud = player.PlayerGui:WaitForChild("GameHUD")
    boardRoot = hud:WaitForChild("Root")
    -- The Menu button shares the room's layer, so it stays clickable over the room
    hud:WaitForChild("MenuButton").ZIndex = 3

    BuildRoom()
    RunService.Heartbeat:Connect(function(dt)
        if room.Visible then StepAnimations() end
        if ownKing then ownKing:Update(dt) end
        for _, king in pairs(teammates) do
            king:Update(dt)
        end
    end)

    -- Clicking or tapping the floor walks the King there; things in the room are buttons, so those clicks are taken
    UserInputService.InputBegan:Connect(function(input, processed)
        if processed or not isOpen or isSliding then return end
        local kind = input.UserInputType
        if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.MouseButton2 and kind ~= Enum.UserInputType.Touch then return end

        local x, y = ScreenToFloor(input.Position)
        if x then WalkOwnKing(x, y) end
    end)
    -- Leaving the match hides the game screen; the board must be back in place for the next one
    hud:GetPropertyChangedSignal("Enabled"):Connect(function()
        if not hud.Enabled then SupplyRoomController.Reset() end
    end)

    if DevConfig.IsDev(player) then
        UserInputService.InputBegan:Connect(function(input, processed)
            if processed or input.KeyCode ~= DEV_TOGGLE_KEY or not hud.Enabled then return end
            if isOpen then SupplyRoomController.Close() else SupplyRoomController.Open() end
        end)
    end
end

return SupplyRoomController
