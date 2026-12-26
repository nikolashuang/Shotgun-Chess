local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local SkinConfig = require(ReplicatedStorage.Shared.Skins.SkinConfig)
local SiegeUI = require(script.Parent.Parent.UI.SiegeUI)
local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local PANEL_Z = 15
-- Markel's grid, and Minsky's rows
local MARKEL_COLUMNS = 5
local MARKEL_ROWS = 3
-- Minsky's stock (3 artifacts and maybe a doll) and his bag upgrade below them, beside the King's own artifacts
local MINSKY_ROWS = 5
local MINSKY_WIDTH = 0.62
local OWNED_ROWS = 10
-- Tallest a description's text gets, as a share of its row
local BODY_TEXT_SIZE = 0.23
local TITLES = {Markel = "Markel's Hardware", Minsky = "Minsky's Artifacts"}

-- The intermission's shops over the board: Markel's hardware as a grid (hover for what each does) and Minsky's
-- artifacts as rows
local SiegeShopController = {}

local panel = nil
local markelGrid = nil
local minskyList = nil
local ownedList = nil
local slotCard = nil
local cards = {Markel = {}, Minsky = {}, Owned = {}}
-- The merchant whose shop is open, and the latest turn state
local openMerchant = nil
local state = nil

local function NewImage(parent, position, size)
    local image = Instance.new("ImageLabel")
    image.Name = "Picture"
    image.BackgroundTransparency = 1
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Position = position
    image.Size = size
    image.SizeConstraint = Enum.SizeConstraint.RelativeYY
    image.Visible = false
    image.Parent = parent

    return image
end

local function Buy(merchant, card)
    if not card:GetAttribute("Enabled") then return end

    BoardRemote:FireServer("Buy", merchant, card:GetAttribute("Goods"))
end

local function BuildMarkel()
    markelGrid = Instance.new("Frame")
    markelGrid.Name = "Markel"
    markelGrid.BackgroundTransparency = 1
    markelGrid.Position = UDim2.fromScale(0.03, 0.15)
    markelGrid.Size = UDim2.fromScale(0.94, 0.82)
    markelGrid.Parent = panel

    for i = 1, MARKEL_COLUMNS * MARKEL_ROWS do
        local column, row = (i - 1) % MARKEL_COLUMNS, (i - 1) // MARKEL_COLUMNS
        local card = SiegeUI.NewButton(markelGrid, "Card" .. i, UDim2.fromScale(column / MARKEL_COLUMNS + 0.01, row / MARKEL_ROWS + 0.01),
            UDim2.fromScale(1 / MARKEL_COLUMNS - 0.02, 1 / MARKEL_ROWS - 0.025))
        NewImage(card, UDim2.fromScale(0.5, 0.22), UDim2.fromScale(0.5, 0.5))
        SiegeUI.NewText(card, "ItemName", "", UDim2.fromScale(0.05, 0.42), UDim2.fromScale(0.9, 0.2), SiegeUI.TITLE_COLOR)
        SiegeUI.NewText(card, "Left", "", UDim2.fromScale(0.05, 0.62), UDim2.fromScale(0.9, 0.14), SiegeUI.DIM_COLOR)
        SiegeUI.NewText(card, "Price", "", UDim2.fromScale(0.05, 0.77), UDim2.fromScale(0.9, 0.18), SiegeUI.SILVER_COLOR)

        card.Activated:Connect(function()
            Buy("Markel", card)
        end)
        card.MouseEnter:Connect(function()
            local title, body = SiegeUI.GetInfo(card:GetAttribute("Goods"))
            ArtifactTooltip.ShowText(title, body, card)
        end)
        card.MouseLeave:Connect(function()
            ArtifactTooltip.Hide(card)
        end)

        cards.Markel[i] = card
    end
end

