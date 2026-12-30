local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local TweenService = game:GetService("TweenService")

local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ShopConfig = require(ReplicatedStorage.Shared.Shop.ShopConfig)
local EarlyAccessConfig = require(ReplicatedStorage.Shared.Player.EarlyAccessConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local SkinConfig = require(ReplicatedStorage.Shared.Skins.SkinConfig)
local AtlasImage = require(script.Parent.Parent.UI.AtlasImage)
local PlayerCard = require(script.Parent.Parent.UI.PlayerCard)
local TextUtil = require(script.Parent.Parent.UI.TextUtil)
local ProfileController = require(script.Parent.ProfileController)
local BoardSkinController = require(script.Parent.BoardSkinController)
local EarlyAccessController = require(script.Parent.EarlyAccessController)
local GiftController = require(script.Parent.GiftController)
local GunPreview = require(script.Parent.Parent.UI.GunPreview)

local LoadoutRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LoadoutRemote")
local CrateRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CrateRemote")

local AFFORDABLE_COLOR = Color3.fromHex("F1D4AC")
local OWNED_COLOR = Color3.fromHex("D49A77")
local LOCKED_COLOR = Color3.fromHex("C8644F")
local NOTICE_TIME = 1.5
local SINGLE_CELL = UDim2.fromScale(0.3, 1)
local MULTI_CELL = UDim2.fromScale(0.18, 0.48)
local PULSE_SCALE = 1.18
local PULSE_TIME = 0.5
-- Pulsing tags become a tilted sale badge hanging off the card's top right corner
local BADGE_COLOR = Color3.fromHex("C8644F")
local BADGE_TEXT_COLOR = Color3.fromHex("F1D4AC")
local BADGE_STROKE_COLOR = Color3.fromHex("271F29")
local BADGE_TILT = 12
-- Shotgun row width over height, so rows keep their shape at any screen size
local ROW_ASPECT = 4.5
local SELECTED_STROKE_COLOR = Color3.fromHex("F1D4AC")

local player = Players.LocalPlayer
local rows = {}
local rowStrokeColor = nil
-- The Shotguns section: a scrolling list on the left, the selected gun's info and Buy button on the right
local shotgunInfo = nil
local selectedShotgun = ShotgunConfig.ORDER[1]
local boostCards = {}
local crateIndex = 1
local crates = nil
local crateResult = nil
local resultTemplate = nil

-- The shop is one scrolling page: featured skins and skin crates, shotguns, gold packs, 2x boosts, the Early Access gamepass and donations
-- Crates are rolled on the server; the results popup shows each drop and any duplicate refund
-- Shotguns are bought with gold (the server checks price and ownership); everything with a Robux price is a Developer Product
local ShopController = {}

local function FormatNumber(number)
    local text = tostring(number)

    while true do
        local formatted, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
        text = formatted
        if count == 0 then return text end
    end
end

local function FormatTime(seconds)
    seconds = math.ceil(seconds)

    return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- Briefly swaps a label's text, then puts it back
local function Flash(label, text)
    local original = label:GetAttribute("Original") or label.Text
    label:SetAttribute("Original", original)
    label.Text = text

    task.delay(NOTICE_TIME, function()
        label.Text = original
    end)
end

-- Products without an id haven't been created on the experience yet
local function Prompt(item, label)
    if item.ProductId == 0 then
        Flash(label, "Coming Soon")
        return
    end

    MarketplaceService:PromptProductPurchase(player, item.ProductId)
end

-- Close to far, times the number of blasts, the same as the Armory shows
local function GetDamageText(weapon)
    local damage = string.format("%g-%g", weapon.MaxDamage, weapon.MinDamage)

    if weapon.Blasts > 1 then
        damage ..= " x" .. weapon.Blasts
    end

    return damage
end

local function ShowShotgun(name)
    selectedShotgun = name

    local weapon = ShotgunConfig.Shotguns[name]
    local gold = player:GetAttribute("Gold") or 0
    local buyLabel = shotgunInfo.Buy.Label

    AtlasImage.SetRect(shotgunInfo.Icon, SpriteConfig.Guns[name].Rect)
    shotgunInfo.GunName.Text = weapon.DisplayName
    shotgunInfo.Price.Text = weapon.Price > 0 and FormatNumber(weapon.Price) .. " Gold" or "Starter"
    shotgunInfo.Description.Text = TextUtil.TrimPeriod(weapon.Description)
    shotgunInfo.Stats.Text = string.format("Ammo %d   Range %d   Damage %s", weapon.MaxAmmo, weapon.MaxRange, GetDamageText(weapon))

    if ProfileController.Data.Shotguns[name] then
        buyLabel.Text = "Owned"
        buyLabel.TextColor3 = OWNED_COLOR
    elseif gold >= weapon.Price then
        buyLabel.Text = "Buy"
        buyLabel.TextColor3 = AFFORDABLE_COLOR
    else
        buyLabel.Text = "Not Enough Gold"
        buyLabel.TextColor3 = LOCKED_COLOR
    end

    for rowName, row in pairs(rows) do
        row.UIStroke.Color = rowName == name and SELECTED_STROKE_COLOR or rowStrokeColor
    end
end

local function RefreshShotguns()
    local gold = player:GetAttribute("Gold") or 0

    for name, row in pairs(rows) do
        local weapon = ShotgunConfig.Shotguns[name]

        if ProfileController.Data.Shotguns[name] then
            row.Tag.Text = "Owned"
            row.Tag.TextColor3 = OWNED_COLOR
        else
            row.Tag.Text = FormatNumber(weapon.Price) .. " Gold"
            row.Tag.TextColor3 = gold >= weapon.Price and AFFORDABLE_COLOR or LOCKED_COLOR
        end
    end

    ShowShotgun(selectedShotgun)
end

local function RefreshBoosts()
    for kind, card in pairs(boostCards) do
        local left = player:GetAttribute(kind .. "Boost") or 0

        card.Status.Text = left > 0 and "Active: " .. FormatTime(left) .. " left" or "Not active"
        card.Status.TextColor3 = left > 0 and AFFORDABLE_COLOR or OWNED_COLOR
    end
end

local function BuildShotguns(list, template)
    rowStrokeColor = template.UIStroke.Color

    for i, name in ipairs(ShotgunConfig.ORDER) do
        local weapon = ShotgunConfig.Shotguns[name]

        local row = template:Clone()
        row.Name = name
        row.Label.Text = weapon.DisplayName
        row.LayoutOrder = i
        AtlasImage.SetRect(row.Icon, SpriteConfig.Guns[name].Rect)
        row.Visible = true
        row.Parent = list

        row.Activated:Connect(function()
            ShowShotgun(name)
        end)

        rows[name] = row
    end

    shotgunInfo.Buy.Activated:Connect(function()
        local weapon = ShotgunConfig.Shotguns[selectedShotgun]
        if ProfileController.Data.Shotguns[selectedShotgun] then return end
        if (player:GetAttribute("Gold") or 0) < weapon.Price then return end

        LoadoutRemote:FireServer("Buy", "Shotgun", selectedShotgun)
    end)

    -- Rows keep their shape as the list resizes; the list scrolls once more guns are added
    local function ResizeRows()
        local height = list.AbsoluteSize.X / ROW_ASPECT

        for _, row in pairs(rows) do
            row.Size = UDim2.new(1, -list.ScrollBarThickness, 0, height)
        end
    end

    list:GetPropertyChangedSignal("AbsoluteSize"):Connect(ResizeRows)
    ResizeRows()
end

local function GetCrateId()
    return SkinConfig.CRATE_ORDER[crateIndex]
end

local function ShowCrate()
    local crateId = GetCrateId()
    local crate = SkinConfig.Crates[crateId]

    crates.Title.Text = crate.DisplayName
    crates.OpenOne.Label.Text = "1 Crate - " .. FormatNumber(crate.Price) .. " Gold"
    crates.OpenTen.Label.Text = "10 Crates - " .. FormatNumber(crate.TenPrice) .. " Gold"

    if SkinConfig.CanOpen(crateId) then
        local odds = {}

        for _, rarity in ipairs(SkinConfig.RARITY_ORDER) do
            if crate.Odds[rarity] then
                table.insert(odds, SkinConfig.Rarities[rarity].DisplayName .. " " .. crate.Odds[rarity] .. "%")
            end
        end

        -- Over two lines, the longer one first
        local half = math.ceil(#odds / 2)
        crates.Body.Text = table.concat(odds, "   ", 1, half) .. "\n" .. table.concat(odds, "   ", half + 1)
    else
        crates.Body.Text = "Coming Soon"
    end
end

local function OpenCrate(count, label)
    local crateId = GetCrateId()
    local crate = SkinConfig.Crates[crateId]
    local price = count == 1 and crate.Price or crate.TenPrice

    if not SkinConfig.CanOpen(crateId) then
        Flash(label, "Coming Soon")
    elseif (player:GetAttribute("Gold") or 0) < price then
        Flash(label, "Not enough Gold")
    else
        CrateRemote:FireServer("Open", crateId, count)
    end
end

local function ShowResults(crateId, results)
    for _, card in pairs(crateResult.Panel.Results:GetChildren()) do
        if card:IsA("GuiObject") then
            card:Destroy()
        end
    end

    -- A single drop gets one big card; a 10-pack fills two rows
    crateResult.Panel.Results.UIGridLayout.CellSize = #results == 1 and SINGLE_CELL or MULTI_CELL

    local refund = 0
    local kind = SkinConfig.Crates[crateId].Kind

    for i, result in ipairs(results) do
        local skin = SkinConfig.Skins[kind][result.Name]
        local rarity = SkinConfig.Rarities[skin.Rarity]

        local card = resultTemplate:Clone()
        card.LayoutOrder = i
        card.SkinName.Text = skin.DisplayName
        card.Rarity.Text = rarity.DisplayName
        card.Rarity.TextColor3 = rarity.Color
        card.UIStroke.Color = rarity.Color
        card.Note.Text = result.Duplicate and "Duplicate +" .. FormatNumber(result.Refund) .. " Gold" or "New!"
        card.Note.TextColor3 = result.Duplicate and OWNED_COLOR or AFFORDABLE_COLOR
        if kind == "Board" then
            BoardSkinController.BuildPreview(card.Preview, result.Name)
        elseif kind == "Shotgun" then
            -- On the shotgun the player has equipped, like the Armory
            GunPreview.Build(card.Preview, player:GetAttribute("Shotgun") or ShotgunConfig.STARTER, result.Name)
        end
        card.Parent = crateResult.Panel.Results

        refund += result.Refund
    end

    crateResult.Panel.Title.Text = SkinConfig.Crates[crateId].DisplayName
    crateResult.Panel.Summary.Text = refund > 0 and "Duplicates refunded " .. FormatNumber(refund) .. " Gold" or "Equip new skins in the Armory"
    crateResult.Visible = true
end

local function BuildCards(container, template, items, fill)
    for i, item in ipairs(items) do
        local card = template:Clone()
        card.Name = item.Id
        card.LayoutOrder = i
        card.Visible = true
        fill(card, item)
        card.Parent = container

        card.Buy.Activated:Connect(function()
            Prompt(item, card.Buy.Label)
        end)
    end
end

-- The gamepass card; testers and developers have access without buying it
local function BindEarlyAccess(card)
    local isConfirming = false

    local function Refresh()
        local hasAccess = EarlyAccessConfig.HasAccess(player)

        card.Buy.Label.Text = hasAccess and "Owned" or "R$ " .. FormatNumber(EarlyAccessConfig.ROBUX)
        card.Buy.Label.TextColor3 = hasAccess and OWNED_COLOR or AFFORDABLE_COLOR
        card.Status.Visible = hasAccess or isConfirming
        card.Status.Text = hasAccess and "You have Early Access" or "Confirming your purchase. Rejoin if it takes too long"
    end

    card.Buy.Activated:Connect(function()
        if EarlyAccessConfig.HasAccess(player) or isConfirming then return end

        if EarlyAccessConfig.PASS_ID == 0 then
            Flash(card.Buy.Label, "Coming Soon")
            return
        end

        EarlyAccessController.Prompt()
    end)

    -- Open to everyone, owners included
    card.Gift.Activated:Connect(GiftController.Open)

    -- The server grants it once Roblox confirms the pass is owned, which can take a moment
    MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(_, passId, wasPurchased)
        if not wasPurchased or passId ~= EarlyAccessConfig.PASS_ID then return end

        isConfirming = true
        Refresh()
    end)

    player:GetAttributeChangedSignal("EarlyAccess"):Connect(Refresh)
    Refresh()
end

-- Sections are sized from the page's width (each has an Aspect attribute), and the canvas follows the layout
local function BindPage(page)
    local layout = page:WaitForChild("UIListLayout")
    local padding = page:WaitForChild("UIPadding")

    local function Resize()
        local width = page.AbsoluteSize.X - padding.PaddingLeft.Offset - padding.PaddingRight.Offset - page.ScrollBarThickness

        for _, section in pairs(page:GetChildren()) do
            local aspect = section:GetAttribute("Aspect")

            if aspect then
                section.Size = UDim2.new(1, 0, 0, width / aspect)
            end
        end
    end

    local function UpdateCanvas()
        page.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y + padding.PaddingTop.Offset + padding.PaddingBottom.Offset)
    end

    page.AutomaticCanvasSize = Enum.AutomaticSize.None
    page:GetPropertyChangedSignal("AbsoluteSize"):Connect(Resize)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(UpdateCanvas)
    Resize()
    UpdateCanvas()
