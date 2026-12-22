local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoardRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Board"):WaitForChild("BoardRules"))
local TutorialConfig = require(ReplicatedStorage.Shared:WaitForChild("Tutorial"):WaitForChild("TutorialConfig"))
local ProfileController = require(script.Parent.ProfileController)
local InputController = require(script.Parent.InputController)
local ActionPanelController = require(script.Parent.ActionPanelController)
local PartyController = require(script.Parent.PartyController)
local SummonPanelController = require(script.Parent.SummonPanelController)
local ScreenPages = require(script.Parent.Parent.UI.ScreenPages)
local AdvisorDialogueClass = require(script.Parent.Parent.UI.AdvisorDialogueClass)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)

local TutorialRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TutorialRemote")
local ProfileRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ProfileRemote")

local FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)
local DARK_COLOR = Color3.fromHex("332A35")
local WOOD_COLOR = Color3.fromHex("9C574B")
local GLOW_COLOR = Color3.fromHex("F1D4AC")
local LOGO_COLOR = Color3.fromHex("F28C28")

local FADE_INFO = TweenInfo.new(0.8, Enum.EasingStyle.Quad)

local LOGO_HOLD = 1.2
local SHAKE_TIME = 0.3
local SHAKE_PIXELS = 6
local SKIP_CONFIRM_TIME = 3
-- Most seconds the shut curtains wait on the profile before parting on the menu
local PROFILE_WAIT = 10

-- Everything but the lesson's highlights is darkened this much, with a little room left round each lit piece
local SHADE_TRANSPARENCY = 0.28
local LIT_PADDING = 6

-- Unused actions are dimmed so only the lesson's buttons can be pressed
local ACTION_NAMES = {"Move", "Fire", "Reload", "Summon", "Command", "Special", "Ultimate"}

local player = Players.LocalPlayer
local playerGui = player.PlayerGui

local hud = nil
local root = nil
local board = nil
local leaveMatch = nil

local advisor = nil
local overlay = nil
local skipButton = nil
local renderConnection = nil

-- {Target, Frame} pairs kept on top of their HUD piece every frame
local marks = {}
local arrow = nil
-- HUD pieces and tiles kept out of the shade: the highlights, plus anything the lesson needs to see
local litTargets = {}
-- Shade frames, reused every frame; only shown once a lesson is up (not over the intro)
local shades = {}
local isShading = false
-- The lesson on screen: its step, the server's tile groups, the line he's on and the stage last drawn
local lesson = nil
-- Set by main: the ally picked to command, if any
local getCommandPieceId = nil

local isRunning = false
local isIntroDone = false
-- The session's opening (logo, curtains and, for first-time players, the tutorial's own opening) has finished
local isOpeningDone = false
local openingDoneListeners = {}
-- The first profile snapshot has arrived, so it's known whether the tutorial is due
local hasProfile = false
-- Bumped whenever a new lesson starts, so an older one still talking stops
local stepToken = 0

-- The session opening (studio logo, then curtains parting) and the first-time player tutorial: shows each lesson
-- the server (TutorialService) starts, pointing at the HUD pieces it's about and letting the King's Advisor explain
local TutorialController = {}

local function Create(className, properties, parent)
    local instance = Instance.new(className)

    for name, value in pairs(properties) do
        instance[name] = value
    end

    instance.Parent = parent

    return instance
end

local function FindActionButton(action)
    for _, panelName in ipairs({"ActionPanel", "AbilityPanel"}) do
        local panel = root:FindFirstChild(panelName)

        for _, button in ipairs(panel and panel:GetChildren() or {}) do
            if button:IsA("GuiButton") and button:GetAttribute("Action") == action then
                return button
            end
        end
    end

    return nil
end

local function FindTarget(name)
    if name == "Energy" then
        return root:FindFirstChild("EnergyPanel")
    elseif name == "Ammo" then
        return root:FindFirstChild("AmmoBar")
    elseif name == "EndTurn" then
        return root:FindFirstChild("TurnBar") and root.TurnBar:FindFirstChild("EndTurnButton")
    elseif name == "QueenCard" then
        return root:FindFirstChild("RightPanel") and root.RightPanel:FindFirstChild("QueenCard")
    elseif name == "SummonPanel" then
        return root:FindFirstChild("RightPanel")
    end

    return FindActionButton(name)