local function BuildMinsky()
    minskyList = Instance.new("Frame")
    minskyList.Name = "Minsky"
    minskyList.BackgroundTransparency = 1
    minskyList.Position = UDim2.fromScale(0.03, 0.15)
    minskyList.Size = UDim2.fromScale(0.94, 0.82)
    minskyList.Parent = panel

    local stock = Instance.new("Frame")
    stock.Name = "Stock"
    stock.BackgroundTransparency = 1
    stock.Size = UDim2.fromScale(MINSKY_WIDTH, 1)
    stock.Parent = minskyList

    for i = 1, MINSKY_ROWS - 1 do
        local card = SiegeUI.NewButton(stock, "Row" .. i, UDim2.fromScale(0.01, (i - 1) / MINSKY_ROWS + 0.01), UDim2.fromScale(0.98, 1 / MINSKY_ROWS - 0.025))

        local slot = Instance.new("Frame")
        slot.Name = "IconSlot"
        slot.BackgroundTransparency = 1
        slot.Position = UDim2.fromScale(0.01, 0.1)
        slot.Size = UDim2.fromScale(0.15, 0.8)
        slot.Parent = card

        SiegeUI.NewText(card, "ItemName", "", UDim2.fromScale(0.18, 0.1), UDim2.fromScale(0.56, 0.34), SiegeUI.TITLE_COLOR, Enum.TextXAlignment.Left)
        local body = SiegeUI.NewText(card, "Body", "", UDim2.fromScale(0.18, 0.46), UDim2.fromScale(0.56, 0.46), nil, Enum.TextXAlignment.Left)
        body.TextYAlignment = Enum.TextYAlignment.Top
        -- Keeps a short description the same size as a long one
        local limit = Instance.new("UITextSizeConstraint")
        limit.Name = "Limit"
        limit.Parent = body
        SiegeUI.NewText(card, "Rarity", "", UDim2.fromScale(0.76, 0.12), UDim2.fromScale(0.22, 0.26))
        SiegeUI.NewText(card, "Price", "", UDim2.fromScale(0.76, 0.42), UDim2.fromScale(0.22, 0.44), SiegeUI.SILVER_COLOR)

        card.Activated:Connect(function()
            Buy("Minsky", card)
        end)
        cards.Minsky[i] = card
    end

    -- His bag upgrade: room for one more artifact
    slotCard = SiegeUI.NewButton(stock, "BagUpgrade", UDim2.fromScale(0.01, (MINSKY_ROWS - 1) / MINSKY_ROWS + 0.01), UDim2.fromScale(0.98, 1 / MINSKY_ROWS - 0.025))
    SiegeUI.NewText(slotCard, "ItemName", "Artifact Bag", UDim2.fromScale(0.04, 0.1), UDim2.fromScale(0.7, 0.34), SiegeUI.TITLE_COLOR, Enum.TextXAlignment.Left)
    SiegeUI.NewText(slotCard, "Body", "", UDim2.fromScale(0.04, 0.5), UDim2.fromScale(0.7, 0.36), nil, Enum.TextXAlignment.Left)
    SiegeUI.NewText(slotCard, "Price", "", UDim2.fromScale(0.76, 0.28), UDim2.fromScale(0.22, 0.44), SiegeUI.SILVER_COLOR)
    slotCard:SetAttribute("Goods", "ArtifactSlot")
    slotCard.Activated:Connect(function()
        Buy("Minsky", slotCard)
    end)

    -- The King's own artifacts, each sold back with a click
    ownedList = Instance.new("Frame")
    ownedList.Name = "Owned"
    ownedList.BackgroundTransparency = 1
    ownedList.Position = UDim2.fromScale(MINSKY_WIDTH + 0.02, 0)
    ownedList.Size = UDim2.fromScale(1 - MINSKY_WIDTH - 0.02, 1)
    ownedList.Parent = minskyList

    SiegeUI.NewText(ownedList, "Header", "", UDim2.fromScale(0.02, 0), UDim2.fromScale(0.96, 0.07), SiegeUI.TITLE_COLOR, Enum.TextXAlignment.Left)

    local rowHeight = 0.93 / OWNED_ROWS
    for i = 1, OWNED_ROWS do
        local card = SiegeUI.NewButton(ownedList, "Owned" .. i, UDim2.fromScale(0.01, 0.07 + (i - 1) * rowHeight), UDim2.fromScale(0.98, rowHeight - 0.008))

        local slot = Instance.new("Frame")
        slot.Name = "IconSlot"
        slot.BackgroundTransparency = 1
        slot.Position = UDim2.fromScale(0.02, 0.08)
        slot.Size = UDim2.fromScale(0.14, 0.84)
        slot.Parent = card

        SiegeUI.NewText(card, "ItemName", "", UDim2.fromScale(0.18, 0.15), UDim2.fromScale(0.5, 0.7), nil, Enum.TextXAlignment.Left)
        SiegeUI.NewText(card, "Price", "", UDim2.fromScale(0.68, 0.15), UDim2.fromScale(0.3, 0.7), SiegeUI.SILVER_COLOR, Enum.TextXAlignment.Right)

        card.Activated:Connect(function()
            if not card:GetAttribute("Enabled") then return end

            BoardRemote:FireServer("Sell", card:GetAttribute("Goods"))
        end)
        card.MouseEnter:Connect(function()
            ArtifactTooltip.Show(card:GetAttribute("Goods"), card)
        end)
        card.MouseLeave:Connect(function()
            ArtifactTooltip.Hide(card)
        end)
        cards.Owned[i] = card
    end
end

local function UpdateMarkel(siege)
    for i, card in ipairs(cards.Markel) do
        local item = siege.Markel and siege.Markel[i]
        card.Visible = item ~= nil

        if item then
            card:SetAttribute("Goods", item.Name)
            card.ItemName.Text = SiegeUI.GetInfo(item.Name)
            card.Left.Text = item.Stack and string.format("Stack of %d", item.Stack)
                or item.Left > 0 and string.format("%d left", item.Left) or "Sold out"
            card.Price.Text = string.format("%d Silver", item.Price)

            -- Things without a picture yet have their name a little higher
            local hasSprite = SiegeUI.SetBarrierSprite(card.Picture, item.Name)
            if not hasSprite and ExpeditionArt.ArtifactOrder[item.Name] then
                hasSprite = ExpeditionArt.SetArtifactIcon(card, item.Name, 0.38)
                card.Icon.Position = card.Picture.Position
            elseif card:FindFirstChild("Icon") then
                card.Icon.Visible = false
            end
            card.ItemName.Position = UDim2.fromScale(0.05, hasSprite and 0.42 or 0.22)
            SiegeUI.SetEnabled(card, item.Left > 0 and siege.Silver >= item.Price)
        end
    end
