local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ExpeditionRun = require(script.Parent.ExpeditionRun)
local ExpeditionUI = require(script.Parent.ExpeditionUI)
local EncounterText = require(script.Parent.EncounterText)

local ExpeditionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExpeditionRemote")

local MAX_CHOICES = 4
-- Every choice's note shares one text size, this share of a choice button's height, and wraps onto two lines
local NOTE_TEXT_SCALE = 0.3
-- Screen height of a Mystery's text once it shows what the choice did, taller than the prompt so it reads bigger
local RESULT_BODY_HEIGHT = 0.12

-- Transparency, then how long it holds, as the Fallen Knight's eye flickers on like he's waking up
local EYE_FLICKER = {{0.4, 0.06}, {1, 0.14}, {0.6, 0.06}, {1, 0.3}}
local EYE_WAKE_HOLD = 1.4

local mysteryPanel = nil
local mysteryBackground = nil
-- Each animated encounter character's image, by encounter name
local mysteryAnimations = {}
local eyeGlow = nil
local mysteryFade = nil
-- The vote countdown on the Mystery screen, for Mysteries the party votes on (fight or walk away)
local mysteryVoteBar = nil
-- The encounter shown, and the node it belongs to
local encounterName = nil
local encounterNode = nil
local isEncounterBusy = false
-- Starts the encounter's fight on the board, given by the Expedition screen
local startBattle = nil

-- A Mystery encounter's screen: its painting, text and choices, then what the choice did
local MysteryPanel = {}

local function PlayEyeGlow()
    eyeGlow.ImageTransparency = 1
    task.wait(0.4)

    for _, step in ipairs(EYE_FLICKER) do
        eyeGlow.ImageTransparency = step[1]
        task.wait(step[2])
    end

    ExpeditionUI.Tween(eyeGlow, 0.35, {ImageTransparency = 0})
    task.wait(0.35 + EYE_WAKE_HOLD)

    ExpeditionUI.Tween(mysteryFade, 0.5, {BackgroundTransparency = 0})
    task.wait(0.5)
end