end

local function ClearMarks()
    for _, mark in ipairs(marks) do
        mark.Frame:Destroy()
    end

    table.clear(marks)
    table.clear(litTargets)

    if arrow then
        arrow.Visible = false
    end
end

-- A pulsing outline that follows target around
local function Highlight(target)
    if not target then return end

    local frame = Create("Frame", {
        Name = "Highlight",
        BackgroundTransparency = 1,
        Interactable = false,
        ZIndex = 2,
    }, overlay)

    Create("UIStroke", {Name = "Stroke", Color = GLOW_COLOR, Thickness = 3}, frame)

    table.insert(marks, {Target = target, Frame = frame, isPulsing = true})
    table.insert(litTargets, target)
end

-- Covers a button so it can't be pressed during this lesson (the shade already darkens it)
local function Dim(target)
    if not target then return end

    -- While the darkness is lifted (aiming a shot) the block greys the button out itself
    local frame = Create("TextButton", {
        Name = "Block",
        BackgroundColor3 = DARK_COLOR,
        BackgroundTransparency = isShading and 1 or 0.45,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 1,
    }, overlay)

    table.insert(marks, {Target = target, Frame = frame})
end

local function GetTiles(data, name)
    local group = name:match("^Tiles:(%a+)$")
    if not group then return nil end

    local tiles = {}
    for _, tile in ipairs(data.Groups and data.Groups[group] or {}) do
        table.insert(tiles, board:FindFirstChild(BoardRules.GetTileName(tile[1], tile[2])))
    end

    return tiles
end

-- Draws one stage of a lesson: blocks the actions it doesn't allow, outlines and lights what the stage names
local function ShowLesson(step, data, stage)
    ClearMarks()
    isShading = stage.Shade ~= false

    for _, action in ipairs(ACTION_NAMES) do
        if not table.find(step.Allowed, action) then
            Dim(FindActionButton(action))
        end
    end

    if not table.find(step.Allowed, "EndTurn") then
        Dim(FindTarget("EndTurn"))
    end

    for _, name in ipairs(stage.Outline or {}) do
        for _, target in ipairs(GetTiles(data, name) or {FindTarget(name)}) do
            Highlight(target)
        end
    end

    for _, name in ipairs(stage.Lit or {}) do
        for _, target in ipairs(GetTiles(data, name) or {FindTarget(name)}) do
            table.insert(litTargets, target)
        end
    end

    -- A small "Click here" beside the thing to click
    local label = stage.Label
    local labelTarget = label and (GetTiles(data, label) or {FindTarget(label)})[1]
    if labelTarget then
        local isTouch = TouchInput.IsTouchDevice()

        local frame = Create("TextLabel", {
            Name = "ClickHere",
            AnchorPoint = Vector2.new(0, 0.5),
            Size = UDim2.fromOffset(120, 34),
            BackgroundColor3 = DARK_COLOR,
            BorderSizePixel = 0,
            FontFace = FONT,
            Text = isTouch and "Tap here" or "Click here",
            TextColor3 = GLOW_COLOR,
            TextScaled = true,
            Interactable = false,
            ZIndex = 4,
        }, overlay)

        Create("UIStroke", {Color = WOOD_COLOR, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, frame)
        Create("UIPadding", {PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6)}, frame)

        table.insert(marks, {Target = labelTarget, Frame = frame, isLabel = true})
        table.insert(litTargets, labelTarget)
    end
end

local function IsStageOn(when)
    if when.Action and ActionPanelController.SelectedAction ~= when.Action then return false end
    if when.Piece and SummonPanelController.SelectedPiece ~= when.Piece then return false end
    if when.Commanding and not (getCommandPieceId and getCommandPieceId()) then return false end

    return true
end

-- The stage the player's input has reached (the latest one whose When holds), or the first; the first can be moved
-- on by the line he's saying. Returns the stage and a key that changes whenever it does
-- Touch players can get their own lines for a step (Shooting explains drag to aim), with their own prompt line
local function GetLines(step)
    return TouchInput.IsTouchDevice() and step.TouchLines or step.Lines
end

