local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ContentProvider = game:GetService("ContentProvider")

local StoryConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Story"):WaitForChild("StoryConfig"))
local TouchInput = require(script.Parent.Parent.UI.TouchInput)

local FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)
local DARK_COLOR = Color3.fromHex("332A35")
local WOOD_COLOR = Color3.fromHex("9C574B")
local GLOW_COLOR = Color3.fromHex("F1D4AC")
local TEXT_COLOR = Color3.fromHex("E9E3D6")
local OMINOUS_TEXT_COLOR = Color3.fromHex("D9413A")
local OMINOUS_TINT = Color3.fromRGB(120, 30, 30)

local CHARACTERS_PER_SECOND = 40
-- Seconds a typed line stays up before Auto moves on, same as the tutorial's Auto
local AUTO_TIME = 4
local TITLE_HOLD = 1.5
local SKIP_CONFIRM_TIME = 3

local SCENE_FADE = TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
local BLACK_FADE = TweenInfo.new(1.2, Enum.EasingStyle.Quad)
local TEXT_FADE = TweenInfo.new(0.35, Enum.EasingStyle.Quad)
local OMINOUS_FADE = TweenInfo.new(3, Enum.EasingStyle.Sine)

-- Each painting slowly zooms and drifts the way its scene's Pan points; the zoom keeps the drift from showing an edge
local DRIFT_TIME = 30
local DRIFT_DISTANCE = 0.03
local ZOOM_FROM = 1.08
local ZOOM_TO = 1.16

-- Plays a Story Mode chapter as a narrated slideshow over its paintings
local StoryController = {}

local player = Players.LocalPlayer

local gui = nil
local paintings = {}
local driftTweens = {}
local front = 1
local blackout = nil
local titleLabel = nil
local caption = nil
local hint = nil
local skipButton = nil
local autoButton = nil

local isPlaying = false
local isTyping = false
local skipTyping = false
local isAuto = false
local onFinished = nil
local Advanced = Instance.new("BindableEvent")

local function Create(className, properties, parent)
    local instance = Instance.new(className)

    for name, value in pairs(properties) do
        instance[name] = value
    end

    instance.Parent = parent

    return instance
end

local function Tween(instance, info, goal)
    local tween = TweenService:Create(instance, info, goal)
    tween:Play()

    return tween
end