end

local function UpdateMinsky(siege)
    local owned = state.Artifacts or {}
    local isFull = #owned >= siege.ArtifactSlots

    for i, card in ipairs(cards.Minsky) do
        local item = siege.Minsky and siege.Minsky[i]
        card.Visible = item ~= nil

        if item then
            local title, body = SiegeUI.GetInfo(item.Name)
            local isTaken = item.Sold or item.Owned
            -- Named and colored like the skins' rarities; dolls have none
            local rarity = SkinConfig.Rarities[SiegeConfig.GetArtifactRarity(item.Name) or ""]

            card:SetAttribute("Goods", item.Name)
            card.ItemName.Text = title
            card.Rarity.Text = rarity and rarity.DisplayName or ""
            card.Rarity.TextColor3 = rarity and rarity.Color or SiegeUI.TEXT_COLOR
            card.Body.Text = body
            card.Body.Limit.MaxTextSize = math.max(math.floor(card.AbsoluteSize.Y * BODY_TEXT_SIZE), 1)
            card.Price.Text = item.Sold and "Sold" or item.Owned and "Owned" or isFull and "Full: sell one" or string.format("%d Silver", item.Price)
            ExpeditionArt.SetArtifactIcon(card.IconSlot, item.Name, 1)
            SiegeUI.SetEnabled(card, not isTaken and not isFull and siege.Silver >= item.Price)
        end
    end

    slotCard.Body.Text = siege.SlotPrice and string.format("Room for one more artifact (%d now)", siege.ArtifactSlots)
        or string.format("Holds the most it can (%d)", siege.ArtifactSlots)
    slotCard.Price.Text = siege.SlotPrice and string.format("%d Silver", siege.SlotPrice) or "Max"
    SiegeUI.SetEnabled(slotCard, siege.SlotPrice ~= nil and siege.Silver >= siege.SlotPrice)

    ownedList.Header.Text = string.format("Your artifacts %d/%d", #owned, siege.ArtifactSlots)

    for i, card in ipairs(cards.Owned) do
        local name = owned[i]
        local price = name and siege.SellPrices and siege.SellPrices[name]
        card.Visible = name ~= nil

        if name then
            card:SetAttribute("Goods", name)
            card.ItemName.Text = (SiegeUI.GetInfo(name))
            card.Price.Text = price and string.format("Sell %d", price) or "Can't sell"
            ExpeditionArt.SetArtifactIcon(card.IconSlot, name, 1)
            SiegeUI.SetEnabled(card, price ~= nil)
        end
    end
end

function SiegeShopController.IsOpen()
    return openMerchant ~= nil
end

function SiegeShopController.Open(merchant)
    if not state or not state.Siege or not TITLES[merchant] then return end

    openMerchant = merchant
    panel.Title.Text = TITLES[merchant]
    markelGrid.Visible = merchant == "Markel"
    minskyList.Visible = merchant == "Minsky"
    panel.Visible = true
    SiegeShopController.Update(state)
end

function SiegeShopController.Close()
    openMerchant = nil
    panel.Visible = false
    ArtifactTooltip.Hide()
end

-- newState is nil once Siege is over
function SiegeShopController.Update(newState)
    state = newState
    if not openMerchant then return end

    local siege = state and state.Siege
    if not siege or not siege.isIntermission or state.Phase == "Over" then
        SiegeShopController.Close()
        return
    end

    panel.Silver.Text = string.format("%d Silver", siege.Silver)

    if openMerchant == "Markel" then
        UpdateMarkel(siege)
    else
        UpdateMinsky(siege)
    end
end

local init = false
function SiegeShopController.Init()
    if init then return end
    init = true

    local root = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD"):WaitForChild("Root")
    local frame = root:WaitForChild("BoardFrame")

    -- Over the board, leaving the turn bar's Ready and End Turn below it clear
    panel = SiegeUI.NewPanel(root, "SiegeShop", UDim2.fromScale(frame.Position.X.Scale + 0.02, frame.Position.Y.Scale + 0.06),
        UDim2.fromScale(frame.Size.X.Scale - 0.04, frame.Size.Y.Scale - 0.16), PANEL_Z)
    SiegeUI.NewText(panel, "Title", "", UDim2.fromScale(0.04, 0.03), UDim2.fromScale(0.52, 0.09), SiegeUI.TITLE_COLOR, Enum.TextXAlignment.Left)
    SiegeUI.NewText(panel, "Silver", "", UDim2.fromScale(0.58, 0.04), UDim2.fromScale(0.28, 0.07), SiegeUI.SILVER_COLOR, Enum.TextXAlignment.Right)
    SiegeUI.AddClose(panel, UDim2.fromScale(0.89, 0.03), UDim2.fromScale(0.07, 0.08), SiegeShopController.Close)

    BuildMarkel()
    BuildMinsky()
end

return SiegeShopController
