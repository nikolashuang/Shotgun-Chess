local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local ProgressionConfig = require(ReplicatedStorage.Shared.Player.ProgressionConfig)
local ProgressionRules = require(ReplicatedStorage.Shared.Player.ProgressionRules)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local SkinConfig = require(ReplicatedStorage.Shared.Skins.SkinConfig)
local ProfileService = require(ServerScriptService.Player.ProfileService)
local GiftService = require(ServerScriptService.Player.GiftService)

local DevRemote = ReplicatedStorage.Remotes.DevRemote

-- Testing shortcuts for the accounts in DevConfig; every request is checked here, never on the client
local DevService = {}

local function GetExpForLevel(level)
    local total = 0

    for current = ProgressionConfig.START_LEVEL, level - 1 do
        total += ProgressionRules.GetExpToLevel(current)
    end

    return total
end

-- Owns every shotgun and class and raises the level to the Duels unlock
local function UnlockAll(data)
    for name in pairs(ShotgunConfig.Shotguns) do
        data.Shotguns[name] = true
    end

    for name in pairs(ClassConfig.Classes) do
        data.Classes[name] = true
    end

    data.Exp = math.max(data.Exp, GetExpForLevel(ProgressionConfig.DUELS_UNLOCK_LEVEL))
end

-- Owns every skin of every kind, starters included
local function UnlockSkins(data)
    for kind, skins in pairs(SkinConfig.Skins) do
        data.Skins[kind] = data.Skins[kind] or {}

        for name in pairs(skins) do
            data.Skins[kind][name] = true
        end
    end
end

-- A player in this server, by username or display name (any capitalization)
local function FindPlayer(name)
    if typeof(name) ~= "string" or name == "" then return nil end
    name = string.lower(name)

    for _, other in ipairs(Players:GetPlayers()) do
        if string.lower(other.Name) == name or string.lower(other.DisplayName) == name then
            return other
        end
    end

    return nil
end

-- Gifts go to players in this server; returns the line shown in the dev panel
local function GiftGold(targetName, amount)
    local target = FindPlayer(targetName)
    if not target or not ProfileService.Get(target) then return "No player named " .. tostring(targetName) .. " in this server" end
    if typeof(amount) ~= "number" or amount ~= amount or amount < 1 or amount > DevConfig.MAX_GIFT_GOLD then
        return "Gold must be between 1 and " .. DevConfig.MAX_GIFT_GOLD
    end

    amount = math.floor(amount)
    ProfileService.AddGold(target, amount)
    ProfileService.Sync(target)

    return "Gave " .. amount .. " Gold to " .. target.Name
end

local function GiftSkin(targetName, kind, skinName)
    local target = FindPlayer(targetName)
    local profile = target and ProfileService.Get(target)
    if not profile then return "No player named " .. tostring(targetName) .. " in this server" end

    local skins = typeof(kind) == "string" and SkinConfig.Skins[kind]
    local skin = skins and typeof(skinName) == "string" and skins[skinName]
    if not skin then return "That skin doesn't exist" end

    local owned = profile.Data.Skins[kind]
    if owned[skinName] then return target.Name .. " already owns " .. skin.DisplayName end

    owned[skinName] = true
    ProfileService.Sync(target)

    return "Gave " .. skin.DisplayName .. " to " .. target.Name
end

local function GiftPass(player, targetName)
    local target = FindPlayer(targetName)
    if not target or not ProfileService.Get(target) then return "No player named " .. tostring(targetName) .. " in this server" end

    return GiftService.GiveFree(player, target)
end

local init = false
function DevService.Init()
    if init then return end
    init = true

    DevRemote.OnServerEvent:Connect(function(player, action, ...)
        if not DevConfig.IsDev(player) then return end

        if action == "GiftGold" then
            DevRemote:FireClient(player, "GiftResult", GiftGold(...))
            return
        elseif action == "GiftSkin" then
            DevRemote:FireClient(player, "GiftResult", GiftSkin(...))
            return
        elseif action == "GiftPass" then
            DevRemote:FireClient(player, "GiftResult", GiftPass(player, ...))
            return
        end

        local profile = ProfileService.Get(player)
        if not profile then return end

        if action == "UnlockAll" then
            UnlockAll(profile.Data)
        elseif action == "UnlockSkins" then
            UnlockSkins(profile.Data)
        elseif action == "AddGold" then
            ProfileService.AddGold(player, DevConfig.GOLD_GRANT)
        elseif action == "Reset" then
            ProfileService.Reset(player)
        else
            return
        end

        ProfileService.Sync(player)
    end)
end

return DevService
