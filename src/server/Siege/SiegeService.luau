local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local MatchClass = require(ServerScriptService.Match.MatchClass)
local LoadoutService = require(ServerScriptService.Player.LoadoutService)
local ProfileService = require(ServerScriptService.Player.ProfileService)
local SiegeRules = require(script.Parent.SiegeRules)

local BoardRemote = ReplicatedStorage.Remotes.BoardRemote

-- Starts solo Siege runs from the Singleplayer screen and pays out what the base held
local SiegeService = {}

local REASONS = {BaseFallen = "The base has fallen", Defeat = "Your King has fallen"}

function SiegeService.CreateMatch(player)
    BoardConfig.SIZE = BoardConfig.DEFAULT_SIZE

    local rules = SiegeRules.new()
    local shotgun, class = LoadoutService.GetLoadout(player)
    local match = MatchClass.new(player, shotgun, class, rules:GetFirstWave(), SiegeConfig.AI_RATING)

    match.Rules = rules
    match.Music = "Battle"
    match.RegionAI = {AIWeights = SiegeConfig.AI_WEIGHTS}
    match.King:SetTile(SiegeConfig.KING_TILE[1], SiegeConfig.KING_TILE[2])

    -- Waves the base held pay out whether the run ends or the player leaves; the wave it fell on doesn't count
    local isPaid = false

    local function PayOut()
        if isPaid then return 0, 0 end
        isPaid = true

        local held = rules.Wave - 1
        local reward = SiegeConfig.REWARD_PER_WAVE
        local gold, exp = ProfileService.AddEarned(player, reward.Gold * held, reward.Exp * held)
        ProfileService.Sync(player)

        return gold, exp
    end

    match.OnLeave = PayOut

    match.OnEnd = function(result)
        if not player.Parent then return end

        local gold, exp = PayOut()

        BoardRemote:FireClient(player, "SiegeResult", {
            Wave = rules.Wave,
            Held = rules.Wave - 1,
            Reason = REASONS[result] or REASONS.Defeat,
            Gold = gold,
            Exp = exp,
        })
    end

    return match
end

return SiegeService