local function CreateButton(name, text, position)
    local button = Create("TextButton", {
        Name = name,
        AnchorPoint = Vector2.new(1, 0),
        Position = position,
        Size = UDim2.fromOffset(150, 40),
        BackgroundColor3 = DARK_COLOR,
        BorderSizePixel = 0,
        AutoButtonColor = true,
        FontFace = FONT,
        Text = text,
        TextColor3 = GLOW_COLOR,
        TextScaled = true,
        ZIndex = 8,
    }, gui)

    Create("UIStroke", {Color = WOOD_COLOR, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, button)
    Create("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6)}, button)

    return button
end

-- Clicking finishes the line being typed first, then moves on
local function Advance()
    if not isPlaying then return end

    if isTyping then
        skipTyping = true
        return
    end

    Advanced:Fire()
end

local function Finish()
    if not isPlaying then return end
    isPlaying = false

    for _, tween in pairs(driftTweens) do
        tween:Cancel()
    end

    Tween(blackout, BLACK_FADE, {BackgroundTransparency = 0}).Completed:Wait()
    gui.Enabled = false

    if onFinished then
        onFinished()
    end
end

local function Build()
    gui = Create("ScreenGui", {
        Name = "StoryCutscene",
        DisplayOrder = 200,
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
        Enabled = false,
    }, player.PlayerGui)

    Create("Frame", {Name = "Background", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0}, gui)

    local clip = Create("Frame", {Name = "Paintings", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 2}, gui)

    for index = 1, 2 do
        paintings[index] = Create("ImageLabel", {
            Name = "Painting" .. index,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(ZOOM_FROM, ZOOM_FROM),
            BackgroundTransparency = 1,
            ImageTransparency = 1,
            ScaleType = Enum.ScaleType.Crop,
            ResampleMode = Enum.ResamplerMode.Pixelated,
            ZIndex = index,
        }, clip)
    end

    blackout = Create("Frame", {Name = "Blackout", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 3}, gui)

    -- Darkens the bottom of the painting so the narration reads over any scene
    local shade = Create("Frame", {
        Name = "Shade",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.fromScale(1, 0.38),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        ZIndex = 4,
    }, gui)

    Create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.6, 0.35), NumberSequenceKeypoint.new(1, 0.2)}),
    }, shade)

    local clickCatcher = Create("TextButton", {Name = "ClickCatcher", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 5}, gui)
    clickCatcher.Activated:Connect(Advance)

    caption = Create("TextLabel", {
        Name = "Caption",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.fromScale(0.5, 0.9),
        Size = UDim2.fromScale(0.78, 0.17),
        BackgroundTransparency = 1,
        FontFace = FONT,
        Text = "",
        TextColor3 = TEXT_COLOR,
        TextStrokeTransparency = 0.5,
        TextScaled = true,
        TextWrapped = true,
        Interactable = false,
        ZIndex = 6,
    }, gui)

    Create("UITextSizeConstraint", {MinTextSize = 14, MaxTextSize = 36}, caption)

    hint = Create("TextLabel", {
        Name = "Hint",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -24, 1, -16),
        Size = UDim2.fromOffset(190, 26),
        BackgroundTransparency = 1,
        FontFace = FONT,
        Text = TouchInput.IsTouchDevice() and "Tap to proceed" or "Click to proceed",
        TextColor3 = GLOW_COLOR,
        TextTransparency = 0.25,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Right,
        Interactable = false,
        Visible = false,
        ZIndex = 6,
    }, gui)

    titleLabel = Create("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(0.5, 0.12),
        BackgroundTransparency = 1,
        FontFace = FONT,
        Text = "",
        TextColor3 = GLOW_COLOR,
        TextTransparency = 1,
        TextScaled = true,
        Interactable = false,
        ZIndex = 7,
    }, gui)

    skipButton = CreateButton("SkipButton", "Skip", UDim2.new(1, -16, 0, 16))
    autoButton = CreateButton("AutoButton", "Auto: Off", UDim2.new(1, -176, 0, 16))

    -- Skipping asks for a second press, so a stray tap doesn't throw the story away
    local confirmUntil = 0

    skipButton.Activated:Connect(function()
        if os.clock() > confirmUntil then
            confirmUntil = os.clock() + SKIP_CONFIRM_TIME
            skipButton.Text = "Skip? Press again"

            task.delay(SKIP_CONFIRM_TIME, function()
                if os.clock() > confirmUntil then
                    skipButton.Text = "Skip"
                end
            end)
            return
        end

        Finish()
    end)

    autoButton.Activated:Connect(function()
        isAuto = not isAuto
        autoButton.Text = isAuto and "Auto: On" or "Auto: Off"
    end)

    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed or not gui.Enabled then return end

        local key = input.KeyCode
        if key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then
            Advance()
        end
    end)
end

-- Fades a painting in over the last one and starts its slow drift
local function ShowPainting(scene)
    front = front % 2 + 1

    local painting = paintings[front]
    local old = paintings[front % 2 + 1]
    local pan = scene.Pan or Vector2.zero

    if driftTweens[front] then
        driftTweens[front]:Cancel()
    end

    painting.Image = StoryConfig.IMAGES[scene.Image]
    painting.ImageColor3 = Color3.new(1, 1, 1)
    painting.ImageTransparency = 1
    painting.ZIndex = 2
    old.ZIndex = 1
    painting.Size = UDim2.fromScale(ZOOM_FROM, ZOOM_FROM)
    painting.Position = UDim2.fromScale(0.5 - pan.X * DRIFT_DISTANCE, 0.5 - pan.Y * DRIFT_DISTANCE)

    driftTweens[front] = Tween(painting, TweenInfo.new(DRIFT_TIME, Enum.EasingStyle.Linear), {
        Size = UDim2.fromScale(ZOOM_TO, ZOOM_TO),
        Position = UDim2.fromScale(0.5 + pan.X * DRIFT_DISTANCE, 0.5 + pan.Y * DRIFT_DISTANCE),
    })

    Tween(painting, SCENE_FADE, {ImageTransparency = 0}).Completed:Wait()
    old.ImageTransparency = 1

    return painting
