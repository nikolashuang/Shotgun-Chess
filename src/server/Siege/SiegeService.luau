local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local MatchClass = require(ServerScriptService.Match.MatchClass)
local LoadoutService = require(ServerScriptService.Player.LoadoutService)
local ProfileService = require(ServerScriptService.Player.ProfileService)
local ExpeditionParty = require(ServerScriptService.Expedition.ExpeditionParty)
local SiegeRules = require(script.Parent.SiegeRules)

local BoardRemote = ReplicatedStorage.Remotes.BoardRemote

-- Starts Siege runs, solo from the Singleplayer screen and co-op from a Multiplayer party, and pays every player for
-- the waves the base held
local SiegeService = {}

local REASONS = {BaseFallen = "The base has fallen", Defeat = "Your King has fallen", CoopDefeat = "Every King has fallen"}

-- Set by Init: main's StartMatch(player, match)
local startMatch = nil

local function NewRules(match, rules)
    match.Rules = rules
    match.Music = "Battle"
    match.RegionAI = {AIWeights = SiegeConfig.AI_WEIGHTS}
end

-- Pays each player for the waves the base held and his early starts, once, whether the run ends or they leave; the wave it fell on
-- doesn't count. Sends the result to everyone still there when the run ends
local function SetPayouts(match, rules, players, onEnded)
    local paid = {}

    local function PayOut(player)
        if paid[player] then return 0, 0 end
        paid[player] = true

        local held = math.max(rules.Wave - 1, 0)
        local reward = SiegeConfig.REWARD_PER_WAVE
        local earlyGold = rules:GetKing(match:GetSide(player)).EarlyGold
        local gold, exp = ProfileService.AddEarned(player, reward.Gold * held + earlyGold, reward.Exp * held)
        ProfileService.Sync(player)

        return gold, exp
    end

    match.OnLeave = PayOut

    match.OnEnd = function(result)
        local reason = REASONS[result] or REASONS.Defeat
        if result == "Defeat" and match.isCoop then
            reason = REASONS.CoopDefeat
        end

        for _, player in ipairs(players) do
            if player.Parent and not paid[player] then
                local gold, exp = PayOut(player)

                BoardRemote:FireClient(player, "SiegeResult", {
                    Wave = rules.Wave,
                    Held = math.max(rules.Wave - 1, 0),
                    Reason = reason,
                    Gold = gold,
                    Exp = exp,
                })
            end
        end

        if onEnded then onEnded() end
    end
end

function SiegeService.CreateMatch(player)
    BoardConfig.SIZE = BoardConfig.DEFAULT_SIZE

    local rules = SiegeRules.new()
    local shotgun, class = LoadoutService.GetLoadout(player)
    -- No enemies yet: the run opens in the intermission, and wave 1 comes on Ready
    local match = MatchClass.new(player, shotgun, class, {}, SiegeConfig.AI_RATING)

    NewRules(match, rules)
    match.King:SetTile(SiegeConfig.GetKingTile())
    SetPayouts(match, rules, {player})

    return match
end

-- Practice's Base Builder: the player's loadout on a Siege board set up from a template (Custom: empty), building
-- with the standard walls' barriers. Nothing is paid, and it lasts until he leaves
function SiegeService.CreateBuilderMatch(player, template)
    BoardConfig.SIZE = BoardConfig.DEFAULT_SIZE

    if not table.find(SiegeConfig.TEMPLATE_ORDER, template) then
        template = "Custom"
    end

    local rules = SiegeRules.new(true, template)
    local shotgun, class = LoadoutService.GetLoadout(player)
    local match = MatchClass.new(player, shotgun, class, {}, SiegeConfig.AI_RATING)

    NewRules(match, rules)
    match.King:SetTile(SiegeConfig.GetKingTile())

    return match
end

-- Co-op: one board for the party, grown like co-op Expedition's, with the Kings side by side behind the doors and
-- the first wave sized for everyone
function SiegeService.CreateCoopMatch(players, onEnded)
    local count = #players
    local size = BoardConfig.DEFAULT_SIZE + ExpeditionConfig.Coop.BOARD_GROWTH * (count - 1)
    BoardConfig.SIZE = size

    local rules = SiegeRules.new()
    local members = {}

    for _, player in ipairs(players) do
        local shotgun, class = LoadoutService.GetLoadout(player)
        table.insert(members, {Player = player, Shotgun = shotgun, Class = class})
    end

    local match = MatchClass.newCoop(members, {}, SiegeConfig.AI_RATING, size)
    NewRules(match, rules)

    local tiles = SiegeConfig.GetKingTiles(count)
    for i, member in ipairs(members) do
        match:GetSide(member.Player).King:SetTile(tiles[i][1], tiles[i][2])
    end

    SetPayouts(match, rules, players, onEnded)

    return match
end

-- A Multiplayer party's host starts co-op Siege: every member goes to the board together
local function StartCoop(party)
    local players = table.clone(party.Members)
    local match = SiegeService.CreateCoopMatch(players, function()
        ExpeditionParty.EndRun(party)
    end)

    for _, player in ipairs(players) do
        startMatch(player, match)
        BoardRemote:FireClient(player, "SiegeCoopStarted")
    end

    match:Start()
end

local init = false
function SiegeService.Init(startMatchCallback)
    if init then return end
    init = true

    startMatch = startMatchCallback
    -- Leaving the party mid-run is leaving the match, which main handles; nothing more to do here
    ExpeditionParty.SetSiege(StartCoop, function() end)
end

return SiegeService
