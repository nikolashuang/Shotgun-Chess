local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EarlyAccessConfig = require(ReplicatedStorage.Shared.Player.EarlyAccessConfig)

local CHECK_ATTEMPTS = 3
-- Gifted passes by receiver, kept apart from profiles so a gift still arrives if they leave before it's paid for
local GIFT_STORE_NAME = "EarlyAccessGifts_v1"
-- Roblox can keep answering "not owned" for a while after a purchase, so a new one is checked this often, this many times
local CONFIRM_INTERVAL = 10
local CONFIRM_ATTEMPTS = 12

-- Players whose purchase is being confirmed
local confirming = {}

-- Who owns the Early Access gamepass, on joining and after buying it in the game, and who was gifted it
local EarlyAccessService = {}

-- true or false, or nil when Roblox couldn't be reached
function EarlyAccessService.OwnsPass(player)
    if EarlyAccessConfig.PASS_ID == 0 then return false end

    for _ = 1, CHECK_ATTEMPTS do
        local ok, result = pcall(function()
            return MarketplaceService:UserOwnsGamePassAsync(player.UserId, EarlyAccessConfig.PASS_ID)
        end)
        if ok then return result end

        warn("[EarlyAccessService] Check failed for " .. player.Name .. ": " .. tostring(result))
        task.wait(1)
    end

    return nil
end

local function GetGiftKey(userId)
    return "User_" .. userId
end

-- true or false, or nil when the data store couldn't be reached
function EarlyAccessService.HasGift(player)
    if RunService:IsStudio() then return false end

    for _ = 1, CHECK_ATTEMPTS do
        local ok, result = pcall(function()
            return DataStoreService:GetDataStore(GIFT_STORE_NAME):GetAsync(GetGiftKey(player.UserId))
        end)
        if ok then return result ~= nil end

        warn("[EarlyAccessService] Gift check failed for " .. player.Name .. ": " .. tostring(result))
        task.wait(1)
    end

    return nil
end

-- Returns true once the gift is safely written; writing the same one again changes nothing
function EarlyAccessService.SaveGift(userId, purchaseId)
    -- Studio purchases are free, so they never give a real player the pass
    if RunService:IsStudio() then return true end

    for _ = 1, CHECK_ATTEMPTS do
        local ok, result = pcall(function()
            DataStoreService:GetDataStore(GIFT_STORE_NAME):UpdateAsync(GetGiftKey(userId), function(saved)
                return saved or {PurchaseId = purchaseId, Time = os.time()}, {userId}
            end)
        end)
        if ok then return true end

        warn("[EarlyAccessService] Gift save failed for " .. userId .. ": " .. tostring(result))
        task.wait(1)
    end

    return false
end

-- A client can fake a finished purchase, so nothing is granted until Roblox says the pass is owned
local function ConfirmPurchase(player, onGranted)
    if confirming[player] then return end
    confirming[player] = true

    for _ = 1, CONFIRM_ATTEMPTS do
        if not player.Parent then break end

        -- Purchases in Studio are only simulated, so they never show as owned
        if RunService:IsStudio() or EarlyAccessService.OwnsPass(player) then
            onGranted(player)
            break
        end

        task.wait(CONFIRM_INTERVAL)
    end

    confirming[player] = nil
end

local init = false
function EarlyAccessService.Init(onGranted)
    if init then return end
    init = true

    MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
        if not wasPurchased or passId ~= EarlyAccessConfig.PASS_ID then return end
        if EarlyAccessConfig.HasAccess(player) then return end

        ConfirmPurchase(player, onGranted)
    end)
end

return EarlyAccessService
