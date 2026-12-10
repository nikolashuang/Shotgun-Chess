local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local DisgracedRules = require(ReplicatedStorage.Shared.Combat.DisgracedRules)
local DisgracedEffectsConfig = require(ReplicatedStorage.Shared.Sprites.DisgracedEffectsConfig)
local PieceController = require(script.Parent.PieceController)

local Effects = DisgracedEffectsConfig.Effects
local TILE_PIXELS = DisgracedEffectsConfig.TILE_PIXELS
local GlobalSlashConfig = ClassConfig.Classes.DisgracedOne.GlobalSlash
local FlameArrowConfig = ClassConfig.Classes.DisgracedOne.FlameArrow

-- The HUD's hand and orbs, in shares of the ammo bar: heights, and the gap between orbs
local HUD_HAND_HEIGHT = 1.05
local HUD_ORB_HEIGHT = 0.95
local HUD_ORB_GAP = 0.02
-- A spent orb burns down to a dark ember; Channel lights them again one after another
local SPENT_COLOR = Color3.fromHex("4A5A66")
local SPENT_TRANSPARENCY = 0.6
local ORB_LIGHT_DELAY = 0.08
local ORB_LIGHT_TIME = 0.25
local ORB_POP_SCALE = 0.4

-- Scared pieces tremble this far from side to side (tiles), in steps this long (seconds)
local TREMBLE = 0.03
local TREMBLE_TIME = 0.05

local DARKEN_COLOR = Color3.fromHex("0B0714")
local DARKEN_TRANSPARENCY = 0.35

-- Altar of Carnage's hand sign, in seconds; like Cognitive Overload it never follows the game's Speed setting
local SIGN_IN = 0.3
-- The same slow pan as Cognitive Overload's hand: it starts this much bigger and eases back over SIGN_PAN
local SIGN_START_SCALE = 1.15
local SIGN_PAN = 2.2
local SIGN_OUT = 0.4
-- Share of the screen's height the hands fill
local SIGN_HEIGHT = 0.62

local board = nil
local getKing = nil
local layer = nil
local scaredRigs = {}

-- The Disgraced One's (dev class) effects: the hand and orbs on his HUD, the fear around him, and the server's DisgracedFx events
local DisgracedEffectsController = {}

local function ToBoardPosition(column, row)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5) / BoardConfig.SIZE)
end

local function GetLayer()
    if layer and layer.Parent then return layer end

    layer = Instance.new("Frame")
    layer.Name = "DisgracedEffects"
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = 8
    -- The Global Slash is as wide as the board, so it's cut off at the edges
    layer.ClipsDescendants = true
    layer.Interactable = false
    layer.Parent = board

    return layer
end

local function SetFrame(image, effectName, frame)
    local rect = Effects[effectName].Rects[frame]

    image.ImageRectOffset = Vector2.new(rect[1], rect[2])
    image.ImageRectSize = Vector2.new(rect[3], rect[4])
end

-- parentTiles is the parent's width in tiles, so the sprite keeps the pieces' pixel scale
local function NewSprite(effectName, parent, parentTiles, zIndex, scale)
    local rect = Effects[effectName].Rects[1]
    local pixel = (scale or 1) / TILE_PIXELS / parentTiles

    local image = Instance.new("ImageLabel")
    image.Name = effectName
    image.BackgroundTransparency = 1
    image.Image = DisgracedEffectsConfig.ASSET_ID
    image.ResampleMode = Enum.ResamplerMode.Pixelated
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Position = UDim2.fromScale(0.5, 0.5)
    image.Size = UDim2.fromScale(rect[3] * pixel, rect[4] * pixel)
    image.ZIndex = zIndex
    image.Interactable = false
    SetFrame(image, effectName, 1)
    image.Parent = parent

    return image
end

local function NewBoardSprite(effectName, column, row, zIndex)
    local image = NewSprite(effectName, GetLayer(), BoardConfig.SIZE, zIndex or 8)
    image.Position = ToBoardPosition(column, row)

    return image
end