local function GetPromptLine(step)
    return TouchInput.IsTouchDevice() and step.TouchLines and step.TouchPromptLine or step.PromptLine
end

local function GetStage(step)
    local stages = step.Stages or {}
    local promptLine = GetPromptLine(step)

    -- No action is pointed at until he says which box or key to press; only what he's talking about lights up
    if promptLine and (lesson.Line or 0) < promptLine then
        local outline = lesson.Line and step.LineHighlights and step.LineHighlights[lesson.Line]
        if outline then
            return {Outline = outline}, "Line" .. lesson.Line
        end

        return {}, "BeforePrompt"
    end

    for index = #stages, 2, -1 do
        if IsStageOn(stages[index].When or {}) then
            return stages[index], "Stage" .. index
        end
    end

    local line = lesson.Line
    local outline = line and step.LineHighlights and step.LineHighlights[line]
    if outline then
        return {Outline = outline}, "Line" .. line
    end

    return stages[1] or {}, "Stage1"
end

-- Redraws the lesson when the player's input or his line moves it to another stage
local function UpdateLesson()
    if not lesson then return end

    local stage, key = GetStage(lesson.Step)
    if key == lesson.StageKey then return end

    lesson.StageKey = key
    ShowLesson(lesson.Step, lesson.Data, stage)
end

local function IsShown(target)
    return target.Parent ~= nil and target.Visible and target.AbsoluteSize.X > 0
end

-- Darkens the screen around the lit rectangles: the screen is cut into a grid along their edges and every cell
-- outside them (merged along each row) gets a shade frame
local function UpdateShade(origin)
    if not isShading then
        for _, shade in ipairs(shades) do
            shade.Visible = false
        end
        return
    end

    local screen = overlay.AbsoluteSize
    local rects = {}
    local xs, ys = {0, screen.X}, {0, screen.Y}

    for _, target in ipairs(litTargets) do
        if IsShown(target) then
            local position = target.AbsolutePosition - origin
            local x0 = math.clamp(position.X - LIT_PADDING, 0, screen.X)
            local y0 = math.clamp(position.Y - LIT_PADDING, 0, screen.Y)
            local x1 = math.clamp(position.X + target.AbsoluteSize.X + LIT_PADDING, 0, screen.X)
            local y1 = math.clamp(position.Y + target.AbsoluteSize.Y + LIT_PADDING, 0, screen.Y)

            table.insert(rects, {x0, y0, x1, y1})
            table.insert(xs, x0)
            table.insert(xs, x1)
            table.insert(ys, y0)
            table.insert(ys, y1)
        end
    end

    table.sort(xs)
    table.sort(ys)

    local function IsLit(x, y)
        for _, rect in ipairs(rects) do
            if x > rect[1] and x < rect[3] and y > rect[2] and y < rect[4] then return true end
        end
        return false
    end

    local used = 0

    local function AddShade(x0, y0, x1, y1)
        used += 1

        local shade = shades[used]
        if not shade then
            shade = Create("Frame", {
                Name = "Shade",
                BackgroundColor3 = Color3.new(0, 0, 0),
                BackgroundTransparency = SHADE_TRANSPARENCY,
                BorderSizePixel = 0,
                Interactable = false,
                ZIndex = 0,
            }, overlay)
            shades[used] = shade
        end

        shade.Position = UDim2.fromOffset(x0, y0)
        shade.Size = UDim2.fromOffset(x1 - x0, y1 - y0)
        shade.Visible = true
    end

    for j = 1, #ys - 1 do
        local y0, y1 = ys[j], ys[j + 1]

        if y1 > y0 then
            local runStart = nil

            for i = 1, #xs - 1 do
                local x0, x1 = xs[i], xs[i + 1]
                local isDark = x1 > x0 and not IsLit((x0 + x1) / 2, (y0 + y1) / 2)

                if isDark and not runStart then
                    runStart = x0
                elseif not isDark and runStart and x1 > x0 then
                    AddShade(runStart, y0, x0, y1)
                    runStart = nil
                end
            end

            if runStart then
                AddShade(runStart, y0, screen.X, y1)
            end
        end
    end

    for index = used + 1, #shades do
        shades[index].Visible = false
    end
end

