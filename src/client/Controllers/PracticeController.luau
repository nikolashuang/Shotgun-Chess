local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local DuelConfig = require(ReplicatedStorage.Shared.Duel.DuelConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)

local DuelRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DuelRemote")

local CLASS_OPTIONS = {"None"}
for _, name in ipairs(ClassConfig.ORDER) do
    -- Developer-only classes are only offered to developers
    if not ClassConfig.IsDevOnly(name) or DevConfig.IsDev(Players.LocalPlayer) then
        table.insert(CLASS_OPTIONS, name)
    end
end
-- 1v1 against the Practice AI, or a Sandbox board to build and test on
local MODES = {"AI", "Sandbox"}
local MODE_NAMES = {AI = "1v1 AI", Sandbox = "Sandbox"}

-- Pickers stack from the top in this order, skipping hidden ones
local PICKERS = {"ModePicker", "RatingPicker", "ShotgunPicker", "ClassPicker"}
local PICKER_TOP = 0.16
local PICKER_STEP = 0.14

local panel = nil

-- Index into each picker's options
local picks = {
    Mode = 1,
    Rating = table.find(DuelConfig.PRACTICE_RATINGS, DuelConfig.PRACTICE_DEFAULT_RATING) or 1,
    Shotgun = 1,
    Class = 1,
}

-- Practice setup: a duel against the AI (its rating, shotgun and class), or a Sandbox with the player's pick of
-- shotgun and class
local PracticeController = {}

local function Update()
    local shotgunName = ShotgunConfig.ORDER[picks.Shotgun]
    local className = CLASS_OPTIONS[picks.Class]
    local mode = MODES[picks.Mode]
    local isSandbox = mode == "Sandbox"

    panel.Title.Text = isSandbox and "Sandbox" or "Choose Difficulty"
    panel.ModePicker.Value.Text = MODE_NAMES[mode]
    panel.RatingPicker.Visible = not isSandbox
    panel.ShotgunPicker.NameLabel.Text = isSandbox and "Your Shotgun" or "AI Shotgun"
    panel.ClassPicker.NameLabel.Text = isSandbox and "Your Class" or "AI Class"
    panel.InfoLabel.Text = isSandbox and "Place pieces anywhere  -  enemies never act" or "5:00 clock  -  no rewards"

    local slot = 0
    for _, name in ipairs(PICKERS) do
        local picker = panel[name]

        if picker.Visible then
            picker.Position = UDim2.fromScale(picker.Position.X.Scale, PICKER_TOP + slot * PICKER_STEP)
            slot += 1
        end
    end

    panel.RatingPicker.Value.Text = tostring(DuelConfig.PRACTICE_RATINGS[picks.Rating])
    panel.ShotgunPicker.Value.Text = ShotgunConfig.Shotguns[shotgunName].DisplayName
    panel.ClassPicker.Value.Text = className == "None" and "None" or ClassConfig.Classes[className].DisplayName
end

-- Arrows wrap around the option list
local function BindPicker(picker, key, count)
    local function Step(amount)
        picks[key] = (picks[key] - 1 + amount) % count + 1
        Update()
    end

    picker.LeftButton.Activated:Connect(function()
        Step(-1)
    end)

    picker.RightButton.Activated:Connect(function()
        Step(1)
    end)
end

-- The match itself starts when the server answers with DuelStarted (handled by MultiplayerController)
local function Start()
    if MODES[picks.Mode] == "Sandbox" then
        DuelRemote:FireServer("Sandbox", ShotgunConfig.ORDER[picks.Shotgun], CLASS_OPTIONS[picks.Class])
        return
    end

    DuelRemote:FireServer(
        "Practice",
        DuelConfig.PRACTICE_RATINGS[picks.Rating],
        ShotgunConfig.ORDER[picks.Shotgun],
        CLASS_OPTIONS[picks.Class]
    )
end

local init = false
function PracticeController.Init(practiceView)
    if init then return end
    init = true

    panel = practiceView:WaitForChild("Panel")

    BindPicker(panel:WaitForChild("ModePicker"), "Mode", #MODES)
    BindPicker(panel:WaitForChild("RatingPicker"), "Rating", #DuelConfig.PRACTICE_RATINGS)
    BindPicker(panel:WaitForChild("ShotgunPicker"), "Shotgun", #ShotgunConfig.ORDER)
    BindPicker(panel:WaitForChild("ClassPicker"), "Class", #CLASS_OPTIONS)
    panel:WaitForChild("StartButton").Activated:Connect(Start)

    Update()
end

return PracticeController
