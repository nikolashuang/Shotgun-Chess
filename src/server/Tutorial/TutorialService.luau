local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Combat.CombatConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Tutorial.TutorialConfig)
local SiegeTutorialConfig = require(ReplicatedStorage.Shared.Tutorial.SiegeTutorialConfig)
local MatchClass = require(ServerScriptService.Match.MatchClass)
local ProfileService = require(ServerScriptService.Player.ProfileService)
local SiegeLessons = require(script.Parent.SiegeLessons)

local TutorialRemote = ReplicatedStorage.Remotes.TutorialRemote

local ActionCost = CombatConfig.ActionCost

-- Every player action main can pass to a match; the tutorial only lets the current lesson's through
local GUARDED_ACTIONS = {
    "Move", "Fire", "Reload", "Special", "Ultimate", "Summon", "Command", "Promote", "EndTurn", "ResumeTurn",
    "Surrender", "SandboxPlace", "SandboxRemove", "SandboxMoveKing", "SandboxHealth", "SandboxRefill",
}

local DIRECTIONS = {{0, 1}, {1, 1}, {-1, 1}, {1, 0}, {-1, 0}, {0, -1}, {1, -1}, {-1, -1}}

-- Runs the tutorials, each on a match of its own with the starter shotgun and no class; the lessons only gate actions
-- and top up energy and ammo, so every rule taught is the real one. Nothing in them pays out or reaches the player's
-- progression
local TutorialService = {}

-- Player -> {Player, Tutorial, Match, Side, StepIndex, Dummy, Queen, TurnAtStep, DummyHealth}
local sessions = {}
local onMatchCreated = nil

local function GetStepName(session)
    return session.Tutorial.Config.ORDER[session.StepIndex]
end

local function IsAllowed(session, action, ...)
    local name = GetStepName(session)
    local step = session.Tutorial.Config.Steps[name]
    if not step or not table.find(step.Allowed, action) then return false end

    local lesson = session.Tutorial.Steps[name]
    if lesson and lesson.IsValid and not lesson.IsValid(session, action, ...) then return false end

    return true
end

-- A lesson always starts with what its action needs, and the action unused this turn
local function Prepare(session, action, cost)
    local side = session.Side

    side.UsedActions[action] = nil
    side.Energy = math.max(side.Energy, math.min(cost, side.MaxEnergy))
end

local function SendRetry(session)
    TutorialRemote:FireClient(session.Player, "Retry", GetStepName(session))
end

local function FindFreeTile(match, column, row, distances)
    for _, distance in ipairs(distances) do
        for _, direction in ipairs(DIRECTIONS) do
            local checkColumn = column + direction[1] * distance
            local checkRow = row + direction[2] * distance

            if BoardRules.IsOnBoard(checkColumn, checkRow) and not match:IsOccupied(checkColumn, checkRow) then
                return checkColumn, checkRow
            end
        end
    end

    return nil
end

-- A tile the Queen can attack from where she stands
local function FindCommandTarget(match, queen)
    for _, distance in ipairs(TutorialConfig.COMMAND_DISTANCES) do
        for _, direction in ipairs(DIRECTIONS) do
            local column = queen.Column + direction[1] * distance
            local row = queen.Row + direction[2] * distance

            if BoardRules.IsOnBoard(column, row) and not match:IsOccupied(column, row) then
                -- The dummy isn't placed yet, so its tile counts as taken (slides stop at the first piece)
                local function IsBlocked(blockColumn, blockRow)
                    if blockColumn == column and blockRow == row then return true end
                    return match:IsOccupied(blockColumn, blockRow)
                end

                local function IsEnemy(enemyColumn, enemyRow)
                    return enemyColumn == column and enemyRow == row
                end

                if PieceRules.IsValidAttack(queen.Type, queen.Team, queen.Column, queen.Row, column, row, IsBlocked, IsEnemy) then
                    return column, row
                end
            end
        end
    end

    return nil
end

local function FindQueen(match, team)
    for _, piece in pairs(match.Pieces) do
        if piece.Type == TutorialConfig.SUMMON_PIECE and piece.Team == team then
            return piece
        end
    end

    return nil
end

local function SpawnDummy(session, column, row)
    -- Dummies are plain Black Pawns with no AI rating, so they never act
    local dummy = session.Match:AddPiece("Pawn", "Black", column, row)
    session.Dummy = dummy
    session.DummyHealth = dummy.Health

    return dummy
end