-- Steps through the frames until the image is gone; one-shots destroy it after the last frame
-- Effects keep real time rather than the game's Speed setting, so they stay in step with the server's reveals
local function Play(image, effectName, isLooped, startFrame)
    local effect = Effects[effectName]
    local frame = startFrame or 1
    SetFrame(image, effectName, frame)

    task.spawn(function()
        while true do
            task.wait(effect.FrameTime)
            if not image.Parent then return end
            -- A spent orb holds still until Channel lights it again
            if image:GetAttribute("Lit") == false then continue end

            frame += 1

            if frame > #effect.Rects then
                if not isLooped then
                    image:Destroy()
                    return
                end
                frame = 1
            end

            SetFrame(image, effectName, frame)
        end
    end)
end

--HUD--

local function NewHudSprite(effectName, parent, height)
    local rect = Effects[effectName].Rects[1]
    local image = NewSprite(effectName, parent, 1, 1)
    image.Size = UDim2.fromScale(1, height)

    local ratio = Instance.new("UIAspectRatioConstraint")
    ratio.AspectRatio = rect[3] / rect[4]
    ratio.AspectType = Enum.AspectType.ScaleWithParentSize
    ratio.DominantAxis = Enum.DominantAxis.Height
    ratio.Parent = image

    return image
end

-- His hand where the HUD shows the shotgun, and a row for his orbs where it shows the shells; returns both to show or hide
function DisgracedEffectsController.NewHud(ammoBar)
    local hand = NewHudSprite("SlashHand", ammoBar, HUD_HAND_HEIGHT)
    hand.LayoutOrder = 1
    hand.Interactable = true

    local row = Instance.new("Frame")
    row.Name = "EnergyOrbs"
    row.BackgroundTransparency = 1
    row.Size = ammoBar.Slugs.Size
    row.LayoutOrder = 2

    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Padding = UDim.new(HUD_ORB_GAP, 0)
    layout.Parent = row
    row.Parent = ammoBar

    return hand, row
end

