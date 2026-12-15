local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local MatchClass = require(ServerScriptService.Match.MatchClass)
local LoadoutService = require(ServerScriptService.Player.LoadoutService)

local BossRemote = ReplicatedStorage.Remotes.BossRemote
local DuelRemote = ReplicatedStorage.Remotes.DuelRemote

-- Each boss's board rules, by name
local BOSSES = {
    Monarch = require(script.Parent.MonarchBoss),
}

-- Boss Events from the Multiplayer screen. Players fight bosses whose event is running; developers can test any boss,
-- which pays nothing. The fight starts and ends through DuelRemote, like Practice, so the board and result screen
-- are shared
local BossEventService = {}

-- Set by Init: main's StartMatch(player, match)
local startMatch = nil

local function CanFight(player, bossName)
    if typeof(bossName) ~= "string" or not BOSSES[bossName] then return false end
    if not player.Parent or player:GetAttribute("InMatch") then return false end

    return DevConfig.IsDev(player)
end

local function StartFight(player, bossName)
    if not CanFight(player, bossName) then return end

    BoardConfig.SIZE = BoardConfig.DEFAULT_SIZE

    local boss = BOSSES[bossName]
    local shotgun, class = LoadoutService.GetLoadout(player)
    local match = MatchClass.new(player, shotgun, class, boss.GetEnemies(), BossConfig.AI_RATING)

    match.Rules = boss.new()
    match.RegionAI = ExpeditionConfig.Regions[BossConfig.REGION]

    -- Developer tests give no progression rewards
    match.OnEnd = function(result)
        if not player.Parent then return end

        DuelRemote:FireClient(player, "Result", {
            Victory = result == "Victory",
            Reason = "BossTest",
            Practice = true,
            Gold = 0,
            Exp = 0,
        })
    end

    startMatch(player, match)
    DuelRemote:FireClient(player, "DuelStarted", BossConfig[bossName].DisplayName)
    match:Start()
end

local init = false
function BossEventService.Init(startMatchCallback)
    if init then return end
    init = true

    startMatch = startMatchCallback

    BossRemote.OnServerEvent:Connect(function(player, action, bossName)
        if action == "Fight" then
            StartFight(player, bossName)
        end
    end)
end

return BossEventService
