local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local ProfileService = require(ServerScriptService.Player.ProfileService)
local LoadoutService = require(ServerScriptService.Player.LoadoutService)
local ExpeditionService = require(ServerScriptService.Expedition.ExpeditionService)
local ExpeditionParty = require(ServerScriptService.Expedition.ExpeditionParty)
local DuelService = require(ServerScriptService.Duel.DuelService)
local DuelPlaceService = require(ServerScriptService.Duel.DuelPlaceService)
local DuelConfig = require(ReplicatedStorage.Shared.Duel.DuelConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local DevService = require(ServerScriptService.Player.DevService)
local PurchaseService = require(ServerScriptService.Player.PurchaseService)
local EarlyAccessService = require(ServerScriptService.Player.EarlyAccessService)
local GiftService = require(ServerScriptService.Player.GiftService)
local CrateService = require(ServerScriptService.Player.CrateService)
local MirrorRules = require(ServerScriptService.Match.MirrorRules)
local TutorialService = require(ServerScriptService.Tutorial.TutorialService)
local SiegeService = require(ServerScriptService.Siege.SiegeService)
local ChatService = require(ServerScriptService.Chat.ChatService)
local BossEventService = require(ServerScriptService.Boss.BossEventService)

local BoardRemote = ReplicatedStorage.Remotes.BoardRemote

-- Both duel players point at the same match
local Matches = {}

local function LeaveMatch(player)
    if Matches[player] then
        Matches[player]:Leave(player)
    end

    Matches[player] = nil
    player:SetAttribute("InMatch", nil)
    player:SetAttribute("InMultiplayer", nil)
end

ProfileService.OnLeaving = LeaveMatch

-- Practice is a duel too, but its rival has no player
local function IsMultiplayer(match)
    local count = 0

    for _, side in pairs(match.Sides) do
        if side.Player then
            count += 1
        end
    end

    return count > 1
end

local function StartMatch(player, match)
    LeaveMatch(player)

    Matches[player] = match
    player:SetAttribute("InMatch", true)
    -- Players in a multiplayer match are Busy and can't be invited to a party
    player:SetAttribute("InMultiplayer", IsMultiplayer(match) or nil)
end

-- Accepting a party invite takes the player out of whatever they were in. The party goes first, so a co-op run is
-- already without them when their King falls
local function LeaveCurrent(player)
    ExpeditionParty.Leave(player)
    DuelService.Leave(player)
    LeaveMatch(player)
end

-- The duel place shares this code but only runs the global duel it was reserved for
local isDuelPlace = game.PlaceId == DuelConfig.DUEL_PLACE_ID

ProfileService.Init()
LoadoutService.Init()
-- Both places take receipts, since Roblox retries an unfinished purchase wherever the player joins next
PurchaseService.Init()
EarlyAccessService.Init(ProfileService.GrantEarlyAccess)
-- Chat runs in both places; teams come from the match a player is in
ChatService.Init(function(player)
    return Matches[player]
end)

if isDuelPlace then
    DuelPlaceService.Init(StartMatch)
else
    ExpeditionService.Init(StartMatch)
    SiegeService.Init(StartMatch)
    DuelService.Init(StartMatch, LeaveCurrent)
    ExpeditionParty.SetLeaveCurrent(LeaveCurrent)
    BossEventService.Init(StartMatch)
    TutorialService.Init(StartMatch)
    DevService.Init()
    CrateService.Init()
    GiftService.Init()
end

local function IsFiniteNumber(value)
    return typeof(value) == "number" and value == value and math.abs(value) < 1e6
end

local function IsTileArgument(column, row)
    if not IsFiniteNumber(column) or not IsFiniteNumber(row) then return false end
    if column % 1 ~= 0 or row % 1 ~= 0 then return false end

    return true
end

BoardRemote.OnServerEvent:Connect(function(player, action, first, second, third)
    if action == "StartMatch" then
        if isDuelPlace then return end

        if first == "Siege" or first == "SiegeBuilder" then
            local match = first == "SiegeBuilder" and SiegeService.CreateBuilderMatch(player, second) or SiegeService.CreateMatch(player)
            StartMatch(player, match)
            match:Start()
            return
        end

        if first ~= "Expedition" then return end

        -- Co-op parties vote on fights instead; their matches are started for everyone by the Expedition
        local match = ExpeditionService.CreateMatch(player, second)
        if not match then return end

        StartMatch(player, match)
        match:Start()
        return
    elseif action == "LeaveMatch" then
        LeaveMatch(player)
        return
    end

    local match = Matches[player]
    if not match then return end

    local side = match:GetSide(player)
    if not side then return end

    -- Co-op boards are bigger, so every action works on the size of its own match
    match:UseBoard()

    -- The Black player sees the board turned around, so their input is turned back
    local isMirrored = side.Team == "Black"

    if action == "Move" then
        if not IsTileArgument(first, second) then return end

        if isMirrored then
            first, second = MirrorRules.Tile(first), MirrorRules.Tile(second)
        end

        match:Move(side, first, second)
    elseif action == "Fire" then
        if not IsFiniteNumber(first) or not IsFiniteNumber(second) then return end
        if third ~= "Normal" and third ~= "Alt" then return end

        if isMirrored then
            first, second = MirrorRules.Point(first), MirrorRules.Point(second)
        end

        match:Fire(side, first, second, third)
    elseif action == "Reload" then
        -- first is "Revolver" when the Gunslinger reloads with Quickdraw out
        match:Reload(side, first == "Revolver" and "Revolver" or nil)
    elseif action == "SandboxPlace" then
        -- first is {Type, Team, Boss}; Boss is a boss's name for a King, nil for anything else
        if typeof(first) ~= "table" or typeof(first.Type) ~= "string" or typeof(first.Team) ~= "string" then return end
        if first.Boss ~= nil and typeof(first.Boss) ~= "string" then return end
        if not IsTileArgument(second, third) then return end

        match:SandboxPlace(side, first.Type, first.Team, second, third, first.Boss)
    elseif action == "SandboxRemove" then
        if not IsTileArgument(first, second) then return end

        match:SandboxRemove(side, first, second)
    elseif action == "SandboxKing" then
        if not IsTileArgument(first, second) then return end

        match:SandboxMoveKing(side, first, second)
    elseif action == "SandboxHealth" then
        if not IsTileArgument(first, second) or not IsFiniteNumber(third) then return end

        match:SandboxHealth(side, first, second, third)
    elseif action == "SandboxRefill" then
        match:SandboxRefill(side)
    elseif action == "DrawSidearm" then
        -- Gunslinger: the revolver or Winchester he pulled out ("Revolver", "Rifle"); Ronin: his "Katana"; nil when it's put away
        if first ~= nil and typeof(first) ~= "string" then return end

        match:CallAbility(side, "DrawSidearm", first)
    elseif action == "Special" then
        if typeof(first) ~= "table" then return end

        match:Special(side, isMirrored and MirrorRules.Table(first) or first)
    elseif action == "Ultimate" then
        if typeof(first) ~= "table" then return end

        match:Ultimate(side, isMirrored and MirrorRules.Table(first) or first)
    elseif action == "Summon" then
        if typeof(first) ~= "string" then return end
        if not IsTileArgument(second, third) then return end

        if isMirrored then
            second, third = MirrorRules.Tile(second), MirrorRules.Tile(third)
        end

        match:Summon(side, first, second, third)
    elseif action == "Command" then
        if not IsFiniteNumber(first) then return end
        if not IsTileArgument(second, third) then return end

        if isMirrored then
            second, third = MirrorRules.Tile(second), MirrorRules.Tile(third)
        end

        match:Command(side, first, second, third)
    elseif action == "Promote" then
        if not IsFiniteNumber(first) or typeof(second) ~= "string" then return end

        match:Promote(side, first, second)
    elseif action == "Repair" then
        -- Siege: patch up a barrier next to the King
        if not IsFiniteNumber(first) or not match.Rules or not match.Rules.Repair then return end

        match.Rules:Repair(match, side, first)
    elseif action == "Supply" then
        -- Siege: the supply room's Ammo Cabinet ("Ammo") and Doctor Rook (an item name)
        if typeof(first) ~= "string" or not match.Rules or not match.Rules.Supply then return end

        match.Rules:Supply(match, side, first)
    elseif action == "Gunsmith" then
        -- Siege: a shotgun upgrade from the Gunsmith in the supply room
        if not match.Rules or not match.Rules.UpgradeShotgun then return end

        match.Rules:UpgradeShotgun(match, side, first)
    elseif action == "CampWalk" then
        -- Siege's intermission: walk to a tile
        if not IsTileArgument(first, second) or not match.Rules or not match.Rules.CampWalk then return end

        match.Rules:CampWalk(match, side, first, second)
    elseif action == "Visit" then
        -- Siege's intermission: walk up to "Minsky" or "Markel"
        if typeof(first) ~= "string" or not match.Rules or not match.Rules.Visit then return end

        match.Rules:Visit(match, side, first)
    elseif action == "Buy" then
        -- Siege's intermission: merchant, name
        if typeof(first) ~= "string" or typeof(second) ~= "string" or not match.Rules or not match.Rules.Buy then return end

        match.Rules:Buy(match, side, first, second)
    elseif action == "PlaceBarrier" then
        -- Siege's intermission: a bought barrier from the Inventory
        if typeof(first) ~= "string" or not IsTileArgument(second, third) then return end
        if not match.Rules or not match.Rules.PlaceBarrier then return end

        match.Rules:PlaceBarrier(match, side, first, second, third)
    elseif action == "SiegeTemplate" then
        -- Siege's opening intermission: vote for a template to set the walls up from
        if typeof(first) ~= "string" or not match.Rules or not match.Rules.VoteTemplate then return end

        match.Rules:VoteTemplate(match, side, first)
    elseif action == "RemoveBarrier" then
        -- Siege, on a clear board: a barrier on the board back into the Inventory
        if not IsFiniteNumber(first) or not match.Rules or not match.Rules.RemoveBarrier then return end

        match.Rules:RemoveBarrier(match, side, first)
    elseif action == "MoveBarrier" then
        -- Siege, on a clear board: pieceId, column, row
        if not IsFiniteNumber(first) or not IsTileArgument(second, third) then return end
        if not match.Rules or not match.Rules.MoveBarrier then return end

        match.Rules:MoveBarrier(match, side, first, second, third)
    elseif action == "SiegeDevIntermission" then
        -- Siege, devs only: skip straight to the intermission
        if not DevConfig.IsDev(player) or not match.Rules or not match.Rules.DevIntermission then return end

        match.Rules:DevIntermission(match)
    elseif action == "Sell" then
        -- Siege's intermission: an artifact back to Minsky
        if typeof(first) ~= "string" or not match.Rules or not match.Rules.Sell then return end

        match.Rules:Sell(match, side, first)
    elseif action == "LoadSlug" then
        -- Siege: the slug the next reloads load
        if typeof(first) ~= "string" or not match.Rules or not match.Rules.LoadSlug then return end

        match.Rules:LoadSlug(match, side, first)
    elseif action == "SiegeReady" then
        -- Siege: ready for the next wave, after an intermission or early on a clear board
        if not match.Rules or not match.Rules.SetReady then return end

        match.Rules:SetReady(match, side)
    elseif action == "Ballista" then
        -- Siege: fire a Ballista the King stands next to
        if not IsFiniteNumber(first) or not match.Rules or not match.Rules.FireBallista then return end

        match.Rules:FireBallista(match, side, first)
    elseif action == "EnterSupply" then
        -- Siege: the door button over the supply room's doors
        if not match.Rules or not match.Rules.EnterSupply then return end

        match.Rules:EnterSupply(match, side)
    elseif action == "RoomWalk" then
        -- Siege: where the King is walking to in the supply room, for teammates to see
        if not IsFiniteNumber(first) or not IsFiniteNumber(second) or not match.Rules or not match.Rules.RoomWalk then return end

        match.Rules:RoomWalk(match, side, first, second)
    elseif action == "Revive" then
        -- Siege co-op: get a downed teammate next to the King back up
        if not IsFiniteNumber(first) or not match.Rules or not match.Rules.Revive then return end

        match.Rules:Revive(match, side, first)
    elseif action == "LeaveSupply" then
        if not match.Rules or not match.Rules.LeaveSupply then return end

        match.Rules:LeaveSupply(match, side)
    elseif action == "UseItem" then
        -- Siege: a healing item from the King's inventory
        if typeof(first) ~= "string" or not match.Rules or not match.Rules.UseItem then return end

        match.Rules:UseItem(match, side, first)
    elseif action == "EndTurn" then
        match:EndTurn(side)
    elseif action == "ResumeTurn" then
        match:ResumeTurn(side)
    elseif action == "Surrender" then
        match:Surrender(side)
    end
end)

Players.PlayerRemoving:Connect(LeaveMatch)