end

local init = false
function ShopController.Init()
    if init then return end
    init = true

    local screen = player.PlayerGui:WaitForChild("ShopScreen")
    local root = screen:WaitForChild("Root")
    local page = root:WaitForChild("Page")
    local templates = root:WaitForChild("Templates")

    -- Arrows cycle the crate types; crates without skins yet say Coming Soon
    crates = page:WaitForChild("TopRow"):WaitForChild("Crates")
    crateResult = screen:WaitForChild("CrateResult")
    resultTemplate = templates:WaitForChild("ResultCard")

    crates.Prev.Activated:Connect(function()
        crateIndex = (crateIndex - 2) % #SkinConfig.CRATE_ORDER + 1
        ShowCrate()
    end)

    crates.Next.Activated:Connect(function()
        crateIndex = crateIndex % #SkinConfig.CRATE_ORDER + 1
        ShowCrate()
    end)

    crates.OpenOne.Activated:Connect(function()
        OpenCrate(1, crates.OpenOne.Label)
    end)

    crates.OpenTen.Activated:Connect(function()
        OpenCrate(10, crates.OpenTen.Label)
    end)

    crateResult.Panel.Close.Activated:Connect(function()
        crateResult.Visible = false
    end)

    CrateRemote.OnClientEvent:Connect(function(action, crateId, results)
        if action == "Opened" then
            ShowResults(crateId, results)
        end
    end)

    ShowCrate()

    local shotgunSection = page:WaitForChild("ShotgunSection")
    shotgunInfo = shotgunSection:WaitForChild("Info")
    BuildShotguns(shotgunSection:WaitForChild("List"), templates:WaitForChild("ShotgunRow"))

    BindEarlyAccess(page:WaitForChild("EarlyAccessRow"):WaitForChild("EarlyAccessCard"))

    BuildCards(page:WaitForChild("GoldRow"), templates:WaitForChild("GoldCard"), ShopConfig.GoldPacks, function(card, item)
        card.Amount.Text = FormatNumber(item.Gold) .. " Gold"
        card.Tag.Text = item.Tag or ""

        if item.Pulse then
            local tag = card.Tag

            -- Anchored at its center so the pulse grows and shrinks in place
            tag.AnchorPoint = Vector2.new(0.5, 0.5)
            tag.Position = UDim2.fromScale(0.8, 0.03)
            tag.Size = UDim2.fromScale(0.62, 0.15)
            tag.Rotation = BADGE_TILT
            tag.ZIndex = 3
            -- Drawn above the next card, which the badge hangs over
            card.ZIndex = 2
            tag.BackgroundColor3 = BADGE_COLOR
            tag.BackgroundTransparency = 0
            tag.TextColor3 = BADGE_TEXT_COLOR
            tag.TextXAlignment = Enum.TextXAlignment.Center

            local stroke = Instance.new("UIStroke")
            stroke.Color = BADGE_STROKE_COLOR
            stroke.Thickness = 2
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Parent = tag

            local padding = Instance.new("UIPadding")
            padding.PaddingTop = UDim.new(0.12, 0)
            padding.PaddingBottom = UDim.new(0.12, 0)
            padding.Parent = tag

            local scale = Instance.new("UIScale")
            scale.Parent = tag

            TweenService:Create(scale, TweenInfo.new(PULSE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
                Scale = PULSE_SCALE,
            }):Play()
        end
        card.Buy.Label.Text = "R$ " .. FormatNumber(item.Robux)
    end)

    BuildCards(page:WaitForChild("BoostRow"), templates:WaitForChild("BoostCard"), ShopConfig.Boosts, function(card, item)
        card.Title.Text = item.DisplayName
        card.Duration.Text = ShopConfig.BOOST_SECONDS // 3600 .. " hour of play time"
        card.Buy.Label.Text = "R$ " .. FormatNumber(item.Robux)
        boostCards[item.Kind] = card
    end)

    BuildCards(page:WaitForChild("DonationRow"), templates:WaitForChild("DonationCard"), ShopConfig.Donations, function(card, item)
        card.Buy.Label.Text = "R$ " .. FormatNumber(item.Robux)
    end)

    BindPage(page)

    player:GetAttributeChangedSignal("Gold"):Connect(RefreshShotguns)
    player:GetAttributeChangedSignal("GoldBoost"):Connect(RefreshBoosts)
    player:GetAttributeChangedSignal("ExpBoost"):Connect(RefreshBoosts)
    ProfileController.OnChanged(RefreshShotguns)
    RefreshShotguns()
    RefreshBoosts()

    PlayerCard.Bind(screen:WaitForChild("Profile"))
end

return ShopController
