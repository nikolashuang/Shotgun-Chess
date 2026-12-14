local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local MenuArt = require(ReplicatedStorage.Shared.UI.MenuArt)
local PlayerCard = require(script.Parent.Parent.UI.PlayerCard)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)

local HOVER_OFFSET = 0.02
local HOVER_TIME = 0.12
-- Play swaps the menu's buttons for the mode buttons by sliding one set out left and the other in
local SLIDE_TIME = 0.4
-- Delay between each button starting its slide, for both leaving and arriving buttons
local SLIDE_STAGGER = 0.03
-- How far arriving buttons overshoot before settling (Roblox's Back ease is about 1.7)
local SLIDE_OVERSHOOT = 0.6
-- How much of the root's width past its left edge clears a button, its hover slide and ribbon
local SLIDE_CLEAR = 0.45

-- Dark text so the label reads on the gold ribbon
local HOVER_COLOR = Color3.fromHex("332A35")

-- The ribbon opens from its middle outward behind the label
local RIBBON_TIME = 0.2
-- Ribbon height as a fraction of the button's, and the gap left of and right of the text as a fraction of the ribbon's height
local RIBBON_HEIGHT = 1.3
local RIBBON_PADDING = 1.1
-- Pixels of the ribbon image that stretch with the text; the tails outside it keep their shape
local RIBBON_SLICE = Rect.new(24, 0, 90, 34)

local hoverResets = {}
local root = nil

local MenuController = {}

-- Shows the middle `amount` (0 to 1) of the ribbon by fading out everything left and right of it
local function SetRibbonReveal(ribbon, amount)
    ribbon.Visible = amount > 0.01

    if not ribbon.Visible then return end

    if amount >= 0.99 then
        ribbon.UIGradient.Transparency = NumberSequence.new(0)
        return
    end

    local left = 0.5 - amount / 2
    local right = 0.5 + amount / 2

    ribbon.UIGradient.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(left, 1),
        NumberSequenceKeypoint.new(left + 0.001, 0),
        NumberSequenceKeypoint.new(right - 0.001, 0),
        NumberSequenceKeypoint.new(right, 1),
        NumberSequenceKeypoint.new(1, 1),
    })
end

local function NewRibbon(button, label)
    local ribbon = Instance.new("ImageLabel")
    ribbon.Name = "Ribbon"
    ribbon.BackgroundTransparency = 1
    ribbon.Image = MenuArt.RIBBON
    ribbon.ResampleMode = Enum.ResamplerMode.Pixelated
    ribbon.ScaleType = Enum.ScaleType.Slice
    ribbon.SliceCenter = RIBBON_SLICE
    ribbon.AnchorPoint = Vector2.new(0.5, 0.5)
    ribbon.ZIndex = label.ZIndex
    ribbon.Interactable = false
    ribbon.Visible = false
    ribbon.Parent = button

    Instance.new("UIGradient").Parent = ribbon

    -- The label draws over the ribbon
    label.ZIndex += 1

    return ribbon
end

-- Fits the ribbon around the label's text at the button's current size
local function FitRibbon(ribbon, button, label)
    local height = button.AbsoluteSize.Y * RIBBON_HEIGHT
    local textWidth = label.TextBounds.X
    local textCenter = label.AbsolutePosition.X - button.AbsolutePosition.X + textWidth / 2

    -- Lines the band (not the whole image) up with the middle of the text
    local imageHeight = MenuArt.RIBBON_SIZE.Y
    local bandOffset = (imageHeight / 2 - MenuArt.RIBBON_BAND_CENTER) / imageHeight * height
    local textMiddle = label.AbsolutePosition.Y - button.AbsolutePosition.Y + label.AbsoluteSize.Y / 2

    ribbon.Size = UDim2.fromOffset(textWidth + height * RIBBON_PADDING * 2, height)
    ribbon.Position = UDim2.fromOffset(textCenter, textMiddle + bandOffset)
    -- Tails scale with the height so their pixels stay square
    ribbon.SliceScale = height / MenuArt.RIBBON_SIZE.Y
