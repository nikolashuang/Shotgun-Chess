local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local DuelConfig = require(ReplicatedStorage.Shared.Duel.DuelConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local EarlyAccessConfig = require(ReplicatedStorage.Shared.Player.EarlyAccessConfig)
local ArmoryArt = require(ReplicatedStorage.Shared.UI.ArmoryArt)
local AdvisorConfig = require(ReplicatedStorage.Shared.Sprites.AdvisorConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)
local SiegeController = require(script.Parent.SiegeController)
local TutorialController = require(script.Parent.TutorialController)
local EarlyAccessController = require(script.Parent.EarlyAccessController)

local DuelRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DuelRemote")

local CLASS_OPTIONS = {"None"}
for _, name in ipairs(ClassConfig.ORDER) do
    -- Developer-only classes are only offered to developers
    if not ClassConfig.IsDevOnly(name) or DevConfig.IsDev(Players.LocalPlayer) then
        table.insert(CLASS_OPTIONS, name)
    end
end
-- Locked cards' drawings are dimmed to this, like Singleplayer's
local LOCKED_COLOR = Color3.fromHex("8A8290")

-- Pickers stack from the top in this order, skipping hidden ones
local PICKERS = {"RatingPicker", "ShotgunPicker", "ClassPicker"}
local PICKER_TOP = 0.16
local PICKER_STEP = 0.14

-- Where the mode cards sit across the screen with Tutorials beside them, and the two cards inside Tutorials
local MODE_CARDS = {AICard = 0.04, SandboxCard = 0.275, BuilderCard = 0.51, TutorialsCard = 0.745}
local BASICS_X, SIEGE_X = 0.2775, 0.5125

local panel = nil
-- The class picker's own text color, put back after an Early Access class's gold
local classNameColor = nil
local modes = nil
-- The Tutorials card's own cards: the first-time tutorial and Siege's
local tutorials = nil
-- The mode whose setup panel is open: "AI" (1v1 against the Practice AI), "Sandbox" (a board to build and test on) or
-- "Builder" (Siege's Base Builder, which picks a template on the rating picker)
local mode = "AI"

-- Index into each picker's options
local picks = {
    Rating = table.find(DuelConfig.PRACTICE_RATINGS, DuelConfig.PRACTICE_DEFAULT_RATING) or 1,
    Shotgun = 1,
    Class = 1,
    -- The Sandbox's own class pick, so its default leaves the AI's alone
    SandboxClass = table.find(CLASS_OPTIONS, "Classic") or 1,
    Template = 1,
}

local COUNTS = {
    Rating = #DuelConfig.PRACTICE_RATINGS,
    Shotgun = #ShotgunConfig.ORDER,
    Class = #CLASS_OPTIONS,
    SandboxClass = #CLASS_OPTIONS,
    Template = #SiegeConfig.TEMPLATE_ORDER,
}

-- Practice's modes, picked by card: a duel against the AI (its rating, shotgun and class), a Sandbox with the
-- player's pick of shotgun and class, or the Base Builder (a Siege board from a template, or empty, to build a base on)
local PracticeController = {}

local function Update()
    local shotgunName = ShotgunConfig.ORDER[picks.Shotgun]
    local isSandbox = mode == "Sandbox"
    local className = CLASS_OPTIONS[isSandbox and picks.SandboxClass or picks.Class]
    local isBuilder = mode == "Builder"
    local template = SiegeConfig.TEMPLATE_ORDER[picks.Template]

    panel.Title.Text = isBuilder and "Base Builder" or isSandbox and "Sandbox" or "Choose Difficulty"
    panel.RatingPicker.Visible = not isSandbox
    panel.ShotgunPicker.Visible = not isBuilder
    panel.ClassPicker.Visible = not isBuilder
    panel.RatingPicker.NameLabel.Text = isBuilder and "Layout" or "Rating"
    panel.ShotgunPicker.NameLabel.Text = isSandbox and "Your Shotgun" or "AI Shotgun"
    panel.ClassPicker.NameLabel.Text = isSandbox and "Your Class" or "AI Class"
    if isBuilder then
        panel.InfoLabel.Text = template == "Custom" and "An empty board  -  build it yourself" or "Your loadout  -  no waves, nothing saved"
    else
        panel.InfoLabel.Text = isSandbox and "Place pieces anywhere  -  enemies never act" or "5:00 clock  -  no rewards"
    end

    local slot = 0
    for _, name in ipairs(PICKERS) do
        local picker = panel[name]

        if picker.Visible then
            picker.Position = UDim2.fromScale(picker.Position.X.Scale, PICKER_TOP + slot * PICKER_STEP)
            slot += 1
        end
    end

    panel.RatingPicker.Value.Text = isBuilder and SiegeConfig.TEMPLATE_NAMES[template]
        or tostring(DuelConfig.PRACTICE_RATINGS[picks.Rating])
    panel.ShotgunPicker.Value.Text = ShotgunConfig.Shotguns[shotgunName].DisplayName
    panel.ClassPicker.Value.Text = className == "None" and "None" or ClassConfig.Classes[className].DisplayName
    classNameColor = classNameColor or panel.ClassPicker.Value.TextColor3
    panel.ClassPicker.Value.TextColor3 = EarlyAccessConfig.IsEarlyClass(className) and EarlyAccessConfig.NAME_COLOR or classNameColor
    if not EarlyAccessConfig.CanUseClass(Players.LocalPlayer, className) then
        panel.ClassPicker.Value.Text ..= " (Early Access)"
    end
end

-- Arrows wrap around the option list. The rating picker picks the template in the Base Builder, and the class picker
-- picks the player's own class in the Sandbox
local function BindPicker(picker, key)
    local function Step(amount)
        local pick = key
        if key == "Rating" and mode == "Builder" then
            pick = "Template"
        elseif key == "Class" and mode == "Sandbox" then
            pick = "SandboxClass"
        end

        picks[pick] = (picks[pick] - 1 + amount) % COUNTS[pick] + 1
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
    if mode == "Builder" then
        SiegeController.StartBuilder(SiegeConfig.TEMPLATE_ORDER[picks.Template])
        return
    end

    local className = CLASS_OPTIONS[mode == "Sandbox" and picks.SandboxClass or picks.Class]
    if not EarlyAccessConfig.CanUseClass(Players.LocalPlayer, className) then
        EarlyAccessController.Prompt()
        return
    end

    if mode == "Sandbox" then
        DuelRemote:FireServer("Sandbox", ShotgunConfig.ORDER[picks.Shotgun], className)
        return
    end

    DuelRemote:FireServer(
        "Practice",
        DuelConfig.PRACTICE_RATINGS[picks.Rating],
        ShotgunConfig.ORDER[picks.Shotgun],
        className
    )
end

-- Back to the mode cards
function PracticeController.ShowModes()
    modes.Visible = true
    panel.Visible = false
    tutorials.Visible = false
end

-- Back from a mode's setup panel or the tutorials to the cards; false when the cards are already showing
function PracticeController.Back()
    if not panel.Visible and not tutorials.Visible then return false end

    PracticeController.ShowModes()
    return true
end

local function ShowPanel(newMode)
    mode = newMode
    modes.Visible = false
    panel.Visible = true
    Update()
end

-- Cards copied from Sandbox's, which has no lock of its own: Tutorials beside the modes, with the King's Advisor on
-- it, and one inside for each tutorial
local function BuildTutorials(practiceView, template, bindHover, addLock)
    tutorials = Instance.new("Frame")
    tutorials.Name = "Tutorials"
    tutorials.BackgroundTransparency = 1
    tutorials.Size = UDim2.fromScale(1, 1)
    tutorials.Visible = false
    tutorials.Parent = practiceView

    local function AddCard(parent, name, text, x)
        local card = template:Clone()
        card.Name = name
        card.Label.Text = text
        card.Position = UDim2.fromScale(x, card.Position.Y.Scale)
        card.Parent = parent

        return card
    end

    local tutorialsCard = AddCard(modes, "TutorialsCard", "Tutorials", MODE_CARDS.TutorialsCard)
    local portrait = tutorialsCard.Art.Image
    portrait.Image = AdvisorConfig.ASSET_ID
    portrait.ImageRectSize = Vector2.new(AdvisorConfig.WIDTH, AdvisorConfig.HEIGHT)
    portrait.ImageRectOffset = Vector2.new(AdvisorConfig.PAD, AdvisorConfig.PAD + AdvisorConfig.Anims.Idle.Row * AdvisorConfig.STRIDE_Y)
    portrait.ScaleType = Enum.ScaleType.Fit
    portrait.ResampleMode = Enum.ResamplerMode.Pixelated
    bindHover(tutorialsCard)
    tutorialsCard.Activated:Connect(function()
        modes.Visible = false
        tutorials.Visible = true
    end)

    local basicsCard = AddCard(tutorials, "BasicsCard", "The Basics", BASICS_X)
    ArmoryArt.SetIcon(basicsCard.Art.Image, "Practice")
    bindHover(basicsCard)
    basicsCard.Activated:Connect(function()
        TutorialController.Play("Basics", "SingleplayerScreen")
    end)

    local siegeCard = AddCard(tutorials, "SiegeTutorialCard", "Siege", SIEGE_X)
    ArmoryArt.SetIcon(siegeCard.Art.Image, "Siege")

    -- PC only for now, like Siege
    local isSiegeLocked = TouchInput.IsPhoneOrTablet()
    if isSiegeLocked then
        siegeCard.Art.Image.ImageColor3 = LOCKED_COLOR
        siegeCard.Label.TextTransparency = 0.5
        addLock(siegeCard.Art)
    else
        bindHover(siegeCard)
    end
    siegeCard.Activated:Connect(function()
        if isSiegeLocked then return end
        TutorialController.Play("Siege", "SingleplayerScreen")
    end)
end

-- bindHover and addLock are Singleplayer's, so these cards look and behave like its own
local init = false
function PracticeController.Init(practiceView, bindHover, addLock)
    if init then return end
    init = true

    panel = practiceView:WaitForChild("Panel")
    modes = practiceView:WaitForChild("Modes")

    local aiCard = modes:WaitForChild("AICard")
    BuildTutorials(practiceView, modes:WaitForChild("SandboxCard"), bindHover, addLock)
    for name, x in pairs(MODE_CARDS) do
        local card = modes:WaitForChild(name)
        card.Position = UDim2.fromScale(x, card.Position.Y.Scale)
    end

    ArmoryArt.SetIcon(aiCard.Art.Image, "Duels")
    bindHover(aiCard)
    aiCard.Activated:Connect(function()
        ShowPanel("AI")
    end)

    local sandboxCard = modes:WaitForChild("SandboxCard")
    ArmoryArt.SetIcon(sandboxCard.Art.Image, "Practice")
    bindHover(sandboxCard)
    sandboxCard.Activated:Connect(function()
        ShowPanel("Sandbox")
    end)

    -- Siege is PC only for now, so its Base Builder is too
    local builderCard = modes:WaitForChild("BuilderCard")
    ArmoryArt.SetIcon(builderCard.Art.Image, "Siege")
    local isBuilderLocked = TouchInput.IsPhoneOrTablet()
    if isBuilderLocked then
        builderCard.Art.Image.ImageColor3 = LOCKED_COLOR
        builderCard.Label.TextTransparency = 0.5
        builderCard.Lock.Text = "PC only for now"
        builderCard.Lock.Visible = true
        addLock(builderCard.Art)
    else
        bindHover(builderCard)
    end
    builderCard.Activated:Connect(function()
        if isBuilderLocked then return end
        ShowPanel("Builder")
    end)

    BindPicker(panel:WaitForChild("RatingPicker"), "Rating")
    BindPicker(panel:WaitForChild("ShotgunPicker"), "Shotgun")
    BindPicker(panel:WaitForChild("ClassPicker"), "Class")
    panel:WaitForChild("StartButton").Activated:Connect(Start)

    Update()
end

return PracticeController
