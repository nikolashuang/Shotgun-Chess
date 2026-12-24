local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local BoardClip = require(script.Parent.Parent.UI.BoardClip)
local DoctorRookSprites = require(script.Parent.Parent.UI.DoctorRookSprites)
local SiegeUI = require(script.Parent.Parent.UI.SiegeUI)
local SoundController = require(script.Parent.SoundController)

local BossRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BossRemote")

local RookConfig = BossConfig.BossRush.DoctorRook

-- The boss's death and his army leaving play out before the wagon comes
local ARRIVE_DELAY = 2.4
local ROLL_IN_TIME = 2.2
local ROLL_OUT_TIME = 1.4

-- Over everything on the board; the panel is over that
local WAGON_Z = 15
local PANEL_Z = 30

local ROOK_FRAME_TIME = 0.22
local LANTERN_FRAME_TIME = 0.3
local ROLL_FRAME_TIME = 0.06

-- The wagon on the board, in tiles from the bottom left: the row it stands on, where it stops, and off either side
local WAGON_ROW = 7
local STOP_COLUMN = 5.5
local OUTSIDE = 3

-- In tiles from the middle of the wagon's wheels: the middles of its drawing and of Doctor Rook's, who waits in front
-- of it like Minsky and Markel do, and the window he hops out of
local WAGON_SPOT = Vector2.new(0, 29 / 23)
local ROOK_SPOT = Vector2.new(-1, -0.45)
local WINDOW_SPOT = Vector2.new(0, 1.05)
local HOP_TIME = 0.35
local HOP_HEIGHT = 0.6

-- Both offers' notes share a size, this share of a button's height
local NOTE_TEXT_SCALE = 0.19

local LINES = {
    "That looked painful. Hold still, this won't take long.",
    "Another King down. Let me have a look at you.",
    "I came as fast as the wagon would go.",
    "Still standing? Good. Let's keep it that way.",
}

local board = nil
local hud = nil
local panel = nil
local wagon = nil
-- {Health, MaxHealth, Next, Beaten, Total} from the server, while Doctor Rook is here
local visit = nil
-- Bumped by every arrival and goodbye, so an old one's delays do nothing
local visitToken = 0

-- Boss Rush: between two bosses Doctor Rook drives his Medical Wagon onto the board and offers the player's King a
-- treatment
local DoctorRookController = {}

--WAGON--

local function PlaceWagon(column)
    local size = BoardConfig.SIZE
    wagon.Frame.Position = UDim2.fromScale((column - 0.5) / size, 1 - (WAGON_ROW - 1) / size)
end

local function PlaceRook(spot, transparency)
    wagon.Rook.Position = UDim2.fromScale(spot.X, -spot.Y)
    wagon.Rook.ImageTransparency = transparency
end

-- A frame one tile big standing where the wagon's wheels do, everything in it placed in tiles
local function BuildWagon()
    local size = BoardConfig.SIZE

    local frame = Instance.new("Frame")
    frame.Name = "MedicalWagon"
    frame.BackgroundTransparency = 1
    frame.Size = UDim2.fromScale(1 / size, 1 / size)
    frame.Interactable = false

    -- Rolling in and out, the wagon goes under the board's border
    local clip = BoardClip.New(board, "MedicalWagonClip", WAGON_Z)
    frame.Parent = clip

    wagon = {
        Clip = clip,
        Frame = frame,
        Cart = DoctorRookSprites.New("Wagon", frame, UDim2.fromScale(WAGON_SPOT.X, -WAGON_SPOT.Y), 1, 1),
        Rook = DoctorRookSprites.New("Rook", frame, UDim2.new(), 1, 2),
        isRolling = false,
    }
    PlaceRook(WINDOW_SPOT, 1)
end

local function RemoveWagon()
    if not wagon then return end

    wagon.Clip:Destroy()
    wagon = nil
end

local function Animate(image, effectName, frameTime)
    DoctorRookSprites.SetFrame(image, effectName, math.floor(time() / frameTime) % DoctorRookSprites.GetFrameCount(effectName) + 1)
end

local function StepWagon()
    if not wagon then return end

    Animate(wagon.Rook, "Rook", ROOK_FRAME_TIME)

    if wagon.isRolling then
        Animate(wagon.Cart, "WagonRoll", ROLL_FRAME_TIME)
    else
        Animate(wagon.Cart, "Wagon", LANTERN_FRAME_TIME)
    end
end

