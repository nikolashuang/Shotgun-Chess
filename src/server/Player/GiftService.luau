local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local ShopConfig = require(ReplicatedStorage.Shared.Shop.ShopConfig)
local EarlyAccessConfig = require(ReplicatedStorage.Shared.Player.EarlyAccessConfig)
local ProfileService = require(ServerScriptService.Player.ProfileService)
local EarlyAccessService = require(ServerScriptService.Player.EarlyAccessService)

local GiftRemote = ReplicatedStorage.Remotes.GiftRemote

-- Buyer -> {UserId, IsSaving, IsPaid} while they're buying a gift
local buying = {}

-- Gifting the Early Access pass to a player in the same server
-- The server remembers who the gift is for before the purchase opens, and gives it out once the receipt arrives
local GiftService = {}

local function SendStatus(player, text)
    GiftRemote:FireClient(player, "Status", text)
end

-- Why the gift can't be bought, or nil if it can
local function GetRefusal(player, receiver)
    if EarlyAccessConfig.HasAccess(receiver) then return receiver.DisplayName .. " already has Early Access" end
    if not ProfileService.Get(player) or not ProfileService.Get(receiver) then return "Still loading. Try again in a moment" end

    local gift = buying[player]
    if gift and gift.IsPaid then return "Your last gift is still being sent. Rejoin if it takes too long" end

    for buyer, other in pairs(buying) do
        if buyer ~= player and other.UserId == receiver.UserId then
            return "Someone else is already gifting " .. receiver.DisplayName
        end
    end

    return nil
end

local function StartGift(player, receiver)
    if typeof(receiver) ~= "Instance" or not receiver:IsA("Player") then return end
    if receiver == player or receiver.Parent ~= Players then return end
    if buying[player] and buying[player].IsSaving then return end

    local refusal = GetRefusal(player, receiver)
    if refusal then
        SendStatus(player, refusal)
        return
    end

    local gift = {UserId = receiver.UserId, IsSaving = true, IsPaid = false}
    buying[player] = gift
    ProfileService.Get(player).Data.PendingGift = {UserId = receiver.UserId, Name = receiver.DisplayName}

    -- Saved before any Robux are spent, so the gift can still be delivered from another server
    local isSaved = ProfileService.Save(player) or RunService:IsStudio()
    gift.IsSaving = false

    if not player.Parent then
        buying[player] = nil
        return
    end

    if not isSaved or not receiver.Parent then
        buying[player] = nil
        SendStatus(player, isSaved and receiver.DisplayName .. " left the server" or "Couldn't start the gift. Try again")
        return
    end

    MarketplaceService:PromptProductPurchase(player, ShopConfig.GiftPass.ProductId)
end

-- Called with the gift's receipt; returns true once it's safely given
function GiftService.Deliver(player, purchaseId)
    local profile = ProfileService.Get(player)
    local pending = profile.Data.PendingGift

    if not pending then
        warn("[GiftService] No one picked for " .. player.Name .. "'s gift " .. tostring(purchaseId))
        return false
    end

    if not EarlyAccessService.SaveGift(pending.UserId, purchaseId) then
        SendStatus(player, "Couldn't send your gift yet. Rejoin to finish sending it")
        return false
    end

    -- They left while it was saving; the receipt comes back on their next join
    if ProfileService.Get(player) ~= profile then return false end

    profile.Data.PendingGift = nil
    buying[player] = nil
    GiftRemote:FireClient(player, "Sent", pending.Name)

    -- A receiver who already left gets it when they next join
    local receiver = Players:GetPlayerByUserId(pending.UserId)
    if receiver then
        ProfileService.GrantGiftedPass(receiver)
        GiftRemote:FireClient(receiver, "Received", player.DisplayName)
    end

    return true
end

-- A free gift from the dev panel; returns the line shown there
function GiftService.GiveFree(player, receiver)
    if EarlyAccessConfig.HasAccess(receiver) then return receiver.Name .. " already has Early Access" end

    -- Giving it now would make another player's purchase worthless
    for _, gift in pairs(buying) do
        if gift.UserId == receiver.UserId then return "Someone is buying it for " .. receiver.Name .. " right now" end
    end

    if not EarlyAccessService.SaveGift(receiver.UserId, "Dev " .. player.UserId) then
        return "Couldn't save the gift. Try again"
    end

    ProfileService.GrantGiftedPass(receiver)
    GiftRemote:FireClient(receiver, "Received", player.DisplayName)

    return "Gave Early Access to " .. receiver.Name
end

local init = false
function GiftService.Init()
    if init then return end
    init = true

    GiftRemote.OnServerEvent:Connect(function(player, action, receiver)
        if action == "Gift" then
            StartGift(player, receiver)
        end
    end)

    MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, wasPurchased)
        if productId ~= ShopConfig.GiftPass.ProductId then return end

        local player = Players:GetPlayerByUserId(userId)
        -- Already empty if the receipt got here first
        local gift = player and buying[player]
        if not gift or gift.IsPaid then return end

        if wasPurchased then
            -- Picking someone else now would send them this gift
            gift.IsPaid = true
            SendStatus(player, "Sending your gift...")
        else
            buying[player] = nil
            SendStatus(player, "")
        end
    end)

    Players.PlayerRemoving:Connect(function(player)
        buying[player] = nil
    end)
end

return GiftService
