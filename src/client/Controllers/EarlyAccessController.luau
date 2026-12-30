local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local EarlyAccessConfig = require(ReplicatedStorage.Shared.Player.EarlyAccessConfig)

-- Offers the Early Access gamepass, from the Shop or from anything locked behind it
local EarlyAccessController = {}

function EarlyAccessController.Prompt()
    if EarlyAccessConfig.PASS_ID == 0 or EarlyAccessConfig.HasAccess(Players.LocalPlayer) then return end

    MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, EarlyAccessConfig.PASS_ID)
end

return EarlyAccessController