end

-- MouseEnter only fires when the mouse moves, so a button that slides in under a still cursor needs this check
local function IsMouseOver(guiButton)
    if not UserInputService.MouseEnabled then return false end

    local screenGui = guiButton:FindFirstAncestorOfClass("ScreenGui")
    if not (screenGui and screenGui.Enabled and guiButton.Parent.Visible) then return false end

    -- Mouse location counts the top bar, AbsolutePosition never does (even with IgnoreGuiInset)
    local mouse = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()

    local corner = guiButton.AbsolutePosition
    local size = guiButton.AbsoluteSize
    return mouse.X >= corner.X and mouse.X <= corner.X + size.X and mouse.Y >= corner.Y and mouse.Y <= corner.Y + size.Y
end

-- Hovering slides the button right and opens a gold ribbon behind its label from the middle outward
local function BindHover(button)
    -- Only the X slides, so a button moved up or down later (Developer, when Quit shows) keeps its new height
    local restX = button.Position.X
    local hoverX = restX + UDim.new(HOVER_OFFSET, 0)
    local label = button.Label
    local restColor = label.TextColor3
    local tweenInfo = TweenInfo.new(HOVER_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local ribbonInfo = TweenInfo.new(RIBBON_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local tween = nil
    local ribbonTween = nil

    local ribbon = NewRibbon(button, label)
    local reveal = Instance.new("NumberValue")

    reveal.Changed:Connect(function(amount)
        SetRibbonReveal(ribbon, amount)
    end)

    local function TweenTo(position, amount)
        if tween then
            tween:Cancel()
        end

        if ribbonTween then
            ribbonTween:Cancel()
        end

        tween = TweenService:Create(button, tweenInfo, {Position = position})
        tween:Play()

        ribbonTween = TweenService:Create(reveal, ribbonInfo, {Value = amount})
        ribbonTween:Play()
    end

    -- A hover that starts while the button is sliding in a Play/Back swap waits until it lands
    local hoverQueued = false

    local function HoverIn()
        FitRibbon(ribbon, button, label)
        TweenTo(UDim2.new(hoverX, button.Position.Y), 1)
        label.TextColor3 = HOVER_COLOR
    end

    button.MouseEnter:Connect(function()
        if button:GetAttribute("Sliding") then
            hoverQueued = true
            return
        end

        HoverIn()
    end)

    button.MouseLeave:Connect(function()
        if hoverQueued then
            hoverQueued = false
            return
        end
        if button:GetAttribute("Sliding") then return end

        TweenTo(UDim2.new(restX, button.Position.Y), 0)
        label.TextColor3 = restColor
    end)

    button:GetAttributeChangedSignal("Sliding"):Connect(function()
        if button:GetAttribute("Sliding") then return end
        if not (hoverQueued or IsMouseOver(button)) then return end

        hoverQueued = false
        HoverIn()
    end)

    local function Reset()
        if tween then
            tween:Cancel()
        end

        if ribbonTween then
            ribbonTween:Cancel()
        end

        hoverQueued = false
        button.Position = UDim2.new(restX, button.Position.Y)
        label.TextColor3 = restColor
        reveal.Value = 0
    end

    -- Clicking closes the ribbon and slides the label back, even while the cursor is still on it
    button.Activated:Connect(Reset)

    -- MouseLeave never fires when the menu hides under the cursor, so this snaps the button back
    table.insert(hoverResets, Reset)
end

local function CloseAllPanels(root)
    for _, child in pairs(root:GetChildren()) do
        if child:IsA("GuiObject") and child.Name:sub(-5) == "Panel" then
            child.Visible = false
        end
    end
end


-- Background art covers the whole screen at any aspect ratio, cropping toward its Focus point
local function BindBackground(background)
    local art = background:WaitForChild("Art")
    local sourceSize = art:GetAttribute("SourceSize")
    local focus = art:GetAttribute("Focus")

    art.AnchorPoint = focus
    art.Position = UDim2.fromScale(focus.X, focus.Y)

    local function Fit()
        local screenSize = background.AbsoluteSize
        local scale = math.max(screenSize.X / sourceSize.X, screenSize.Y / sourceSize.Y)

        art.Size = UDim2.fromOffset(math.ceil(sourceSize.X * scale), math.ceil(sourceSize.Y * scale))
    end

    background:GetPropertyChangedSignal("AbsoluteSize"):Connect(Fit)
    Fit()
end

-- Runs step every frame, only while the menu is open
local function RunWhileOpen(menu, step)
    local connection = nil

    local function Refresh()
        if menu.Enabled and not connection then
            connection = RunService.RenderStepped:Connect(step)
        elseif not menu.Enabled and connection then
            connection:Disconnect()
            connection = nil
        end
    end

    menu:GetPropertyChangedSignal("Enabled"):Connect(Refresh)
    Refresh()
end

-- How brightly the light beam shines at a point of the background art (0 outside it)
local function BeamLight(x, y)
    local apex = MenuArt.BEAM_APEX
    local angles = MenuArt.BEAM_ANGLES
    local dx, dy = apex.X - x, y - apex.Y
    local angle = math.deg(math.atan2(dy, dx))

    local edge = math.min(
        math.clamp((angle - angles[1]) / (angles[2] - angles[1]), 0, 1),
        math.clamp((angles[4] - angle) / (angles[4] - angles[3]), 0, 1)
    )
    local fade = math.clamp(1.15 - math.sqrt(dx * dx + dy * dy) / MenuArt.BEAM_REACH, 0, 1)

    return edge * fade
end

local function NewMote(parent, isDebris)
    local mote = Instance.new("Frame")
    mote.Name = isDebris and "Debris" or "Dust"
    mote.BorderSizePixel = 0
    mote.BackgroundColor3 = isDebris and MenuArt.DEBRIS_COLOR or MenuArt.DUST_NEAR
    mote.BackgroundTransparency = 1
    mote.Parent = parent

    return {
        Frame = mote,
        IsDebris = isDebris,
        X = 0,
        Y = 0,
        VX = 0,
        VY = 0,
        Phase = math.random() * math.pi * 2,
        Twinkle = 0.6 + math.random() * 1.4,
        IsBig = not isDebris and math.random() < MenuArt.DUST_BIG_SHARE,
    }
end

-- Drops a mote somewhere lit, so the motes gather where the light is instead of over the dark side
local function Respawn(mote, fromTop)
    local size = MenuArt.BACKGROUND_SIZE

    for _ = 1, 20 do
        mote.X = math.random(500, size.X)
        mote.Y = fromTop and math.random(-10, 120) or math.random(0, size.Y)
        if BeamLight(mote.X, mote.Y) > 0.15 then break end
    end

    if mote.IsDebris then
        mote.VX = -4 - math.random() * 8
        mote.VY = 8 + math.random() * 10
    else
        mote.VX = (math.random() - 0.5) * 10
        mote.VY = (math.random() - 0.5) * 6 + 2
    end
end

-- Dust and small stone chips float through the light beam; they only show while the beam is on them
local function BindDust(menu, art)
    local size = MenuArt.BACKGROUND_SIZE
    local pixel = MenuArt.ART_PIXEL

    local layer = Instance.new("Frame")
    layer.Name = "Dust"
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = 3
    layer.Parent = art

    local motes = {}
    for i = 1, MenuArt.DUST_COUNT + MenuArt.DEBRIS_COUNT do
        local mote = NewMote(layer, i > MenuArt.DUST_COUNT)
        Respawn(mote, false)
        table.insert(motes, mote)
    end

    -- Debris tumbles by swapping between these block shapes (in art pixels)
    local debrisShapes = {Vector2.new(2, 2), Vector2.new(2, 1), Vector2.new(1, 2), Vector2.new(2, 2)}

    local function Step(dt)
        local now = os.clock()

        for _, mote in ipairs(motes) do
            -- Air currents: a slow sway on top of each mote's own drift
            mote.X += (mote.VX + math.sin(now * 0.7 + mote.Phase) * 6) * dt
            mote.Y += (mote.VY + math.cos(now * 0.5 + mote.Phase) * 4) * dt

            if mote.X < 0 or mote.Y > size.Y + 10 or mote.Y < -20 or mote.X > size.X + 10 then
                Respawn(mote, mote.IsDebris)
            end

            local blocks = mote.IsBig and Vector2.new(2, 2) or Vector2.new(1, 1)
            if mote.IsDebris then
                blocks = debrisShapes[math.floor(now * 3 + mote.Phase) % #debrisShapes + 1]
            end

            -- Snap to the art's pixel grid so motes step like the rest of the pixel art
            local x = math.floor(mote.X / pixel) * pixel
            local y = math.floor(mote.Y / pixel) * pixel
            local light = BeamLight(x, y)
            local glow = math.min(light * MenuArt.DUST_BOOST, 1)
            local twinkle = 0.55 + 0.45 * math.sin(now * mote.Twinkle + mote.Phase)

            local frame = mote.Frame
            frame.Position = UDim2.fromScale(x / size.X, y / size.Y)
            frame.Size = UDim2.fromScale(blocks.X * pixel / size.X, blocks.Y * pixel / size.Y)

            if mote.IsDebris then
                frame.BackgroundTransparency = 1 - light * 0.8
            else
                frame.BackgroundTransparency = 1 - glow * twinkle
                frame.BackgroundColor3 = MenuArt.DUST_FAR:Lerp(MenuArt.DUST_NEAR, glow)
            end
        end
    end

    RunWhileOpen(menu, Step)
end

-- A fairy is a bright head over a small body with flapping wings, in a diamond of glow (7x7 art pixels)
local FAIRY_CELLS = 7
-- How see-through each ring of glow is at the dim and bright ends of its pulse, core outward
local FAIRY_RINGS = {{0, 0}, {0.35, 0.05}, {0.75, 0.5}, {0.95, 0.85}}
-- Right wing cells from the head in each flap pose (the left wing mirrors them); the outer column is the faint tip
local WING_POSES = {
    {{1, -1}, {2, -1}, {2, -2}, {3, -2}, {3, -3}},
    {{1, 0}, {2, 0}, {2, -1}, {3, 0}, {3, -1}},
}
-- Wing beats (pose changes) per second
local WING_BEATS = 8

local function NewFairy(parent, color)
    local pixel = MenuArt.ART_PIXEL
    local size = MenuArt.BACKGROUND_SIZE
    local middle = (FAIRY_CELLS - 1) / 2

    local fairy = Instance.new("Frame")
    fairy.Name = "Fairy"
    fairy.BackgroundTransparency = 1
    fairy.Size = UDim2.fromScale(FAIRY_CELLS * pixel / size.X, FAIRY_CELLS * pixel / size.Y)
    fairy.Parent = parent

    local cells = {}
    for cellX = 0, FAIRY_CELLS - 1 do
        for cellY = 0, FAIRY_CELLS - 1 do
            -- Rings by distance from the core; the corners stay empty
            local ring = math.abs(cellX - middle) + math.abs(cellY - middle)

            if ring <= middle then
                local cell = Instance.new("Frame")
                cell.BorderSizePixel = 0
                cell.Position = UDim2.fromScale(cellX / FAIRY_CELLS, cellY / FAIRY_CELLS)
                cell.Size = UDim2.fromScale(1 / FAIRY_CELLS, 1 / FAIRY_CELLS)
                -- The core is nearly white; the glow around it takes the fairy's colour
                cell.BackgroundColor3 = ring == 0 and color:Lerp(Color3.new(1, 1, 1), 0.6) or color
                cell.Parent = fairy

                table.insert(cells, {Frame = cell, Ring = ring})
            end
        end
    end

    -- Wings, body and head sit above the glow
    local function AddPart(offsetX, offsetY, partColor, transparency)
        local part = Instance.new("Frame")
        part.BorderSizePixel = 0
        part.Position = UDim2.fromScale((middle + offsetX) / FAIRY_CELLS, (middle + offsetY) / FAIRY_CELLS)
        part.Size = UDim2.fromScale(1 / FAIRY_CELLS, 1 / FAIRY_CELLS)
        part.BackgroundColor3 = partColor
        part.BackgroundTransparency = transparency
        part.ZIndex = 2
        part.Parent = fairy
        return part
    end

    AddPart(0, 1, color, 0.1)

    local wingColor = color:Lerp(Color3.new(1, 1, 1), 0.75)
    local wings = {}
    for pose, cellsInPose in ipairs(WING_POSES) do
        wings[pose] = {}
        for _, offset in ipairs(cellsInPose) do
            local transparency = offset[1] == 3 and 0.55 or 0.2
            for _, side in ipairs({1, -1}) do
                local part = AddPart(offset[1] * side, offset[2], wingColor, transparency)
                part.Visible = false
                table.insert(wings[pose], part)
            end
        end
    end

    return {
        Frame = fairy,
        Cells = cells,
        Wings = wings,
        Pose = nil,
        Beat = WING_BEATS * (0.8 + math.random() * 0.4),
        Color = color,
        -- Each fairy wanders its own looping path around the statue
        SpeedX = 0.07 + math.random() * 0.08,
        SpeedY = 0.06 + math.random() * 0.08,
        Phases = {math.random() * math.pi * 2, math.random() * math.pi * 2, math.random() * math.pi * 2, math.random() * math.pi * 2},
        Pulse = 1.5 + math.random() * 1.5,
        NextSpark = 0,
    }
end

-- Gold and white fairies drift around the statue, leaving sparkles that sink and fade behind them
local function BindFairies(menu, art)
    local size = MenuArt.BACKGROUND_SIZE
    local pixel = MenuArt.ART_PIXEL
    local center = MenuArt.FAIRY_CENTER
    local range = MenuArt.FAIRY_RANGE

    local layer = Instance.new("Frame")
    layer.Name = "Fairies"
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = 4
    layer.Parent = art

    local fairies = {}
    for i = 1, MenuArt.FAIRY_COUNT do
        table.insert(fairies, NewFairy(layer, i % 2 == 0 and MenuArt.FAIRY_WHITE or MenuArt.FAIRY_GOLD))
    end

    -- Sparkles are reused from a pool instead of made and destroyed
    local sparks = {}
    local sparkCount = math.ceil(MenuArt.FAIRY_COUNT * MenuArt.FAIRY_SPARK_LIFE / MenuArt.FAIRY_SPARK_RATE) + MenuArt.FAIRY_COUNT
    for _ = 1, sparkCount do
        local frame = Instance.new("Frame")
        frame.Name = "Sparkle"
        frame.BorderSizePixel = 0
        frame.BackgroundTransparency = 1
        frame.Size = UDim2.fromScale(pixel / size.X, pixel / size.Y)
        frame.Parent = layer
        table.insert(sparks, {Frame = frame, Age = math.huge, X = 0, Y = 0})
    end
    local nextSpark = 1

    local function PlaceOnGrid(frame, x, y)
        frame.Position = UDim2.fromScale(math.floor(x / pixel) * pixel / size.X, math.floor(y / pixel) * pixel / size.Y)
    end

    local function Step(dt)
        local now = os.clock()

        for _, fairy in ipairs(fairies) do
            local phases = fairy.Phases
            local x = center.X + range.X * (0.7 * math.sin(now * fairy.SpeedX + phases[1]) + 0.3 * math.sin(now * fairy.SpeedX * 2.3 + phases[3]))
            local y = center.Y + range.Y * (0.7 * math.sin(now * fairy.SpeedY + phases[2]) + 0.3 * math.cos(now * fairy.SpeedY * 1.7 + phases[4]))
            -- A little flutter on top of the long path
            y += math.sin(now * 3 + phases[1]) * 6

            PlaceOnGrid(fairy.Frame, x - 3 * pixel, y - 3 * pixel)

            -- The glow breathes in and out around a steady core
            local pulse = 0.5 + 0.5 * math.sin(now * fairy.Pulse + phases[2])
            for _, cell in ipairs(fairy.Cells) do
                local ring = FAIRY_RINGS[cell.Ring + 1]
                cell.Frame.BackgroundTransparency = ring[1] + (ring[2] - ring[1]) * pulse
            end

            local pose = math.floor(now * fairy.Beat + phases[3]) % #WING_POSES + 1
            if pose ~= fairy.Pose then
                for index, parts in ipairs(fairy.Wings) do
                    for _, part in ipairs(parts) do
                        part.Visible = index == pose
                    end
                end
                fairy.Pose = pose
            end

            if now >= fairy.NextSpark then
                fairy.NextSpark = now + MenuArt.FAIRY_SPARK_RATE * (0.7 + math.random() * 0.6)

                local spark = sparks[nextSpark]
                nextSpark = nextSpark % #sparks + 1
                spark.Age = 0
                spark.X = x + (math.random() - 0.5) * 8
                spark.Y = y + (math.random() - 0.5) * 8
                spark.Frame.BackgroundColor3 = fairy.Color
            end
        end

        for _, spark in ipairs(sparks) do
            if spark.Age < MenuArt.FAIRY_SPARK_LIFE then
                spark.Age += dt
                spark.Y += 14 * dt

                local life = math.clamp(spark.Age / MenuArt.FAIRY_SPARK_LIFE, 0, 1)
                spark.Frame.BackgroundTransparency = 0.15 + 0.85 * life
                PlaceOnGrid(spark.Frame, spark.X, spark.Y)
            else
                spark.Frame.BackgroundTransparency = 1
            end
        end
    end

    RunWhileOpen(menu, Step)
end

local init = false
-- openSettings shows the settings overlay over whatever screen is open, openPatchNotes the patch notes overlay
function MenuController.Init(openSettings, openPatchNotes)
    if init then return end
    init = true

    local player = Players.LocalPlayer
    local playerGui = player.PlayerGui
    local menu = playerGui:WaitForChild("MainMenu")
    root = menu:WaitForChild("Root")

    local background = menu:WaitForChild("Background")
    BindBackground(background)
    BindDust(menu, background.Art)
    BindFairies(menu, background.Art)
    PlayerCard.Bind(menu:WaitForChild("Profile"))

    -- Options with a <Option>Screen ScreenGui open it in place of the menu; its Menu button comes back
    local screens = {}

    for _, option in ipairs({"Singleplayer", "Multiplayer", "Armory", "Shop"}) do
        local screen = playerGui:WaitForChild(option .. "Screen")
        screens[option] = screen

        -- Screens with their own sub-views (Multiplayer) step back through them themselves
        if screen:GetAttribute("HandlesBack") then continue end

        screen:WaitForChild("BackButton").Activated:Connect(function()
            screen.Enabled = false
            menu.Enabled = true
        end)
    end

    -- Every screen keeps Settings beside its Menu button at the bottom right screen edge; Singleplayer wires its own
    for _, name in ipairs({"MultiplayerScreen", "ArmoryScreen", "ShopScreen", "ExpeditionScreen"}) do
        playerGui:WaitForChild(name):WaitForChild("SettingsButton").Activated:Connect(openSettings)
    end

    -- Quit is only for touch players; PC players already have Esc, so the Developer button takes its slot there
    local options = root:WaitForChild("Options")
    local playOptions = root:WaitForChild("PlayOptions")
    local quitButton = options:WaitForChild("QuitButton")
    local devButton = options:WaitForChild("DevButton")
    local quitY = quitButton.Position.Y
    local belowQuitY = devButton.Position.Y

    local function UpdateQuit()
        local isTouch = TouchInput.IsTouchDevice()

        quitButton.Visible = isTouch
        devButton.Position = UDim2.new(devButton.Position.X, isTouch and belowQuitY or quitY)
        if not isTouch then
            root:WaitForChild("QuitPanel").Visible = false
        end
    end

    UpdateQuit()
    TouchInput.Changed:Connect(UpdateQuit)

    -- Quit opens QuitPanel like any other panel option, so a stray tap only asks first
    local quitPanel = root:WaitForChild("QuitPanel")

    quitPanel:WaitForChild("ConfirmButton").Activated:Connect(function()
        -- Kicking yourself is the only way a game can close itself
        Players.LocalPlayer:Kick("Thanks for playing Shotgun Chess!")
    end)

    quitPanel:WaitForChild("CancelButton").Activated:Connect(function()
        quitPanel.Visible = false
    end)

    local shownGroup = options
    local slides = {}
    local restXs = {}
    -- Bumped on every swap so delayed steps from an older swap don't run
    local swapId = 0

    for _, swapGroup in ipairs({options, playOptions}) do
        for _, swapChild in ipairs(swapGroup:GetChildren()) do
            if swapChild:IsA("TextButton") then
                restXs[swapChild] = swapChild.Position.X
            end
        end
    end

    -- A group's shown buttons, top to bottom
    local function OrderedButtons(orderedGroup)
        local list = {}
        for _, orderedChild in ipairs(orderedGroup:GetChildren()) do
            if orderedChild:IsA("TextButton") and orderedChild.Visible then
                table.insert(list, orderedChild)
            end
        end
        table.sort(list, function(a, b)
            return a.Position.Y.Scale < b.Position.Y.Scale
        end)
        return list
    end

    -- Leaving buttons ease out smoothly; arriving ones overshoot by SLIDE_OVERSHOOT and settle back.
    -- One per-frame loop runs every slide, so starting a new slide on a button simply replaces its old one
    local function SlideButton(slidingButton, x, overshoot)
        slides[slidingButton] = {
            From = slidingButton.Position.X,
            To = x,
            Elapsed = 0,
            Overshoot = overshoot,
        }
        slidingButton:SetAttribute("Sliding", true)
    end

    RunService.RenderStepped:Connect(function(dt)
        for animButton, anim in pairs(slides) do
            anim.Elapsed += dt
            local t = math.min(anim.Elapsed / SLIDE_TIME, 1)

            local eased
            if anim.Overshoot then
                local u = t - 1
                eased = 1 + (SLIDE_OVERSHOOT + 1) * u * u * u + SLIDE_OVERSHOOT * u * u
            else
                eased = 1 - (1 - t) * (1 - t)
            end

            local from = anim.From
            local to = anim.To
            animButton.Position = UDim2.new(
                UDim.new(from.Scale + (to.Scale - from.Scale) * eased, from.Offset + (to.Offset - from.Offset) * eased),
                animButton.Position.Y
            )

            if t >= 1 then
                slides[animButton] = nil
                -- Leaving buttons stay flagged while off screen, so only a landed button takes a queued hover
                if anim.Overshoot then
                    animButton:SetAttribute("Sliding", false)
                end
            end
        end
    end)

    -- Buttons of the shown group slide off the left one at a time, then `incoming`'s pop in one at a time
    local function ShowGroup(incoming)
        if incoming == shownGroup then return end

        local outgoing = shownGroup
        shownGroup = incoming
        swapId += 1
        local thisSwap = swapId
        CloseAllPanels(root)

        local clearPixels = root.AbsolutePosition.X + root.AbsoluteSize.X * SLIDE_CLEAR
        local function Offscreen(offButton)
            return UDim.new(restXs[offButton].Scale, restXs[offButton].Offset - clearPixels)
        end

        outgoing.Interactable = false
        local leaving = OrderedButtons(outgoing)
        for _, flaggedButton in ipairs(leaving) do
            flaggedButton:SetAttribute("Sliding", true)
        end
        for index, leavingButton in ipairs(leaving) do
            task.delay((index - 1) * SLIDE_STAGGER, function()
                if swapId ~= thisSwap then return end
                SlideButton(leavingButton, Offscreen(leavingButton), false)
            end)
        end

        local arriving = OrderedButtons(incoming)
        for _, arrivingButton in ipairs(arriving) do
            slides[arrivingButton] = nil
            arrivingButton.Position = UDim2.new(Offscreen(arrivingButton), arrivingButton.Position.Y)
            arrivingButton:SetAttribute("Sliding", true)
        end
        -- Arriving buttons take input straight away; a hover on one mid-slide is queued until it lands
        incoming.Interactable = true
        incoming.Visible = true

        -- The new buttons start once the last old one has begun leaving
        local arriveStart = #leaving * SLIDE_STAGGER
        for index, arrivingButton in ipairs(arriving) do
            task.delay(arriveStart + (index - 1) * SLIDE_STAGGER, function()
                if swapId ~= thisSwap then return end
                SlideButton(arrivingButton, restXs[arrivingButton], true)
            end)
        end

        task.delay(arriveStart + #arriving * SLIDE_STAGGER + SLIDE_TIME, function()
            if swapId ~= thisSwap then return end
            outgoing.Visible = false
        end)
    end

    -- Shows `target`'s buttons at rest with no animation, finishing any swap in progress
    local function SnapToGroup(target)
        swapId += 1
        for resetButton, restX in pairs(restXs) do
            slides[resetButton] = nil
            resetButton.Position = UDim2.new(restX, resetButton.Position.Y)
            resetButton:SetAttribute("Sliding", false)
        end
        options.Visible = target == options
        options.Interactable = target == options
        playOptions.Visible = target == playOptions
        playOptions.Interactable = target == playOptions
        shownGroup = target
    end

    SnapToGroup(options)

    local function BindMenuButton(menuButton)
        if not menuButton:IsA("TextButton") then return end

        local option = menuButton:GetAttribute("Menu")

        BindHover(menuButton)

        menuButton.Activated:Connect(function()
            if option == "Play" then
                ShowGroup(playOptions)
                return
            elseif option == "Back" then
                ShowGroup(options)
                return
            elseif option == "Settings" then
                openSettings()
                return
            elseif option == "PatchNotes" then
                openPatchNotes()
                return
            end

            local screen = screens[option]
            if screen then
                menu.Enabled = false
                screen.Enabled = true
                return
            end

            -- Options with a matching panel toggle it and close the others
            local panel = root:FindFirstChild(option .. "Panel")
            if not panel then return end

            local isOpen = panel.Visible

            CloseAllPanels(root)
            panel.Visible = not isOpen
        end)
    end

    for _, optionButton in pairs(options:GetChildren()) do
        BindMenuButton(optionButton)
    end
    for _, modeButton in pairs(playOptions:GetChildren()) do
        BindMenuButton(modeButton)
    end

    -- Leaving the menu resets it so returning from a match shows it fresh
    -- (done on hide so a panel opened on return, like the campaign map, isn't closed by this deferred handler).
    -- Whichever button group was showing stays, so coming back from a screen opened under Play lands on the Play
    -- buttons and Back is what returns to the main ones
    menu:GetPropertyChangedSignal("Enabled"):Connect(function()
        if menu.Enabled then return end

        for _, reset in pairs(hoverResets) do
            reset()
        end

        CloseAllPanels(root)
        SnapToGroup(shownGroup)
    end)
end

return MenuController
