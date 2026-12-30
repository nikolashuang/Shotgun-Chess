local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local ProgressionConfig = require(ReplicatedStorage.Shared.Player.ProgressionConfig)
local ProgressionRules = require(ReplicatedStorage.Shared.Player.ProgressionRules)
local SettingsConfig = require(ReplicatedStorage.Shared.Player.SettingsConfig)
local KeybindConfig = require(ReplicatedStorage.Shared.Player.KeybindConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ShopConfig = require(ReplicatedStorage.Shared.Shop.ShopConfig)
local SkinConfig = require(ReplicatedStorage.Shared.Skins.SkinConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Tutorial.TutorialConfig)
local EarlyAccessService = require(ServerScriptService.Player.EarlyAccessService)

local ProfileRemote = ReplicatedStorage.Remotes.ProfileRemote

local STORE_NAME = "PlayerProfile_v1"
local LOAD_ATTEMPTS = 3
local AUTOSAVE_INTERVAL = 120
-- Robux purchases already granted, kept so a retried receipt is never granted twice
local MAX_RECEIPTS = 50

local store = nil
local Profiles = {}

-- Persistent player data: gold, exp, owned shotguns, unlocked classes, the Expedition in progress, and loadout
-- Gold, Level and Exp are mirrored to player attributes; the rest is sent to the client as a snapshot
local ProfileService = {}

-- Set by the server's entry script: takes a leaving player out of their match before their profile is saved
ProfileService.OnLeaving = nil

-- Every class is unlocked from the start, except developer-only ones
local function GetAllClasses()
    local classes = {}

    for name in pairs(ClassConfig.Classes) do
        if not ClassConfig.IsDevOnly(name) then
            classes[name] = true
        end
    end

    return classes
end

local function NewData()
    return {
        Gold = ProgressionConfig.START_GOLD,
        Exp = 0,
        Shotguns = {[ShotgunConfig.STARTER] = true},
        Classes = GetAllClasses(),
        -- The Expedition run in progress (ExpeditionRules.NewRun), nil between runs
        Expedition = nil,
        Equipped = {
            Shotgun = ShotgunConfig.STARTER,
            Class = ClassConfig.STARTER,
            BoardSkin = SkinConfig.DEFAULT_BOARD,
            GunSkin = SkinConfig.DEFAULT_GUN,
        },
        -- Kind -> skin name -> true, for skins won from crates
        Skins = {Board = {}, Shotgun = {}, King = {}},
        Settings = table.clone(SettingsConfig.DEFAULTS),
        -- Action -> Enum.KeyCode name, only for actions moved off their default key
        Keybinds = {},
        -- Seconds of play time left on each 2x boost
        Boosts = {Gold = 0, Exp = 0},
        -- Robux purchase ids already granted, oldest first
        Receipts = {},
        -- Index entry id -> true for every kind of enemy the player has killed; the Index only shows these
        IndexKills = {},
        -- Artifact name -> true for every Artifact the player has held; the Index's Items page only shows these
        IndexItems = {},
        -- The version of the tutorial last finished or skipped; anything below TutorialConfig.VERSION plays it again
        TutorialVersion = 0,
        -- Finished, skipped or turned down the Siege tutorial, so clicking Siege no longer offers it
        SiegeTutorialSeen = false,
        -- Played on a phone or tablet before; the first mobile visit offers the tutorial again with touch controls
        MobileSeen = false,
        -- Played before the Early Access gamepass existed, so they have it for free (see LoadData)
        Tester = false,
        -- Owned the gamepass at the last check, for when Roblox can't be reached
        OwnsPass = false,
        -- Another player bought them the pass
        GiftedPass = false,
        -- {UserId, Name} of the player they last picked to gift the pass to, so a receipt that arrives late still
        -- reaches them. Cleared once the gift is delivered
        PendingGift = nil,
    }
end

-- Fills in fields added after a profile was first saved
-- Artifacts renamed since a profile was saved: old name -> new name
local RENAMED_ARTIFACTS = {CalvaryDrape = "CavalryDrape"}

-- Swaps old Artifact names anywhere in a saved run (its Artifacts, checkpoint and shop stock)
local function RenameArtifacts(value)
    for key, item in pairs(value) do
        if typeof(item) == "table" then
            RenameArtifacts(item)
        elseif RENAMED_ARTIFACTS[item] then
            value[key] = RENAMED_ARTIFACTS[item]
        end
    end
end

local function Reconcile(data)
    -- Replaced by TutorialVersion, so every player (testers included) goes through the tutorial once
    data.TutorialDone = nil

    local default = NewData()

    for key, value in pairs(default) do
        if data[key] == nil then
            data[key] = value
        end
    end

    data.Shotguns[ShotgunConfig.STARTER] = true

    for kind in pairs(SkinConfig.Skins) do
        if data.Skins[kind] == nil then
            data.Skins[kind] = {}
        end
    end
    -- Became King skins before any were made
    data.Skins.Piece = nil

    -- No Class was removed, so profiles without one get the starter class
    if not ClassConfig.Classes[data.Equipped.Class] then
        data.Equipped.Class = ClassConfig.STARTER
    end

    if data.Equipped.BoardSkin == nil then
        data.Equipped.BoardSkin = SkinConfig.DEFAULT_BOARD
    end

    if not SkinConfig.Skins.Shotgun[data.Equipped.GunSkin or ""] then
        data.Equipped.GunSkin = SkinConfig.DEFAULT_GUN
    end

    for kind, seconds in pairs(NewData().Boosts) do
        if data.Boosts[kind] == nil then
            data.Boosts[kind] = seconds
        end
    end

    for name, value in pairs(SettingsConfig.DEFAULTS) do
        if data.Settings[name] == nil then
            data.Settings[name] = value
        end
    end

    for name in pairs(GetAllClasses()) do
        data.Classes[name] = true
    end

    -- The old Campaign's progress and runs, replaced by the Expedition
    data.Nodes = nil
    data.Runs = nil

    for oldName, newName in pairs(RENAMED_ARTIFACTS) do
        if data.IndexItems[oldName] then
            data.IndexItems[oldName] = nil
            data.IndexItems[newName] = true
        end
    end

    if data.Expedition then
        RenameArtifacts(data.Expedition)
    end

    -- A run through a region that no longer exists (renamed during playtesting) can't be played, so it's dropped
    local run = data.Expedition
    if run then
        for _, region in ipairs(run.Regions or {}) do
            if not ExpeditionConfig.Regions[region] then
                data.Expedition = nil
                break
            end
        end
    end

    return data
end

-- keybinds is action -> Enum.KeyCode name; returns only the ones that differ from the defaults,
-- or nil if anything is invalid (unknown action or key, reserved key, or a key bound twice)
local function ValidateKeybinds(keybinds)
    if typeof(keybinds) ~= "table" then return nil end

    local saved = {}
    local used = {}

    for _, action in ipairs(KeybindConfig.ORDER) do
        local keyName = keybinds[action] or KeybindConfig.Defaults[action]
        if typeof(keyName) ~= "string" then return nil end
        if table.find(KeybindConfig.RESERVED, keyName) then return nil end
        if used[keyName] then return nil end

        local isKey = pcall(function()
            return Enum.KeyCode[keyName]
        end)
        if not isKey then return nil end

        used[keyName] = true

        if keyName ~= KeybindConfig.Defaults[action] then
            saved[action] = keyName
        end
    end

    return saved
end

local function LoadData(player)
    if not store then return nil end

    for _ = 1, LOAD_ATTEMPTS do
        local ok, result = pcall(function()
            return store:GetAsync(tostring(player.UserId))
        end)

        -- Every new profile has a Tester field, so a saved one without it is from before Early Access
        if ok and result and result.Tester == nil then
            result.Tester = true
        end

        -- Runs are saved as they stand, so leaving mid-Expedition picks up exactly where the player left
        if ok then return Reconcile(result or NewData()) end

        warn("[ProfileService] Load failed for " .. player.Name .. ": " .. tostring(result))
        task.wait(1)
    end

    return nil
end

function ProfileService.Get(player)
    return Profiles[player]
end

function ProfileService.Sync(player)
    local profile = Profiles[player]
    if not profile then return end

    local data = profile.Data
    local level, exp = ProgressionRules.GetLevel(data.Exp)

    player:SetAttribute("Gold", data.Gold)
    player:SetAttribute("Level", level)
    player:SetAttribute("Exp", exp)
    player:SetAttribute("Shotgun", data.Equipped.Shotgun)
    player:SetAttribute("Class", data.Equipped.Class)
    player:SetAttribute("BoardSkin", data.Equipped.BoardSkin)
    player:SetAttribute("GunSkin", data.Equipped.GunSkin)
    -- Matches read this to shorten the wait for enemy animations
    player:SetAttribute("GameSpeed", SettingsConfig.SPEEDS[data.Settings.Speed] or 1)
    player:SetAttribute("GoldBoost", data.Boosts.Gold)
    player:SetAttribute("ExpBoost", data.Boosts.Exp)
    player:SetAttribute("EarlyAccess", data.Tester or data.OwnsPass or data.GiftedPass or DevConfig.IsDev(player))

    ProfileRemote:FireClient(player, "Profile", {
        Shotguns = data.Shotguns,
        Classes = data.Classes,
        -- A co-op party's run shows in place of the player's own while it's under way (it's never saved)
        Expedition = ExpeditionRules.GetClientRun(profile.PartyRun or data.Expedition),
        InParty = profile.PartyRun ~= nil,
        Settings = data.Settings,
        Keybinds = data.Keybinds,
        Skins = data.Skins,
        IndexKills = data.IndexKills,
        IndexItems = data.IndexItems,
        TutorialDone = data.TutorialVersion >= TutorialConfig.VERSION,
        SiegeTutorialSeen = data.SiegeTutorialSeen,
        MobileSeen = data.MobileSeen,
    })