end

local function TypeLine(text, color)
    caption.Text = text
    caption.TextColor3 = color
    caption.TextTransparency = 0
    caption.MaxVisibleGraphemes = 0
    hint.Visible = false

    isTyping = true
    skipTyping = false

    local total = utf8.len(text) or #text
    local shown = 0

    while shown < total and not skipTyping and isPlaying do
        shown += CHARACTERS_PER_SECOND * task.wait()
        caption.MaxVisibleGraphemes = math.floor(shown)
    end

    caption.MaxVisibleGraphemes = -1
    isTyping = false
    hint.Visible = isPlaying
end

local function WaitForAdvance()
    local isAdvanced = false
    local connection = Advanced.Event:Connect(function()
        isAdvanced = true
    end)
    local started = os.clock()

    while isPlaying and not isAdvanced and not (isAuto and os.clock() - started >= AUTO_TIME) do
        task.wait()
    end

    connection:Disconnect()
    hint.Visible = false
end

local function HideCaption()
    if caption.Text == "" then return end

    Tween(caption, TEXT_FADE, {TextTransparency = 1}).Completed:Wait()
end

local function ShowTitle(text)
    titleLabel.Text = text
    Tween(titleLabel, BLACK_FADE, {TextTransparency = 0}).Completed:Wait()
    task.wait(TITLE_HOLD)
    Tween(titleLabel, BLACK_FADE, {TextTransparency = 1}).Completed:Wait()
end

function StoryController.Play(chapterName, finishedCallback)
    if isPlaying then return end

    local chapter = StoryConfig.CHAPTERS[chapterName]
    if not chapter then return end

    if not gui then
        Build()
    end

    isPlaying = true
    onFinished = finishedCallback
    skipButton.Text = "Skip"
    caption.Text = ""
    hint.Visible = false
    blackout.BackgroundTransparency = 0

    for _, painting in ipairs(paintings) do
        painting.ImageTransparency = 1
    end

    gui.Enabled = true

    -- The paintings load behind the chapter title
    local images = {}
    for _, scene in ipairs(chapter.Scenes) do
        table.insert(images, StoryConfig.IMAGES[scene.Image])
    end
    task.spawn(ContentProvider.PreloadAsync, ContentProvider, images)

    ShowTitle(chapter.Title)

    for sceneIndex, scene in ipairs(chapter.Scenes) do
        if not isPlaying then return end

        HideCaption()

        if sceneIndex == 1 then
            task.spawn(ShowPainting, scene)
            Tween(blackout, BLACK_FADE, {BackgroundTransparency = 1}).Completed:Wait()
        else
            ShowPainting(scene)
        end

        for lineIndex, line in ipairs(scene.Lines) do
            if not isPlaying then return end

            local text = type(line) == "table" and line.Text or line
            local isOminous = type(line) == "table" and line.Ominous

            if lineIndex > 1 then
                HideCaption()
            end

            if isOminous then
                Tween(paintings[front], OMINOUS_FADE, {ImageColor3 = OMINOUS_TINT})
            end

            TypeLine(text, isOminous and OMINOUS_TEXT_COLOR or TEXT_COLOR)
            WaitForAdvance()
        end
    end

    if not isPlaying then return end

    HideCaption()
    Finish()
end

return StoryController