-- Calls onStep(0 to 1) every frame for duration; returns whether it finished before the visit was cut short
local function Run(duration, onStep)
    local token = visitToken
    local startTime = time()

    while token == visitToken and wagon do
        local alpha = math.min((time() - startTime) / duration, 1)
        onStep(alpha)
        if alpha >= 1 then return true end

        RunService.RenderStepped:Wait()
    end

    return false
end

local function Roll(fromColumn, toColumn, duration, easingDirection)
    wagon.isRolling = true

    local hasArrived = Run(duration, function(alpha)
        PlaceWagon(fromColumn + (toColumn - fromColumn) * TweenService:GetValue(alpha, Enum.EasingStyle.Quad, easingDirection))
    end)

    if hasArrived then
        wagon.isRolling = false
    end

    return hasArrived
end

-- Doctor Rook climbing out of his wagon, or back in
local function HopRook(fromSpot, toSpot, isLeaving)
    return Run(HOP_TIME, function(alpha)
        local arc = Vector2.new(0, math.sin(alpha * math.pi) * HOP_HEIGHT)
        local inside = isLeaving and alpha or 1 - alpha
        PlaceRook(fromSpot:Lerp(toSpot, alpha) + arc, math.clamp(inside * 4 - 3, 0, 1))
    end)
end

--PANEL--

local function BuildOffer(name, position, iconName)
    local button = SiegeUI.NewButton(panel, name, position, UDim2.fromScale(0.45, 0.36))

    local icon = DoctorRookSprites.New(iconName, button, UDim2.fromScale(0.15, 0.5), 1, 1)
    icon.Name = "Icon"
    icon.Size = UDim2.fromScale(0.62, 0.62)
    icon.SizeConstraint = Enum.SizeConstraint.RelativeYY

    SiegeUI.NewText(button, "Title", "", UDim2.fromScale(0.29, 0.1), UDim2.fromScale(0.68, 0.36), SiegeUI.TITLE_COLOR, Enum.TextXAlignment.Left)

    local note = SiegeUI.NewText(button, "Note", "", UDim2.fromScale(0.29, 0.5), UDim2.fromScale(0.68, 0.44), nil, Enum.TextXAlignment.Left)
    note.TextScaled = false
    note.TextYAlignment = Enum.TextYAlignment.Top
    button:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        note.TextSize = math.floor(button.AbsoluteSize.Y * NOTE_TEXT_SCALE)
    end)
    note.TextSize = math.floor(button.AbsoluteSize.Y * NOTE_TEXT_SCALE)

    return button
end

local function Pick(choice)
    if not visit or visit.hasPicked then return end
    if choice == "Treatment" and visit.Health >= visit.MaxHealth then return end

    visit.hasPicked = true
    BossRemote:FireServer("DoctorRook", choice)
end

local function BuildPanel()
    panel = SiegeUI.NewPanel(hud, "DoctorRookPanel", UDim2.fromScale(0.5, 0.95), UDim2.fromScale(0.46, 0.4), PANEL_Z)
    panel.AnchorPoint = Vector2.new(0.5, 1)

    local portrait = Instance.new("Frame")
    portrait.Name = "Portrait"
    portrait.BackgroundColor3 = SiegeUI.BUTTON_COLOR
    portrait.BorderSizePixel = 0
    portrait.Position = UDim2.fromScale(0.03, 0.06)
    portrait.Size = UDim2.fromScale(0.34, 0.34)
    portrait.SizeConstraint = Enum.SizeConstraint.RelativeYY
    portrait.ClipsDescendants = true
    portrait.Parent = panel

    local face = DoctorRookSprites.New("Rook", portrait, UDim2.fromScale(0.5, 0.36), 1, 1)
    face.Name = "Face"
    face.Size = UDim2.fromScale(1.4, 1.4)

    SiegeUI.NewText(panel, "Title", "Doctor Rook", UDim2.fromScale(0.24, 0.05), UDim2.fromScale(0.45, 0.15), SiegeUI.TITLE_COLOR, Enum.TextXAlignment.Left)
    SiegeUI.NewText(panel, "Health", "", UDim2.fromScale(0.69, 0.06), UDim2.fromScale(0.28, 0.12), nil, Enum.TextXAlignment.Right)
    SiegeUI.NewText(panel, "Speech", "", UDim2.fromScale(0.24, 0.22), UDim2.fromScale(0.73, 0.16), nil, Enum.TextXAlignment.Left)
    SiegeUI.NewText(panel, "Next", "", UDim2.fromScale(0.03, 0.86), UDim2.fromScale(0.94, 0.1), SiegeUI.DIM_COLOR)

    BuildOffer("Treatment", UDim2.fromScale(0.035, 0.46), "IconTreatment").Activated:Connect(function()
        Pick("Treatment")
    end)
    BuildOffer("Vitality", UDim2.fromScale(0.515, 0.46), "IconVitality").Activated:Connect(function()
        Pick("Vitality")
    end)