end

-- The player just bought the Early Access gamepass
function ProfileService.GrantEarlyAccess(player)
    local profile = Profiles[player]
    if not profile then return end

    profile.Data.OwnsPass = true
    ProfileService.Sync(player)
end

-- Another player just gifted them the pass
function ProfileService.GrantGiftedPass(player)
    local profile = Profiles[player]
    if not profile then return end

    profile.Data.GiftedPass = true
    ProfileService.Sync(player)
end

function ProfileService.SetTutorialDone(player)
    local profile = Profiles[player]
    if not profile or profile.Data.TutorialVersion >= TutorialConfig.VERSION then return end

    profile.Data.TutorialVersion = TutorialConfig.VERSION
    ProfileService.Sync(player)
end

function ProfileService.SetSiegeTutorialSeen(player)
    local profile = Profiles[player]
    if not profile or profile.Data.SiegeTutorialSeen then return end

    profile.Data.SiegeTutorialSeen = true
    ProfileService.Sync(player)
end

-- Marks an Index entry as killed; only a first kill is sent on to the client
function ProfileService.RecordKill(player, entryId)
    local profile = Profiles[player]
    if not profile or profile.Data.IndexKills[entryId] then return end

    profile.Data.IndexKills[entryId] = true
    ProfileService.Sync(player)