function MysteryPanel.Show(run, data)
    local text = EncounterText.Panels[data.Name]
    if not text then return end

    encounterName = data.Name
    encounterNode = data.Node
    isEncounterBusy = false

    mysteryBackground.Image = ExpeditionArt.MysteryBackgrounds[data.Name] or ExpeditionArt.FALLBACK_BACKGROUND
    mysteryPanel.Title.Text = text.Title
    mysteryPanel.Body.Text = text.Body
    mysteryPanel.Body.Size = UDim2.new(mysteryPanel.Body.Size.X, UDim.new(mysteryPanel.Body:GetAttribute("PromptHeight") or mysteryPanel.Body.Size.Y.Scale, 0))
    mysteryPanel.Health.Text = string.format("Health %d/%d    %d Silver", run.Health, run.MaxHealth, run.Silver)
    mysteryPanel.CloseButton.Visible = false
    mysteryPanel.Choices.Visible = true
    mysteryFade.BackgroundTransparency = 1
    eyeGlow.ImageTransparency = 1
    for name, label in pairs(mysteryAnimations) do
        label.Visible = name == data.Name
    end

    for i = 1, MAX_CHOICES do
        local button = mysteryPanel.Choices["Choice" .. i]
        local choice = text.Choices[i]

        button.Visible = choice ~= nil

        if choice then
            -- An ambush's fight is already decided by the server
            local canChoose, reason = true, nil

            if choice[1] ~= "Fight" then
                canChoose, reason = ExpeditionRules.CanChoose(run, data.Name, choice[1], choice[4])
            end

            button.Label.Text = choice[2]
            button.Label.TextColor3 = canChoose and ExpeditionUI.HIGHLIGHT_COLOR or ExpeditionUI.LOCKED_TEXT_COLOR
            button:SetAttribute("Choice", choice[1])
            button:SetAttribute("Extra", choice[4])
            button:SetAttribute("Enabled", canChoose == true)
            button.Note.Text = canChoose and choice[3] or (reason or "")
        end
    end

    mysteryPanel.Visible = true

    local animation = ExpeditionArt.MysteryAnimations[data.Name]

    if animation then
        local label = mysteryAnimations[data.Name]

        task.spawn(function()
            local frame = 0
            local size = animation.Frame

            while mysteryPanel.Visible and encounterName == data.Name do
                label.ImageRectOffset = Vector2.new(frame % animation.Columns * size.X, frame // animation.Columns * size.Y)
                frame = (frame + 1) % animation.Frames
                task.wait(animation.Time)
            end
        end)
    end
end

local function ChooseEncounter(index)
    local button = mysteryPanel.Choices["Choice" .. index]
    if not button:GetAttribute("Enabled") or mysteryPanel.CloseButton.Visible or isEncounterBusy then return end

    local choice = button:GetAttribute("Choice")

    if choice == "Fight" then
        mysteryPanel.Visible = false
        startBattle(encounterNode)
        return
    end

    -- A party votes on whether to fight; the vote can still change, so the panel stays as it is until one wins
    if ExpeditionRun.IsParty() and ExpeditionConfig.Coop.VOTED_ENCOUNTERS[encounterName] then
        ExpeditionRemote:FireServer("Choose", encounterNode, choice, button:GetAttribute("Extra"))
        return
    end

    if choice == "Challenge" then
        isEncounterBusy = true
        mysteryPanel.Choices.Visible = false

        -- The Fallen Knight wakes before his fight
        if encounterName == "FallenKnight" then
            PlayEyeGlow()
        end
    end

    ExpeditionRemote:FireServer("Choose", encounterNode, choice, button:GetAttribute("Extra"))
end

-- What the choice did replaces the prompt, in bigger text, and the panel can be closed
function MysteryPanel.ShowResult(summary, lines)
    local body = mysteryPanel.Body
    if not body:GetAttribute("PromptHeight") then
        body:SetAttribute("PromptHeight", body.Size.Y.Scale)
    end
    body.Size = UDim2.new(body.Size.X, UDim.new(RESULT_BODY_HEIGHT, 0))
    body.Text = EncounterText.Describe(summary) .. "\n" .. table.concat(lines, "\n")
    mysteryPanel.Choices.Visible = false
    mysteryPanel.CloseButton.Visible = true
end

function MysteryPanel.Hide()
    mysteryPanel.Visible = false
end

function MysteryPanel.IsVisible()
    return mysteryPanel.Visible
end

-- The shown choice button that sends this choice, for hanging the party's vote icons on it
function MysteryPanel.GetChoiceButton(choice)
    for i = 1, MAX_CHOICES do
        local button = mysteryPanel.Choices:FindFirstChild("Choice" .. i)

        if button and button.Visible and button:GetAttribute("Choice") == choice then return button end
    end

    return nil
end

function MysteryPanel.GetChoiceButtons()
    local buttons = {}

    for i = 1, MAX_CHOICES do
        local button = mysteryPanel.Choices:FindFirstChild("Choice" .. i)

        if button then
            table.insert(buttons, button)
        end
    end

    return buttons
end

-- The Mystery screen covers the map, so a fight-or-walk-away vote shows its own countdown here
function MysteryPanel.UpdateVoteBar(state)
    if not mysteryVoteBar then return end

    local isVote = state ~= nil and state.Started == true and ExpeditionRun.IsParty() and mysteryPanel.Visible
        and not mysteryPanel.CloseButton.Visible and ExpeditionConfig.Coop.VOTED_ENCOUNTERS[encounterName] == true
    mysteryVoteBar.Visible = isVote

    if not isVote then return end

    local left = state.VoteEnds and math.max(math.ceil(state.VoteEnds - workspace:GetServerTimeNow()), 0)
    mysteryVoteBar.Title.Text = left and string.format("Party vote - %ds left", left) or "Party vote"
    mysteryVoteBar.Votes.Text = string.format("%d of %d voted", #state.Votes, #state.Members)
end

function MysteryPanel.IsVoteBarVisible()
    return mysteryVoteBar ~= nil and mysteryVoteBar.Visible
end

-- startBattleCallback(nodeId) opens the board for the encounter's fight
function MysteryPanel.Init(playerGui, startBattleCallback)
    startBattle = startBattleCallback
    mysteryPanel = playerGui:WaitForChild("MysteryScreen"):WaitForChild("Root")

    -- Like the camp, each encounter's art covers the whole screen and keeps its shape
    local mysteryScene = mysteryPanel:WaitForChild("Scene")

    local function FitMysteryScene()
        local size = mysteryPanel.AbsoluteSize
        local width = math.max(size.X, size.Y * ExpeditionArt.MYSTERY_ASPECT)
        mysteryScene.Size = UDim2.fromOffset(width, width / ExpeditionArt.MYSTERY_ASPECT)
    end

    mysteryPanel:GetPropertyChangedSignal("AbsoluteSize"):Connect(FitMysteryScene)
    FitMysteryScene()

    mysteryBackground = mysteryScene:WaitForChild("Background")
    for name, animation in pairs(ExpeditionArt.MysteryAnimations) do
        local label = mysteryScene:WaitForChild(name)
        label.Image = animation.Sheet
        label.ImageRectSize = animation.Frame
        label.Position = UDim2.fromScale(animation.Rect[1], animation.Rect[2])
        label.Size = UDim2.fromScale(animation.Rect[3], animation.Rect[4])
        mysteryAnimations[name] = label
    end

    eyeGlow = mysteryScene:WaitForChild("EyeGlow")
    eyeGlow.Image = ExpeditionArt.EYE_WAKE
    local eyeRect = ExpeditionArt.EYE_RECT
    eyeGlow.Position = UDim2.fromScale(eyeRect[1], eyeRect[2])
    eyeGlow.Size = UDim2.fromScale(eyeRect[3], eyeRect[4])
    mysteryFade = mysteryPanel:WaitForChild("Fade")

    local choices = mysteryPanel:WaitForChild("Choices")

    for i = 1, MAX_CHOICES do
        local choiceButton = choices:WaitForChild("Choice" .. i)

        choiceButton.Activated:Connect(function()
            ChooseEncounter(i)
        end)
        ExpeditionUI.AddHover(choiceButton)
    end

    local function SizeNotes()
        local textSize = math.floor(choices.Choice1.AbsoluteSize.Y * NOTE_TEXT_SCALE)

        for i = 1, MAX_CHOICES do
            choices["Choice" .. i].Note.TextSize = textSize
        end
    end

    choices:GetPropertyChangedSignal("AbsoluteSize"):Connect(SizeNotes)
    SizeNotes()

    mysteryPanel:WaitForChild("CloseButton").Activated:Connect(function()
        mysteryPanel.Visible = false
    end)
    ExpeditionUI.AddHover(mysteryPanel.CloseButton)

    mysteryVoteBar = mysteryPanel:FindFirstChild("VoteBar")
end

return MysteryPanel
