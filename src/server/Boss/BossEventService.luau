local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local MatchClass = require(ServerScriptService.Match.MatchClass)
local LoadoutService = require(ServerScriptService.Player.LoadoutService)
local ExpeditionParty = require(ServerScriptService.Expedition.ExpeditionParty)
local BossRush = require(script.Parent.BossRush)

local BossRemote = ReplicatedStorage.Remotes.BossRemote
local DuelRemote = ReplicatedStorage.Remotes.DuelRemote

-- Each boss's board rules, by name
local BOSSES = {
    Monarch = require(script.Parent.MonarchBoss),
    Reaper = require(script.Parent.ReaperBoss),
    Bandit = require(script.Parent.BanditBoss),
    Hunter = require(script.Parent.HunterBoss),
    Gunslinger = require(script.Parent.GunslingerBoss),
}

-- Boss Events from the Multiplayer screen, alone or with a party. Players fight bosses whose event is running;
-- developers can host any boss for anyone they invite. Fights pay nothing yet. They start and end through DuelRemote,
-- like Practice, so the board and result screen are shared
local BossEventService = {}

-- Set by Init: main's StartMatch(player, match)
local startMatch = nil

local function CanHost(player, bossName)
    if typeof(bossName) ~= "string" or not BOSSES[bossName] and bossName ~= "BossRush" then return false end

    return BossConfig.IsActive(bossName) or DevConfig.IsDev(player)
end

-- The board stays the usual size whatever the party's; the boss and his army grow instead
function BossEventService.CreateMatch(members, bossName, mode)
    BoardConfig.SIZE = BoardConfig.DEFAULT_SIZE

    local boss = BOSSES[bossName]
    local count = #members
    local scale = BossConfig.GetScale(count)
    local enemies = boss.GetEnemies(scale, count)
    local rating = BossConfig.AI_RATING[mode]
    local match = nil

    if count > 1 then
        match = MatchClass.newCoop(members, enemies, rating, BoardConfig.DEFAULT_SIZE)

        for index = 1, count do
            local side = match.Sides[index == 1 and "White" or "White" .. index]
            side.King:SetTile(BoardConfig.KING_START_COLUMN + BossConfig.KING_OFFSETS[index], BoardConfig.KING_START_ROW)
        end
    else
        match = MatchClass.new(members[1].Player, members[1].Shotgun, members[1].Class, enemies, rating)
    end

    match.Rules = boss.new(scale)
    match.RegionAI = ExpeditionConfig.Regions[BossConfig[bossName].REGION or BossConfig.REGION]
    -- Pawns that promote
    match.ScaleEnemy = function(pieceType)
        local stats = BossConfig.GetPieceStats(pieceType, scale)
        return stats.MaxHealth, stats.DamageBonus
    end

    return match
end

-- The party's host starts the fight: every member goes to the board together
local function StartFight(party)
    if party.Boss == "BossRush" then
        BossRush.Start(party)
        return
    end

    local bossName = party.Boss
    local players = table.clone(party.Members)
    local members = {}

    for _, player in ipairs(players) do
        local shotgun, class = LoadoutService.GetLoadout(player)
        table.insert(members, {Player = player, Shotgun = shotgun, Class = class})
    end

    local match = BossEventService.CreateMatch(members, bossName, party.Mode)
    local hasLeft = {}

    -- In a party, the last one leaving loses the fight, which ends it; alone, leaving just closes the board
    match.OnLeave = function(leaver)
        hasLeft[leaver] = true

        if not match.isCoop then
            ExpeditionParty.EndRun(party)
        end
    end

    match.OnEnd = function(result)
        for _, player in ipairs(players) do
            if player.Parent and not hasLeft[player] then
                DuelRemote:FireClient(player, "Result", {
                    Victory = result == "Victory",
                    Reason = BossConfig.IsActive(bossName) and "BossEvent" or "BossTest",
                    Practice = true,
                    Gold = 0,
                    Exp = 0,
                })
            end
        end

        ExpeditionParty.EndRun(party)
    end

    for _, player in ipairs(players) do
        startMatch(player, match)
        DuelRemote:FireClient(player, "DuelStarted", BossConfig[bossName].DisplayName)
    end

    match:Start()
end

local init = false
function BossEventService.Init(startMatchCallback)
    if init then return end
    init = true

    startMatch = startMatchCallback
    BossRush.Init(BossEventService.CreateMatch, startMatchCallback)
    ExpeditionParty.SetBossEvents(StartFight, CanHost, BossRush.OnPartyLeft)

    BossRemote.OnServerEvent:Connect(function(player, action, bossName)
        if action == "Pick" then
            if not CanHost(player, bossName) or player:GetAttribute("InMatch") then return end

            ExpeditionParty.PickBoss(player, bossName)
        end
    end)
end

return BossEventService
