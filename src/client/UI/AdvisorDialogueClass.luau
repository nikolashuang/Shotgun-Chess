local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AdvisorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sprites"):WaitForChild("AdvisorConfig"))
local TouchInput = require(script.Parent.TouchInput)

local FONT = Font.new("rbxasset://fonts/families/Fondamento.json")
local NAME_FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)

local BOX_COLOR = Color3.fromHex("332A35")
local EDGE_COLOR = Color3.fromHex("D49A77")
local NAME_COLOR = Color3.fromHex("F1D4AC")
local TEXT_COLOR = Color3.fromHex("E9E3D6")

local CHARACTERS_PER_SECOND = 45

-- The circle is this many times the box's height
local CIRCLE_SCALE = 1.15

-- The King's Advisor (a Rook in a red drape, holding a closed book) rising out of his circle beside a dialogue box
-- Shared by the tutorial and Story Mode: Show, Say lines, then Hide
local AdvisorDialogueClass = {}

AdvisorDialogueClass.__index = AdvisorDialogueClass

local function Create(className, properties, parent)
    local instance = Instance.new(className)

    for name, value in pairs(properties) do
        instance[name] = value
    end

    instance.Parent = parent

    return instance
end

-- displayOrder places the box above whatever screen it speaks over
function AdvisorDialogueClass.new(displayOrder)
    local self = setmetatable({}, AdvisorDialogueClass)

    self.isTyping = false
    self.isShown = false
    self.Clicked = Instance.new("BindableEvent")
    -- Bumped by every Say, so an older one still running stops
    self.SayId = 0
    -- Seconds after a line is typed before he moves on by himself; nil waits for a click
    -- AutoTime is what the Auto button switches it back on to (SetAutoAdvance shows the button)
    self.AutoAdvance = nil
    self.AutoTime = nil
    self.WaitStarted = 0

    self.Anim = nil
    self.Frame = 1
    self.LastFrame = 0
    self.OnAnimFinished = nil

    self.Gui = Create("ScreenGui", {
        Name = "AdvisorDialogue",
        DisplayOrder = displayOrder or 60,
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
        Enabled = false,
    }, Players.LocalPlayer.PlayerGui)

    -- Sits above the board, where only its far rows are covered; low enough for his head to clear the screen top
    self.Holder = Create("Frame", {
        Name = "Holder",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.6, 0, 0, 62),
        Size = UDim2.fromScale(0.46, 0.15),
        BackgroundTransparency = 1,
    }, self.Gui)

    self.DefaultTop = self.Holder.Position.Y

    Create("UISizeConstraint", {MinSize = Vector2.new(280, 90), MaxSize = Vector2.new(760, 150)}, self.Holder)

    local box = Create("TextButton", {
        Name = "Box",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = BOX_COLOR,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
    }, self.Holder)

    Create("UIStroke", {Color = EDGE_COLOR, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, box)

    -- His own circle beside the box; the circle and his head rising out of it are drawn into the sheet
    local frameHeight = CIRCLE_SCALE / AdvisorConfig.CIRCLE_SIZE

    self.Portrait = Create("ImageLabel", {
        Name = "Portrait",
        AnchorPoint = Vector2.new(1, AdvisorConfig.CIRCLE_CENTER_Y),
        Position = UDim2.new(0, -6, 0.5, 0),
        Size = UDim2.fromScale(frameHeight * AdvisorConfig.WIDTH / AdvisorConfig.HEIGHT, frameHeight),
        SizeConstraint = Enum.SizeConstraint.RelativeYY,
        BackgroundTransparency = 1,
        Image = AdvisorConfig.ASSET_ID,
        ImageRectSize = Vector2.new(AdvisorConfig.WIDTH, AdvisorConfig.HEIGHT),
        ResampleMode = Enum.ResamplerMode.Pixelated,
        Interactable = false,
    }, self.Holder)

    Create("TextLabel", {
        Name = "NameLabel",
        Position = UDim2.fromScale(0.03, 0.08),
        Size = UDim2.fromScale(0.6, 0.22),
        BackgroundTransparency = 1,
        FontFace = NAME_FONT,
        Text = "King's Advisor",
        TextColor3 = NAME_COLOR,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, box)

    self.Body = Create("TextLabel", {
        Name = "Body",
        Position = UDim2.fromScale(0.03, 0.34),
        -- Stops above "Click to proceed"
        Size = UDim2.fromScale(0.9, 0.44),
        BackgroundTransparency = 1,
        FontFace = FONT,
        Text = "",
        TextColor3 = TEXT_COLOR,
        TextScaled = true,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
    }, box)

    Create("UITextSizeConstraint", {MaxTextSize = 26, MinTextSize = 12}, self.Body)

    self.Hint = Create("TextLabel", {
        Name = "Hint",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.fromScale(0.98, 0.94),
        Size = UDim2.fromScale(0.04, 0.22),
        BackgroundTransparency = 1,
        FontFace = NAME_FONT,
        Text = ">",
        TextColor3 = NAME_COLOR,
        TextScaled = true,
        Visible = false,
    }, box)

    -- Lets the player choose between clicking through and letting him carry on by himself
    self.AutoButton = Create("TextButton", {
        Name = "AutoButton",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(0.98, 0.08),
        Size = UDim2.fromScale(0.13, 0.22),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        FontFace = NAME_FONT,
        Text = "Auto",
        TextScaled = true,
        Visible = false,
    }, box)

    -- Spelled out beside the arrow; touch screens are tapped, not clicked
    self.Proceed = Create("TextLabel", {
        Name = "Proceed",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.fromScale(0.94, 0.92),
        Size = UDim2.fromScale(0.3, 0.16),
        BackgroundTransparency = 1,
        FontFace = FONT,
        Text = TouchInput.IsTouchDevice() and "Tap to proceed" or "Click to proceed",
        TextColor3 = NAME_COLOR,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Right,
        Visible = false,
    }, box)

    Create("UIStroke", {Color = EDGE_COLOR, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, self.AutoButton)
    Create("UIPadding", {PaddingTop = UDim.new(0.12, 0), PaddingBottom = UDim.new(0.12, 0)}, self.AutoButton)

    self.AutoButton.Activated:Connect(function()
        self:SetAutoOn(self.AutoAdvance == nil)
    end)

    box.Activated:Connect(function()
        -- A click while typing finishes the line; the next one moves on
        if self.isTyping then
            self.isTyping = false
            return
        end

        self.Clicked:Fire()
    end)

    self.Connection = RunService.RenderStepped:Connect(function()
        if not self.Gui.Enabled then return end

        self:StepAnim()
        self.Hint.TextTransparency = (math.sin(os.clock() * 6) + 1) * 0.3
        self.Proceed.TextTransparency = 0.25 + (math.sin(os.clock() * 6) + 1) * 0.15
    end)

    return self
end

-- Moves the box up or down, out of the way of what he's pointing at
function AdvisorDialogueClass:SetTop(top)
    self.Holder.Position = UDim2.new(self.Holder.Position.X, top)
end

function AdvisorDialogueClass:SetFrame(frame)
    self.Frame = frame

    local anim = AdvisorConfig.Anims[self.Anim]
    self.Portrait.ImageRectOffset = Vector2.new(
        AdvisorConfig.PAD + (frame - 1) * AdvisorConfig.STRIDE_X,
        AdvisorConfig.PAD + anim.Row * AdvisorConfig.STRIDE_Y
    )
end

function AdvisorDialogueClass:PlayAnim(name, onFinished)
    self.Anim = name
    self.OnAnimFinished = onFinished
    self.LastFrame = os.clock()
    self:SetFrame(1)
end

function AdvisorDialogueClass:StepAnim()
    local anim = self.Anim and AdvisorConfig.Anims[self.Anim]
    if not anim then return end

    local now = os.clock()
    if now - self.LastFrame < anim.FrameTime then return end
    self.LastFrame = now

    if self.Frame < anim.Frames then
        self:SetFrame(self.Frame + 1)
    elseif anim.Looped then
        self:SetFrame(1)
    elseif self.OnAnimFinished then
        local onFinished = self.OnAnimFinished
        self.OnAnimFinished = nil
        onFinished()
    end
end

-- The box appears and the Advisor rises out of his circle
function AdvisorDialogueClass:Show()
    if self.isShown then return end
    self.isShown = true

    self.Body.Text = ""
    self.Gui.Enabled = true
    self:PlayAnim("Emerge", function()
        if self.isShown then
            self:PlayAnim("Idle")
        end
    end)
end

function AdvisorDialogueClass:PlayAndWait(name)
    local finished = Instance.new("BindableEvent")
    self:PlayAnim(name, function()
        finished:Fire()
    end)
    finished.Event:Wait()
    finished:Destroy()
end

-- He sinks back into the circle; yields until he's gone
function AdvisorDialogueClass:Hide()
    if not self.isShown then return end
    self.isShown = false
    self.isTyping = false

    -- Lets a Say still waiting on a click return
    self.Clicked:Fire()

    self:PlayAndWait("Retreat")

    if not self.isShown then
        self.Gui.Enabled = false
    end
end

function AdvisorDialogueClass:TypeLine(text, sayId)
    self.Body.Text = text
    self.Body.MaxVisibleGraphemes = 0
    self:SetProceedShown(false)
    self.isTyping = true

    local length = utf8.len(text) or #text
    local started = os.clock()

    while self.isTyping and self.SayId == sayId do
        local shown = math.floor((os.clock() - started) * CHARACTERS_PER_SECOND)
        if shown >= length then break end

        self.Body.MaxVisibleGraphemes = shown
        task.wait()
    end

    self.isTyping = false
    self.Body.MaxVisibleGraphemes = -1
end

-- Types each line and waits for a click after it; with holdLast the last line stays up without waiting,
-- for lines that ask the player to do something on the board
-- The blinking arrow and "Click to proceed", shown once a line is done and waiting
function AdvisorDialogueClass:SetProceedShown(isShown)
    self.Hint.Visible = isShown
    self.Proceed.Visible = isShown
end

-- Shows the Auto button, for lines to move on by themselves after seconds once it's switched on
-- (isOn starts it switched on; otherwise the player turns it on themselves)
function AdvisorDialogueClass:SetAutoAdvance(seconds, isOn)
    self.AutoTime = seconds
    self.AutoButton.Visible = seconds ~= nil
    self:SetAutoOn(seconds ~= nil and isOn == true)
end

function AdvisorDialogueClass:SetAutoOn(isOn)
    self.AutoAdvance = isOn and self.AutoTime or nil
    -- Switching it on mid-wait gives the line its full time again
    self.WaitStarted = os.clock()

    self.AutoButton.BackgroundColor3 = isOn and EDGE_COLOR or BOX_COLOR
    self.AutoButton.TextColor3 = isOn and BOX_COLOR or NAME_COLOR
end

-- Until a click, or AutoAdvance seconds while Auto is on (it can be switched either way while waiting)
function AdvisorDialogueClass:WaitForNext()
    local isClicked = false
    local connection = self.Clicked.Event:Connect(function()
        isClicked = true
    end)

    self.WaitStarted = os.clock()

    while not isClicked do
        if self.AutoAdvance and os.clock() - self.WaitStarted >= self.AutoAdvance then break end
        task.wait()
    end

    connection:Disconnect()
end

-- A newer Say cuts this one off; returns whether every line was shown
-- onLine(index), if given, runs as each line starts
function AdvisorDialogueClass:Say(lines, holdLast, onLine)
    self.SayId += 1
    local sayId = self.SayId

    -- Releases an older Say waiting on a click, which then sees it's been replaced
    self.isTyping = false
    self.Clicked:Fire()

    self:Show()

    for index, line in ipairs(lines) do
        if not self.isShown or self.SayId ~= sayId then return false end

        if onLine then
            onLine(index)
        end

        self:TypeLine(line, sayId)

        if self.SayId ~= sayId then return false end
        if holdLast and index == #lines then return true end

        self:SetProceedShown(true)
        self:WaitForNext()
        self:SetProceedShown(false)
    end

    return self.isShown and self.SayId == sayId
end

function AdvisorDialogueClass:Destroy()
    self.isShown = false
    self.isTyping = false
    self.Clicked:Fire()
    self.Connection:Disconnect()
    self.Gui:Destroy()
    self.Clicked:Destroy()
end

return AdvisorDialogueClass
