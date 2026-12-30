local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local ShopConfig = require(ReplicatedStorage.Shared.Shop.ShopConfig)
local ProfileService = require(ServerScriptService.Player.ProfileService)
local GiftService = require(ServerScriptService.Player.GiftService)

-- Seconds a receipt waits for the buyer's profile
local PROFILE_WAIT = 30

-- Grants Robux purchases (gold packs, 2x boosts, donations, gifted passes)
-- Each purchase is granted once: its id is saved with the profile before Roblox is told it went through
local PurchaseService = {}

-- Returns false when it couldn't be granted yet
local function Grant(player, product, purchaseId)
    local item = product.Item

    if product.Kind == "Gold" then
        ProfileService.AddGold(player, item.Gold)
    elseif product.Kind == "Boost" then
        ProfileService.AddBoost(player, item.Kind, ShopConfig.BOOST_SECONDS)
    elseif product.Kind == "Gift" then
        return GiftService.Deliver(player, purchaseId)
    end
    -- Donations grant nothing

    return true
end

local function ProcessReceipt(receipt)
    local player = Players:GetPlayerByUserId(receipt.PlayerId)
    if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end

    local product = ShopConfig.GetProduct(receipt.ProductId)
    if not product then
        warn("[PurchaseService] Unknown product " .. tostring(receipt.ProductId))
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end

    -- An unfinished receipt comes back as the player joins, before their profile has loaded, and Roblox won't send it
    -- again until their next join or purchase
    local waitUntil = os.clock() + PROFILE_WAIT
    while player.Parent and not ProfileService.Get(player) and os.clock() < waitUntil do
        task.wait(0.5)
    end

    local profile = ProfileService.Get(player)
    if not profile then return Enum.ProductPurchaseDecision.NotProcessedYet end

    if ProfileService.HasReceipt(player, receipt.PurchaseId) then
        return Enum.ProductPurchaseDecision.PurchaseGranted
    end

    if not Grant(player, product, receipt.PurchaseId) then return Enum.ProductPurchaseDecision.NotProcessedYet end

    ProfileService.AddReceipt(player, receipt.PurchaseId)
    ProfileService.Sync(player)

    -- A temporary profile (DataStores off, as in Studio without API access) can't be saved; the grant still stands
    if profile.CanSave and not ProfileService.Save(player) then
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end

    return Enum.ProductPurchaseDecision.PurchaseGranted
end

local init = false
function PurchaseService.Init()
    if init then return end
    init = true

    MarketplaceService.ProcessReceipt = ProcessReceipt
end

return PurchaseService