-- Setup returns what the client needs to point at (tiles as {column, row}, the command's cost)
-- IsDone is checked after every allowed action; lessons without it wait for the client. IsValid turns down an allowed
-- action used the wrong way
local Steps = {}

Steps.Movement = {
    Setup = function(session)
        local match, side = session.Match, session.Side
        local king = side.King

        Prepare(session, "Move", match:GetMoveCost(side))

        -- Any step will do, so every free tile around him is lit
        local lit = {}
        for _, direction in ipairs(DIRECTIONS) do
            local column, row = king.Column + direction[1], king.Row + direction[2]

            if BoardRules.IsOnBoard(column, row) and not match:IsOccupied(column, row) then
                table.insert(lit, {column, row})
            end
        end

        return {Groups = {King = {{king.Column, king.Row}}, Moves = lit}}
    end,

    IsDone = function(session)
        return session.Side.HasMoved
    end,
}

Steps.EnergyAndTurns = {
    Setup = function(session)
        session.TurnAtStep = session.Match.Turn
        return {}
    end,

    IsDone = function(session)
        local match = session.Match
        return match.Turn > session.TurnAtStep and match.Phase == "PlayerTurn"
    end,
}

Steps.Shooting = {
    Setup = function(session)
        local match, side = session.Match, session.Side
        local king = side.King

        local column, row = FindFreeTile(match, king.Column, king.Row, {TutorialConfig.DUMMY_DISTANCE, 1})
        SpawnDummy(session, column, row)

        king.Ammo = math.max(king.Ammo, king.Shotgun.AmmoPerShot or 1)
        Prepare(session, "Fire", ActionCost.Fire)

        return {Groups = {Target = {{column, row}}, King = {{king.Column, king.Row}}}}
    end,

    IsDone = function(session)
        local dummy = session.Dummy
        return session.Match.Pieces[dummy.Id] == nil or dummy.Health < session.DummyHealth
    end,

    -- A miss spends the shot, so it's handed back to try again
    OnFailed = function(session)
        local king = session.Side.King

        king.Ammo = math.max(king.Ammo, king.Shotgun.AmmoPerShot or 1)
        Prepare(session, "Fire", ActionCost.Fire)

        session.Match:SendTurnState()
        SendRetry(session)
    end,
}

Steps.Summoning = {
    Setup = function(session)
        Prepare(session, "Summon", PieceConfig.Cost[TutorialConfig.SUMMON_PIECE])

        -- The free tiles the Queen can be placed on
        local match, king = session.Match, session.Side.King
        local place = {}
        for row = king.Row - BoardConfig.SUMMON_RANGE, king.Row + BoardConfig.SUMMON_RANGE do
            for column = king.Column - BoardConfig.SUMMON_RANGE, king.Column + BoardConfig.SUMMON_RANGE do
                if BoardRules.IsOnBoard(column, row) and not match:IsOccupied(column, row) then
                    table.insert(place, {column, row})
                end
            end
        end

        return {Groups = {King = {{king.Column, king.Row}}, Place = place}}
    end,

    IsValid = function(_, _, pieceType)
        return pieceType == TutorialConfig.SUMMON_PIECE
    end,

    IsDone = function(session)
        session.Queen = FindQueen(session.Match, session.Side.Team)
        return session.Queen ~= nil
    end,
}

Steps.Commanding = {
    Setup = function(session)
        local match, side, queen = session.Match, session.Side, session.Queen
        local column, row = FindCommandTarget(match, queen)

        -- Boxed in on every side: any command at all still teaches it
        if not column then
            Prepare(session, "Command", ActionCost.Command)
            return {Groups = {Queen = {{queen.Column, queen.Row}}}}
        end

        SpawnDummy(session, column, row)

        local cost = BoardRules.GetCommandCost(queen.Column, queen.Row, column, row, match:GetCommandTilesPerEnergy(side))
        Prepare(session, "Command", cost)

        return {Groups = {Queen = {{queen.Column, queen.Row}}, Target = {{column, row}}}, Cost = cost}
    end,

    IsDone = function(session)
        return session.Side.UsedActions.Command == true
    end,
}

Steps.Reloading = {
    Setup = function(session)
        -- Normally already empty from the shot; a King who somehow kept a shell is emptied
        session.Side.King.Ammo = 0
        Prepare(session, "Reload", ActionCost.Reload)
        return {}
    end,

    IsDone = function(session)
        local king = session.Side.King
        return king.Ammo >= king:GetMaxAmmo()
    end,
}

-- What each tutorial teaches, the match it's played on, and what finishing or skipping it saves
local Tutorials = {
    Basics = {
        Config = TutorialConfig,
        Steps = Steps,
        CreateMatch = function(player)
            return MatchClass.new(player, ShotgunConfig.STARTER, nil, {})
        end,
        StartAmmo = TutorialConfig.START_AMMO,
        OnDone = ProfileService.SetTutorialDone,
    },
    Siege = {
        Config = SiegeTutorialConfig,
        Steps = SiegeLessons.Steps,
        CreateMatch = SiegeLessons.CreateMatch,
        OnDone = ProfileService.SetSiegeTutorialSeen,
    },
}

local function Advance(session)
    session.StepIndex += 1
    session.Match:UseBoard()

    local name = GetStepName(session)
    if not name then return end

    local step = session.Tutorial.Steps[name]
    local data = step and step.Setup and step.Setup(session, Prepare) or {}

    session.Match:SendTurnState()
    TutorialRemote:FireClient(session.Player, "Step", name, data)
end

local function Check(session, action)
    if sessions[session.Player] ~= session then return end

    local step = session.Tutorial.Steps[GetStepName(session)]
    if not step or not step.IsDone then return end

    if step.IsDone(session) then
        Advance(session)
    elseif step.OnFailed and action then
        step.OnFailed(session, Prepare, SendRetry)
    end
end

local function EndSession(session)
    if sessions[session.Player] == session then
        sessions[session.Player] = nil
    end
end

-- Lets only the current lesson's action through, and checks the lesson after it
local function Guard(session)
    local match = session.Match

    for _, action in ipairs(GUARDED_ACTIONS) do
        match[action] = function(self, side, ...)
            if not IsAllowed(session, action, ...) then return end

            MatchClass[action](self, side, ...)

            -- The dummies have nothing to do, so their turn is cut short
            if action == "EndTurn" and self.Phase == "EnemyTurn" then
                local turn = self.Turn

                task.delay(TutorialConfig.ENEMY_TURN_TIME, function()
                    if not self.isActive or self.Turn ~= turn then return end

                    self:UseBoard()
                    self:StartPlayerTurn()
                    Check(session)
                end)
                return
            end

            Check(session, action)
        end
    end

    -- Siege's own actions go through its rules rather than the match
    if match.Rules then
        for _, action in ipairs(SiegeLessons.GUARDED_RULES) do
            local run = match.Rules[action]

            match.Rules[action] = function(self, ruleMatch, side, ...)
                if not IsAllowed(session, SiegeLessons.GetRuleAction(action, ...), ...) then return end

                run(self, ruleMatch, side, ...)
                Check(session)
            end
        end
    end

    -- Practice kills don't count towards the Index
    match.RecordKill = function() end

    match.Leave = function(self, player)
        EndSession(session)
        MatchClass.Leave(self, player)
    end
end

local function Start(player, tutorial)
    if sessions[player] or player:GetAttribute("InMatch") then return end

    local match = tutorial.CreateMatch(player)

    local session = {
        Player = player,
        Tutorial = tutorial,
        Match = match,
        Side = match:GetSide(player),
        StepIndex = 0,
    }

    sessions[player] = session
    Guard(session)

    onMatchCreated(player, match)
    match:Start()

    -- One shell in the first tutorial, so the shot at the first dummy is what empties the gun before the reload lesson
    session.Side.King.Ammo = tutorial.StartAmmo or session.Side.King.Ammo

    Advance(session)
end

local function Complete(player, tutorial)
    local session = sessions[player]

    tutorial = session and session.Tutorial or tutorial
    tutorial.OnDone(player)

    if session then
        EndSession(session)
    end

    TutorialRemote:FireClient(player, "Ended")
end

local init = false
function TutorialService.Init(matchCreatedCallback)
    if init then return end
    init = true

    onMatchCreated = matchCreatedCallback

    TutorialRemote.OnServerEvent:Connect(function(player, action, tutorialName)
        local session = sessions[player]
        -- Which tutorial to start or skip; the lessons after that go by the one that's running
        local tutorial = Tutorials[tutorialName or "Basics"]
        if not tutorial then return end

        if action == "Start" then
            Start(player, tutorial)
        elseif action == "Continue" then
            local step = session and session.Tutorial.Config.Steps[GetStepName(session)]
            if not step or not step.isDialogue then return end

            Advance(session)
        elseif action == "Finish" then
            if not session or GetStepName(session) ~= "Completion" then return end

            Complete(player, tutorial)
        elseif action == "Skip" then
            Complete(player, tutorial)
        end
    end)

    Players.PlayerRemoving:Connect(function(player)
        sessions[player] = nil
    end)
end

return TutorialService
