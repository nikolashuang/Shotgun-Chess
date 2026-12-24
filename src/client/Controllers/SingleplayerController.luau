local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ArmoryArt = require(ReplicatedStorage.Shared.UI.ArmoryArt)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local PracticeController = require(script.Parent.PracticeController)
local SiegeController = require(script.Parent.SiegeController)
local StoryController = require(script.Parent.StoryController)
local TouchInput = require(script.Parent.Parent.UI.TouchInput)

local HOVER_COLOR = Color3.fromHex("F1D4AC")
local DEFAULT_COLOR = Color3.fromHex("9C574B")
-- Locked cards' drawings are dimmed to this, like Multiplayer's co-op Siege
local LOCKED_COLOR = Color3.fromHex("8A8290")

-- Picks Story, Expedition, Siege or Practice (a duel against the AI)
local SingleplayerController = {}

local function SetIsland(image, row, column)
    local size = ExpeditionArt.ISLAND_SIZE

    image.Image = ExpeditionArt.ISLANDS
    image.ImageRectOffset = Vector2.new(column, row) * size
    image.ImageRectSize = Vector2.new(size, size)
end

local function BindHover(card)
    card.MouseEnter:Connect(function()
        card.UIStroke.Color = HOVER_COLOR
    end)

    card.MouseLeave:Connect(function()
        card.UIStroke.Color = DEFAULT_COLOR
    end)
end

-- Drapes the island art's chain and padlock layers over a card's drawing; art without one drawing of its own passes
-- the image to size the layers from
local function AddLock(art, image)
    for name, column in pairs(ExpeditionArt.LockColumn) do
        local layer = (image or art.Image):Clone()
        layer.Name = name
        layer.ZIndex = 2
        SetIsland(layer, 2, column)
        layer.Parent = art
    end
end

-- Multiplayer locks its co-op Siege card the same way, and draws its co-op Expedition card from the islands too
SingleplayerController.AddLock = AddLock
SingleplayerController.SetIsland = SetIsland

local init = false
function SingleplayerController.Init(openSettings)
    if init then return end
    init = true

    local playerGui = Players.LocalPlayer.PlayerGui
    local menu = playerGui:WaitForChild("MainMenu")
    local screen = playerGui:WaitForChild("SingleplayerScreen")
    local expedition = playerGui:WaitForChild("ExpeditionScreen")
    local root = screen:WaitForChild("Root")
    local header = root:WaitForChild("Header")
    local practiceView = root:WaitForChild("PracticeView")
    local storyView = root:WaitForChild("StoryView")
    local cards = {root:WaitForChild("StoryCard"), root:WaitForChild("ExpeditionCard"), root:WaitForChild("PracticeCard"), root:WaitForChild("SiegeCard")}

    -- Practice's Choose Difficulty panel and Story's chapter list each replace the cards on this screen
    local function ShowView(view, title)
        practiceView.Visible = view == practiceView
        storyView.Visible = view == storyView
        header.Text = title or "Singleplayer"

        for _, card in ipairs(cards) do
            card.Visible = view == nil
        end
    end

    local function ShowPractice(isShown)
        ShowView(isShown and practiceView or nil, isShown and "Practice" or nil)
        if isShown then
            PracticeController.ShowModes()
        end
    end

    local storyCard = root:WaitForChild("StoryCard")
    SetIsland(storyCard.Art.Image, 0, ExpeditionArt.IslandColumn.KingsThrone)
    storyCard.Lock.Visible = false

    -- The Campaign is still being made, so only devs can open it for now
    local isStoryLocked = not DevConfig.IsDev(Players.LocalPlayer)
    if isStoryLocked then
        storyCard.Art.Image.ImageColor3 = LOCKED_COLOR
        storyCard.Label.TextTransparency = 0.5
        storyCard.Lock.Text = "Coming Soon"
        storyCard.Lock.Visible = true
        AddLock(storyCard.Art)
    else
        BindHover(storyCard)
    end

    storyCard.Activated:Connect(function()
        if isStoryLocked then return end
        ShowView(storyView, "Campaign")
    end)

    local prologueButton = storyView.Panel:WaitForChild("PrologueButton")
    BindHover(prologueButton)

    prologueButton.Activated:Connect(function()
        StoryController.Play("Prologue")
    end)

    local expeditionCard = root:WaitForChild("ExpeditionCard")
    SetIsland(expeditionCard.Art.Image, 0, ExpeditionArt.IslandColumn.Gravehollow)
    BindHover(expeditionCard)

    expeditionCard.Activated:Connect(function()
        screen.Enabled = false
        expedition.Enabled = true
    end)

    local practiceCard = root:WaitForChild("PracticeCard")
    ArmoryArt.SetIcon(practiceCard.Art.Image, "Practice")
    BindHover(practiceCard)

    practiceCard.Activated:Connect(function()
        ShowPractice(true)
    end)

    PracticeController.Init(practiceView, BindHover, AddLock)

    local siegeCard = root:WaitForChild("SiegeCard")
    ArmoryArt.SetIcon(siegeCard.Art.Image, "Siege")
    siegeCard.Lock.Visible = false

    -- Solo Siege; the co-op one on the Multiplayer screen stays locked for now. Siege is PC only until its phone and
    -- tablet controls are worked out, so there the card is locked too
    local isSiegeLocked = TouchInput.IsPhoneOrTablet()
    if isSiegeLocked then
        siegeCard.Art.Image.ImageColor3 = LOCKED_COLOR
        siegeCard.Label.TextTransparency = 0.5
        siegeCard.Lock.Text = "PC only for now"
        siegeCard.Lock.Visible = true
        AddLock(siegeCard.Art)
    else
        BindHover(siegeCard)
    end
    siegeCard.Activated:Connect(function()
        if isSiegeLocked then return end
        SiegeController.Start()
    end)

    screen:WaitForChild("SettingsButton").Activated:Connect(openSettings)

    -- Back steps out of a Practice mode's setup, then out of Practice, then to the main menu
    screen:WaitForChild("BackButton").Activated:Connect(function()
        if practiceView.Visible and PracticeController.Back() then return end

        if practiceView.Visible or storyView.Visible then
            ShowView(nil)
            return
        end

        screen.Enabled = false
        menu.Enabled = true
    end)

    screen:GetPropertyChangedSignal("Enabled"):Connect(function()
        if screen.Enabled then
            ShowView(nil)
        end
    end)
end

return SingleplayerController
