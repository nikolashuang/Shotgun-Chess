local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ExpeditionUI = require(script.Parent.ExpeditionUI)
local TextUtil = require(script.Parent.Parent.Parent.UI.TextUtil)

local ExpeditionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExpeditionRemote")

local shopPanel = nil
-- The node this Shop is on, sent with every purchase
local shopNode = nil

-- A Shop (or Minsky's Market) selling Artifacts for Silver
local ShopPanel = {}

function ShopPanel.Show(run, nodeId, stock, isMinsky)
    shopNode = nodeId
    shopPanel.Title.Text = isMinsky and "Minsky's Market" or "Shop"
    shopPanel.Silver.Text = string.format("%d Silver", run.Silver)

    local items = shopPanel.Items
    stock = stock or {}

    for i = 1, ExpeditionConfig.Shop.INVENTORY_SIZE do
        local card = items["Item" .. i]
        local item = stock[i]

        card.Visible = item ~= nil

        if item then
            local artifact = ExpeditionConfig.Artifacts.Pool[item.Name]
            card.Title.Text = artifact and artifact.DisplayName or item.Name
            card.Body.Text = artifact and TextUtil.TrimPeriod(artifact.Description) or ""

            -- The icon sits under the name and the description moves down to make room for it
            local hasIcon = ExpeditionArt.SetArtifactIcon(card, item.Name, 0.17)
            card.Icon.Position = UDim2.fromScale(0.5, 0.26)
            card.Body.Position = UDim2.fromScale(0.04, hasIcon and 0.36 or 0.2)
            card.Body.Size = UDim2.fromScale(0.92, hasIcon and 0.44 or 0.6)
            card.BuyButton.Label.Text = item.Sold and "Sold" or string.format("%d Silver", item.Price)
            card.BuyButton:SetAttribute("Enabled", not item.Sold and run.Silver >= item.Price)
            card.BuyButton.Label.TextColor3 = (not item.Sold and run.Silver >= item.Price) and ExpeditionUI.HIGHLIGHT_COLOR or ExpeditionUI.LOCKED_TEXT_COLOR
        end
    end

    -- Everything worth selling is already in the run's Artifacts
    shopPanel.Empty.Text = "The shelves are bare. You already carry everything they had"
    shopPanel.Empty.Visible = #stock == 0
    shopPanel.Visible = true
end

function ShopPanel.Hide()
    shopPanel.Visible = false
end

function ShopPanel.Init(root)
    shopPanel = root:WaitForChild("ShopPanel")

    for i = 1, ExpeditionConfig.Shop.INVENTORY_SIZE do
        local buyButton = shopPanel:WaitForChild("Items"):WaitForChild("Item" .. i):WaitForChild("BuyButton")

        buyButton.Activated:Connect(function()
            if not buyButton:GetAttribute("Enabled") then return end
            ExpeditionRemote:FireServer("Buy", shopNode, i)
        end)
        ExpeditionUI.AddHover(buyButton)
    end

    shopPanel:WaitForChild("LeaveButton").Activated:Connect(function()
        ExpeditionRemote:FireServer("LeaveShop", shopNode)
    end)
    ExpeditionUI.AddHover(shopPanel.LeaveButton)
end

return ShopPanel
