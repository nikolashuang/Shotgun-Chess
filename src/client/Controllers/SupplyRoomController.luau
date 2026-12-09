local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local SiegeArt = require(ReplicatedStorage.Shared.UI.SiegeArt)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)

-- The board lifts off the top of the screen as the supply room slides up from below, and the reverse on the way out
local SLIDE_TIME = 0.6
local SLIDE_INFO = TweenInfo.new(SLIDE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
-- Shown around the room where the screen isn't 16:9
local LETTERBOX_COLOR = Color3.fromHex("1E1820")
-- Devs can flip into the room mid-fight to test it until Siege sends players there
local DEV_TOGGLE_KEY = Enum.KeyCode.F6
local STATUS_FONT = Font.new("rbxasset://fonts/families/Fondamento.json")
local STATUS_COLOR = Color3.fromHex("F1D4AC")

-- The Siege supply room: a free-movement screen with the Ammo Cabinet, Doctor Rook and the door back out
local SupplyRoomController = {}

-- Called when a player clicks the Ammo Cabinet or Doctor Rook; Siege fills these in
SupplyRoomController.OnAmmoCabinet = nil
SupplyRoomController.OnDoctorRook = nil
-- Called once the room has slid away again after leaving through the door
SupplyRoomController.OnLeft = nil

local hud = nil
local room = nil
local boardRoot = nil
local boardHome = nil
local statusLabel = nil
local isOpen = false
local isSliding = false
local tweens = {}

local function CellBox(box)
    local cells = SiegeArt.SUPPLY_ROOM_CELLS
    local left, top, width, height = table.unpack(box)
    return UDim2.fromScale(left / cells.X, top / cells.Y), UDim2.fromScale(width / cells.X, height / cells.Y)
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

-- An invisible button over part of the art; hovering swaps its layer to the outlined version
local function NewHotspot(art, name, box, layer, image, hoverImage, onClick)
    local position, size = CellBox(box)
    local hotspot = Instance.new("TextButton")
    hotspot.Name = name
    hotspot.Text = ""
    hotspot.BackgroundTransparency = 1
    hotspot.Position = position
    hotspot.Size = size
    hotspot.ZIndex = 5
    hotspot.Parent = art

    if layer then
        hotspot.MouseEnter:Connect(function()
            layer.Image = hoverImage
        end)
        hotspot.MouseLeave:Connect(function()
            layer.Image = image
        end)
    end

    hotspot.Activated:Connect(function()
        if not isOpen or isSliding then return end
        onClick()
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

    local cabinet = NewLayer(art, "AmmoCabinet", SiegeArt.AMMO_CABINET)
    local doctor = NewLayer(art, "DoctorRook", SiegeArt.DOCTOR_ROOK)

    NewHotspot(art, "AmmoCabinetButton", SiegeArt.AMMO_CABINET_BOX, cabinet, SiegeArt.AMMO_CABINET, SiegeArt.AMMO_CABINET_HOVER, function()
        if SupplyRoomController.OnAmmoCabinet then SupplyRoomController.OnAmmoCabinet() end
    end)
    NewHotspot(art, "DoctorRookButton", SiegeArt.DOCTOR_ROOK_BOX, doctor, SiegeArt.DOCTOR_ROOK, SiegeArt.DOCTOR_ROOK_HOVER, function()
        if SupplyRoomController.OnDoctorRook then SupplyRoomController.OnDoctorRook() end
    end)
    -- What's left in the bag, the team's shells and Doctor Rook's bandages, along the bottom of the room
    statusLabel = Instance.new("TextLabel")
    statusLabel.Name = "Status"
    statusLabel.AnchorPoint = Vector2.new(0.5, 1)
    statusLabel.Position = UDim2.fromScale(0.5, 0.97)
    statusLabel.Size = UDim2.fromScale(0.9, 0.07)
    statusLabel.BackgroundTransparency = 1
    statusLabel.FontFace = STATUS_FONT
    statusLabel.TextScaled = true
    statusLabel.TextColor3 = STATUS_COLOR
    statusLabel.Text = ""
    statusLabel.ZIndex = 6
    statusLabel.Parent = art

    local stroke = Instance.new("UIStroke")
    stroke.Color = LETTERBOX_COLOR
    stroke.Thickness = 2
    stroke.Parent = statusLabel

    NewHotspot(art, "ExitDoorButton", SiegeArt.EXIT_DOOR_BOX, nil, nil, nil, function()
        SupplyRoomController.Close()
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

function SupplyRoomController.SetStatus(text)
    if statusLabel then
        statusLabel.Text = text
    end
end

function SupplyRoomController.IsOpen()
    return isOpen
end

function SupplyRoomController.Open()
    if isOpen or isSliding then return end
    isOpen = true
    Slide(true)
end

function SupplyRoomController.Close()
    if not isOpen or isSliding then return end
    isOpen = false
    Slide(false, SupplyRoomController.OnLeft)
end

-- Snaps back to the board without sliding, for when the match ends while the player is in the room
function SupplyRoomController.Reset()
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