end

-- Marks Artifacts as found for the Index; returns whether any were new so the caller can sync
function ProfileService.RecordItems(player, names)
    local profile = Profiles[player]
    if not profile then return false end

    local isNew = false

    for _, name in pairs(names) do
        if not profile.Data.IndexItems[name] then
            profile.Data.IndexItems[name] = true
            isNew = true
        end
    end

    return isNew
end

function ProfileService.AddGold(player, amount)
    local profile = Profiles[player]
    if not profile then return end

    profile.Data.Gold += amount
end

function ProfileService.SpendGold(player, amount)
    local profile = Profiles[player]
    if not profile then return false end
    if profile.Data.Gold < amount then return false end

    profile.Data.Gold -= amount

    return true
end

function ProfileService.AddExp(player, amount)
    local profile = Profiles[player]
    if not profile then return end

    profile.Data.Exp += amount
end

-- Gold and Exp won by playing (Expedition payouts and duels), doubled by any active boost
-- Returns what was actually added
function ProfileService.AddEarned(player, gold, exp)
    local profile = Profiles[player]
    if not profile then return 0, 0 end

    local boosts = profile.Data.Boosts

    if boosts.Gold > 0 then
        gold *= ShopConfig.BOOST_MULTIPLIER
    end

    if boosts.Exp > 0 then
        exp *= ShopConfig.BOOST_MULTIPLIER
    end

    profile.Data.Gold += gold
    profile.Data.Exp += exp

    return gold, exp
end

function ProfileService.AddBoost(player, kind, seconds)
    local profile = Profiles[player]
    if not profile then return end

    profile.Data.Boosts[kind] += seconds
    player:SetAttribute(kind .. "Boost", profile.Data.Boosts[kind])
end

function ProfileService.HasReceipt(player, purchaseId)
    local profile = Profiles[player]

    return profile ~= nil and table.find(profile.Data.Receipts, purchaseId) ~= nil
end

function ProfileService.AddReceipt(player, purchaseId)
    local receipts = Profiles[player].Data.Receipts
    table.insert(receipts, purchaseId)

    while #receipts > MAX_RECEIPTS do
        table.remove(receipts, 1)
    end
end

-- Boosts only run down while the player is in a server
local function TickBoosts(seconds)
    for player, profile in pairs(Profiles) do
        for kind, left in pairs(profile.Data.Boosts) do
            if left <= 0 then continue end

            profile.Data.Boosts[kind] = math.max(left - seconds, 0)
            player:SetAttribute(kind .. "Boost", profile.Data.Boosts[kind])
        end
    end
end

-- Wipes the player back to a new profile; saving stays allowed only if their data loaded
function ProfileService.Reset(player)
    local profile = Profiles[player]
    if not profile then return end

    profile.Data = NewData()
end