-- One orb per Slash he has left, spent ones dark; returns them in order for the HUD to lay out
function DisgracedEffectsController.SetHudOrbs(row, loaded, max)
    local height = HUD_ORB_HEIGHT / row.Size.Y.Scale
    local orbs = {}
    local lit = 0

    for i = 1, max do
        local orb = row:FindFirstChild("Orb" .. i)

        if not orb then
            orb = NewHudSprite("EnergyOrb", row, height)
            orb.Name = "Orb" .. i
            orb.LayoutOrder = i
            orb:SetAttribute("Lit", true)
            -- Fits the cell when the HUD puts the orbs in rows
            orb.UIAspectRatioConstraint.AspectType = Enum.AspectType.FitWithinMaxSize
            Instance.new("UIScale").Parent = orb
            Play(orb, "EnergyOrb", true, (i - 1) % #Effects.EnergyOrb.Rects + 1)
        end

        orb.Size = UDim2.fromScale(1, height)
        table.insert(orbs, orb)

        local isLit = i <= loaded
        if orb:GetAttribute("Lit") == isLit then continue end
        orb:SetAttribute("Lit", isLit)

        local delay = isLit and lit * ORB_LIGHT_DELAY or 0
        TweenService:Create(orb, TweenInfo.new(ORB_LIGHT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay), {
            ImageColor3 = isLit and Color3.new(1, 1, 1) or SPENT_COLOR,
            ImageTransparency = isLit and 0 or SPENT_TRANSPARENCY,
        }):Play()

        if isLit then
            lit += 1
            orb.UIScale.Scale = ORB_POP_SCALE
            TweenService:Create(orb.UIScale, TweenInfo.new(ORB_LIGHT_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, delay), {Scale = 1}):Play()
        end
    end

    for _, orb in ipairs(row:GetChildren()) do
        if orb:IsA("ImageLabel") and orb.LayoutOrder > max then
            orb:Destroy()
        end
    end

    return orbs
end

--INTIMIDATE--

-- Whether a Disgraced One on the other team has a piece standing on the tile too scared to move
function DisgracedEffectsController.IsIntimidated(team, column, row)
    if team ~= "White" then
        local kingColumn, kingRow, className = getKing()

        if kingColumn and className == "DisgracedOne" and DisgracedRules.IsIntimidated(kingColumn, kingRow, column, row) then
            return true
        end
    end

    for _, piece in pairs(PieceController.GetTeamPieces(team == "White" and "Black" or "White")) do
        if piece.Type == "King" and piece.ClassName == "DisgracedOne"
            and DisgracedRules.IsIntimidated(piece.Rig.Column, piece.Rig.Row, column, row) then
            return true
        end
    end

    return false
end

local function UpdateScared()
    local scared = {}

    for _, team in ipairs({"White", "Black"}) do
        for _, piece in pairs(PieceController.GetTeamPieces(team)) do
            if piece.Type ~= "Altar" and DisgracedEffectsController.IsIntimidated(team, piece.Rig.Column, piece.Rig.Row) then
                scared[piece.Rig] = true
                piece.Rig:SetTremble((math.random() * 2 - 1) * TREMBLE)
            end
        end
    end

    for rig in pairs(scaredRigs) do
        if not scared[rig] and rig.Rig.Parent then
            rig:SetTremble(0)
        end
    end

    scaredRigs = scared
end

--SLASHES--

local function PlaySlices(column, row)
    Play(NewBoardSprite("SmallSlices", column, row, 9), "SmallSlices", false)
end

-- Slash, over the same cone the shotgun's blast would fill; hits is a list of the struck tiles
-- pellets are the spread's end points on the board
function DisgracedEffectsController.PlaySlash(column, row, pellets, hits)
    local middle = pellets[math.ceil(#pellets / 2)]
    local angle = math.atan2(middle.Y - (row - 0.5), middle.X - (column - 0.5))
    local reach = Effects.SlashCone.Rects[1][3] / TILE_PIXELS / 2

    local cone = NewBoardSprite("SlashCone", column + math.cos(angle) * reach, row + math.sin(angle) * reach)
    cone.Rotation = -math.deg(angle)
    Play(cone, "SlashCone", false)

    for _, tile in ipairs(hits) do
        PlaySlices(tile.Column, tile.Row)
    end
end

-- The board goes dark for a beat, then one cut as wide as the board flies to the far edge
local function PlayGlobalSlash(fx)
    local from = fx.From
    local directionX, directionY = fx.Toward.Column - from.Column, fx.Toward.Row - from.Row
    local leanX, leanY = fx.Lean.Column - from.Column, fx.Lean.Row - from.Row
    local length = math.sqrt(directionX * directionX + directionY * directionY)
    directionX, directionY = directionX / length, directionY / length

    -- Ten tiles across sit half a tile off the King's own line
    local startColumn = from.Column + leanX / length / 2
    local startRow = from.Row + leanY / length / 2

    local dark = Instance.new("Frame")
    dark.Name = "Darken"
    dark.BorderSizePixel = 0
    dark.BackgroundColor3 = DARKEN_COLOR
    dark.BackgroundTransparency = DARKEN_TRANSPARENCY
    dark.Size = UDim2.fromScale(1, 1)
    dark.ZIndex = 7
    dark.Parent = GetLayer()

    task.delay(GlobalSlashConfig.Windup, function()
        if not dark.Parent then return end

        TweenService:Create(dark, TweenInfo.new(fx.Length / GlobalSlashConfig.Speed + 0.2), {BackgroundTransparency = 1}):Play()

        local wave = NewBoardSprite("GlobalSlash", startColumn, startRow)
        wave.Rotation = math.deg(math.atan2(directionX, directionY))
        Play(wave, "GlobalSlash", true)

        for _, tile in ipairs(fx.Struck) do
            task.delay(tile.Distance / GlobalSlashConfig.Speed, PlaySlices, tile.Column, tile.Row)
        end

        local startTime = time()
        local distance = fx.Length + 2
        local connection = nil

        connection = RunService.RenderStepped:Connect(function()
            local travelled = (time() - startTime) * GlobalSlashConfig.Speed

            if not wave.Parent or travelled >= distance then
                connection:Disconnect()
                wave:Destroy()
                dark:Destroy()
                return
            end

            wave.Position = ToBoardPosition(startColumn + directionX * travelled, startRow + directionY * travelled)
        end)
    end)
end

--FLAME ARROW--

local function PlayFlameArrow(fx)
    local from, to = fx.From, fx.To
    local deltaX, deltaY = to.Column - from.Column, to.Row - from.Row
    local length = math.sqrt(deltaX * deltaX + deltaY * deltaY)
    if length == 0 then return end

    task.delay(FlameArrowConfig.Windup, function()
        if not board then return end

        local arrow = NewBoardSprite("FlameArrow", from.Column, from.Row, 9)
        arrow.Rotation = -math.deg(math.atan2(deltaY, deltaX))
        Play(arrow, "FlameArrow", true)

        local flight = TweenService:Create(arrow, TweenInfo.new(length / FlameArrowConfig.Speed, Enum.EasingStyle.Linear), {Position = ToBoardPosition(to.Column, to.Row)})
        flight.Completed:Connect(function()
            if not arrow.Parent then return end

            arrow:Destroy()
            Play(NewBoardSprite("FlameBlast", to.Column, to.Row, 9), "FlameBlast", false)
        end)
        flight:Play()
    end)
end

--ALTAR OF CARNAGE--

-- The hand sign fades in over the board, panning back as it settles, and fades out; nothing else plays with it
local function PlayAltar()
    local hud = Players.LocalPlayer.PlayerGui:FindFirstChild("GameHUD")

    local gui = Instance.new("ScreenGui")
    gui.Name = "AltarOfCarnage"
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.DisplayOrder = (hud and hud.DisplayOrder or 0) + 60
    gui.Parent = Players.LocalPlayer.PlayerGui

    local rect = Effects.HandSign.Rects[1]
    local sign = NewSprite("HandSign", gui, 1, 1)
    sign.AnchorPoint = Vector2.new(0.5, 1)
    sign.Position = UDim2.fromScale(0.5, 1.02)
    local size = UDim2.fromScale(SIGN_HEIGHT * rect[3] / rect[4], SIGN_HEIGHT)
    sign.Size = UDim2.fromScale(size.X.Scale * SIGN_START_SCALE, size.Y.Scale * SIGN_START_SCALE)
    sign.SizeConstraint = Enum.SizeConstraint.RelativeYY
    sign.ImageTransparency = 1

    TweenService:Create(sign, TweenInfo.new(SIGN_IN), {ImageTransparency = 0}):Play()
    TweenService:Create(sign, TweenInfo.new(SIGN_PAN, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = size}):Play()
    task.wait(SIGN_PAN)
    TweenService:Create(sign, TweenInfo.new(SIGN_OUT), {ImageTransparency = 1}):Play()
    task.wait(SIGN_OUT)
    gui:Destroy()
end

local function PlayAltarCuts(fx)
    for _, tile in ipairs(fx.Tiles) do
        PlaySlices(tile.Column, tile.Row)
    end
end

--EVENTS--

local PLAYERS = {
    GlobalSlash = PlayGlobalSlash,
    FlameArrow = PlayFlameArrow,
    Altar = PlayAltar,
    AltarCuts = PlayAltarCuts,
}

-- fx is the server's DisgracedFx table; Kind picks the effect
function DisgracedEffectsController.Play(fx)
    local play = typeof(fx) == "table" and PLAYERS[fx.Kind]
    if not play or not board then return end

    task.spawn(play, fx)
end

function DisgracedEffectsController.Clear()
    scaredRigs = {}

    if layer then
        layer:ClearAllChildren()
    end
end

local init = false
-- kingGetter returns the player's King's column, row and class
function DisgracedEffectsController.Init(boardFrame, kingGetter)
    if init then return end
    init = true

    board = boardFrame
    getKing = kingGetter

    task.spawn(function()
        while true do
            UpdateScared()
            task.wait(TREMBLE_TIME)
        end
    end)
end

return DisgracedEffectsController
