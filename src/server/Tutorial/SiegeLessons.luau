local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Combat.CombatConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local SiegeTutorialConfig = require(ReplicatedStorage.Shared.Tutorial.SiegeTutorialConfig)
local MatchClass = require(ServerScriptService.Match.MatchClass)
local SiegeRules = require(ServerScriptService.Siege.SiegeRules)

local GAP_COLUMN, GAP_ROW = table.unpack(SiegeTutorialConfig.GAP_TILE)

-- The Siege tutorial's board and lessons, run by TutorialService. It's a real Siege with its own walls and one
-- scripted wave: no clocks, no AI, nothing that can end it and no rewards
local SiegeLessons = {}

-- Every Siege action main can pass to the rules, and what the lessons call it. Supply is split in two, so the Ammo
-- Cabinet and Doctor Rook each get a lesson of their own
SiegeLessons.GUARDED_RULES = {
    "Repair", "Supply", "UpgradeShotgun", "CampWalk", "Visit", "Buy", "Sell", "PlaceBarrier", "RemoveBarrier",
    "MoveBarrier", "VoteTemplate", "DevIntermission", "LoadSlug", "SetReady", "FireBallista", "EnterSupply",
    "LeaveSupply", "Revive", "UseItem",
}

function SiegeLessons.GetRuleAction(action, first)
    if action == "Supply" then
        return first == "Ammo" and "SupplyAmmo" or "SupplyItem"
    end

    return action
end

-- The lone enemy strikes the new barrier, like an enemy with an AI would
local function StrikeWall(match)
    for _, piece in pairs(match.Pieces) do
        if piece.Team == "Black" then
            match:EnemyAttack(piece, GAP_COLUMN, GAP_ROW)
            return
        end
    end
end

local function SetUpRules(rules)
    rules.StartTurnTimer = function() end

    rules.RollWave = function()
        return {table.clone(SiegeTutorialConfig.ENEMY)}
    end

    -- No wave comes after it, and the enemy only does what OnEnemyTurn tells it to
    rules.SendWave = function(self, match)
        SiegeRules.SendWave(self, match)
        self.NextWaveAt = math.huge
        match.AIRating = nil
    end

    rules.OnEnemyTurn = function(_, match)
        StrikeWall(match)
    end

    -- No countdowns, layout screen or merchants' camp on the client
    rules.GetState = function(self, match, side)
        local state = SiegeRules.GetState(self, match, side)
        state.WaveIn = nil
        state.TurnLeft = nil
        state.isOpening = false
        state.hasCamp = false

        return state
    end
end

function SiegeLessons.CreateMatch(player)
    BoardConfig.SIZE = BoardConfig.DEFAULT_SIZE

    local rules = SiegeRules.new(false, "Tutorial")
    SetUpRules(rules)

    local match = MatchClass.new(player, ShotgunConfig.STARTER, nil, {})
    match.Rules = rules
    match.King:SetTile(SiegeConfig.GetKingTile())

    return match
end

local function GetKingTiles(session)
    local king = session.Side.King
    return {{king.Column, king.Row}}
end

local function GetGates(match)
    local gates = {}

    for _, piece in pairs(match.Pieces) do
        if piece.Type == "LightBarrier" then
            table.insert(gates, {piece.Column, piece.Row})
        end
    end

    return gates
end

local function GetGap()
    return {{GAP_COLUMN, GAP_ROW}}
end

local function GetEnemyTiles()
    return {{SiegeTutorialConfig.ENEMY.Column, SiegeTutorialConfig.ENEMY.Row}}
end

-- Same shape as TutorialService's own Steps, plus IsValid(session, action, ...), which turns down an allowed action
-- used on something else
local Steps = {}
SiegeLessons.Steps = Steps

Steps.SiegeIntroduction = {
    Setup = function()
        return {Groups = {Doors = SiegeConfig.GetDoorTiles()}}
    end,
}

Steps.Building = {
    Setup = function()
        return {Groups = {Gap = GetGap()}}
    end,

    IsValid = function(_, _, name, column, row)
        return name == "HeavyBarrier" and column == GAP_COLUMN and row == GAP_ROW
    end,

    IsDone = function(session)
        return session.Match:GetPieceAt(GAP_COLUMN, GAP_ROW) ~= nil
    end,
}

Steps.Waves = {
    IsDone = function(session)
        return session.Match.Rules.Wave > 0
    end,
}