-- Returns true once the profile is safely written
function ProfileService.Save(player)
    local profile = Profiles[player]
    if not profile then return false end

    -- Profiles that failed to load are never saved so they can't overwrite real data
    if not profile.CanSave then return false end
    -- Already saved for a teleport; a later save could overwrite what the next place writes
    if profile.isTeleporting then return false end

    local ok, result = pcall(function()
        store:UpdateAsync(tostring(player.UserId), function()
            return profile.Data
        end)
    end)

    if not ok then
        warn("[ProfileService] Save failed for " .. player.Name .. ": " .. tostring(result))
    end

    return ok
end

-- Saves now and stops this server saving the player again, so the place they teleport to loads their latest data
function ProfileService.SaveForTeleport(player)
    ProfileService.Save(player)

    local profile = Profiles[player]
    if profile then
        profile.isTeleporting = true
    end
end

-- The teleport failed and the player is staying, so this server saves them again
function ProfileService.CancelTeleport(player)
    local profile = Profiles[player]
    if profile then
        profile.isTeleporting = false
    end
end

local function SetupPlayer(player)
    local data = LoadData(player)
    if not player.Parent then return end

    if not data then
        warn("[ProfileService] Using a temporary profile for " .. player.Name .. ", progress won't be saved")
    end

    local profileData = data or NewData()

    -- Checked before the profile is ready, so a match never starts without knowing. A failed check keeps the last answer
    if not profileData.Tester then
        local ownsPass = EarlyAccessService.OwnsPass(player)
        if not player.Parent then return end

        if ownsPass ~= nil then
            profileData.OwnsPass = ownsPass
        end
    end

    if not profileData.Tester and not profileData.OwnsPass and not profileData.GiftedPass then
        profileData.GiftedPass = EarlyAccessService.HasGift(player) == true
        if not player.Parent then return end
    end

    Profiles[player] = {
        Data = profileData,
        CanSave = data ~= nil,
    }

    -- Developer-only classes belong to developers alone
    for name in pairs(ClassConfig.Classes) do
        if ClassConfig.IsDevOnly(name) then
            Profiles[player].Data.Classes[name] = DevConfig.IsDev(player) or nil
        end
    end

    ProfileService.Sync(player)
end

local init = false
function ProfileService.Init()
    if init then return end
    init = true

    local ok, result = pcall(function()
        return DataStoreService:GetDataStore(STORE_NAME)
    end)

    if ok then
        store = result
    else
        warn("[ProfileService] DataStores unavailable: " .. tostring(result))
    end

    Players.PlayerAdded:Connect(SetupPlayer)

    for _, player in pairs(Players:GetPlayers()) do
        task.spawn(SetupPlayer, player)
    end

    Players.PlayerRemoving:Connect(function(player)
        -- Leaving the match first lets a solo Expedition fight save its board before the profile is written
        if ProfileService.OnLeaving then
            ProfileService.OnLeaving(player)
        end

        ProfileService.Save(player)
        Profiles[player] = nil
    end)

    game:BindToClose(function()
        for player in pairs(Profiles) do
            task.spawn(ProfileService.Save, player)
        end

        task.wait(2)
    end)

    ProfileRemote.OnServerEvent:Connect(function(player, action, name, value)
        if action == "Request" then
            ProfileService.Sync(player)
        elseif action == "SetSetting" then
            local profile = Profiles[player]
            if not profile then return end

            -- Only known settings, and only values of the default's type
            local default = SettingsConfig.DEFAULTS[name]
            if default == nil then return end
            if typeof(value) ~= typeof(default) then return end
            -- Number settings are volumes
            if typeof(value) == "number" and not (value >= 0 and value <= 1) then return end
            if typeof(value) == "string" and not table.find(SettingsConfig.OPTIONS[name] or {}, value) then return end

            profile.Data.Settings[name] = value

            if name == "Speed" then
                player:SetAttribute("GameSpeed", SettingsConfig.SPEEDS[value])
            end
        elseif action == "SetKeybinds" then
            local profile = Profiles[player]
            if not profile then return end

            local keybinds = ValidateKeybinds(name)
            if not keybinds then return end

            profile.Data.Keybinds = keybinds
        elseif action == "SetMobileSeen" then
            local profile = Profiles[player]
            if not profile then return end

            profile.Data.MobileSeen = true
        elseif action == "SetSiegeTutorialSeen" then
            ProfileService.SetSiegeTutorialSeen(player)
        end
    end)

    task.spawn(function()
        while true do
            TickBoosts(task.wait(1))
        end
    end)

    task.spawn(function()
        while true do
            task.wait(AUTOSAVE_INTERVAL)

            for player in pairs(Profiles) do
                task.spawn(ProfileService.Save, player)
            end
        end
    end)
end

return ProfileService