local function UpdateMarks()
    UpdateLesson()

    local now = os.clock()
    local pulse = (math.sin(now * 5) + 1) / 2
    local firstShown = nil
    -- Marks sit in the overlay, which can start above the screen's top edge (inset), so positions are relative to it
    local origin = overlay.AbsolutePosition

    UpdateShade(origin)

    for _, mark in ipairs(marks) do
        local target = mark.Target
        local isShown = IsShown(target)

        mark.Frame.Visible = isShown
        if not isShown then continue end

        local position = target.AbsolutePosition - origin

        if mark.isLabel then
            -- Beside the target, nudging toward it
            local nudge = math.sin(now * 5) * 4
            mark.Frame.Position = UDim2.fromOffset(
                position.X + target.AbsoluteSize.X + 10 + nudge,
                position.Y + target.AbsoluteSize.Y / 2
            )
            continue
        end

        mark.Frame.Position = UDim2.fromOffset(position.X, position.Y)
        mark.Frame.Size = UDim2.fromOffset(target.AbsoluteSize.X, target.AbsoluteSize.Y)

        if mark.isPulsing then
            mark.Frame.Stroke.Transparency = pulse * 0.6
            mark.Frame.Stroke.Thickness = 2 + pulse * 2
            firstShown = firstShown or mark.Frame
        end
    end

    -- One bobbing arrow over the first thing to look at, so it never gets cluttered
    if arrow then
        arrow.Visible = firstShown ~= nil

        if firstShown then
            local bob = math.sin(now * 4) * 10
            local position = firstShown.AbsolutePosition - origin
            arrow.Position = UDim2.fromOffset(position.X + firstShown.AbsoluteSize.X / 2, position.Y - 4 + bob)
        end
    end
end

local function Shake(frame)
    local origin = frame.Position
    local started = os.clock()

    while os.clock() - started < SHAKE_TIME do
        local strength = SHAKE_PIXELS * (1 - (os.clock() - started) / SHAKE_TIME)
        frame.Position = origin + UDim2.fromOffset(math.random(-1, 1) * strength, math.random(-1, 1) * strength)
        task.wait()
    end

    frame.Position = origin
end

local function Fade(instance, properties)
    local tween = TweenService:Create(instance, FADE_INFO, properties)
    tween:Play()
    tween.Completed:Wait()
end

-- Full-screen red curtains (art/Curtains.blend), shown at a frame of their parting: 0 closed, the last one open
local function CreateCurtains(parent)
    local frame = TutorialConfig.CURTAIN_FRAME
    local pad = TutorialConfig.CURTAIN_PAD
    local stride = frame + Vector2.new(pad * 2, pad * 2)

    local curtains = Create("ImageLabel", {
        Name = "Curtains",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = TutorialConfig.CURTAIN_IMAGE,
        ImageRectSize = frame,
        ResampleMode = Enum.ResamplerMode.Pixelated,
        ScaleType = Enum.ScaleType.Stretch,
        ZIndex = 2,
    }, parent)

    local function ShowFrame(index)
        local column = index % TutorialConfig.CURTAIN_COLUMNS
        local row = index // TutorialConfig.CURTAIN_COLUMNS
        curtains.ImageRectOffset = Vector2.new(column * stride.X + pad, row * stride.Y + pad)
    end

    return curtains, ShowFrame
end

-- Steps the curtains from one frame to another (backwards closes them)
local function PlayCurtains(showFrame, from, to)
    local step = to >= from and 1 or -1

    for index = from, to, step do
        showFrame(index)
        task.wait(TutorialConfig.CURTAIN_FRAME_TIME)
    end
end