Steps.Walls = {
    Setup = function(session)
        session.TurnAtStep = session.Match.Turn

        -- The base zone, where enemies are slowed down
        local zone = {}
        for row = 1, SiegeConfig.BASE_ZONE_TOP do
            for column = 1, BoardConfig.SIZE do
                table.insert(zone, {column, row})
            end
        end

        return {Groups = {Enemy = GetEnemyTiles(), Gap = GetGap(), Zone = zone}}
    end,

    IsDone = function(session)
        local match = session.Match
        return match.Turn > session.TurnAtStep and match.Phase == "PlayerTurn"
    end,
}

Steps.Gates = {
    Setup = function(session, prepare)
        prepare(session, "Move", session.Match:GetMoveCost(session.Side))

        return {Groups = {
            King = GetKingTiles(session),
            Gap = GetGap(),
            Gates = GetGates(session.Match),
            Exit = {SiegeTutorialConfig.GATE_EXIT},
        }}
    end,

    IsValid = function(_, _, column, row)
        return column == SiegeTutorialConfig.GATE_EXIT[1] and row == SiegeTutorialConfig.GATE_EXIT[2]
    end,

    IsDone = function(session)
        return session.Side.King.Row == SiegeTutorialConfig.GATE_EXIT[2]
    end,
}

Steps.Shooting = {
    Setup = function(session, prepare)
        prepare(session, "Fire", CombatConfig.ActionCost.Fire)

        return {Groups = {Enemy = GetEnemyTiles(), King = GetKingTiles(session)}}
    end,

    IsDone = function(session)
        return session.Match:CountTeam("Black") == 0
    end,

    -- A miss is handed back to try again
    OnFailed = function(session, prepare, sendRetry)
        local king = session.Side.King

        king.Ammo = math.max(king.Ammo, king.Shotgun.AmmoPerShot or 1)
        prepare(session, "Fire", CombatConfig.ActionCost.Fire)

        session.Match:SendTurnState()
        sendRetry(session)
    end,
}

Steps.ReturnToBase = {
    Setup = function(session)
        local match, side = session.Match, session.Side
        local king = side.King
        match.Rules:GetKing(side).Bag = SiegeTutorialConfig.LOW_BAG

        -- Every tile inside the inner walls he can reach from here
        local inside = {}
        for row = 1, BoardConfig.SIZE do
            for column = 1, BoardConfig.SIZE do
                if SiegeConfig.IsRoomTile(column, row) and match.Rules:CanPassThrough(match, king, column, row) then
                    table.insert(inside, {column, row})
                end
            end
        end

        return {Groups = {King = GetKingTiles(session), Gates = GetGates(match), Inside = inside}}
    end,

    IsValid = function(_, _, column, row)
        return SiegeConfig.IsRoomTile(column, row)
    end,

    IsDone = function(session)
        return SiegeConfig.IsRoomTile(session.Side.King.Column, session.Side.King.Row)
    end,
}

Steps.EnterSupply = {
    IsDone = function(session)
        return session.Match.Rules:GetKing(session.Side).isInRoom
    end,
}

Steps.AmmoCabinet = {
    IsDone = function(session)
        local state = session.Match.Rules:GetKing(session.Side)
        return state.Bag >= state.BagSize
    end,
}

Steps.DoctorRook = {
    IsDone = function(session)
        for _, count in pairs(session.Match.Rules:GetKing(session.Side).Inventory) do
            if count > 0 then return true end
        end

        return false
    end,
}

Steps.Gunsmith = {
    Setup = function(session)
        session.Match.Rules:GetKing(session.Side).Silver += SiegeTutorialConfig.UPGRADE_SILVER

        return {}
    end,

    IsDone = function(session)
        for _, bought in pairs(session.Match.Rules:GetKing(session.Side).Upgrades) do
            if bought > 0 then return true end
        end

        return false
    end,
}

Steps.LeaveSupply = {
    IsDone = function(session)
        return not session.Match.Rules:GetKing(session.Side).isInRoom
    end,
}

Steps.Repairing = {
    Setup = function(session)
        -- Build Mode only repairs during an intermission; the opening kind comes without the merchants
        session.Match.Rules:StartIntermission(session.Match, true)

        return {Groups = {Gap = GetGap()}}
    end,

    IsDone = function(session)
        local wall = session.Match:GetPieceAt(GAP_COLUMN, GAP_ROW)
        return wall ~= nil and wall.Health >= wall.MaxHealth
    end,
}

return SiegeLessons