end

local function UpdatePanel()
    local missing = visit.MaxHealth - visit.Health
    local heal = math.min(math.ceil(visit.MaxHealth * RookConfig.HEAL_SHARE), missing)

    panel.Health.Text = string.format("Health %d/%d", visit.Health, visit.MaxHealth)
    panel.Treatment.Title.Text = "Treatment"
    panel.Treatment.Note.Text = missing > 0 and string.format("Heal %d health", heal) or "You're at full health"
    panel.Treatment.Title.TextColor3 = missing > 0 and SiegeUI.TITLE_COLOR or SiegeUI.DIM_COLOR
    panel.Treatment.AutoButtonColor = missing > 0
    panel.Vitality.Title.Text = "Vitality"
    panel.Vitality.Note.Text = string.format("+%d health and max health", RookConfig.MAX_HEALTH)
    panel.Next.Text = string.format("%d of %d bosses beaten. Next: %s", visit.Beaten, visit.Total, visit.Next)
end

local function SetOffersShown(isShown)
    panel.Treatment.Visible = isShown
    panel.Vitality.Visible = isShown
end

--VISIT--

local function EndVisit()
    visitToken += 1
    visit = nil
    panel.Visible = false
    RemoveWagon()
end

local function StartVisit(data)
    EndVisit()
    visit = data

    local token = visitToken
    task.wait(ARRIVE_DELAY)
    if token ~= visitToken then return end

    BuildWagon()
    if not Roll(BoardConfig.SIZE + OUTSIDE, STOP_COLUMN, ROLL_IN_TIME, Enum.EasingDirection.Out) then return end
    if not HopRook(WINDOW_SPOT, ROOK_SPOT, false) then return end

    SoundController.Play("PieceMove")
    UpdatePanel()
    panel.Speech.Text = LINES[Random.new():NextInteger(1, #LINES)]
    SetOffersShown(true)
    panel.Visible = true
end

local function OnTreated(result)
    if not visit then return end

    visit.Health, visit.MaxHealth = result.Health, result.MaxHealth
    UpdatePanel()
    SetOffersShown(false)
    panel.Speech.Text = result.Choice == "Vitality" and "Drink up. That'll put some stone back in you." or "Good as new. Try to stay that way."
end

-- waiting is how many Kings are still deciding; once nobody is, he's off to his next patient
local function OnWaiting(waiting)
    if not visit then return end

    if waiting > 0 then
        panel.Next.Text = string.format("Waiting for %d more King%s", waiting, waiting == 1 and "" or "s")
        return
    end

    task.wait(math.max(RookConfig.LEAVE_TIME - HOP_TIME - ROLL_OUT_TIME, 0))
    if not visit or not wagon then return end

    panel.Visible = false
    if HopRook(ROOK_SPOT, WINDOW_SPOT, true) and Roll(STOP_COLUMN, -OUTSIDE, ROLL_OUT_TIME, Enum.EasingDirection.In) then
        EndVisit()
    end
end

local init = false
function DoctorRookController.Init()
    if init then return end
    init = true

    hud = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD")
    board = hud:WaitForChild("Root"):WaitForChild("BoardFrame"):WaitForChild("Board")
    BuildPanel()

    RunService.RenderStepped:Connect(StepWagon)

    -- Leaving the board takes him with it
    hud:GetPropertyChangedSignal("Enabled"):Connect(function()
        if not hud.Enabled then
            EndVisit()
        end
    end)

    BossRemote.OnClientEvent:Connect(function(action, data)
        if action == "DoctorRook" then
            StartVisit(data)
        elseif action == "DoctorRookDone" then
            OnTreated(data)
        elseif action == "DoctorRookWaiting" then
            OnWaiting(data)
        elseif action == "DoctorRookGone" then
            EndVisit()
        end
    end)

    task.spawn(function()
        ContentProvider:PreloadAsync({DoctorRookSprites.GetAssetId()})
    end)
end

return DoctorRookController