-- The opening every session starts with: the studio logo on black, then red curtains shut over the screen.
-- onClosed runs while they're shut (to put up the tutorial board or leave the menu), then they part on it
local function PlayOpening(onClosed)
    local intro = Create("ScreenGui", {
        Name = "TutorialIntro",
        DisplayOrder = hud.DisplayOrder + 20,
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
    }, playerGui)

    local backdrop = Create("Frame", {
        Name = "Backdrop",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
    }, intro)

    local logo = nil
    local logoProperty = nil

    if TutorialConfig.LOGO_IMAGE ~= "" then
        logo = Create("ImageLabel", {
            Image = TutorialConfig.LOGO_IMAGE,
            ImageTransparency = 1,
            ScaleType = Enum.ScaleType.Fit,
        }, backdrop)
        logoProperty = "ImageTransparency"
    else
        logo = Create("TextLabel", {
            FontFace = FONT,
            Text = "OUTERFORGE GAMES",
            TextColor3 = LOGO_COLOR,
            TextScaled = true,
            TextTransparency = 1,
        }, backdrop)
        logoProperty = "TextTransparency"
    end

    logo.Name = "Logo"
    logo.AnchorPoint = Vector2.new(0.5, 0.5)
    logo.Position = UDim2.fromScale(0.5, 0.5)
    logo.Size = UDim2.fromScale(0.5, 0.5)
    logo.BackgroundTransparency = 1
    Create("UIAspectRatioConstraint", {AspectRatio = 1}, logo)

    Fade(logo, {[logoProperty] = 0})
    task.wait(LOGO_HOLD)
    Fade(logo, {[logoProperty] = 1})

    local _, showCurtainFrame = CreateCurtains(intro)

    showCurtainFrame(0)
    backdrop.BackgroundTransparency = 1
    logo.Visible = false

    if onClosed then
        onClosed()
    end

    task.wait(TutorialConfig.CURTAIN_HOLD)

    if intro.Parent then
        PlayCurtains(showCurtainFrame, 1, TutorialConfig.CURTAIN_FRAMES - 1)
    end

    intro:Destroy()
end

-- Behind the shut curtains: the board goes up and the server starts the tutorial match
local function SetUpBoard()
    ScreenPages.Show(nil)
    hud.Enabled = true
    TutorialRemote:FireServer("Start")
end

-- Once the curtains have parted on the board, the King lands
local function LandKing()
    task.wait(0.2)
    Shake(root)

    isIntroDone = true
end

-- Touch players aim by dragging, have no keys, and tap rather than click
local TOUCH_WORDING = {
    {" or press {key:%a+}", ""},
    {"Click", "Tap"},
    {"click", "tap"},
}

-- {key:Action} becomes the key the player has that action bound to
local function FillKeys(lines)
    local filled = {}
    local isTouch = TouchInput.IsTouchDevice()

    for index, line in ipairs(lines) do
        if isTouch then
            for _, swap in ipairs(TOUCH_WORDING) do
                line = line:gsub(swap[1], swap[2])
            end
        end

        filled[index] = line:gsub("{key:(%a+)}", function(action)
            local keyCode = InputController.GetBinding(action)
            return keyCode and InputController.GetKeyLabel(keyCode) or action
        end)
    end

    return filled
end

local function ShowStep(name, data)
    stepToken += 1
    local token = stepToken

    while isRunning and not isIntroDone do
        task.wait()
    end
    if not isRunning or token ~= stepToken then return end

    local step = TutorialConfig.Steps[name]
    if not step then return end

    lesson = {Step = step, Data = data, Line = nil, StageKey = nil}
    local current = lesson
    UpdateLesson()

    local function OnLine(index)
        if current == lesson then
            lesson.Line = index
        end
    end

    advisor:Say(FillKeys(GetLines(step)), #step.Allowed > 0, OnLine)

    if not isRunning or token ~= stepToken then return end

    if name == "AdvisorIntroduction" then
        TutorialRemote:FireServer("Continue")
    elseif name == "Completion" then
        advisor:Hide()
        TutorialRemote:FireServer("Finish")
    end
end

local function Cleanup()
    isRunning = false
    isShading = false
    lesson = nil
    stepToken += 1

    if renderConnection then
        renderConnection:Disconnect()
        renderConnection = nil
    end

    ClearMarks()

    local intro = playerGui:FindFirstChild("TutorialIntro")
    if intro then
        intro:Destroy()
    end

    if overlay then
        overlay.Parent:Destroy()
        overlay = nil
        arrow = nil
        table.clear(shades)
    end

    if advisor then
        advisor:Destroy()
        advisor = nil
    end
end

-- Back to the main menu: the curtains close on the board, the menu is put up behind them, and they part on it
local function ReturnToMenu()
    local gui = Create("ScreenGui", {
        Name = "TutorialOutro",
        DisplayOrder = hud.DisplayOrder + 50,
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
    }, playerGui)

    local _, showCurtainFrame = CreateCurtains(gui)
    local last = TutorialConfig.CURTAIN_FRAMES - 1

    PlayCurtains(showCurtainFrame, last, 0)

    -- Left for a party while the curtains were closing
    if not isRunning then
        gui:Destroy()
        return
    end

    Cleanup()
    leaveMatch()

    hud.Enabled = false
    playerGui:WaitForChild("MainMenu").Enabled = true

    task.wait(TutorialConfig.CURTAIN_HOLD)
    PlayCurtains(showCurtainFrame, 1, last)

    gui:Destroy()
end

local function BuildOverlay()
    local gui = Create("ScreenGui", {
        Name = "TutorialOverlay",
        DisplayOrder = hud.DisplayOrder + 30,
        IgnoreGuiInset = hud.IgnoreGuiInset,
        ScreenInsets = hud.ScreenInsets,
        ResetOnSpawn = false,
    }, playerGui)

    overlay = Create("Frame", {
        Name = "Marks",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
    }, gui)

    -- Pixel arrow (art/tools/build_tutorial_arrow.py), drawn 3 screen pixels per art pixel
    arrow = Create("ImageLabel", {
        Name = "Arrow",
        AnchorPoint = Vector2.new(0.5, 1),
        Size = UDim2.fromOffset(48, 60),
        BackgroundTransparency = 1,
        Image = TutorialConfig.ARROW_IMAGE,
        ResampleMode = Enum.ResamplerMode.Pixelated,
        Interactable = false,
        Visible = false,
        ZIndex = 3,
    }, overlay)

    skipButton = Create("TextButton", {
        Name = "SkipButton",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 16),
        Size = UDim2.fromOffset(170, 40),
        BackgroundColor3 = DARK_COLOR,
        BorderSizePixel = 0,
        FontFace = FONT,
        Text = "Skip Tutorial",
        TextColor3 = GLOW_COLOR,
        TextScaled = true,
        ZIndex = 5,
    }, gui)

    Create("UIStroke", {Color = WOOD_COLOR, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, skipButton)
    Create("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6)}, skipButton)

    -- Skipping asks for a second press, so a stray tap doesn't throw the lesson away
    local confirmUntil = 0

    skipButton.Activated:Connect(function()
        if os.clock() > confirmUntil then
            confirmUntil = os.clock() + SKIP_CONFIRM_TIME
            skipButton.Text = "Skip? Press again"

            task.delay(SKIP_CONFIRM_TIME, function()
                if skipButton and os.clock() > confirmUntil then
                    skipButton.Text = "Skip Tutorial"
                end
            end)
            return
        end

        TutorialRemote:FireServer("Skip")
    end)

    -- For playtesting, everyone gets it for now: leaves the tutorial match and plays it again from the opening
    if not TutorialConfig.SHOW_RESTART then return end

    local restartButton = Create("TextButton", {
        Name = "RestartButton",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 64),
        Size = UDim2.fromOffset(170, 40),
        BackgroundColor3 = DARK_COLOR,
        BorderSizePixel = 0,
        FontFace = FONT,
        Text = "Restart Tutorial",
        TextColor3 = GLOW_COLOR,
        TextScaled = true,
        ZIndex = 5,
    }, gui)

    Create("UIStroke", {Color = WOOD_COLOR, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, restartButton)
    Create("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6)}, restartButton)

    restartButton.Activated:Connect(function()
        if not isRunning then return end

        Cleanup()
        leaveMatch()

        task.spawn(function()
            -- The server lets go of the old match before a new one can start
            local started = os.clock()
            while player:GetAttribute("InMatch") and os.clock() - started < 5 do
                task.wait()
            end

            TutorialController.Play()
        end)
    end)
end

-- Starts the tutorial from the top; also how players replay it later
local function BeginTutorial()
    isRunning = true
    isIntroDone = false

    -- The overlay sits above the opening, so Skip works from the very start
    ScreenPages.Show(nil)

    BuildOverlay()
    advisor = AdvisorDialogueClass.new(hud.DisplayOrder + 40)
    advisor:SetAutoAdvance(TutorialConfig.LINE_TIME, TutorialConfig.AUTO_ON)
    renderConnection = RunService.RenderStepped:Connect(UpdateMarks)
end

-- The player accepted a party invite: the tutorial stops unfinished, so it comes back next session
function TutorialController.Stop()
    if isRunning then
        Cleanup()
    end
end

local function IsTutorialDue()
    if player:GetAttribute("InMatch") or PartyController.State then return false end

    local isForced = TutorialConfig.ALWAYS_IN_STUDIO and RunService:IsStudio()
    return ProfileController.Data.TutorialDone == false or isForced
end

-- Starts the tutorial from the top, with its own opening; how players replay it later
function TutorialController.Play()
    if isRunning or player:GetAttribute("InMatch") then return end

    BeginTutorial()

    task.spawn(function()
        PlayOpening(function()
            if isRunning then
                SetUpBoard()
            end
        end)

        if isRunning then
            LandKing()
        end
    end)
end

-- A player who learned on PC is offered the tutorial the first time they play on a phone or tablet
-- Asked once: a first-time player taking the tutorial on mobile counts too
local function OfferMobileTutorial(isTutorial)
    if not hasProfile or ProfileController.Data.MobileSeen ~= false then return end
    if not TouchInput.IsPhoneOrTablet() then return end

    ProfileController.Data.MobileSeen = true
    ProfileRemote:FireServer("SetMobileSeen")

    if isTutorial then return end

    local panel = playerGui:WaitForChild("MainMenu"):WaitForChild("Root"):WaitForChild("MobileTutorialPanel")
    panel.Visible = true

    local confirm, cancel = nil, nil
    local function Answer(takeTutorial)
        confirm:Disconnect()
        cancel:Disconnect()
        panel.Visible = false

        if takeTutorial then
            TutorialController.Play()
        end
    end

    confirm = panel:WaitForChild("ConfirmButton").Activated:Connect(function()
        Answer(true)
    end)
    cancel = panel:WaitForChild("CancelButton").Activated:Connect(function()
        Answer(false)
    end)
end

-- Every session opens with the logo and curtains; behind the shut curtains a first-time player gets the tutorial
-- board, everyone else the main menu they part on
local function PlaySessionOpening()
    local isTutorial = false

    PlayOpening(function()
        local waited = 0
        while not hasProfile and waited < PROFILE_WAIT do
            waited += task.wait()
        end

        if IsTutorialDue() then
            isTutorial = true
            BeginTutorial()
            SetUpBoard()
        end
    end)

    if isTutorial and isRunning then
        LandKing()
    end

    isOpeningDone = true
    for _, callback in ipairs(openingDoneListeners) do
        task.spawn(callback)
    end

    OfferMobileTutorial(isTutorial)
end

-- callback runs once the session's opening has finished (right away if it already has)
function TutorialController.OnOpeningDone(callback)
    if isOpeningDone then
        task.spawn(callback)
        return
    end

    table.insert(openingDoneListeners, callback)
end

local init = false
function TutorialController.Init(leaveMatchCallback, getCommandPieceIdCallback)
    if init then return end
    init = true

    leaveMatch = leaveMatchCallback
    getCommandPieceId = getCommandPieceIdCallback

    hud = playerGui:WaitForChild("GameHUD")
    root = hud:WaitForChild("Root")
    board = root:WaitForChild("BoardFrame"):WaitForChild("Board")

    TutorialRemote.OnClientEvent:Connect(function(action, name, data)
        if not isRunning then return end

        if action == "Step" then
            task.spawn(ShowStep, name, data or {})
        elseif action == "Retry" then
            local step = TutorialConfig.Steps[name]
            if step and step.Retry then
                task.spawn(function()
                    advisor:Say({step.Retry}, true)
                end)
            end
        elseif action == "Ended" then
            task.spawn(ReturnToMenu)
        end
    end)

    -- Leaving through the in-match Menu ends the tutorial without finishing it
    hud:GetPropertyChangedSignal("Enabled"):Connect(function()
        if isRunning and isIntroDone and not hud.Enabled then
            Cleanup()
        end
    end)

    ProfileController.OnChanged(function()
        hasProfile = true
    end)

    task.spawn(PlaySessionOpening)
end

return TutorialController
