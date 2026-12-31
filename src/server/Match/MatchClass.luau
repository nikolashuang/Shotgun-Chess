local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local CombatConfig = require(ReplicatedStorage.Shared.Combat.CombatConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local DuelConfig = require(ReplicatedStorage.Shared.Duel.DuelConfig)
local MatchConfig = require(script.Parent.MatchConfig)
local MirrorRules = require(script.Parent.MirrorRules)
local KingClass = require(script.Parent.KingClass)
local PieceClass = require(script.Parent.PieceClass)
local SideClass = require(script.Parent.SideClass)
local EnemyAIService = require(ServerScriptService.AI.EnemyAIService)
local BossAbilityService = require(ServerScriptService.AI.BossAbilityService)
local PracticeAIService = require(ServerScriptService.AI.PracticeAIService)
local CompanionAIService = require(ServerScriptService.AI.CompanionAIService)
local AIConfig = require(ServerScriptService.AI.AIConfig)
local ProfileService = require(ServerScriptService.Player.ProfileService)
local IndexConfig = require(ReplicatedStorage.Shared.UI.IndexConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)

-- Each class's passive, special and ultimate live in its own component
local ClassComponents = {
    Classic = require(script.Parent.Classes.ClassicClass),
    Reaper = require(script.Parent.Classes.ReaperClass),
    Hunter = require(script.Parent.Classes.HunterClass),
    Gunslinger = require(script.Parent.Classes.GunslingerClass),
    Outlaw = require(script.Parent.Classes.OutlawClass),
    Monarch = require(script.Parent.Classes.MonarchClass),
    Ronin = require(script.Parent.Classes.RoninClass),
    HonoredOne = require(script.Parent.Classes.HonoredOneClass),
    DisgracedOne = require(script.Parent.Classes.DisgracedOneClass),
}

local BoardRemote = ReplicatedStorage.Remotes.BoardRemote

local NecromancerConfig = PieceConfig.Necromancer
local RegentConfig = PieceConfig.Regent
local ScoutConfig = PieceConfig.ScoutPawn
local GraveConfig = PieceConfig.GraveKnight
local ProwlerConfig = PieceConfig.ProwlerRook
local SkirmisherConfig = PieceConfig.SkirmisherPawn
local DynamiteConfig = PieceConfig.DynamiterPawn
-- Pieces that fire down a line instead of attacking (Archer Bishop, Sharpshooter Knight)
local SNIPERS = {ArcherBishop = true, SharpshooterKnight = true}
-- Scout Pawn traps are numbered apart from the players' and the boss Hunter's
local SCOUT_TRAP_ID_START = 200000
local ArtifactPool = ExpeditionConfig.Artifacts.Pool

-- Statuses shown over health bars, by the unit's field that counts their turns
local STATUS_FIELDS = {Bleed = "BleedTurns", Cripple = "CrippleTurns", Vulnerable = "VulnerableTurns", HighNoon = "HighNoonTurns"}

-- Horn Flute and Cavalry Drape let these actions be used more than once a turn
local REPEAT_ARTIFACTS = {Command = "HornFlute", Summon = "CavalryDrape"}

-- For side.ShotScale, SummonScale, TakenScale and AbilityScale
local ScaleDamage = ShotgunRules.ScaleDamage

local EnergyConfig = CombatConfig.Energy
local UltimateConfig = CombatConfig.Ultimate
local ActionCost = CombatConfig.ActionCost

local MatchClass = {}

MatchClass.__index = MatchClass

-- enemies is a list of {Type, Column, Row, Class, MaxHealth, DamageBonus}; without one the match uses the test dummies
-- aiRating is a key of AIConfig.Ratings; without one the enemies never act
function MatchClass.new(player, shotgunName, className, enemies, aiRating)
    local self = setmetatable({}, MatchClass)

    self.Enemies = enemies or MatchConfig.TEST_DUMMIES

    -- Set by whoever owns the match to be told the result; campaign matches without it never end
    self.OnEnd = nil
    self.HasEnemyKing = false

    -- Expedition Fallen Knight: {Type, Column, Row, Health} set before Start; Companion is the piece once placed
    self.CompanionStart = nil
    self.Companion = nil

    -- Solo Expedition: called when the player leaves mid-fight, so the board can be saved (SaveState)
    self.OnLeave = nil
    -- A saved board's White pieces (summons, the Fallen Knight), placed by Setup in place of a fresh start
    self.RestoredAllies = nil
    -- A saved board's turn (SaveState's Turn field), picked up by Begin in place of a new turn
    self.RestoredTurn = nil
    -- What the Rules saved of their own (a boss's cooldowns, marks, souls...), handed back to them by Setup
    self.RestoredRules = nil
    -- The last enemy turn the Rules acted on, so one left halfway isn't played by them twice
    self.RulesTurn = nil

    -- Expedition: {Health, Damage} added to every summoned piece, a function giving a promoted enemy's
    -- max health and damage bonus for the Act, and the region whose AI weights the enemies use
    self.SummonBonus = nil
    self.ScaleEnemy = nil
    self.RegionAI = nil

    -- Expedition Regional Encounters change the board and how the fight is won; any of these is optional:
    -- Walls (tile key -> true, blocks everyone), CanKingEnter(match, column, row), Summonable (piece types),
    -- CanSummon(side, pieceType) when it's up to each King,
    -- Setup(match), OnKingMoved(match), OnEnemyTurn(match) before the enemies plan, CheckResult(match) returning
    -- "Victory", "Failed" or nil in place of the usual win check, and GetTerrain() for the client's board
    -- Siege co-op adds DownKing(match, side) in place of knocking a fallen King out, and OnSideLeft(match, side)
    -- Boss Events add OnPieceDamaged(match, piece) for a piece hurt but still standing, OnPieceHit(piece, amount,
    -- isTick) to change a hit before it lands, and BreakClone(piece, amount) for the Bandit's clones
    -- The Hunter boss's bushes add CanSee(piece, unit) and GetKnownTile(unit) for what the enemies know,
    -- IsSpotted(unit), OnUnitAttacked(unit), OnSync() before players are sent a turn state, OnUnitMoved(unit),
    -- InterceptPath(piece, column, row) and GetTrapAt(column, row)
    -- Siege adds: BlocksShot(match, column, row), OnBarrierAttacked(match, barrier, attacker), OnPlayerTurn(match), IsDoor(column, row) and AttackBase(match, piece, column, row) for enemies striking the base, Respawn(match,
    -- side), TakeShells(side, missing) for reloads, CanPassThrough(match, king, column, row), OnPieceKilled(match, piece,
    -- attacker), GetState(match, side) for the turn state, IsSheltered(side) for a King off the board, and AllowsEnemyMove(fromColumn, fromRow, column, row) and
    -- IsZoneMove(fromRow, toRow) for its base zone
    -- A boss fight in a solo Expedition is saved with SaveState() and picked up by RestoreState(saved, newIds)
    self.Rules = nil

    -- Board size; shared rules read it from BoardConfig, so the match sets it there whenever it runs (UseBoard)
    self.Size = BoardConfig.DEFAULT_SIZE

    -- Black pieces that died this battle, for Necromancers to raise: {Type, Column, Row, MaxHealth, DamageBonus}
    self.Fallen = {}

    self.Pieces = {}
    self.NextPieceId = 1
    -- Reaper souls, numbered across both sides so the rival's never clash with your own
    self.NextSoulId = 1
    -- Hunter traps too, since teammates see each other's
    self.NextTrapId = 1
    -- Thorned Forest Scout Pawns' hidden spike traps: {Id, Column, Row}
    self.ScoutTraps = {}
    self.NextScoutTrapId = SCOUT_TRAP_ID_START
    -- Outskirts Dynamiter Pawns' lit sticks: {Id, Column, Row, Turn thrown}
    self.Dynamite = {}
    self.NextDynamiteId = 1

    self.Sides = {}

    -- Phase is "PlayerTurn" while ActiveTeam's player acts, "EnemyTurn" while the AI acts, "Countdown" before a
    -- duel place match begins, or "Over"
    self.Phase = "PlayerTurn"
    self.ActiveTeam = "White"
    self.Turn = 1
    self.TurnStartedAt = 0
    -- Seconds left before the clocks start, during the "Countdown" phase
    self.CountdownLeft = nil

    self.Random = Random.new()

    self.AIRating = aiRating
    self.AIMistakes = 0
    -- Enemy AI notes kept between turns, by piece Id: the tile it last left, turns spent backing off
    self.AIMemory = {}

    self.isDuel = false
    self.isTeamDuel = false
    -- Co-op Expedition: several White players against the AI, every King a board piece
    self.isCoop = false
    -- Practice Sandbox: the player places pieces and moves the King freely; enemies are dummies and it never ends
    self.isSandbox = false
    -- Siege with the board clear: actions cost nothing and aren't once a turn, and energy holds where it was
    self.isFreePlay = false
    self.isActive = true

    local side = self:AddSide(player, "White", BoardConfig.KING_START_COLUMN, BoardConfig.KING_START_ROW, shotgunName, className)

    -- The enemy AI reads the player and their king straight off the match
    self.Player = player
    self.King = side.King

    return self
end

-- Black starts on the White king's tile turned 180 degrees, so both see the same opening
-- A side with no player (Practice) is played by PracticeAIService
function MatchClass.newDuel(whitePlayer, whiteShotgun, whiteClass, blackPlayer, blackShotgun, blackClass)
    local self = MatchClass.new(whitePlayer, whiteShotgun, whiteClass, {})

    self.isDuel = true

    local column = MirrorRules.Tile(BoardConfig.KING_START_COLUMN)
    local row = MirrorRules.Tile(BoardConfig.KING_START_ROW)
    self:AddSide(blackPlayer, "Black", column, row, blackShotgun, blackClass)

    for _, side in pairs(self.Sides) do
        self:AddDuelKing(side)
    end

    return self
end

-- 2v2: whites and blacks are each two {Player, Shotgun, Class}; teammates start side by side on their back row
-- Both players on a team act during the team's turn, each with their own king, energy and clock
function MatchClass.newTeamDuel(whites, blacks)
    local white, black = whites[1], blacks[1]
    local self = MatchClass.newDuel(white.Player, white.Shotgun, white.Class, black.Player, black.Shotgun, black.Class)

    self.isTeamDuel = true

    local column = BoardConfig.KING_START_COLUMN + 1
    local row = BoardConfig.KING_START_ROW
    local secondWhite = self:AddSide(whites[2].Player, "White", column, row, whites[2].Shotgun, whites[2].Class, "White2")
    local secondBlack = self:AddSide(blacks[2].Player, "Black", MirrorRules.Tile(column), MirrorRules.Tile(row), blacks[2].Shotgun, blacks[2].Class, "Black2")

    self:AddDuelKing(secondWhite)
    self:AddDuelKing(secondBlack)

    return self
end

-- Co-op Expedition: members is a list of {Player, Shotgun, Class}, the first being the White side
-- The team acts together and the enemy turn starts once every King still standing has ended his turn
-- A King that falls is out for the rest of the fight
function MatchClass.newCoop(members, enemies, aiRating, size)
    local first = members[1]
    local self = MatchClass.new(first.Player, first.Shotgun, first.Class, enemies, aiRating)

    self.isCoop = true
    self.Size = size

    for i = 2, #members do
        local member = members[i]
        self:AddSide(member.Player, "White", BoardConfig.KING_START_COLUMN, BoardConfig.KING_START_ROW, member.Shotgun, member.Class, "White" .. i)
    end

    for _, side in pairs(self.Sides) do
        self:AddKingPiece(side)
    end

    return self
end

-- Kings that are board pieces (duels, co-op) can be reached by shots, commands and traps like any piece
function MatchClass:AddKingPiece(side)
    side.King.Id = self.NextPieceId
    self.NextPieceId += 1
    self.Pieces[side.King.Id] = side.King
end

function MatchClass:AddDuelKing(side)
    side.Clock = DuelConfig.CLOCK
    self:AddKingPiece(side)
end

-- Shared board rules read BoardConfig.SIZE, so the match sets its own size before anything it runs
function MatchClass:UseBoard()
    BoardConfig.SIZE = self.Size
end

-- The White side whose King stands on the tile, if he's still in the fight
function MatchClass:GetWhiteKingAt(column, row)
    for _, side in ipairs(self:GetTeamSides("White")) do
        local king = side.King

        if not side.isOut and king:IsAlive() and king.Column == column and king.Row == row then return side end
    end

    return nil
end

-- White sides still in the fight
function MatchClass:GetStandingSides()
    local sides = {}

    for _, side in ipairs(self:GetTeamSides("White")) do
        if not side.isOut and side.King:IsAlive() then
            table.insert(sides, side)
        end
    end

    return sides
end

-- The King the enemy AI plays against: the weakest one still standing (the only one outside co-op)
function MatchClass:GetFocusSide()
    if not self.isCoop then return self.Sides.White end

    local focus = nil

    for _, side in ipairs(self:GetStandingSides()) do
        if not focus or side.King.Health < focus.King.Health then
            focus = side
        end
    end

    return focus or self.Sides.White
end

-- Whether any White King's ability (Hunter traps) stops an enemy piece on its way
function MatchClass:InterceptWhite(piece, column, row)
    for _, side in ipairs(self:GetTeamSides("White")) do
        if self:CallAbility(side, "InterceptPath", piece, column, row) then return true end
    end

    return false
end

-- key defaults to the team; the second player on a 2v2 team gets its own key
function MatchClass:AddSide(player, team, column, row, shotgunName, className, key)
    local king = KingClass.new(player, column, row, shotgunName, className, team)
    local side = SideClass.new(self, player, team, king, className)

    local component = ClassComponents[className]
    side.Ability = component and component.new(side)

    side.Key = key or team
    self.Sides[side.Key] = side

    return side
end

function MatchClass:GetSide(player)
    for _, side in pairs(self.Sides) do
        if side.Player == player then return side end
    end

    return nil
end

-- nil in campaign matches, where the other team is the AI
function MatchClass:GetOpponent(side)
    return self.Sides[side.EnemyTeam]
end

-- Every side on the team, still playing or not
function MatchClass:GetTeamSides(team)
    local sides = {}

    for _, side in pairs(self.Sides) do
        if side.Team == team then
            table.insert(sides, side)
        end
    end

    return sides
end

function MatchClass:GetOpponents(side)
    return self:GetTeamSides(side.EnemyTeam)
end

-- nil outside 2v2
function MatchClass:GetTeammate(side)
    for _, other in pairs(self.Sides) do
        if other ~= side and other.Team == side.Team then return other end
    end

    return nil
end

-- The side whose class reacts to things happening to this team (its traps, its bleeds)
function MatchClass:GetDefender(team)
    return self.Sides[team == "White" and "Black" or "White"]
end

-- Calls an optional hook on a side's class component; returns nil when there is no class or no hook
function MatchClass:CallAbility(side, method, ...)
    local ability = side and side.Ability
    if not ability or not ability[method] then return nil end

    return ability[method](ability, ...)
end

-- Unyielding on a unit, from any Monarch on its team
-- What its next attack's damage is multiplied by (ShotgunRules.BoostDamage)
function MatchClass:GetAllyScale(unit)
    local scale = 1

    for _, side in ipairs(self:GetTeamSides(unit.Team)) do
        scale += self:CallAbility(side, "GetAllyDamageShare", unit) or 0
    end

    return scale
end

-- Unyielding is used up by the attack, hit or miss
function MatchClass:SpendAllyBonus(unit)
    for _, side in ipairs(self:GetTeamSides(unit.Team)) do
        self:CallAbility(side, "OnAllyAttacked", unit)
    end
end

--MESSAGES--

-- The Black player gets every event turned around so their own king is at the bottom as White
function MatchClass:SendTo(side, action, ...)
    if not side or not side.Player then return end
    if side.isDisconnected or not side.Player.Parent then return end

    if side.Team == "Black" then
        BoardRemote:FireClient(side.Player, action, MirrorRules.Event(action, table.pack(...)))
    else
        BoardRemote:FireClient(side.Player, action, ...)
    end
end

function MatchClass:SendAll(action, ...)
    for _, side in pairs(self.Sides) do
        self:SendTo(side, action, ...)
    end
end

-- The side and its teammates (co-op and 2v2), for things the other team mustn't see
function MatchClass:SendTeam(side, action, ...)
    for _, other in pairs(self.Sides) do
        if other.Team == side.Team then
            self:SendTo(other, action, ...)
        end
    end
end

function MatchClass:SendOthers(exceptSide, action, ...)
    for _, side in pairs(self.Sides) do
        if side ~= exceptSide then
            self:SendTo(side, action, ...)
        end
    end
end

-- Each player sees their own king through King events and the other king as a piece
function MatchClass:SendKingMoved(side, ownAction)
    local king = side.King

    side:Send(ownAction, king.Column, king.Row)
    self:SendOthers(side, "PieceMoved", king.Id, king.Column, king.Row)
end

-- Health updates for everyone except exceptSide, who already saw the hit through their own event
-- death (optional) is how a killed piece goes on players' screens: {Style, To} (the dev classes' kills)
function MatchClass:ShowDamage(unit, exceptSide, death)
    for _, side in pairs(self.Sides) do
        if side == exceptSide then continue end

        if unit == side.King then
            side:Send("KingAttacked", 0, unit.Health)
        else
            self:SendTo(side, "PieceDamaged", unit.Id, unit.Health, death)
        end
    end
end

function MatchClass:SendAttack(piece, target, isCapture)
    for _, side in pairs(self.Sides) do
        if target == side.King then
            side:Send("KingAttacked", piece.Id, target.Health)
        else
            self:SendTo(side, "PieceAttacked", piece.Id, target.Id, target.Health, isCapture)
        end
    end
end

-- Seconds left on a side's clock, counting the turn in progress
function MatchClass:GetClock(side)
    if not side or not side.Clock then return nil end
    if not self:IsSideTurn(side) then return side.Clock end
    if side.isSkipping then return side.Clock end

    -- A 2v2 player who took back their End Turn runs their clock from then
    return math.max(side.Clock - (time() - (side.ResumedAt or self.TurnStartedAt)), 0)
end

function MatchClass:GetTurnState(side)
    local phase = "EnemyTurn"

    if self.Phase == "Over" or self.Phase == "Countdown" then
        phase = self.Phase
    elseif self:IsSideTurn(side) and side.isSkipping then
        phase = "Stunned"
    elseif self:IsSideTurn(side) then
        phase = "PlayerTurn"
    end

    return {
        Phase = phase,
        -- Duel turns count once both players have gone
        Turn = self.isDuel and math.ceil(self.Turn / 2) or self.Turn,
        HasMoved = side.HasMoved,
        UsedActions = side.UsedActions,
        MoveCost = self:GetMoveCost(side),
        FireCost = self:GetFireCost(side),
        CommandTilesPerEnergy = self:GetCommandTilesPerEnergy(side),
        ShotgunTuning = side.King.Tuning,
        Class = side.ClassName,
        Shotgun = side.King.ShotgunName,
        GunSkin = side.King.GunSkin,
        Ammo = side.King.Ammo,
        MaxAmmo = side.King:GetMaxAmmo(),
        Heat = self:HasArtifact("FlameDoll", side) and side.Heat or nil,
        MaxHeat = self:HasArtifact("FlameDoll", side) and ArtifactPool.FlameDoll.MAX_HEAT or nil,
        Energy = side.Energy,
        MaxEnergy = side.MaxEnergy,
        UltimateCharge = side.UltimateCharge,
        MaxUltimateCharge = UltimateConfig.MAX_CHARGE,
        KingHealth = side.King.Health,
        KingMaxHealth = side.King.MaxHealth,
        -- Practice Sandbox shows its build tools
        Sandbox = self.isSandbox or nil,
        -- Siege between waves: actions are free and repeatable, energy holds
        FreePlay = self.isFreePlay or nil,
        -- Elite Expeditions don't show which King moves an enemy could attack
        HideThreats = self.HideThreats or nil,
        KingStunned = side.King:IsStunned(),
        KingCrippled = side.King:IsCrippled(),
        -- Ended, but the team is still going, so the End Turn can be taken back
        CanResume = self:CanResumeTurn(side),
        -- Co-op and 2v2: who on this side's team has ended their turn, shown under End Turn
        EndedTurn = self:GetEndedPlayers(side),
        KingShield = (side.King.WanderShield or 0) + (side.King.Shield or 0) + (side.King.LastingShield or 0),
        -- Under the Stealth Cloth, or unseen in one of the Hunter boss's bushes
        KingHidden = self:IsKingHidden(side.King) or side.King.isInCover == true,
        NextShotBonus = side.NextShotBonus,
        DamageBonus = side.King.DamageBonus,
        KingDamageScale = self:GetAllyScale(side.King),
        SummonDamageBonus = side.SummonBonus and side.SummonBonus.Damage or 0,
        -- Siege's dolls scale the King's and summons' hits, so the damage previews do too
        ShotScale = side.ShotScale,
        AbilityScale = side.AbilityScale,
        SummonScale = side.SummonScale,
        SummonHealthBonus = side.SummonBonus and side.SummonBonus.Health or 0,
        SummonCosts = self:GetSummonCosts(side),
        BoardSize = self.Size,
        Coop = self.isCoop,
        Ability = self:CallAbility(side, "GetState"),
        Clock = self:GetClock(side),
        EnemyClock = self:GetRivalClock(side),
        TeamDuel = self.isTeamDuel,
        IsOut = side.isOut,
        -- Siege co-op: fallen but lying on his tile, waiting for a teammate to revive him
        IsDowned = side.isDowned,
        Artifacts = side.ArtifactList,
        Countdown = self.CountdownLeft,
        Siege = self.Rules and self.Rules.GetState and self.Rules:GetState(self, side) or nil,
    }
end

-- UserIds of the players on the side's team who ended their turn while it's still going; empty outside co-op and 2v2
function MatchClass:GetEndedPlayers(side)
    local ended = {}
    if not (self.isCoop or self.isTeamDuel) then return ended end
    if self.Phase ~= "PlayerTurn" or self.ActiveTeam ~= side.Team then return ended end

    -- In join order (White, White2, ...) so the avatars don't shuffle between updates
    local teammates = self:GetTeamSides(side.Team)
    table.sort(teammates, function(a, b) return a.Key < b.Key end)

    for _, teammate in ipairs(teammates) do
        if teammate.Player and teammate.hasEndedTurn and not teammate.isOut then
            table.insert(ended, teammate.Player.UserId)
        end
    end

    return ended
end

-- 2v2 shows the lowest clock still running on the other team; once they're all out, the last one's clock
function MatchClass:GetRivalClock(side)
    local lowest = nil
    local last = nil

    for _, opponent in ipairs(self:GetOpponents(side)) do
        local clock = self:GetClock(opponent)
        last = clock or last

        if clock and not opponent.isOut and (not lowest or clock < lowest) then
            lowest = clock
        end
    end

    return lowest or last
end

-- Turns left of each status, for the symbols over health bars; only units whose turns changed are sent. A player
-- sees their own King's through its own event, since it isn't one of their pieces
function MatchClass:SyncStatus()
    local units = {}

    for _, piece in pairs(self.Pieces) do
        table.insert(units, piece)
    end

    -- The campaign King isn't one of the pieces
    if not self.King.Id then
        table.insert(units, self.King)
    end

    for _, unit in ipairs(units) do
        -- The Bandit boss's clones show his
        local source = unit.StatusSource or unit
        local shown = unit.ShownStatus or {}
        local turns = {}
        local isChanged = false

        for status, field in pairs(STATUS_FIELDS) do
            turns[status] = source[field]
            isChanged = isChanged or (shown[status] or 0) ~= turns[status]
        end

        -- Unyielding shows its extra damage instead of turns: a Monarch's on his team, or the Monarch boss's on his army
        -- A King's is what a point blank shot gains
        local attackDamage = unit.Shotgun and ShotgunRules.GetShellDamage(unit.Shotgun, unit.DamageBonus) * (unit.Shotgun.Blasts or 1) or unit:GetDamage()
        turns.Unyielding = ShotgunRules.BoostDamage(attackDamage, self:GetAllyScale(unit)) - attackDamage + (unit.UnyieldingDamage or 0)
        isChanged = isChanged or (shown.Unyielding or 0) ~= turns.Unyielding

        if isChanged then
            unit.ShownStatus = turns
            -- For Wind Weaver's preview (Ronin), which deals every turn of it at once
            turns.BleedDamage = source.BleedDamage

            for _, side in pairs(self.Sides) do
                if unit == side.King then
                    side:Send("KingStatus", turns)
                elseif unit.Id then
                    self:SendTo(side, "PieceStatus", unit.Id, turns)
                end
            end
        end
    end
end

-- Kings on the board show their ammo on skins with a dial, so everyone else hears when it changes
function MatchClass:SyncAmmo()
    for _, side in pairs(self.Sides) do
        local king = side.King
        local maxAmmo = king:GetMaxAmmo()

        if king.Id and (king.SentAmmo ~= king.Ammo or king.SentMaxAmmo ~= maxAmmo) then
            king.SentAmmo = king.Ammo
            king.SentMaxAmmo = maxAmmo
            self:SendOthers(side, "KingAmmo", king.Id, king.Ammo, maxAmmo)
        end
    end
end

function MatchClass:SendTurnState()
    if self.Rules and self.Rules.OnSync then
        self.Rules:OnSync()
    end

    self:SyncStatus()
    self:SyncAmmo()

    for _, side in pairs(self.Sides) do
        side:Send("TurnState", self:GetTurnState(side))
    end
end

--SETUP--

-- countdown (seconds) shows the board first and only starts the turns and clocks once it runs out
function MatchClass:Start(countdown)
    self:UseBoard()
    self:Setup()

    if not countdown then
        self:Begin()
        return
    end

    self.Phase = "Countdown"

    task.spawn(function()
        for left = countdown, 1, -1 do
            if not self.isActive then return end

            self.CountdownLeft = left
            self:SendTurnState()
            task.wait(1)
        end

        if not self.isActive then return end
        self:UseBoard()

        self.CountdownLeft = nil
        self.Phase = "PlayerTurn"
        self:Begin()
    end)
end

-- Stuns, bleeds and burns a saved piece (or King) still had
local function ApplySavedStatus(unit, saved)
    unit.StunTurns = saved.StunTurns or 0
    unit.BleedDamage = saved.BleedDamage or 0
    unit.BleedTurns = saved.BleedTurns or 0
    unit.BurnDamage = saved.BurnDamage or 0
    unit.BurnTurns = saved.BurnTurns or 0
    unit.CrippleTurns = saved.CrippleTurns or 0
    unit.CrippledOnTurn = saved.CrippledOnTurn
    unit.VulnerableTurns = saved.VulnerableTurns or 0
    unit.isVulnerableFresh = saved.isVulnerableFresh
    unit.HighNoonTurns = saved.HighNoonTurns or 0
    -- Regional pieces' cooldowns and the half of the board a Regent watches
    unit.SnipeTurn = saved.SnipeTurn
    unit.TrapTurn = saved.TrapTurn
    unit.GraspTurn = saved.GraspTurn
    unit.ThrowTurn = saved.ThrowTurn
    unit.DodgeTurn = saved.DodgeTurn
    unit.HasDodge = saved.HasDodge or unit.HasDodge
    unit.isStealthed = saved.isStealthed
    unit.StealthEndTurn = saved.StealthEndTurn
    unit.RevealTurn = saved.RevealTurn
    unit.GuardShield = saved.GuardShield or unit.GuardShield

    if saved.HomeLeft ~= nil then
        unit.HomeLeft = saved.HomeLeft
    end
end

MatchClass.ApplySavedStatus = ApplySavedStatus

-- What a boss fight gives its pieces: shields and damage from Rally, Morale and Unyielding, the Reaper's undead, the
-- Bandit's clones, and who sits out the enemy turn it was left in
local BOSS_PIECE_FIELDS = {"Shield", "RallyShield", "RallyDamage", "MoraleShield", "MoraleDamage", "UnyieldingDamage", "isUndead", "HealthShare", "isRaised", "isClone", "isResting"}

local function GetSavedStatus(unit, saved)
    saved.StunTurns = unit.StunTurns
    saved.BleedDamage = unit.BleedDamage
    saved.BleedTurns = unit.BleedTurns
    saved.BurnDamage = unit.BurnDamage
    saved.BurnTurns = unit.BurnTurns
    saved.CrippleTurns = unit.CrippleTurns
    saved.CrippledOnTurn = unit.CrippledOnTurn
    saved.VulnerableTurns = unit.VulnerableTurns
    saved.isVulnerableFresh = unit.isVulnerableFresh
    saved.HighNoonTurns = unit.HighNoonTurns
    -- Pieces get new ids when a saved board is set up again; the old one links a Scout to its traps
    saved.SavedId = unit.Id
    saved.SnipeTurn = unit.SnipeTurn
    saved.TrapTurn = unit.TrapTurn
    saved.GraspTurn = unit.GraspTurn
    saved.ThrowTurn = unit.ThrowTurn
    saved.DodgeTurn = unit.DodgeTurn
    saved.HasDodge = unit.HasDodge
    saved.isStealthed = unit.isStealthed
    saved.StealthEndTurn = unit.StealthEndTurn
    saved.RevealTurn = unit.RevealTurn
    saved.GuardShield = unit.GuardShield
    saved.HomeLeft = unit.HomeLeft

    return saved
end

-- Solo Expedition: everything on the board, for picking the fight back up later
-- Saved pieces use the same fields as an enemy list, plus Health and their status
function MatchClass:SaveState()
    local side = self:GetSide(self.Player)
    local king = side.King
    local pieces = {}

    for _, piece in pairs(self.Pieces) do
        if piece:IsAlive() and piece ~= king then
            local saved = GetSavedStatus(piece, {
                Type = piece.Type,
                Team = piece.Team,
                Column = piece.Column,
                Row = piece.Row,
                Health = piece.Health,
                MaxHealth = piece.MaxHealth,
                DamageBonus = piece.DamageBonus,
                Class = piece.ClassName,
                NoGun = piece.hasNoGun,
                Companion = piece.isCompanion or nil,
            })

            for _, field in ipairs(BOSS_PIECE_FIELDS) do
                saved[field] = piece[field]
            end

            table.insert(pieces, saved)
        end
    end

    local usedActions = {}
    for action in pairs(side.UsedActions) do
        table.insert(usedActions, action)
    end

    return {
        Turn = self.Turn,
        UltimateCharge = side.UltimateCharge,
        -- Exactly where the turn was, so leaving and coming back never hands out a fresh turn
        TurnState = {
            Phase = self.Phase,
            Energy = side.Energy,
            HasMoved = side.HasMoved,
            MovesMade = side.MovesMade,
            FreeMoves = side.FreeMoves,
            ShotsFired = side.ShotsFired,
            UsedActions = usedActions,
            TurnsTaken = side.TurnsTaken,
            BonusEnergy = side.BonusEnergy,
            NextShotBonus = side.NextShotBonus,
            Ability = self:CallAbility(side, "SaveState"),
        },
        King = GetSavedStatus(king, {Column = king.Column, Row = king.Row, Health = king.Health, Ammo = king.Ammo, StunnedOnTurn = king.StunnedOnTurn}),
        Pieces = pieces,
        ScoutTraps = self.ScoutTraps,
        Dynamite = self.Dynamite,
        NextScoutTrapId = self.NextScoutTrapId,
        Rules = self.Rules and self.Rules.SaveState and self.Rules:SaveState() or nil,
        RulesTurn = self.RulesTurn,
    }
end

-- Solo Expedition: carries on the saved turn instead of starting a new one; left during the enemy's turn, the
-- enemies take their turn first
function MatchClass:RestoreTurn(side)
    local saved = self.RestoredTurn
    self.RestoredTurn = nil

    side.Energy = math.min(saved.Energy, side.MaxEnergy)
    side.HasMoved = saved.HasMoved
    side.MovesMade = saved.MovesMade
    side.FreeMoves = saved.FreeMoves
    side.ShotsFired = saved.ShotsFired or 0
    side.TurnsTaken = saved.TurnsTaken
    side.BonusEnergy = saved.BonusEnergy
    side.NextShotBonus = saved.NextShotBonus
    side.UsedActions = {}

    for _, action in ipairs(saved.UsedActions) do
        side.UsedActions[action] = true
    end

    if saved.Ability then
        self:CallAbility(side, "RestoreState", saved.Ability)
    end

    self.TurnStartedAt = time()

    if saved.Phase == "EnemyTurn" then
        self:SendTurnState()
        self:StartEnemyTurn()
        return
    end

    self:SendTurnState()
end

function MatchClass:Setup()
    self:SendAll("MatchStarted", self.Size, self.Music)

    for _, side in pairs(self.Sides) do
        local king = side.King
        side:Send("KingMoved", king.Column, king.Row)

        -- Other Kings come with their shotgun, its skin and their class so everyone can see what they are running and wearing
        self:SendOthers(side, "PieceAdded", king.Id, king.Type, king.Team, king.Column, king.Row, king.Health, king.MaxHealth, king.ShotgunName, nil, side.ClassName, nil, king.GunSkin)
    end

    local newIds = {}

    for _, enemy in ipairs(self.Enemies) do
        local piece = self:AddPiece(enemy.Type, "Black", enemy.Column, enemy.Row, enemy.Health, nil, enemy.Class, enemy)
        ApplySavedStatus(piece, enemy)

        for _, field in ipairs(BOSS_PIECE_FIELDS) do
            piece[field] = enemy[field]
        end

        if enemy.SavedId then
            newIds[enemy.SavedId] = piece.Id
        end
    end

    -- A saved board's Scout traps stay with the Scouts that laid them
    for _, trap in ipairs(self.ScoutTraps) do
        trap.ScoutId = trap.ScoutId and newIds[trap.ScoutId]
    end

    -- A saved board's hidden Prowlers, shields, undead, worn Guard Pawn shields and lit dynamite
    local undeadIds = {}

    for _, piece in pairs(self.Pieces) do
        if (piece.Shield or 0) > 0 then
            self:SendShield(piece)
        end

        if piece.isUndead then
            table.insert(undeadIds, piece.Id)
        end

        if piece.isStealthed then
            self:SendAll("PieceStealthed", piece.Id, true)
        end

        if piece.GuardShield then
            self:SendAll("GuardShielded", piece.Id, piece.GuardShield, true)
        end
    end

    if #undeadIds > 0 then
        self:SendAll("PiecesUndead", undeadIds)
    end

    self:SendDynamite()

    -- Summons keep the stats they had (summon upgrades included), so they're placed without an owner and given one after
    for _, ally in ipairs(self.RestoredAllies or {}) do
        local piece = self:AddPiece(ally.Type, "White", ally.Column, ally.Row, ally.Health, nil, ally.Class, ally)
        ApplySavedStatus(piece, ally)

        if ally.SavedId then
            newIds[ally.SavedId] = piece.Id
        end

        if ally.Companion then
            piece.isCompanion = true
            self.Companion = piece
        else
            piece.Owner = self:GetSide(self.Player)
        end
    end

    self.HasEnemyKing = self:CountPieces("King", "Black") > 0
    -- Expedition boss Kings fight with their class's abilities
    self.Boss = self.AIRating and BossAbilityService.New(self) or nil

    if self.Rules and self.Rules.Setup then
        self.Rules:Setup(self)
    end

    if self.RestoredRules then
        self.Rules:RestoreState(self.RestoredRules, newIds)
        self.RestoredRules = nil
    end

    -- The Fallen Knight takes his tile beside the King, or the nearest free one
    local ally = self.CompanionStart
    if ally then
        local column, row = self:GetNearestFreeTile(ally.Column, ally.Row)

        if column then
            self.Companion = self:AddPiece(ally.Type, "White", column, row, ally.Health)
            self.Companion.isCompanion = true
        end
    end

    self:SendTerrain()
end

-- isAllowed(column, row) can rule tiles out
function MatchClass:GetNearestFreeTile(column, row, isAllowed)
    for distance = 0, BoardConfig.SIZE do
        for checkRow = row - distance, row + distance do
            for checkColumn = column - distance, column + distance do
                local isRing = BoardRules.GetDistance(column, row, checkColumn, checkRow) == distance

                if isRing and BoardRules.IsOnBoard(checkColumn, checkRow) and not self:IsOccupied(checkColumn, checkRow)
                    and (not isAllowed or isAllowed(checkColumn, checkRow)) then
                    return checkColumn, checkRow
                end
            end
        end
    end

    return nil
end

-- The Regional Encounter's board (walls, path, marks...) for the client to draw; an empty one clears it
function MatchClass:SendTerrain()
    local terrain = self.Rules and self.Rules.GetTerrain and self.Rules:GetTerrain() or {}
    self:SendAll("Terrain", terrain)
end

function MatchClass:Begin()
    local whites = self:GetTeamSides("White")

    if self.RestoredTurn then
        self:RestoreTurn(whites[1])
        return
    end

    for _, side in ipairs(whites) do
        side:GainEnergy()

        -- Practice Sandbox spends nothing, so it starts full and stays that way
        if self.isSandbox then
            side.Energy = side.MaxEnergy
            side.UltimateCharge = UltimateConfig.MAX_CHARGE
        end
    end

    self:ApplyStartArtifacts()

    if self.Rules and self.Rules.OnBegin then
        self.Rules:OnBegin(self)
    end

    self.TurnStartedAt = time()
    self:SendTurnState()

    if not self.isDuel then return end

    for _, side in ipairs(whites) do
        self:StartClock(side)
        self:StartAITurn(side)
    end
end

function MatchClass:Destroy()
    self.isActive = false
end

-- Leaving a duel early forfeits it; in 2v2 the teammate fights on alone or surrenders
function MatchClass:Leave(player)
    local side = self:GetSide(player)

    if self.OnLeave and self.isActive and self.Phase ~= "Over" then
        self.OnLeave(player)
    end

    -- A co-op player leaving mid-fight falls like a dead King; the rest fight on
    if self.isCoop and self.isActive and side then
        self:UseBoard()
        side.isDisconnected = true
        side.King.Health = 0
        self:KnockOut(side)

        if self.Rules and self.Rules.OnSideLeft then
            self.Rules:OnSideLeft(self, side)
        end

        if self:CheckDefeat() then return end
        self:CheckCoopTurnDone()
        return
    end

    if self.isTeamDuel and self.isActive and side then
        self:Disconnect(side)
        return
    end

    if self.isDuel and self.isActive and side then
        self:EndDuel(self:GetOpponent(side), "Forfeit")
    end

    self:Destroy()
end

-- A 2v2 player who leaves is out for good; a team that loses both players forfeits
function MatchClass:Disconnect(side)
    if side.isDisconnected then return end

    side.isDisconnected = true
    self:KnockOut(side)

    if self:CheckDuelOver("Forfeit") then return end

    local teammate = self:GetTeammate(side)
    if teammate and not teammate.isOut then
        teammate:Send("TeammateLeft")
    end

    self:CheckTeamTurnDone()
end

-- A 2v2 player is out once their king dies, their clock runs out or they leave; a king still standing is taken off
-- The out player's summons go to their teammate
function MatchClass:KnockOut(side)
    if side.isOut then return end

    side.isOut = true

    local king = side.King
    if self.Pieces[king.Id] then
        self.Pieces[king.Id] = nil
        king.Health = 0
        self:SendOthers(side, "PieceDamaged", king.Id, 0)
    end

    -- 2v2: the out player's summons go to their teammate (co-op summons of a fallen King just stay where they are)
    local teammate = not self.isCoop and self:GetTeammate(side)
    if teammate then
        teammate:Send("TeammatePiecesFreed")
    end
end

-- A 1v1 surrender ends the duel at once; a 2v2 team surrenders once every player still in agrees
-- A player left alone by a disconnect surrenders on their own, for a smaller reward to the winners
function MatchClass:Surrender(side)
    if not self.isDuel or not self.isActive then return end
    if side.isOut then return end

    if not self.isTeamDuel then
        self:EndDuel(self:GetOpponent(side), "Surrender")
        return
    end

    side.wantsSurrender = true

    local teammate = self:GetTeammate(side)
    local winner = self:GetOpponents(side)[1]

    if teammate.isDisconnected then
        self:EndDuel(winner, "DisconnectSurrender")
    elseif teammate.isOut or teammate.wantsSurrender then
        self:EndDuel(winner, "Surrender")
    else
        teammate:Send("SurrenderVote")
    end
end

--BOARD--

function MatchClass:GetPieceAt(column, row)
    for _, piece in pairs(self.Pieces) do
        if PieceRules.CoversTile(piece.Type, piece.Column, piece.Row, column, row) then return piece end
    end

    return nil
end

function MatchClass:IsWall(column, row)
    local walls = self.Rules and self.Rules.Walls

    return walls ~= nil and walls[column * 100 + row] == true
end

-- Walls count as occupied, so nothing can stand on or slide through them
function MatchClass:IsOccupied(column, row)
    -- The campaign King isn't one of the pieces; duel and co-op Kings are
    if not self.King.Id and self.King.Column == column and self.King.Row == row then return true end
    if self:IsWall(column, row) then return true end

    return self:GetPieceAt(column, row) ~= nil
end

-- Siege's base zone holds the bosses' own moves and attacks to 1 tile, like every other enemy's
function MatchClass:CanEnemyReach(fromColumn, fromRow, column, row)
    local rules = self.Rules
    if not rules or not rules.AllowsEnemyMove then return true end

    return rules:AllowsEnemyMove(fromColumn, fromRow, column, row)
end

-- Whether a boss on one tile could end up on another; enemies never stand on Siege's doors
function MatchClass:CanEnemyStand(fromColumn, fromRow, column, row)
    if self.Rules and self.Rules.IsDoor and self.Rules:IsDoor(column, row) then return false end

    return self:CanEnemyReach(fromColumn, fromRow, column, row)
end

-- Nothing a boss calls in shows up inside the base zone
function MatchClass:CanEnemySpawn(_, row)
    return not (self.Rules and self.Rules.IsZoneMove and self.Rules:IsZoneMove(row, row))
end

function MatchClass:GetReachableTiles(column, row, tiles)
    local reachable = {}

    for _, tile in ipairs(tiles) do
        if self:CanEnemyReach(column, row, tile.Column, tile.Row) then
            table.insert(reachable, tile)
        end
    end

    return reachable
end

-- In 2v2 both teammates act during their team's turn until each ends theirs
function MatchClass:IsSideTurn(side)
    if side.isOut or side.hasEndedTurn then return false end

    return self.Phase == "PlayerTurn" and self.ActiveTeam == side.Team
end

-- health starts the piece hurt (a companion carrying its health between battles)
-- owner is the side that summoned it; a 2v2 teammate is told the piece isn't theirs to command
-- className dresses a King in that class's outfit (Expedition boss Kings wear their region's class)
-- stats overrides the piece's {MaxHealth, DamageBonus} (Expedition enemies scaled for the Act)
function MatchClass:AddPiece(pieceType, team, column, row, health, owner, className, stats)
    local piece = PieceClass.new(self.NextPieceId, pieceType, team, column, row)

    if stats then
        piece.MaxHealth = stats.MaxHealth or piece.MaxHealth
        piece.DamageBonus = stats.DamageBonus or 0
        -- Boss Events Kings fight without a shotgun
        piece.hasNoGun = stats.NoGun
    end

    -- Summoned pieces carry the run's summon upgrades
    if owner and owner.SummonBonus then
        piece.MaxHealth += owner.SummonBonus.Health
        piece.DamageBonus += owner.SummonBonus.Damage
    end

    -- Siege: summons grow with the waves' scaling
    if owner and self.Rules and self.Rules.ScaleSummon then
        self.Rules:ScaleSummon(piece)
    end

    piece.Health = health or piece.MaxHealth
    piece.Owner = owner
    piece.ClassName = className

    -- Each Regent keeps to the half of the board he started on
    if pieceType == "Regent" then
        piece.HomeLeft = column <= BoardConfig.SIZE // 2
    end

    -- Skirmishers keep their Dodge even after they promote
    if pieceType == "SkirmisherPawn" then
        piece.HasDodge = true
    end

    -- The Disgraced One's Altar is built, not alive, like Siege's barriers
    if pieceType == "Altar" then
        piece.isStructure = true
    end
    self.NextPieceId += 1
    self.Pieces[piece.Id] = piece

    -- "None" tells the client this King holds no shotgun
    local shotgunName = piece.hasNoGun and "None" or nil

    for _, side in pairs(self.Sides) do
        local isTeammates = owner ~= nil and owner ~= side and owner.Team == side.Team
        self:SendTo(side, "PieceAdded", piece.Id, piece.Type, piece.Team, piece.Column, piece.Row, piece.Health, piece.MaxHealth, shotgunName, isTeammates, piece.ClassName, piece:GetDamage())
    end

    return piece
end

function MatchClass:CountPieces(pieceType, team)
    local count = 0

    for _, piece in pairs(self.Pieces) do
        if piece.Type == pieceType and piece.Team == team then
            count += 1
        end
    end

    return count
end

-- A Guard Pawn's shield stops hits coming from in front of it while it has health
function MatchClass:IsShieldBlocked(piece, fromRow)
    return PieceRules.IsShieldBlocked(piece.Type, piece.Team, piece.Row, fromRow, piece.GuardShield)
end

-- Vulnerable raises every hit, rounded to the nearest point
function MatchClass:GetTakenDamage(unit, amount)
    if amount <= 0 or not unit:IsVulnerable() then return amount end

    return math.round(amount * (1 + BossConfig.Hunter.Vulnerable.DAMAGE))
end

-- A King's ability hit with the Hunter's Souvenir's stacks on it (the dolls only scale shots)
function MatchClass:GetAbilityDamage(side, amount)
    return ScaleDamage(amount, side.AbilityScale)
end

-- The same for an ability that's an attack of his own (not a trap or an Altar going off), with Unyielding on it. The
-- ability spends it once every target is hit (SpendAllyBonus)
function MatchClass:GetAbilityAttackDamage(side, amount)
    return self:GetAbilityDamage(side, ShotgunRules.BoostDamage(amount, self:GetAllyScale(side.King)))
end

-- attacker is the side dealing the damage, if any; isKingHit marks damage that builds that side's ultimate charge:
-- its King's own weapons (shotgun, knife, bleed, revolver) and attacks by the pieces it summoned
-- fromRow is the row the hit comes from, for a Guard Pawn's shield (nil for hits it can't block)
-- isTick marks a bleed or burn taking its turn's damage, rather than a new hit
-- Returns true when the piece dies
function MatchClass:DamagePiece(piece, amount, attacker, isKingHit, fromRow, isTick)
    -- Deadman Walking's snipers and the Honored One's King can't be hurt
    if piece.isImmune then return false end

    if self.Rules and self.Rules.OnPieceHit then
        amount = self.Rules:OnPieceHit(piece, amount, isTick)
    end

    if piece.isClone then return self.Rules:BreakClone(piece, amount) end

    amount = self:GetTakenDamage(piece, amount)

    -- Resolve (Classic) on a duel King
    if piece.Type == "King" then
        amount = ClassConfig.ReduceDamage(piece.ClassName, amount)
    end

    -- A Guard Pawn's shield takes the whole hit, even the one that breaks it
    if fromRow and self:IsShieldBlocked(piece, fromRow) then
        piece.GuardShield = math.max(piece.GuardShield - amount, 0)
        self:SendAll("GuardShielded", piece.Id, piece.GuardShield)
        return false
    end

    amount = self:AbsorbShield(piece, amount)

    local dealt = piece:TakeDamage(amount)
    local isEnemy = attacker ~= nil and piece.Team ~= attacker.Team

    if isEnemy and not isTick then
        attacker.HitsLanded = (attacker.HitsLanded or 0) + 1
    end

    if isEnemy and isKingHit then
        -- High Noon (Gunslinger) caps the charge while the Winchester is loaded
        local chargeCap = self:CallAbility(attacker, "GetChargeCap", UltimateConfig.MAX_CHARGE) or UltimateConfig.MAX_CHARGE
        attacker.UltimateCharge = math.max(attacker.UltimateCharge, math.min(attacker.UltimateCharge + dealt * UltimateConfig.CHARGE_PER_DAMAGE, chargeCap))
    end

    if piece:IsAlive() then
        -- Boss Events: a boss reacting to its health (Monarch's Maiden's Plan)
        if self.Rules and self.Rules.OnPieceDamaged then
            self.Rules:OnPieceDamaged(self, piece)
        end

        return false
    end

    self.Pieces[piece.Id] = nil

    -- A raised piece stays down the second time
    if piece.Team == "Black" and not piece.isRaised then
        table.insert(self.Fallen, {
            Type = piece.Type,
            Column = piece.Column,
            Row = piece.Row,
            MaxHealth = piece.MaxHealth,
            DamageBonus = piece.DamageBonus,
            ClassName = piece.ClassName,
        })
    end

    if isEnemy then
        self:CallAbility(attacker, "OnEnemyKilled", piece)
        self:OnPlayerKill(attacker, piece, isKingHit)
    end

    if self.Rules and self.Rules.OnPieceKilled then
        self.Rules:OnPieceKilled(self, piece, isEnemy and attacker or nil)
    end

    for _, side in pairs(self.Sides) do
        self:CallAbility(side, "OnPieceKilled", piece)
    end

    BossAbilityService.OnPieceKilled(self.Boss, piece)
    self:DropSoul(piece)
    self:RecordKill(piece)

    return true
end

--SOULS--

-- Every Reaper in the match (players' and the boss King's), each as {Souls, Side} (Side is nil for the boss)
function MatchClass:GetReapers()
    local reapers = {}

    for _, side in pairs(self.Sides) do
        if side.ClassName == "Reaper" and side.Ability and side.Ability.Souls and not side.isOut then
            table.insert(reapers, {Souls = side.Ability.Souls, Side = side})
        end
    end

    local boss = self.Boss
    if boss and boss.ClassName == "Reaper" and boss.King:IsAlive() then
        table.insert(reapers, {Souls = boss.Souls})
    end

    -- Boss Events: the Reaper boss keeps his souls in his own Rules
    local rules = self.Rules
    if rules and rules.Souls and rules:IsKingAlive() then
        table.insert(reapers, {Souls = rules.Souls})
    end

    return reapers
end

-- One soul per death, whoever's Reaper is on the board. With one Reaper it's his (blue to him, red to the other team);
-- with two or more any of them can take it, first come first served, and everyone sees it purple
function MatchClass:DropSoul(piece)
    local reaperConfig = ClassConfig.Classes.Reaper
    -- Siege barriers are built, not alive
    if reaperConfig.NO_SOUL[piece.Type] or piece.isRaised or piece.isStructure then return end

    if #self:GetReapers() == 0 then return end

    local soul = {Id = self.NextSoulId, Type = piece.Type, Column = piece.Column, Row = piece.Row, Turn = self.Turn, isUndead = piece.isUndead}
    self.NextSoulId += 1
    -- The capture that drops it lands on it straight away; that step mustn't trample it
    self.FreshSoulId = soul.Id
    self:PlaceSoul(soul)
end

function MatchClass:PlaceSoul(soul)
    local reapers = self:GetReapers()

    for _, reaper in ipairs(reapers) do
        reaper.Souls[soul.Id] = soul
    end

    -- The Reaper boss's souls are always purple
    local isShared = #reapers > 1 or (self.Rules ~= nil and self.Rules.Souls ~= nil)
    local owner = not isShared and reapers[1].Side or nil

    for _, viewer in pairs(self.Sides) do
        local isReaper = viewer.ClassName == "Reaper" and not viewer.isOut

        if isShared then
            -- Only a Reaper can take a shared soul
            viewer:Send("SoulAdded", soul.Id, soul.Type, soul.Column, soul.Row, false, not isReaper, true)
        elseif viewer == owner then
            viewer:Send("SoulAdded", soul.Id, soul.Type, soul.Column, soul.Row)
        else
            -- The boss's soul, or another player's: red for the other team, plain for a teammate
            local isRival = not owner or owner.Team ~= viewer.Team
            viewer:Send("SoulAdded", soul.Id, soul.Type, soul.Column, soul.Row, isRival, not isRival)
        end
    end
end

-- A taken soul is gone for every Reaper
function MatchClass:TakeSouls(ids)
    for _, reaper in ipairs(self:GetReapers()) do
        for _, id in ipairs(ids) do
            reaper.Souls[id] = nil
        end
    end
end

-- A unit stepping on a soul that no Reaper on its own team can take scatters it, gone for every Reaper
function MatchClass:TrampleSouls(unit)
    local freshId = self.FreshSoulId
    self.FreshSoulId = nil

    local trampled = {}

    for _, reaper in ipairs(self:GetReapers()) do
        for id, soul in pairs(reaper.Souls) do
            if soul.Column == unit.Column and soul.Row == unit.Row and not table.find(trampled, id)
                and not (id == freshId and soul.Turn == self.Turn) then
                table.insert(trampled, id)
            end
        end
    end

    for i = #trampled, 1, -1 do
        local id = trampled[i]

        for _, reaper in ipairs(self:GetReapers()) do
            -- The boss Reaper fights for Black
            local reaperTeam = reaper.Side and reaper.Side.Team or "Black"

            if reaper.Souls[id] and reaperTeam == unit.Team then
                table.remove(trampled, i)
                break
            end
        end
    end

    if #trampled == 0 then return end

    self:TakeSouls(trampled)
    self:SendAll("SoulsRemoved", trampled)
end

-- Shields soak up damage before health: Wanderer's Path's first (WanderShield), then Morale and Rally shields (Shield),
-- then ones that last until broken (LastingShield: Magic Emblem, Guardian Token); returns the damage left over
local SHIELDS = {"WanderShield", "Shield", "LastingShield"}

local function GetTotalShield(unit)
    local total = 0

    for _, field in ipairs(SHIELDS) do
        total += unit[field] or 0
    end

    return total
end

function MatchClass:AbsorbShield(unit, amount)
    local isChanged = false

    for _, field in ipairs(SHIELDS) do
        if (unit[field] or 0) > 0 and amount > 0 then
            local absorbed = math.min(unit[field], amount)
            unit[field] -= absorbed
            amount -= absorbed
            isChanged = true
        end
    end

    if isChanged then
        self:SendShield(unit)
    end

    -- Wanderer's Path (Ronin) puts a shield up to meet the damage that got through
    if amount > 0 and unit.Type == "King" then
        for _, side in pairs(self.Sides) do
            if side.King == unit and self:CallAbility(side, "RaiseShield") then
                return self:AbsorbShield(unit, amount)
            end
        end
    end

    return amount
end

-- Each player sees their own King's shield through its own event, since it isn't one of their pieces
function MatchClass:SendShield(unit)
    for _, side in pairs(self.Sides) do
        local shield = GetTotalShield(unit)

        if unit == side.King then
            side:Send("KingShielded", shield)
        elseif unit.Id then
            self:SendTo(side, "PieceShielded", unit.Id, shield)
        end
    end
end

-- Every player on the other team unlocks the dead piece's Index entry
function MatchClass:RecordKill(piece)
    local entryId = IndexConfig.GetEntryId(piece.Type, piece.ClassName)
    if not entryId then return end

    for _, side in pairs(self.Sides) do
        if side.Team ~= piece.Team and side.Player then
            ProfileService.RecordKill(side.Player, entryId)
        end
    end
end

function MatchClass:CanAct(side, cost, action)
    if not self:IsSideTurn(side) then return false end
    if side.isSkipping then return false end
    if side.UsedActions[action] then return false end
    if self.isFreePlay and not SiegeConfig.IsFreePlayAction(action) then return false end
    if side.Energy < cost and not self.isFreePlay then return false end

    return true
end

function MatchClass:SpendEnergy(side, cost, action)
    -- Practice Sandbox (and Siege between waves): every action is free and can be used as often as the player likes
    if self.isSandbox or self.isFreePlay then return end

    side.Energy -= cost

    -- The Golden Stock lets the King shoot more than once a turn
    if action == "Fire" then
        side.ShotsFired += 1
        if side.ShotsFired < self:GetMaxShots(side) then return end
    end

    if not self:IsRepeatable(action, side) then
        side.UsedActions[action] = true
    end
end

-- Smoke belongs to the side being attacked; AI attacks (no attacker) are against White
-- Chance any attack (shot pellet, knife swing or piece attack) lands on the tile; lower inside the Bandit's smoke
function MatchClass:GetHitChance(column, row, attacker)
    local defenders = attacker and self:GetOpponents(attacker) or self:GetTeamSides("White")
    local chance = 1

    for _, defender in ipairs(defenders) do
        chance = math.min(chance, self:CallAbility(defender, "GetHitChance", column, row) or 1)
    end

    -- The campaign boss's smoke only covers Black, against the player's attacks
    if attacker and attacker.Team == "White" then
        chance = math.min(chance, BossAbilityService.GetHitChance(self.Boss, column, row))
    end

    return chance
end

function MatchClass:RollHit(column, row, attacker)
    return self.Random:NextNumber() < self:GetHitChance(column, row, attacker)
end

-- Whether an enemy piece knows where a white unit is; only the Hunter boss's bushes hide anyone
function MatchClass:CanSee(piece, unit)
    if not self.Rules or not self.Rules.CanSee then return true end

    return self.Rules:CanSee(piece, unit)
end

function MatchClass:IsSpotted(unit)
    if not self.Rules or not self.Rules.IsSpotted then return true end

    return self.Rules:IsSpotted(unit)
end

-- {Column, Row} the enemies think a white unit is on
function MatchClass:GetKnownTile(unit)
    if not self.Rules or not self.Rules.GetKnownTile then return unit end

    return self.Rules:GetKnownTile(unit)
end

-- A unit that attacks gives itself away in the Hunter boss's bushes
function MatchClass:OnUnitAttacked(unit)
    if self.Rules and self.Rules.OnUnitAttacked then
        self.Rules:OnUnitAttacked(unit)
    end
end

-- Runs a Special or Ultimate; one that hits or stuns an enemy counts as the King attacking
function MatchClass:CastAbility(side, method, payload)
    local hitsBefore = side.HitsLanded or 0
    if not self:CallAbility(side, method, payload) then return false end

    if (side.HitsLanded or 0) > hitsBefore then
        self:OnUnitAttacked(side.King)
    end

    return true
end

-- Crippled, Intimidated (Disgraced One, a unit too close to an enemy King with it), or a boss held back from hunting by
-- Siege's walls (isHeld): it can attack but not move
function MatchClass:IsMoveBlocked(unit)
    if unit:IsCrippled() or unit.isHeld then return true end

    for _, side in pairs(self.Sides) do
        if side.Team ~= unit.Team and self:CallAbility(side, "BlocksMove", unit) then return true end
    end

    return false
end

-- Called whenever a piece or king ends up on a new tile; the other team's traps can catch it
function MatchClass:OnUnitMoved(piece)
    self:TrampleSouls(piece)

    for _, side in pairs(self.Sides) do
        if side.Team ~= piece.Team then
            self:CallAbility(side, "OnEnemyMoved", piece)
        end
    end

    BossAbilityService.OnUnitMoved(self.Boss, piece)

    if self.Rules and self.Rules.OnUnitMoved then
        self.Rules:OnUnitMoved(piece)
    end

    self:SpringScoutTrap(piece)
end

-- The other team's traps on the way stop a commanded piece
function MatchClass:InterceptPath(side, piece, column, row)
    for _, opponent in ipairs(self:GetOpponents(side)) do
        if self:CallAbility(opponent, "InterceptPath", piece, column, row) then return true end
    end

    if self.Rules and self.Rules.InterceptPath and self.Rules:InterceptPath(piece, column, row) then return true end

    return BossAbilityService.InterceptPath(self.Boss, piece, column, row)
end

-- kind is the look of the stun ("Stars" or "Bolas"); bolas fly from the attacker's King on their and their teammates'
-- screens, and everyone else sees them wrapped round the piece
function MatchClass:StunPiece(piece, turns, kind, attacker)
    piece:Stun(turns)
    piece.isStunShown = true
    -- A stun landed on its own side's turn (walking into a trap) starts counting from the next one
    piece.StunnedOnTurn = self.Turn

    if attacker then
        attacker.HitsLanded = (attacker.HitsLanded or 0) + 1
    end

    for _, side in pairs(self.Sides) do
        -- A player sees their own stunned King through its own event, since it isn't one of their pieces
        if piece == side.King then
            side:Send("KingStunned", true, kind or "Stars")
            continue
        end

        local look = kind or "Stars"

        if look == "Bolas" and attacker and side.Team == attacker.Team then
            self:SendTo(side, "PieceStunned", piece.Id, true, look, attacker.King.Column, attacker.King.Row)
        else
            self:SendTo(side, "PieceStunned", piece.Id, true, look)
        end
    end
end

-- Stun stars come off once the stun has run out
function MatchClass:ClearEndedStuns()
    -- The campaign king isn't one of the pieces
    local king = self.King

    if not king.Id and king.isStunShown and not king:IsStunned() then
        king.isStunShown = false
        self.Sides.White:Send("KingStunned", false)
    end

    for _, piece in pairs(self.Pieces) do
        if piece.isStunShown and not piece:IsStunned() then
            piece.isStunShown = false

            for _, side in pairs(self.Sides) do
                if piece == side.King then
                    side:Send("KingStunned", false)
                else
                    self:SendTo(side, "PieceStunned", piece.Id, false)
                end
            end
        end
    end
end

--ARTIFACTS--

-- Artifacts belong to a side: each co-op player has his own. Outside co-op it's the White side
-- names is the run's Artifact list; state carries what the run remembers between fights
function MatchClass:SetArtifacts(names, state, side)
    side = side or self.Sides.White

    for _, name in ipairs(names) do
        side.Artifacts[name] = true
    end
    -- The run's order, for the HUD
    side.ArtifactList = table.clone(names)

    side.ArtifactLog.GuardianReady = state.GuardianReady
    side.ArtifactLog.GluttonKills = state.GluttonKills
end

function MatchClass:HasArtifact(name, side)
    side = side or self.Sides.White

    return side ~= nil and side.Artifacts[name] == true
end

-- Shows the Artifact's name over the board when it does something
-- Only the Artifact's owner sees it go off; teammates and rivals don't need the callout
function MatchClass:ShowArtifact(name, side)
    side:Send("ArtifactTriggered", ArtifactPool[name].DisplayName)
end

-- Artifacts that change the King and his shotgun, once the run's health and upgrades are on him
function MatchClass:ApplyKingArtifacts(side)
    side = side or self.Sides.White
    local king = side.King

    -- Always one more shot: the Double Barrel fires two shells at once, so it gets two
    if self:HasArtifact("Bandolier", side) then
        local shells = ShotgunRules.GetAmmoCost(king.Shotgun)
        king:SetAmmoBonus(king.AmmoBonus + ArtifactPool.Bandolier.AMMO * shells)
    end

    if self:HasArtifact("HandcraftedScope", side) then
        local scope = ArtifactPool.HandcraftedScope
        king:SetTuning({Range = scope.RANGE, Width = scope.WIDTH})
    end

    if self:HasArtifact("ShackledDoll", side) then
        king.DamageBonus += ArtifactPool.ShackledDoll.DAMAGE
    end

    -- Shots and summons are the player's damage sources; both show the extra point in their previews
    if self:HasArtifact("DoubleEdgedDoll", side) then
        local dealt = ArtifactPool.DoubleEdgedDoll.DEALT
        king.DamageBonus += dealt

        if side.SummonBonus then
            side.SummonBonus.Damage += dealt
        end
    end

    if self:HasArtifact("PuppeteerDoll", side) then
        side.SummonBonus = side.SummonBonus or {Health = 0, Damage = 0}
        side.SummonBonus.Damage -= ArtifactPool.PuppeteerDoll.DAMAGE
    end

    if self:HasArtifact("FlameDoll", side) then
        side.Heat = 0
    end

    if self:HasArtifact("MagicEmblem", side) then
        king.LastingShield = ArtifactPool.MagicEmblem.SHIELD
    end

    if self:HasArtifact("GluttonousDoll", side) then
        king.HealingScale = ArtifactPool.GluttonousDoll.HEALING
    end
end

-- The first turn's Artifacts, once its energy is in
function MatchClass:ApplyStartArtifacts()
    for _, side in ipairs(self:GetTeamSides("White")) do
        if self:HasArtifact("EnchantedBead", side) then
            side:AddEnergy(ArtifactPool.EnchantedBead.ENERGY)
        end

        if self:HasArtifact("WornCleats", side) then
            side.FreeMoves = 1
        end

        if (side.King.LastingShield or 0) > 0 then
            self:SendShield(side.King)
        end
    end
end

-- Every later turn: energy owed by the Guardian Totem, and the Pocket Watch every few turns
function MatchClass:ApplyTurnArtifacts(side)
    side.TurnsTaken += 1

    if self:HasArtifact("WornCleats", side) then
        side.FreeMoves = 1
    end

    if side.BonusEnergy > 0 then
        side:AddEnergy(side.BonusEnergy)
        side.BonusEnergy = 0
    end

    local watch = ArtifactPool.PristinePocketWatch
    if self:HasArtifact("PristinePocketWatch", side) and side.TurnsTaken % watch.EVERY == 0 then
        side:AddEnergy(watch.ENERGY)
        self:ShowArtifact("PristinePocketWatch", side)
    end

    -- The Stealth Cloth wears off once the King's next turn starts
    local king = side.King
    if king.HiddenTurn and not self:IsKingCloaked(king) then
        king.HiddenTurn = nil
        self:SendHidden(side, self:IsKingSheltered(king))
    end
end

function MatchClass:IsRepeatable(action, side)
    local artifact = REPEAT_ARTIFACTS[action]

    return artifact ~= nil and self:HasArtifact(artifact, side)
end

-- Worn Cleats make each turn's first move free; the Shackled Doll makes every other one dearer
function MatchClass:GetMoveCost(side)
    if (side.FreeMoves or 0) > 0 then return 0 end
    if self:HasArtifact("ShackledDoll", side) then return ArtifactPool.ShackledDoll.MOVE_COST end
    if self:HasArtifact("SluggishDoll", side) then return ArtifactPool.SluggishDoll.MOVE_COST end

    return ActionCost.Move
end

-- The Liege Doll halves every summon's cost, rounded up
function MatchClass:GetSummonCost(side, pieceType)
    local cost = self:CallAbility(side, "GetSummonCost", pieceType) or PieceConfig.Cost[pieceType]

    return self:HasArtifact("LiegeDoll", side) and math.ceil(cost * ArtifactPool.LiegeDoll.COST_SHARE) or cost
end

-- Every summon's cost for the client's cards, or nil while nothing changes them all
function MatchClass:GetSummonCosts(side)
    if not self:HasArtifact("LiegeDoll", side) then return nil end

    local costs = {}

    for _, pieceType in ipairs(PieceConfig.SUMMONABLE) do
        costs[pieceType] = self:GetSummonCost(side, pieceType)
    end

    return costs
end

function MatchClass:GetMaxShots(side)
    return self:HasArtifact("GoldenStock", side) and ArtifactPool.GoldenStock.SHOTS or 1
end

-- The Silver Stock makes the turn's first shot free (only the first, with the Golden Stock too)
function MatchClass:GetFireCost(side)
    if side.ShotsFired == 0 and self:HasArtifact("SilverStock", side) then return 0 end

    return ActionCost.Fire
end

function MatchClass:GetMaxMoves(side)
    return self:HasArtifact("WingedBoots", side) and ArtifactPool.WingedBoots.MOVES or 1
end

-- The move is used up once the King has taken all his steps for the turn
function MatchClass:SpendMove(side, cost)
    if self.isSandbox or self.isFreePlay then return end

    side.Energy -= cost
    side.MovesMade += 1

    if cost == 0 and side.FreeMoves > 0 then
        side.FreeMoves -= 1
    end

    if side.MovesMade >= self:GetMaxMoves(side) then
        side.HasMoved = true
        side.UsedActions.Move = true
    end
end

-- The Puppeteer Doll's flat 1 energy beats the Trumpet: no board is long enough to cost more
local PUPPETEER_TILES = 1000

function MatchClass:GetCommandTilesPerEnergy(side)
    if self:HasArtifact("PuppeteerDoll", side) then return PUPPETEER_TILES end
    if self:HasArtifact("BellowingTrumpet", side) then return ArtifactPool.BellowingTrumpet.TILES_PER_ENERGY end

    return CombatConfig.COMMAND_TILES_PER_ENERGY
end

-- The Guardian Token and Totem step in when a hit would kill the King; returns the damage he still takes
function MatchClass:SaveKing(side, amount)
    local king = side.King
    local log = side.ArtifactLog
    if amount < king.Health then return amount end

    if self:HasArtifact("GuardianToken", side) and log.GuardianReady then
        log.GuardianReady = false
        log.GuardianUsed = true
        king.LastingShield = (king.LastingShield or 0) + (self.Rules and self.Rules.GuardianShield or ArtifactPool.GuardianToken.SHIELD)
        self:ShowArtifact("GuardianToken", side)

        amount = self:AbsorbShield(king, amount)
        if amount < king.Health then return amount end
    end

    if self:HasArtifact("GuardianTotem", side) and not log.TotemUsed then
        local totem = ArtifactPool.GuardianTotem

        log.TotemUsed = true
        king.Health = math.max(math.ceil(king.MaxHealth * totem.HEALTH_SHARE), 1)
        side.BonusEnergy += totem.ENERGY
        self:ShowArtifact("GuardianTotem", side)

        if self.Rules and self.Rules.OnTotemShattered then
            self.Rules:OnTotemShattered(self, side)
        end

        return 0
    end

    return amount
end

-- Minsky's Straw Doll: a hit is split between the side's allies, at least MIN_SHARE each. The one hit always takes a
-- share; players' Kings (his own, then co-op teammates') share before his summons, each group in random order.
-- The Fallen Knight fights on his own, so he's left out
function MatchClass:ShareDamage(side, target, amount)
    local kings, summons = {}, {}

    for _, ally in ipairs(self:GetTeamSides("White")) do
        if ally ~= side and ally.King ~= target and ally.King:IsAlive() and not ally.isOut then
            table.insert(kings, ally.King)
        end
    end

    self.Random:Shuffle(kings)

    if target ~= side.King and side.King:IsAlive() then
        table.insert(kings, 1, side.King)
    end

    for _, piece in pairs(self.Pieces) do
        if piece.Team == "White" and piece.Owner == side and piece ~= target and not piece.isStructure then
            table.insert(summons, piece)
        end
    end

    self.Random:Shuffle(summons)

    local others = kings
    table.move(summons, 1, #summons, #others + 1, others)

    local count = math.clamp(math.floor(amount / ArtifactPool.StrawDoll.MIN_SHARE), 1, #others + 1)
    local sharers = {target}
    table.move(others, 1, count - 1, 2, sharers)

    for i, unit in ipairs(sharers) do
        local share = math.floor(amount / count) + (i <= amount % count and 1 or 0)
        self:HurtWhite(unit, share)

        if unit ~= target then
            self:ShowDamage(unit)
        end
    end
end

-- A Black piece killed by the player: the Stealth Cloth hides the King after his own kills, and the Soul Lantern and
-- the Gluttonous Doll count every kill except pieces a Necromancer raised
function MatchClass:OnPlayerKill(attacker, piece, isKingHit)
    if attacker.Team ~= "White" then return end

    if isKingHit and self:HasArtifact("StealthCloth", attacker) then
        attacker.King.HiddenTurn = self.Turn
        self:SendHidden(attacker, true)
    end

    if piece.isRaised then return end

    local log = attacker.ArtifactLog

    if self:HasArtifact("SoulLantern", attacker) then
        local lantern = ArtifactPool.SoulLantern
        log.LanternKills += 1

        if log.LanternKills >= lantern.KILLS then
            log.LanternKills -= lantern.KILLS
            attacker:AddEnergy(lantern.ENERGY)
            self:ShowArtifact("SoulLantern", attacker)
        end
    end

    if not self:HasArtifact("GluttonousDoll", attacker) then return end

    local doll = ArtifactPool.GluttonousDoll
    log.GluttonKills += 1

    if log.GluttonKills < doll.KILLS then return end

    log.GluttonKills -= doll.KILLS
    attacker.King.MaxHealth += doll.HEALTH
    attacker.King.Health += doll.HEALTH
end

-- Everyone sees a hidden King fade: his own player through his own event, the rest through his piece
function MatchClass:SendHidden(side, isHidden)
    side:Send("KingHidden", isHidden)

    if side.King.Id then
        self:SendOthers(side, "PieceHidden", side.King.Id, isHidden)
    end
end

-- Siege: down in the supply room
function MatchClass:IsKingSheltered(king)
    if not self.Rules or not self.Rules.IsSheltered then return false end

    local side = self:GetKingSide(king)

    return side ~= nil and self.Rules:IsSheltered(side)
end

-- Whether the enemies can't go for him: sheltered, or under the Stealth Cloth. king defaults to the White side's
function MatchClass:IsKingHidden(king)
    king = king or self.King

    return self:IsKingSheltered(king) or self:IsKingCloaked(king)
end

function MatchClass:IsKingCloaked(king)
    return king.HiddenTurn ~= nil and king.HiddenTurn == self.Turn
end

-- Badge of Honor: the player's Pawn reaching the last row waits for them to pick what it becomes
function MatchClass:CheckPromotion(side, piece)
    if piece.Type ~= "Pawn" or piece.Team ~= "White" then return end
    if not self:HasArtifact("BadgeOfHonor", side) then return end
    if piece.Row ~= BoardConfig.SIZE or not self.Pieces[piece.Id] then return end

    piece.isPromoting = true
    side:Send("PromotionOffered", piece.Id, ArtifactPool.BadgeOfHonor.PROMOTIONS)
end

function MatchClass:Promote(side, pieceId, pieceType)
    if not self:IsSideTurn(side) then return end

    local piece = self.Pieces[pieceId]
    if not piece or not piece.isPromoting or piece.Owner ~= side then return end
    if not table.find(ArtifactPool.BadgeOfHonor.PROMOTIONS, pieceType) then return end

    piece.isPromoting = nil
    piece.Type = pieceType
    piece.MaxHealth = PieceConfig.Health[pieceType] + (side.SummonBonus and side.SummonBonus.Health or 0)
    piece.Health = piece.MaxHealth

    self:SendAll("PiecePromoted", piece.Id, pieceType, piece.Health, piece.MaxHealth, piece:GetDamage())
    self:FinishEvent()
end

--RESULTS--

-- Armies with a King are beaten by killing it, armies without one by clearing the board
-- A Regional Encounter decides for itself (reaching the far end, delivering the payload)
function MatchClass:CheckVictory()
    if self.isDuel then return self:CheckDuelOver() end
    if not self.OnEnd then return false end

    if self.Rules and self.Rules.CheckResult then
        local result = self.Rules:CheckResult(self)
        if not result then return false end

        self:End(result)
        return true
    end

    local isWon = false

    if self.HasEnemyKing then
        isWon = self:CountPieces("King", "Black") == 0
    else
        isWon = self:CountTeam("Black") == 0
    end

    if not isWon then return false end

    self:End("Victory")

    return true
end

function MatchClass:CountTeam(team)
    local count = 0

    for _, piece in pairs(self.Pieces) do
        if piece.Team == team then
            count += 1
        end
    end

    return count
end

function MatchClass:End(result)
    self.isActive = false
    self.Phase = "Over"
    self:SendTurnState()

    if self.OnEnd then
        self.OnEnd(result)
    end
end

-- Co-op: a fallen King is out for the rest of the fight (Siege: down until revived), and the fight is lost once
-- every King has fallen
function MatchClass:CheckDefeat()
    if self.isCoop then
        for _, side in ipairs(self:GetTeamSides("White")) do
            if not side.isOut and not side.King:IsAlive() then
                if self.Rules and self.Rules.DownKing then
                    self.Rules:DownKing(self, side)
                else
                    self:KnockOut(side)
                end
            end
        end

        if self:HasStandingKing() then return false end
    elseif self.King:IsAlive() then
        return false
    elseif self.Rules and self.Rules.Respawn and self.Rules:Respawn(self, self:GetSide(self.Player)) then
        -- Siege: a solo King gets back up while he has respawns left
        return false
    end

    self:End("Defeat")

    return true
end

-- Co-op: the enemies move once every King still standing has ended his turn (or is losing it to a stun)
function MatchClass:CheckCoopTurnDone()
    if not self.isCoop or not self.isActive or self.Phase ~= "PlayerTurn" then return false end

    for _, side in ipairs(self:GetTeamSides("White")) do
        if self:IsSideTurn(side) or side.isSkipping then return false end
    end

    self:StartEnemyTurn()

    return true
end

-- A dead king puts its player out; a team with every player out loses (in 1v1 that's its only king)
function MatchClass:CheckDuelOver(reason)
    for _, side in pairs(self.Sides) do
        if not side.King:IsAlive() then
            self:KnockOut(side)
        end
    end

    for _, team in ipairs({"White", "Black"}) do
        local isBeaten = true

        for _, side in ipairs(self:GetTeamSides(team)) do
            if not side.isOut then
                isBeaten = false
            end
        end

        if isBeaten then
            local winner = self:GetTeamSides(team == "White" and "Black" or "White")[1]
            self:EndDuel(winner, reason or "KingKilled")
            return true
        end
    end

    return false
end

-- reason is "KingKilled", "Timeout", "Forfeit", or in 2v2 "Surrender" or "DisconnectSurrender"
-- winner is any side on the winning team
function MatchClass:EndDuel(winner, reason)
    if not self.isActive then return end

    self.isActive = false
    self.Phase = "Over"
    self:SendTurnState()

    if self.OnEnd then
        self.OnEnd(winner, reason)
    end
end

-- Actions are limited by energy and once per turn each, so the turn ends through End Turn
function MatchClass:FinishEvent()
    if self:CheckVictory() then return end
    -- A boss Hunter's trap can finish the player's king on their own turn
    if not self.isDuel and self:CheckDefeat() then return end
    if self:CheckTeamTurnDone() then return end
    if self:CheckCoopTurnDone() then return end

    -- A King that walks into a trap loses the rest of this turn (and the next one, see EndTeamTurn)
    for _, side in ipairs(self:GetTeamSides(self.ActiveTeam)) do
        self:CheckStunSkip(side)
    end

    self:SendTurnState()
end

-- A stunned King loses its turn: it shows as stunned for a moment, then play passes on
-- A duel King's clock stops while the turn is skipped; a campaign King's turn goes straight to the enemies
function MatchClass:CheckStunSkip(side)
    if side.isSkipping then return true end
    if not self:IsSideTurn(side) then return false end
    if not side.King:IsStunned() then return false end

    if self.isDuel then
        side.Clock = self:GetClock(side)
    end

    side.isSkipping = true
    self:SendTurnState()

    local turn = self.Turn

    task.delay(MatchConfig.STUN_SKIP_TIME, function()
        if not self.isActive then return end
        if self.Turn ~= turn then return end

        self:UseBoard()

        if self.isDuel then
            self:EndDuelTurn(side)
        elseif self.isCoop then
            side.isSkipping = false
            side.hasEndedTurn = true

            if not self:CheckCoopTurnDone() then
                self:SendTurnState()
            end
        else
            side.isSkipping = false
            self:StartEnemyTurn()
        end
    end)

    return true
end

--MOVEMENT EVENT--

-- Assimilate (Reaper) gives a bonus move with another piece's movement; it doesn't use up the turn's move
function MatchClass:Move(side, column, row)
    if not self:IsSideTurn(side) then return end
    if side.King:IsStunned() then return end
    if self:IsMoveBlocked(side.King) then return end
    if self:IsOccupied(column, row) then return end

    local king = side.King
    local moveType = self:CallAbility(side, "GetMoveType")
    if side.HasMoved and not moveType then return end

    local cost = self:GetMoveCost(side)
    if not moveType and not self:CanAct(side, cost, "Move") then return end
    -- Lit dynamite: the King can't walk into a blast area, only out of one
    if self:IsBlastTile(column, row) and not self:IsBlastTile(king.Column, king.Row) then return end

    -- Siege: the King walks through Light Barriers
    local isPassing = not moveType and self.Rules and self.Rules.CanPassThrough and self.Rules:CanPassThrough(self, king, column, row)

    if moveType then
        -- Assimilate's slides and steps carry the King through Siege's Light Barriers, though he can't stop on one
        local function IsBlocked(blockColumn, blockRow)
            local blocker = self:GetPieceAt(blockColumn, blockRow)
            if blocker and SiegeConfig.IsPassable(blocker.Type) then return false end

            return self:IsOccupied(blockColumn, blockRow)
        end

        if not PieceRules.IsValidMove(moveType, side.Team, king.Column, king.Row, column, row, IsBlocked) then return end
        if self.Rules and self.Rules.CanKingEnter and not self.Rules:CanKingEnter(self, column, row, side) then return end

        king:SetTile(column, row)
    else
        if self.Rules and self.Rules.CanKingEnter and not self.Rules:CanKingEnter(self, column, row, side) then return end

        if isPassing then
            king:SetTile(column, row)
        elseif not king:MoveTo(column, row) then
            return
        end
    end

    if not moveType then
        self:SpendMove(side, cost)
    end

    self:CallAbility(side, "OnKingMoved")
    self:SendKingMoved(side, "KingMoved")
    self:OnUnitMoved(king)

    if self.Rules and self.Rules.OnKingMoved then
        self.Rules:OnKingMoved(self, side)
    end

    self:FinishEvent()
end

--ACTION EVENTS--

function MatchClass:Fire(side, targetX, targetY, mode)
    local fireCost = self:GetFireCost(side)
    if not self:CanAct(side, fireCost, "Fire") then return end

    local king = side.King
    if not king:CanFire(mode) then return end

    -- The Honored One casts Singularity from his hand instead of firing a shotgun
    if king.Shotgun.IsSingularity then
        if not self:CallAbility(side, "Singularity", targetX, targetY) then return end

        king:SpendAmmo(mode)
        self:SpendEnergy(side, fireCost, "Fire")
        self:SpendAllyBonus(king)
        self:OnUnitAttacked(king)
        self:FinishEvent()
        return
    end

    local function IsEnemyTile(column, row)
        local piece = self:GetPieceAt(column, row)
        return piece ~= nil and piece.Team ~= side.Team
    end

    -- Siege: the players' Ballista stops their own shots too
    local function IsBlocking(column, row)
        return IsEnemyTile(column, row) or (self.Rules ~= nil and self.Rules.BlocksShot ~= nil and self.Rules:BlocksShot(self, column, row))
    end

    local pellets, hitTiles, shotType = king:GetShot(targetX, targetY, mode, IsBlocking)
    if not pellets then return end

    local isMelee = ShotgunRules.IsMelee(shotType)
    if not isMelee and self:IsOverheated(side) then return end

    local targets = {}

    -- Knife swings and shotgun blasts into smoke roll to hit for each target
    local function IsHit(column, row)
        return self:RollHit(column, row, side)
    end

    for _, tile in pairs(hitTiles) do
        if IsEnemyTile(tile.Column, tile.Row) and IsHit(tile.Column, tile.Row) then
            local piece = self:GetPieceAt(tile.Column, tile.Row)

            -- A Skirmisher may sidestep a shot (not a blade); a Guard Pawn's shield is hit in DamagePiece
            local isDodged = not isMelee and not self:IsShieldBlocked(piece, king.Row) and self:TryDodge(piece)

            -- The Altar covers several tiles of a blast but is only hit once
            if not isDodged and not table.find(targets, piece) then
                table.insert(targets, piece)
            end
        end
    end

    if isMelee and #targets == 0 then return end

    local weapon = king.Shotgun
    -- Siege: special slugs loaded for this shot ({type = count}), nil for plain shells
    local slugs = nil
    local shotShells = ShotgunRules.GetAmmoCost(weapon, mode)
    if not isMelee and self.Rules and self.Rules.SpendSlugs then
        slugs = self.Rules:SpendSlugs(side, shotShells)
    end
    local damaged = {}
    -- What the other player sees: hits keyed by the tile each target stood on
    local enemyDamaged = {}
    -- Farthest first, so a knocked back enemy never blocks one behind it that is also being pushed
    table.sort(targets, function(a, b)
        return BoardRules.GetDistance(king.Column, king.Row, a.Column, a.Row) > BoardRules.GetDistance(king.Column, king.Row, b.Column, b.Row)
    end)

    -- Bonuses are worked out before anyone is hit, so a kill can't change whether a neighbor counts as isolated
    -- Every bonus adds to each blast, so a Double Barrel gets it twice
    local bonuses = {}
    local blasts = shotType == "Knife" and 1 or weapon.Blasts
    local originX, originY = ShotgunRules.GetKingOrigin(king.Column, king.Row)

    for _, piece in ipairs(targets) do
        bonuses[piece] = side.NextShotBonus + (self:CallAbility(side, "GetHitBonus", piece) or 0)

        bonuses[piece] += king.DamageBonus
        bonuses[piece] *= blasts

        -- Piercing blasts (Deadly Rounds) lose damage for every enemy they pass through on the way
        if weapon.Pierces and shotType ~= "Knife" then
            bonuses[piece] -= ShotgunRules.CountBlockers(originX, originY, piece.Column, piece.Row, IsEnemyTile) * weapon.PierceDamageLoss
        end
    end

    side.NextShotBonus = 0

    -- A kill that adds a Hunter's Souvenir stack only counts from the next shot
    local shotScale = side.ShotScale
    local allyScale = self:GetAllyScale(king)

    for _, piece in ipairs(targets) do
        local column, row = piece.Column, piece.Row
        local distance = BoardRules.GetDistance(king.Column, king.Row, column, row)
        local hitDamage = math.max(ShotgunRules.GetHitDamage(weapon, shotType, distance) + bonuses[piece], 0)

        -- Heavy Slugs add a share of the hit
        if slugs then
            hitDamage += self.Rules:GetSlugDamage(slugs, hitDamage, shotShells)
        end

        -- Unyielding (Monarch) boosts the King's own hits too
        hitDamage = ShotgunRules.BoostDamage(hitDamage, allyScale)
        -- Wanderer's Path (Ronin)
        hitDamage = self:CallAbility(side, "ScaleHit", hitDamage) or hitDamage
        hitDamage = ScaleDamage(hitDamage, shotScale)

        -- A hit on a Guard Pawn's shield leaves no bleed, burn, slug effect or knockback
        local isGuarded = self:IsShieldBlocked(piece, king.Row)
        self:DamagePiece(piece, hitDamage, side, true, king.Row)

        if isGuarded then
            table.insert(damaged, {Id = piece.Id, Health = piece.Health})
            table.insert(enemyDamaged, {Piece = piece, Column = column, Row = row, Health = piece.Health, Damage = 0})
            continue
        end

        if shotType == "Knife" and piece:IsAlive() then
            piece:ApplyBleed(weapon.Knife.BleedTurns, self:CallAbility(side, "GetBleedShare"))
        end

        if not isMelee and piece:IsAlive() and self:HasArtifact("FlameDoll", side) then
            piece:ApplyBurn(ArtifactPool.FlameDoll.BURN_DAMAGE, ArtifactPool.FlameDoll.BURN_TURNS)
        end

        if slugs and piece:IsAlive() then
            self.Rules:OnSlugHit(piece, slugs)
        end

        local result = {Id = piece.Id, Health = piece.Health}

        if weapon.Knockback and piece:IsAlive() then
            result.KnockColumn, result.KnockRow = self:KnockBack(piece, weapon.Knockback, king)
        end

        table.insert(damaged, result)
        table.insert(enemyDamaged, {Piece = piece, Column = column, Row = row, Health = piece.Health, Damage = hitDamage})
    end

    king:SpendAmmo(mode)
    self:AddHeat(side, shotType)
    self:SpendEnergy(side, fireCost, "Fire")
    self:SpendAllyBonus(king)
    self:OnUnitAttacked(king)

    side:Send("ShotFired", pellets, hitTiles, damaged, shotType)

    -- Everyone else sees the shot; each player's own king is hit with no Id
    for _, other in pairs(self.Sides) do
        if other == side then continue end

        local seen = {}

        for _, hit in ipairs(enemyDamaged) do
            table.insert(seen, {Id = hit.Piece ~= other.King and hit.Piece.Id or nil, Column = hit.Column, Row = hit.Row, Health = hit.Health})
        end

        self:SendTo(other, "EnemyShotFired", king.Id, pellets, hitTiles, seen, shotType, blasts)
    end

    -- Knocked back enemies can land in traps
    for _, result in ipairs(damaged) do
        local piece = self.Pieces[result.Id]

        if piece and result.KnockColumn then
            self:SendOthers(side, "PieceMoved", piece.Id, piece.Column, piece.Row)
            self:OnUnitMoved(piece)
        end
    end

    if slugs then
        self.Rules:OnSlugsFired(self, side, slugs, enemyDamaged)
    end

    self:FinishEvent()
end

-- Pushes the piece away from the shooting king
function MatchClass:KnockBack(piece, tiles, fromKing)
    if piece.Type == "King" or piece.isStructure then return nil end

    local stepColumn = math.sign(piece.Column - fromKing.Column)
    local stepRow = math.sign(piece.Row - fromKing.Row)
    local column, row = piece.Column, piece.Row

    for _ = 1, tiles do
        local nextColumn = column + stepColumn
        local nextRow = row + stepRow

        if not BoardRules.IsOnBoard(nextColumn, nextRow) then break end
        if self:IsOccupied(nextColumn, nextRow) then break end

        column, row = nextColumn, nextRow
    end

    if column == piece.Column and row == piece.Row then return nil end

    piece.Column = column
    piece.Row = row

    return column, row
end

-- Minsky's Flame Doll: every blast heats the gun, and it won't fire at MAX_HEAT
function MatchClass:IsOverheated(side)
    return self:HasArtifact("FlameDoll", side) and (side.Heat or 0) >= ArtifactPool.FlameDoll.MAX_HEAT
end

function MatchClass:AddHeat(side, shotType)
    if ShotgunRules.IsMelee(shotType) or not self:HasArtifact("FlameDoll", side) then return end

    side.Heat = math.min((side.Heat or 0) + 1, ArtifactPool.FlameDoll.MAX_HEAT)
end

-- A hot gun spends the Reload cooling down instead of loading
-- mode "Revolver" reloads the Gunslinger's revolver (Reload with Quickdraw out) instead of the gun in hand
function MatchClass:Reload(side, mode)
    if not self:CanAct(side, ActionCost.Reload, "Reload") then return end

    local sidearmReloaded = self:CallAbility(side, "ReloadSidearm", mode)
    if sidearmReloaded ~= nil then
        if not sidearmReloaded then return end

        self:SpendEnergy(side, ActionCost.Reload, "Reload")
        side:Send("Reloaded")
        self:FinishEvent()
        return
    end

    if (side.Heat or 0) > 0 then
        side.Heat = 0
        self:SpendEnergy(side, ActionCost.Reload, "Reload")
        side:Send("Cooled")
        self:FinishEvent()
        return
    end

    local shells = side.King:GetMaxAmmo() - side.King.Ammo

    -- Siege: the gun only loads what the King's bag still holds
    if self.Rules and self.Rules.TakeShells and shells > 0 then
        shells = self.Rules:TakeShells(side, shells)
        if shells <= 0 then return end

        side.King.Ammo += shells
    elseif not side.King:Reload() then
        return
    end

    self:SpendEnergy(side, ActionCost.Reload, "Reload")
    side:Send("Reloaded")
    self:SendOthers(side, "KingReloaded", side.King.Id, shells)
    self:FinishEvent()
end

--CLASS ABILITIES--

-- payload is a table whose fields depend on the class; the class component validates it
function MatchClass:Special(side, payload)
    -- The Ronin's landed thrusts pick his mode, not the player
    local mode = self:CallAbility(side, "GetSpecialMode") or payload.Mode
    local cost = ClassConfig.GetSpecialCost(side.ClassName, mode)
    if not self:CanAct(side, cost, "Special") then return end
    if not self:CastAbility(side, "Special", payload) then return end

    self:SpendEnergy(side, cost, "Special")
    self:FinishEvent()
end

-- Free once fully charged, once per turn, and spends the whole charge
function MatchClass:Ultimate(side, payload)
    -- High Noon (Gunslinger): bullets left in the Winchester fire with no charge, once per turn
    if self:CallAbility(side, "HasUltimateLoaded") then
        if not self:CanAct(side, ActionCost.Ultimate, "Ultimate") then return end
        if not self:CastAbility(side, "Ultimate", payload) then return end

        self:SpendEnergy(side, ActionCost.Ultimate, "Ultimate")
        self:FinishEvent()
        return
    end

    if not self:CanAct(side, ActionCost.Ultimate, "Ultimate") then return end
    if side.UltimateCharge < UltimateConfig.MAX_CHARGE then return end
    if not self:CastAbility(side, "Ultimate", payload) then return end

    -- Sandbox keeps the ultimate charged
    if not self.isSandbox then
        side.UltimateCharge = 0
    end
    self:SpendEnergy(side, ActionCost.Ultimate, "Ultimate")
    self:FinishEvent()
end

function MatchClass:Summon(side, pieceType, column, row)
    if not table.find(PieceConfig.SUMMONABLE, pieceType) then return end
    if self.Rules and self.Rules.Summonable and not table.find(self.Rules.Summonable, pieceType) then return end

    if self.Rules and self.Rules.CanSummon and not self.Rules:CanSummon(side, pieceType) then return end

    local cost = self:GetSummonCost(side, pieceType)
    if not self:CanAct(side, cost, "Summon") then return end

    local king = side.King
    if not BoardRules.IsOnBoard(column, row) then return end
    if BoardRules.GetDistance(king.Column, king.Row, column, row) > BoardConfig.SUMMON_RANGE then return end
    if self:IsOccupied(column, row) then return end
    if self.Rules and self.Rules.CanSummonAt and not self.Rules:CanSummonAt(self, column, row) then return end

    local maxActive = PieceConfig.MaxActive[pieceType]
    if maxActive and self:CountPieces(pieceType, side.Team) >= maxActive then return end

    self:SpendEnergy(side, cost, "Summon")
    self:AddPiece(pieceType, side.Team, column, row, nil, side)
    self:SendAll("PieceSummoned")

    self:FinishEvent()
end

function MatchClass:Command(side, pieceId, column, row)
    if not self:CanAct(side, ActionCost.Command, "Command") then return end

    local piece = self.Pieces[pieceId]
    if not piece then return end
    if piece.Team ~= side.Team then return end
    if piece.Type == "King" then return end
    -- 2v2: each player commands their own summons, and their teammate's once that teammate is out
    if piece.Owner and piece.Owner ~= side and not piece.Owner.isOut then return end
    -- The Fallen Knight acts on his own
    if piece.isCompanion or piece.isEscorted then return end
    if piece:IsStunned() then return end

    local function IsBlocked(blockColumn, blockRow)
        return self:IsOccupied(blockColumn, blockRow)
    end

    local cost = BoardRules.GetCommandCost(piece.Column, piece.Row, column, row, self:GetCommandTilesPerEnergy(side))

    -- Commanding onto an enemy attacks it; like a chess capture, a kill moves the attacker onto the enemy's square,
    -- otherwise it stays on its own
    local target = self:GetPieceAt(column, row)
    if target then
        if target.Team == piece.Team then return end

        local function IsEnemy(enemyColumn, enemyRow)
            local enemy = self:GetPieceAt(enemyColumn, enemyRow)
            return enemy ~= nil and enemy.Team ~= piece.Team
        end

        if not PieceRules.IsValidAttack(piece.Type, piece.Team, piece.Column, piece.Row, column, row, IsBlocked, IsEnemy) then return end
        if side.Energy < cost then return end

        self:SpendEnergy(side, cost, "Command")

        local allyScale = self:GetAllyScale(piece)
        self:SpendAllyBonus(piece)
        self:OnUnitAttacked(piece)

        -- Deadman Walking's snipers are knocked off their aim instead of hurt
        if target.StunOnHit then
            self:SendAttack(piece, target, false)
            self:StunPiece(target, target.StunOnHit)
            self:SendTerrain()
            self:FinishEvent()
            return
        end

        -- The other team's traps on the way stop the attack
        if self:InterceptPath(side, piece, column, row) then
            self:FinishEvent()
            return
        end

        -- Attacks into smoke can miss: the piece still lunges, but the target takes nothing
        if not self:RollHit(column, row, side) then
            self:SendAttack(piece, target, false)
            self:FinishEvent()
            return
        end

        -- A Guard Pawn's shield takes a hit from in front of it
        local damage = ScaleDamage(ShotgunRules.BoostDamage(piece:GetDamage(), allyScale), side.SummonScale)
        local isKill = self:DamagePiece(target, damage, side, true, piece.Row)
        local isCapture = isKill and not PieceRules.IsWide(target.Type)

        if isKill and not self.isFreePlay and self:HasArtifact("PieceOffering", side) then
            side:AddEnergy(ArtifactPool.PieceOffering.ENERGY)
            self:ShowArtifact("PieceOffering", side)
        end

        if isCapture then
            piece.Column = column
            piece.Row = row
        end

        self:SendAttack(piece, target, isCapture)

        if isCapture then
            self:CheckPromotion(side, piece)
        end

        self:FinishEvent()
        return
    end

    -- Siege: summons walk through Light Barriers like the King
    local function GetTypeAt(typeColumn, typeRow)
        local blocker = self:GetPieceAt(typeColumn, typeRow)
        return blocker and blocker.Type
    end

    local isValidMove = false
    for _, move in ipairs(SiegeConfig.GetSummonMoves(piece.Type, piece.Team, piece.Column, piece.Row, IsBlocked, GetTypeAt)) do
        if move.Column == column and move.Row == row then
            isValidMove = true
            break
        end
    end

    if not isValidMove then return end
    if self:IsMoveBlocked(piece) then return end
    if side.Energy < cost then return end

    self:SpendEnergy(side, cost, "Command")

    if self:InterceptPath(side, piece, column, row) then
        self:FinishEvent()
        return
    end

    piece.Column = column
    piece.Row = row

    self:SendAll("PieceMoved", piece.Id, column, row)
    self:OnUnitMoved(piece)
    self:CheckPromotion(side, piece)
    self:FinishEvent()
end

--TURNS--

function MatchClass:EndTurn(side)
    if not self:IsSideTurn(side) then return end
    if side.isSkipping then return end

    if self.isDuel then
        self:EndDuelTurn(side)
        side.canResume = self.isTeamDuel
    elseif self.isCoop then
        side.hasEndedTurn = true
        side.canResume = true

        if not self:CheckCoopTurnDone() then
            self:SendTurnState()
        end
    else
        self:StartEnemyTurn()
    end
end

-- Co-op and 2v2: a player who ended their turn can take it back while a teammate is still going
-- (a stun-skipped turn can't be taken back)
function MatchClass:CanResumeTurn(side)
    if not (self.isCoop or self.isTeamDuel) then return false end
    if not side.canResume or not side.hasEndedTurn or side.isOut then return false end

    return self.isActive and self.Phase == "PlayerTurn" and self.ActiveTeam == side.Team
end

function MatchClass:ResumeTurn(side)
    if not self:CanResumeTurn(side) then return end

    side.hasEndedTurn = false
    side.canResume = false

    if self.isTeamDuel then
        side.ResumedAt = time()
    end

    self:SendTurnState()
end

--DUEL TURNS--

-- Each player's clock only runs on their own turn; in 2v2 the team's turn ends once both players have ended theirs
function MatchClass:EndDuelTurn(side)
    side.Clock = self:GetClock(side)
    side.isSkipping = false
    side.hasEndedTurn = true

    if self:CheckTeamTurnDone() then return end

    self:SendTurnState()
end

-- Ends the team's turn once nobody on it can still act; returns true if it did
function MatchClass:CheckTeamTurnDone()
    if not self.isDuel or not self.isActive or self.Phase ~= "PlayerTurn" then return false end

    for _, side in ipairs(self:GetTeamSides(self.ActiveTeam)) do
        if self:IsSideTurn(side) or side.isSkipping then return false end
    end

    self:EndTeamTurn()

    return true
end

function MatchClass:EndTeamTurn()
    local team = self.ActiveTeam
    local enemyTeam = team == "White" and "Black" or "White"

    -- A stun lasts through its piece's own turns, not counting the turn it was stunned on
    for _, piece in pairs(self.Pieces) do
        if piece.Team == team and piece.StunnedOnTurn ~= self.Turn then
            piece:TickStun()
        end
    end

    self:ClearEndedStuns()

    for _, opponent in ipairs(self:GetTeamSides(enemyTeam)) do
        self:CallAbility(opponent, "OnEnemyTurnEnd")
    end

    self:StartTeamTurn(enemyTeam)
end

function MatchClass:StartTeamTurn(team)
    self.ActiveTeam = team
    self.Turn += 1

    local sides = self:GetTeamSides(team)

    for _, side in ipairs(sides) do
        side.HasMoved = false
        side.MovesMade = 0
        side.ShotsFired = 0
        side.UsedActions = {}
        side.hasEndedTurn = false
        side.canResume = false
        side.ResumedAt = nil

        self:CallAbility(side, "OnTeamTurnStart")

        if not side.isOut then
            self:CallAbility(side, "OnPlayerTurnStart")
            side:GainEnergy()
        end
    end

    self:TickBleed(team)
    if self:CheckDuelOver() then return end

    self.TurnStartedAt = time()

    for _, side in ipairs(sides) do
        self:CheckStunSkip(side)
    end

    self:SendTurnState()

    for _, side in ipairs(sides) do
        if self:IsSideTurn(side) and not side.isSkipping then
            self:StartClock(side)
            self:StartAITurn(side)
        end
    end
end

function MatchClass:StartAITurn(side)
    if side.Player then return end

    PracticeAIService.TakeTurn(self, side)
end

-- Running out of time loses a 1v1; in 2v2 it only puts that player out
function MatchClass:StartClock(side)
    local turn = self.Turn

    task.delay(side.Clock, function()
        if not self.isActive then return end
        if self.Turn ~= turn then return end
        if side.isSkipping or side.hasEndedTurn then return end

        side.Clock = 0

        if not self.isTeamDuel then
            self:EndDuel(self:GetOpponent(side), "Timeout")
            return
        end

        self:KnockOut(side)
        if self:CheckDuelOver("Timeout") then return end
        if self:CheckTeamTurnDone() then return end

        self:SendTurnState()
    end)
end

--CAMPAIGN TURNS--

function MatchClass:StartEnemyTurn()
    self.Phase = "EnemyTurn"

    -- The player's king shakes off a stun once per enemy turn, but not on the turn it was stunned (a trap stepped on
    -- during the player's turn costs the rest of that turn and the next)
    for _, side in ipairs(self:GetStandingSides()) do
        local king = side.King

        if king:IsStunned() and king.StunnedOnTurn ~= self.Turn then
            king:TickStun()
        end

        king:TickCripple(self.Turn)
    end

    for _, piece in pairs(self.Pieces) do
        if piece.Team == "White" and piece.Type ~= "King" then
            piece:TickCripple(self.Turn)
        end
    end

    self:TickBleed("Black")
    if self:CheckVictory() then return end

    -- The Fallen Knight moves at the end of the player's turn, before the enemies plan
    self:RunCompanion()
    if self:CheckVictory() then return end

    -- Summons shake off stuns like the King does
    for _, piece in pairs(self.Pieces) do
        if piece.Team == "White" and piece.Type ~= "King" and piece.StunnedOnTurn ~= self.Turn then
            piece:TickStun()
        end
    end

    -- Regional Encounters act first: snipers fire, the payload rolls on, new waves arrive
    if self.Rules and self.Rules.OnEnemyTurn and self.RulesTurn ~= self.Turn then
        self.RulesTurn = self.Turn
        self.Rules:OnEnemyTurn(self)
        if self:CheckDefeat() then return end
        if self:CheckVictory() then return end
    end

    self:SendTurnState()

    local turn = self.Turn

    -- Without an AI rating the enemies are test dummies, so the enemy turn is just a timed wait
    if not self.AIRating then
        task.delay(MatchConfig.ENEMY_TURN_TIME, function()
            if not self.isActive then return end
            if self.Turn ~= turn then return end

            self:UseBoard()
            self:StartPlayerTurn()
        end)
        return
    end

    if self.Boss then
        BossAbilityService.StartTurn(self.Boss)
        BossAbilityService.PrepareTurn(self.Boss)
    end

    -- Last turn's dynamite goes off before anyone plans
    self:ExplodeDynamite()
    if self:CheckDefeat() then return end
    if self:CheckVictory() then return end

    self:RaiseDead()
    self:Rally()
    self:LayScoutTraps()
    self:UpdateStealth()

    -- Grave Knights drag the King in before the rest plan, so they plan around where he lands
    local graspCount = self:GraveGrasp()
    if self.Rules and self.Rules.hasGrasped then
        graspCount += 1
    end
    if self:CheckDefeat() then return end

    local plans = EnemyAIService.PlanTurn(self)

    -- The rest wait until the King has been dragged in; like the other animations, that follows the player's speed setting
    local graspTime = graspCount * GraveConfig.GRASP_TIME / (self.Player:GetAttribute("GameSpeed") or 1)

    -- The Monarch's Royal Decree keeps pace with its sound, so it takes the same time at any speed
    local castTime = self.Rules and self.Rules.CastTime or 0

    task.delay(MatchConfig.ENEMY_THINK_TIME + graspTime + castTime, function()
        if not self.isActive then return end
        if self.Turn ~= turn then return end

        self:UseBoard()
        self:RunEnemyPlans(plans)

        for _, piece in pairs(self.Pieces) do
            piece.isResting = nil
            piece.isRallying = nil
        end

        if self:CheckDefeat() then return end
        -- Traps can kill enemies on their own turn
        if self:CheckVictory() then return end

        self:SendTurnState()

        -- Only the wait for animations follows the player's speed setting, not the think time
        local speed = self.Player:GetAttribute("GameSpeed") or 1

        task.delay(MatchConfig.ENEMY_ACTION_TIME / speed, function()
            if not self.isActive then return end
            if self.Turn ~= turn then return end

            self:UseBoard()
            self:StartPlayerTurn()
        end)
    end)
end

--SANDBOX--

-- Pieces the Sandbox can place: allies are the summonable ones, enemies anything the AI fields
local SANDBOX_ALLIES = {Pawn = true, Knight = true, Bishop = true, Rook = true, Queen = true}
local SANDBOX_ENEMIES = {
    Pawn = true, Knight = true, Bishop = true, Rook = true, Queen = true, King = true,
    FallenPawn = true, FallenKnight = true, FallenBishop = true, FallenRook = true,
    Necromancer = true, Regent = true, Ghost = true, Zombie = true,
    GuardPawn = true, ArcherBishop = true, ScoutPawn = true,
    GraveKnight = true, ProwlerRook = true, SkirmisherPawn = true, SharpshooterKnight = true, DynamiterPawn = true,
}

function MatchClass:CanSandbox(side)
    return self.isSandbox and self.isActive and self:IsSideTurn(side)
end

-- team is "White" (the player's own, commandable) or "Black"
-- bossName makes an enemy King one of the bosses: his look, health and bleed resistance, but a dummy like the rest
function MatchClass:SandboxPlace(side, pieceType, team, column, row, bossName)
    if not self:CanSandbox(side) then return end
    if not BoardRules.IsOnBoard(column, row) or self:IsOccupied(column, row) then return end

    local allowed = team == "White" and SANDBOX_ALLIES or team == "Black" and SANDBOX_ENEMIES or nil
    if not allowed or not allowed[pieceType] then return end

    if bossName then
        if pieceType ~= "King" or team ~= "Black" or not table.find(BossConfig.ORDER, bossName) then return end

        self:PlaceSandboxBoss(bossName, column, row)
    else
        self:AddPiece(pieceType, team, column, row, nil, team == "White" and side or nil)
    end
    self:SendTurnState()
end

-- Without a kill, so it drops no soul and builds no charge
function MatchClass:ClearSandboxPiece(piece)
    self.Pieces[piece.Id] = nil
    self:SendAll("PieceDamaged", piece.Id, 0)
end

-- One of each boss at a time (there's one horse to animate), so placing him again replaces him
function MatchClass:PlaceSandboxBoss(bossName, column, row)
    local config = BossConfig[bossName]

    for _, piece in pairs(self.Pieces) do
        if piece.Type == "King" and piece.hasNoGun and piece.ClassName == config.Class then
            self:ClearSandboxPiece(piece)
            break
        end
    end

    self:AddPiece("King", "Black", column, row, nil, nil, config.Class, {MaxHealth = config.HEALTH, NoGun = true})
end

function MatchClass:SandboxRemove(side, column, row)
    if not self:CanSandbox(side) then return end

    local piece = self:GetPieceAt(column, row)
    if not piece then return end

    self:ClearSandboxPiece(piece)
    self:SendTurnState()
end

-- Any piece's health, or the player's own King's. Going over its max raises the max
function MatchClass:SandboxHealth(side, column, row, health)
    if not self:CanSandbox(side) then return end

    local king = side.King
    local unit = king.Column == column and king.Row == row and king or self:GetPieceAt(column, row)
    if not unit then return end

    unit.Health = math.clamp(math.round(health), 1, CombatConfig.SANDBOX_MAX_HEALTH)
    unit.MaxHealth = math.max(unit.MaxHealth, unit.Health)

    -- The turn state carries his own King's
    if unit ~= king then
        self:SendAll("PieceHealth", unit.Id, unit.Health, unit.MaxHealth)
    end
    self:SendTurnState()
end

-- Puts the King on any empty tile, without using his move or setting off traps
function MatchClass:SandboxMoveKing(side, column, row)
    if not self:CanSandbox(side) then return end
    if not BoardRules.IsOnBoard(column, row) or self:IsOccupied(column, row) then return end

    side.King:SetTile(column, row)
    self:SendKingMoved(side, "KingMoved")
    self:SendTurnState()
end

-- Full energy, ammo, health and ultimate, and every action ready again, so abilities can be tried over and over
function MatchClass:SandboxRefill(side)
    if not self:CanSandbox(side) then return end

    local king = side.King
    king.Health = king.MaxHealth
    king.Ammo = king:GetMaxAmmo()

    side.Energy = side.MaxEnergy
    side.UltimateCharge = UltimateConfig.MAX_CHARGE
    side.Heat = 0
    self:CallAbility(side, "Refill")
    side.UsedActions = {}
    side.HasMoved = false
    side.MovesMade = 0
    side.ShotsFired = 0

    side:Send("KingHealed", king.Health)
    self:SendTurnState()
end

--COMPANION--

function MatchClass:RunCompanion()
    local piece = self.Companion
    if not piece or not self.Pieces[piece.Id] then return end
    if piece:IsStunned() then return end

    local plan = CompanionAIService.Plan(self, piece)
    if not plan then return end

    if plan.Type == "Attack" then
        local target = self:GetPieceAt(plan.Column, plan.Row)
        if not target or target.Team == piece.Team then return end

        local damage = ShotgunRules.BoostDamage(piece:GetDamage(), self:GetAllyScale(piece))
        self:SpendAllyBonus(piece)

        local isCapture = self:DamagePiece(target, damage, self.Sides.White, nil, piece.Row)

        if isCapture then
            piece.Column = plan.Column
            piece.Row = plan.Row
        end

        self:SendAttack(piece, target, isCapture)
        return
    end

    if self:IsOccupied(plan.Column, plan.Row) then return end

    piece.Column = plan.Column
    piece.Row = plan.Row

    self:SendAll("PieceMoved", piece.Id, plan.Column, plan.Row)
    self:OnUnitMoved(piece)
end

--NECROMANCY--

-- Fallen allies a Necromancer could raise now: in range, on a free tile, and of a type that can be raised
function MatchClass:GetRaiseOptions(necromancer)
    local options = {}

    for _, fallen in ipairs(self.Fallen) do
        local isInRange = BoardRules.GetDistance(necromancer.Column, necromancer.Row, fallen.Column, fallen.Row) <= NecromancerConfig.RANGE

        if not fallen.isRaised and not NecromancerConfig.NO_RAISE[fallen.Type] and isInRange
            and not self:IsOccupied(fallen.Column, fallen.Row) then
            table.insert(options, fallen)
        end
    end

    return options
end

function MatchClass:CanRaise(necromancer)
    if (necromancer.RaiseCooldown or 0) > 0 then return false end
    if (necromancer.Raises or 0) >= NecromancerConfig.MAX_RAISES then return false end

    return true
end

-- The nearest fallen piece a Necromancer with a raise ready could walk toward, ignoring range
function MatchClass:GetNearestFallen(necromancer)
    if not self:CanRaise(necromancer) then return nil end

    local best, bestDistance = nil, math.huge

    for _, fallen in ipairs(self.Fallen) do
        if not fallen.isRaised and not NecromancerConfig.NO_RAISE[fallen.Type] then
            local distance = BoardRules.GetDistance(necromancer.Column, necromancer.Row, fallen.Column, fallen.Row)

            if distance < bestDistance then
                best, bestDistance = fallen, distance
            end
        end
    end

    return best
end

-- Before the enemies plan, each ready Necromancer spends its action raising the most valuable fallen ally in range
-- Raised pieces come back at part of their max health with their Act-scaled damage, and wait a turn before acting
function MatchClass:RaiseDead()
    for _, necromancer in pairs(self.Pieces) do
        if necromancer.Type ~= "Necromancer" or necromancer.Team ~= "Black" then continue end

        if (necromancer.RaiseCooldown or 0) > 0 then
            necromancer.RaiseCooldown -= 1
            continue
        end

        if necromancer:IsStunned() or not self:CanRaise(necromancer) then continue end

        local options = self:GetRaiseOptions(necromancer)
        if #options == 0 then continue end

        table.sort(options, function(a, b)
            return (AIConfig.PieceValue[a.Type] or 1) > (AIConfig.PieceValue[b.Type] or 1)
        end)

        local fallen = options[1]
        fallen.isRaised = true

        local health = math.ceil(fallen.MaxHealth * NecromancerConfig.HEALTH_SHARE)
        local stats = {MaxHealth = fallen.MaxHealth, DamageBonus = fallen.DamageBonus}
        local raised = self:AddPiece(fallen.Type, "Black", fallen.Column, fallen.Row, health, nil, fallen.ClassName, stats)
        raised.isRaised = true
        raised.isResting = true

        necromancer.isResting = true
        necromancer.Raises = (necromancer.Raises or 0) + 1
        necromancer.RaiseCooldown = NecromancerConfig.COOLDOWN

        self:SendAll("BossAbility", necromancer.Id, "Raise Dead")
    end
end

-- Regents (King's Throne) spend their action rallying the allies in the 3x3 around them when there are any: a
-- shield until the next enemy turn and extra damage this turn. A rallying Regent can still move, but not attack
-- Rallies don't stack, and last turn's wears off first
function MatchClass:Rally()
    for _, piece in pairs(self.Pieces) do
        if piece.RallyShield then
            piece.Shield = (piece.Shield or 0) - math.min(piece.Shield or 0, piece.RallyShield)
            piece.RallyShield = nil
            piece.RallyDamage = nil
            self:SendShield(piece)
        end
    end

    for _, regent in pairs(self.Pieces) do
        if regent.Type ~= "Regent" or regent.Team ~= "Black" then continue end
        if regent:IsStunned() or regent.isResting then continue end

        local allies = {}

        for _, piece in pairs(self.Pieces) do
            local isNear = BoardRules.GetDistance(regent.Column, regent.Row, piece.Column, piece.Row) <= RegentConfig.RANGE

            if piece ~= regent and piece.Team == "Black" and isNear then
                table.insert(allies, piece)
            end
        end

        if #allies == 0 then continue end

        regent.isRallying = true

        for _, ally in ipairs(allies) do
            if not ally.RallyShield then
                ally.Shield = (ally.Shield or 0) + RegentConfig.SHIELD
                ally.RallyShield = RegentConfig.SHIELD
                ally.RallyDamage = RegentConfig.DAMAGE
                self:SendShield(ally)
            end
        end

        self:SendAll("BossAbility", regent.Id, "Rally")
    end
end

--ARCHERS AND SCOUTS--

-- Thorned Forest's Archer Bishops and Outskirts' Sharpshooter Knights can fire once their cooldown has passed
function MatchClass:CanSnipe(piece)
    if not SNIPERS[piece.Type] then return false end

    return not piece.SnipeTurn or self.Turn - piece.SnipeTurn > PieceConfig[piece.Type].COOLDOWN
end

-- The arrow (or bullet) flies like a shot from the piece's tile and hits the first unit down the line
function MatchClass:EnemySnipe(piece, column, row)
    if not self:HasStandingKing() then return end

    local kingSide = self:GetWhiteKingAt(column, row)
    if kingSide and self:IsKingHidden(kingSide.King) then return end

    piece.SnipeTurn = self.Turn
    self:SendAll("BossAbility", piece.Id, PieceConfig[piece.Type].CALLOUT)

    local damaged = {}

    if self:RollHit(column, row) then
        local health, targetId = self:DamageWhiteTile(column, row, piece:GetDamage())

        if health then
            table.insert(damaged, {Id = targetId, Column = column, Row = row, Health = health})
        end
    end

    local tile = {Column = column, Row = row}
    self:SendAll("EnemyShotFired", piece.Id, {{X = column - 0.5, Y = row - 0.5}}, {tile}, damaged)
end

function MatchClass:GetScoutTrapAt(column, row)
    for i, trap in ipairs(self.ScoutTraps) do
        if trap.Column == column and trap.Row == row then return trap, i end
    end

    return nil
end

-- Traps a Scout has hidden that are still on the board
function MatchClass:CountScoutTraps(scout)
    local count = 0

    for _, trap in ipairs(self.ScoutTraps) do
        if trap.ScoutId == scout.Id then
            count += 1
        end
    end

    return count
end

-- Before the enemies plan, each ready Scout Pawn hides a trap on a free tile in reach, as close to the player's King
-- as it can, until it has MAX_TRAPS of its own out. Laying one doesn't use up the Scout's turn
function MatchClass:LayScoutTraps()
    local focus = self:GetFocusSide()
    if not focus then return end

    local player = self:GetKnownTile(focus.King)
    local range = ScoutConfig.RANGE

    for _, scout in pairs(self.Pieces) do
        if scout.Type ~= "ScoutPawn" or scout.Team ~= "Black" then continue end
        if scout:IsStunned() or scout.isResting then continue end
        if self:CountScoutTraps(scout) >= ScoutConfig.MAX_TRAPS then continue end
        if scout.TrapTurn and self.Turn - scout.TrapTurn <= ScoutConfig.COOLDOWN then continue end

        local best, bestDistance = nil, math.huge

        for column = scout.Column - range, scout.Column + range do
            for row = scout.Row - range, scout.Row + range do
                local hasTrap = self:GetScoutTrapAt(column, row) or self.Rules and self.Rules.GetTrapAt and self.Rules:GetTrapAt(column, row)

                if BoardRules.IsOnBoard(column, row) and not self:IsOccupied(column, row) and not hasTrap then
                    local distance = BoardRules.GetDistance(column, row, player.Column, player.Row)

                    if distance < bestDistance then
                        best, bestDistance = {Column = column, Row = row}, distance
                    end
                end
            end
        end

        if best then
            -- Hidden: the player only finds out when one is stepped on
            table.insert(self.ScoutTraps, {Id = self.NextScoutTrapId, Column = best.Column, Row = best.Row, ScoutId = scout.Id})
            self.NextScoutTrapId += 1
            scout.TrapTurn = self.Turn
        end
    end
end

-- Any white unit touching a Scout trap breaks it and takes its damage: Kings and summons alike
function MatchClass:SpringScoutTrap(unit)
    if unit.Team ~= "White" then return end

    local trap, index = self:GetScoutTrapAt(unit.Column, unit.Row)
    if not trap then return end

    table.remove(self.ScoutTraps, index)

    local health, targetId = self:DamageWhiteTile(unit.Column, unit.Row, ScoutConfig.DAMAGE)

    -- Shown only now, then snapped shut
    self:SendAll("TrapsPlaced", {trap})
    self:SendAll("TrapSprung", trap.Id, targetId, health)

    if not targetId then
        self:SendAll("KingAttacked", nil, health)
    end
end

--GRAVE KNIGHTS--

function MatchClass:CanGrasp(knight)
    return not knight.GraspTurn or self.Turn - knight.GraspTurn > GraveConfig.COOLDOWN
end

-- The tile a King on (column, row) would be dragged to by a Grave Knight: straight at the Knight until he's next to
-- him, stopping early at anything in the way (pieces, walls, tiles a Regional Encounter keeps him off)
function MatchClass:GetGraspTile(knight, side)
    local king = side.King
    local column, row = king.Column, king.Row
    local stepColumn = math.sign(knight.Column - column)
    local stepRow = math.sign(knight.Row - row)

    while BoardRules.GetDistance(column, row, knight.Column, knight.Row) > 1 do
        local nextColumn, nextRow = column + stepColumn, row + stepRow
        -- Each step closes the gap on whichever axis still has one
        if column == knight.Column then nextColumn = column end
        if row == knight.Row then nextRow = row end

        if self:IsOccupied(nextColumn, nextRow) then break end
        if self.Rules and self.Rules.CanKingEnter and not self.Rules:CanKingEnter(self, nextColumn, nextRow, side) then break end

        column, row = nextColumn, nextRow
    end

    return column, row
end

-- Whether another enemy piece could strike the King once he's been dragged from his tile to (column, row)
function MatchClass:IsCoveredByAllies(knight, king, column, row)
    -- He'll be standing on the new tile, where a Rook, Bishop or Queen's slide has to stop, and gone from the old one
    local function IsBlocked(blockColumn, blockRow)
        if blockColumn == column and blockRow == row then return true end
        if blockColumn == king.Column and blockRow == king.Row then return false end

        return self:IsOccupied(blockColumn, blockRow)
    end

    local function IsTarget(targetColumn, targetRow)
        return targetColumn == column and targetRow == row
    end

    for _, piece in pairs(self.Pieces) do
        if piece ~= knight and piece.Team == "Black" and piece.Type ~= "King" and not piece.isStatic
            and PieceRules.IsValidAttack(piece.Type, piece.Team, piece.Column, piece.Row, column, row, IsBlocked, IsTarget) then
            return true
        end
    end

    return false
end

-- Before the enemies plan, a ready Grave Knight grabs the nearest King within RANGE and drags him in, when that lands
-- him where another enemy can strike. The grab is the Knight's whole turn. Returns how many Knights grabbed
function MatchClass:GraveGrasp()
    local graspCount = 0

    for _, knight in pairs(self.Pieces) do
        if knight.Type ~= "GraveKnight" or knight.Team ~= "Black" then continue end
        if knight:IsStunned() or knight.isResting or not self:CanGrasp(knight) then continue end

        local best, bestDistance = nil, math.huge

        for _, side in ipairs(self:GetStandingSides()) do
            local king = side.King
            local distance = BoardRules.GetDistance(knight.Column, knight.Row, king.Column, king.Row)

            if distance > 1 and distance <= GraveConfig.RANGE and distance < bestDistance and not self:IsKingHidden(king) then
                best, bestDistance = side, distance
            end
        end

        if not best then continue end

        local king = best.King
        local column, row = self:GetGraspTile(knight, best)

        if (column ~= king.Column or row ~= king.Row) and self:IsCoveredByAllies(knight, king, column, row) then
            king:SetTile(column, row)
            knight.GraspTurn = self.Turn
            knight.isResting = true

            self:SendAll("BossAbility", knight.Id, "Death's Grasp")
            self:SendAll("KingGrasped", {KnightId = knight.Id, KingId = king.Id, Column = column, Row = row})
            self:OnUnitMoved(king)
            graspCount += 1
        end
    end

    return graspCount
end

--PROWLERS--

-- Everyone sees the Prowler vanish or come back; a hidden one still takes hits, which make him flash for a moment
function MatchClass:SetStealthed(piece, isStealthed)
    piece.isStealthed = isStealthed or nil

    if isStealthed then
        piece.StealthEndTurn = self.Turn + ProwlerConfig.STEALTH_TURNS
    else
        piece.RevealTurn = self.Turn
    end

    self:SendAll("PieceStealthed", piece.Id, isStealthed)
end

-- Start of the enemy turn: Prowlers whose Stealth has run out come back, and ready ones vanish
function MatchClass:UpdateStealth()
    for _, piece in pairs(self.Pieces) do
        if piece.Type ~= "ProwlerRook" or piece.Team ~= "Black" then continue end

        if piece.isStealthed then
            if self.Turn >= piece.StealthEndTurn then
                self:SetStealthed(piece, false)
            end
        elseif not piece:IsStunned() and (not piece.RevealTurn or self.Turn - piece.RevealTurn >= ProwlerConfig.COOLDOWN) then
            self:SetStealthed(piece, true)
            self:SendAll("BossAbility", piece.Id, "Stealth")
        end
    end
end

--SKIRMISHERS--

-- A Skirmisher (or what it promoted into) with its Dodge ready may sidestep a shot from the King's gun
function MatchClass:TryDodge(piece)
    if not piece.HasDodge then return false end
    if piece.DodgeTurn and self.Turn - piece.DodgeTurn <= SkirmisherConfig.COOLDOWN then return false end
    if self.Random:NextNumber() >= SkirmisherConfig.DODGE_CHANCE then return false end

    piece.DodgeTurn = self.Turn
    self:SendAll("BossAbility", piece.Id, "Dodge")

    return true
end

--DYNAMITERS--

function MatchClass:CanThrow(piece)
    return piece.Type == "DynamiterPawn" and (not piece.ThrowTurn or self.Turn - piece.ThrowTurn > DynamiteConfig.COOLDOWN)
end

-- Whether a lit stick's blast covers the tile
function MatchClass:IsBlastTile(column, row)
    for _, stick in ipairs(self.Dynamite) do
        if BoardRules.GetDistance(stick.Column, stick.Row, column, row) <= DynamiteConfig.BLAST then return true end
    end

    return false
end

function MatchClass:SendDynamite()
    self:SendAll("DynamiteChanged", self.Dynamite, DynamiteConfig.BLAST)
end

-- The sticks land on free tiles within 1 of the nearest King in range, sometimes one right on his tile
function MatchClass:ThrowDynamite(piece)
    local target, targetDistance = nil, math.huge

    for _, side in ipairs(self:GetStandingSides()) do
        local king = side.King
        local distance = BoardRules.GetDistance(piece.Column, piece.Row, king.Column, king.Row)

        if distance <= DynamiteConfig.THROW_RANGE and distance < targetDistance then
            target, targetDistance = king, distance
        end
    end

    if not target then return end

    local tiles = {}

    for column = target.Column - 1, target.Column + 1 do
        for row = target.Row - 1, target.Row + 1 do
            if BoardRules.IsOnBoard(column, row) and not self:IsOccupied(column, row) and not self:IsWall(column, row) then
                table.insert(tiles, {column, row})
            end
        end
    end

    self.Random:Shuffle(tiles)

    if self.Random:NextNumber() < DynamiteConfig.ON_KING_CHANCE then
        table.insert(tiles, 1, {target.Column, target.Row})
    end

    for i = 1, math.min(DynamiteConfig.STICKS, #tiles) do
        table.insert(self.Dynamite, {Id = self.NextDynamiteId, Column = tiles[i][1], Row = tiles[i][2], Turn = self.Turn})
        self.NextDynamiteId += 1
    end

    piece.ThrowTurn = self.Turn
    self:SendAll("BossAbility", piece.Id, "Fire in the Hole!")
    self:SendDynamite()
end

-- Sticks thrown on an earlier enemy turn go off: every white unit in each blast is hit for the Pawn's damage (a unit
-- caught by two blasts is hit twice). The Bandit's smoke keeps out the blast like any other enemy attack
function MatchClass:ExplodeDynamite()
    local exploding, left = {}, {}

    for _, stick in ipairs(self.Dynamite) do
        table.insert(stick.Turn < self.Turn and exploding or left, stick)
    end

    if #exploding == 0 then return end

    self.Dynamite = left
    self:SendAll("DynamiteExploded", exploding, DynamiteConfig.BLAST)

    local damage = PieceConfig.Damage.DynamiterPawn

    for _, stick in ipairs(exploding) do
        -- The Altar covers several tiles of a blast but is only hit once
        local struck = {}

        for column = stick.Column - DynamiteConfig.BLAST, stick.Column + DynamiteConfig.BLAST do
            for row = stick.Row - DynamiteConfig.BLAST, stick.Row + DynamiteConfig.BLAST do
                local piece = self:GetPieceAt(column, row)
                if piece and struck[piece] then continue end

                if BoardRules.IsOnBoard(column, row) and self:RollHit(column, row) then
                    if piece then
                        struck[piece] = true
                    end

                    local kingSide = self:GetWhiteKingAt(column, row)
                    local health, targetId = self:DamageWhiteTile(column, row, damage)

                    -- Co-op Kings are shown by DamageWhiteTile itself; a solo King and summons are shown here
                    if kingSide and not targetId then
                        self:SendAll("KingAttacked", nil, health)
                    elseif health and not kingSide then
                        self:SendAll("PieceDamaged", targetId, health)
                    end
                end
            end
        end
    end

    self:SendDynamite()
end

--ENEMY ACTIONS--

-- Every plan was made against the same board, so attacks resolve first and then everyone moves at once
function MatchClass:RunEnemyPlans(plans)
    if self.Boss then
        BossAbilityService.Use(self.Boss, plans.Boss, "Before")
    end

    for _, plan in ipairs(plans) do
        local piece = self.Pieces[plan.PieceId]

        if piece and plan.Type ~= "Move" then
            self:OnUnitAttacked(piece)
        end

        -- A hidden Prowler gives himself away when he strikes
        if piece and plan.Type == "Attack" and piece.isStealthed then
            self:SetStealthed(piece, false)
        end

        if piece and plan.Type == "Attack" then
            self:EnemyAttack(piece, plan.TargetColumn, plan.TargetRow)
        elseif piece and plan.Type == "Shoot" then
            self:EnemyShoot(piece, plan.AimX, plan.AimY)
        elseif piece and plan.Type == "Snipe" then
            self:EnemySnipe(piece, plan.TargetColumn, plan.TargetRow)
        elseif piece and plan.Type == "Throw" then
            self:ThrowDynamite(piece)
        elseif piece and plan.Type == "BaseAttack" and self.Rules and self.Rules.AttackBase then
            self.Rules:AttackBase(self, piece, plan.TargetColumn, plan.TargetRow)
        end
    end

    for _, plan in ipairs(plans) do
        local piece = self.Pieces[plan.PieceId]

        if piece and plan.Type == "Move" and not self:IsMoveBlocked(piece) and not self:IsOccupied(plan.Column, plan.Row)
            and not self:InterceptWhite(piece, plan.Column, plan.Row) then
            piece.Column = plan.Column
            piece.Row = plan.Row

            self:SendAll("PieceMoved", piece.Id, plan.Column, plan.Row)
            self:OnUnitMoved(piece)
            self:TryPromote(piece)
        end
    end

    if self.Boss then
        BossAbilityService.Use(self.Boss, plans.Boss, "After")
        BossAbilityService.EndTurn(self.Boss)
    end

    self:ClearEndedStuns()
end

-- Damages a White King or a white piece on the tile; returns the health left and the piece's Id (nil for a campaign
-- King, who isn't one of the pieces), or nil if nothing was there. Co-op Kings are pieces, so everyone is shown the
-- hit here; their own player sees it through the King's own events
function MatchClass:DamageWhiteTile(column, row, amount)
    local kingSide = self:GetWhiteKingAt(column, row)
    local target = kingSide and kingSide.King

    if not target then
        target = self:GetPieceAt(column, row)
        if not target or target.Team ~= "White" then return nil end
    end

    -- Marked tiles, blasts and arrows pass over a King in the supply room
    if kingSide and self:IsKingSheltered(target) then return target.Health, target.Id end

    -- The Straw Doll belongs to the King hit, or the player who summoned the piece
    local owner = kingSide or target.Owner or self.Sides.White

    if self:HasArtifact("StrawDoll", owner) then
        self:ShareDamage(owner, target, amount)
    else
        self:HurtWhite(target, amount)
    end

    if kingSide and target.Id then
        self:ShowDamage(target)
    end

    return target.Health, target.Id
end

-- The side whose King the unit is, if it's a King
function MatchClass:GetKingSide(unit)
    for _, side in ipairs(self:GetTeamSides("White")) do
        if side.King == unit then return side end
    end

    return nil
end

function MatchClass:HurtWhite(unit, amount)
    local side = self:GetKingSide(unit)

    if side then
        self:HurtKing(side, amount)
    else
        self:DamagePiece(unit, amount)
    end
end

-- Every enemy hit on a player's King goes through here, so the Expedition's Artifacts can step in
function MatchClass:HurtKing(side, amount)
    local king = side.King

    -- Absolute Barrier (Honored One)
    if king.isImmune then return end

    amount = self:GetTakenDamage(king, amount)

    if side.TakenScale then
        amount = ScaleDamage(amount, side.TakenScale)
    elseif amount > 0 and self:HasArtifact("DoubleEdgedDoll", side) then
        amount += ArtifactPool.DoubleEdgedDoll.TAKEN
    end

    -- Resolve (Classic)
    amount = ClassConfig.ReduceDamage(king.ClassName, amount)

    -- Siege's Vigor Potions
    if self.Rules and self.Rules.ReduceDamage then
        amount = self.Rules:ReduceDamage(side, amount)
    end

    amount = self:AbsorbShield(king, amount)
    amount = self:SaveKing(side, amount)

    king:TakeDamage(amount)
end

function MatchClass:HasStandingKing()
    return #self:GetStandingSides() > 0
end

function MatchClass:EnemyAttack(piece, column, row)
    if not self:HasStandingKing() then return end

    local kingSide = self:GetWhiteKingAt(column, row)

    -- The Stealth Cloth hides the King from attacks
    if kingSide and self:IsKingHidden(kingSide.King) then return end
    if self:InterceptWhite(piece, column, row) then return end

    local target = kingSide and kingSide.King or self:GetPieceAt(column, row)
    if not target or target.Team ~= "White" then return end

    -- Attacks into smoke can miss: the piece lunges but nothing is hurt
    if not self:RollHit(column, row) then
        self:SendAttack(piece, target, false)
        return
    end

    local damage = piece:GetDamage() + BossAbilityService.GetDamageBonus(self.Boss)

    -- Hurt here rather than through DamageWhiteTile, so the hit is shown once, with the lunge
    local owner = kingSide or target.Owner or self.Sides.White

    if self:HasArtifact("StrawDoll", owner) then
        self:ShareDamage(owner, target, damage)
    else
        self:HurtWhite(target, damage)
    end

    -- Killing a summoned piece captures its square, like the player's own captures; Kings are never captured
    -- (Siege: not when a Detonate Barrier's blast killed the attacker too)
    local isCapture = not kingSide and target.Health <= 0 and self.Pieces[piece.Id] ~= nil and not PieceRules.IsWide(target.Type)

    if isCapture then
        piece.Column = column
        piece.Row = row
    end

    self:SendAttack(piece, target, isCapture)

    -- Siege: a Spiked Barrier hurts the piece that hit it
    if not kingSide and self.Rules and self.Rules.OnBarrierAttacked and self.Rules:OnBarrierAttacked(self, target, piece) then
        return
    end

    if isCapture then
        self:OnUnitMoved(piece)
        self:TryPromote(piece)
    end
end

-- Enemy pawns reaching the player's back row are promoted at full health; the player's own pawns never are
function MatchClass:TryPromote(piece)
    if not PieceRules.CanPromote(piece.Type) or piece.Team ~= "Black" then return end
    if piece.Row ~= 1 then return end
    if not self.Pieces[piece.Id] then return end

    local total = 0

    for _, option in ipairs(PieceConfig.PROMOTIONS) do
        total += option.Weight
    end

    local roll = self.Random:NextNumber() * total
    local pieceType = PieceConfig.PROMOTIONS[#PieceConfig.PROMOTIONS].Type

    for _, option in ipairs(PieceConfig.PROMOTIONS) do
        roll -= option.Weight

        if roll < 0 then
            pieceType = option.Type
            break
        end
    end

    piece.Type = pieceType
    piece.MaxHealth = PieceConfig.Health[pieceType]

    if self.ScaleEnemy then
        piece.MaxHealth, piece.DamageBonus = self.ScaleEnemy(pieceType)
    end

    -- The Reaper boss's undead
    if piece.HealthShare then
        piece.MaxHealth = math.round(piece.MaxHealth * piece.HealthShare)
    end

    piece.Health = piece.MaxHealth

    self:SendAll("PiecePromoted", piece.Id, pieceType, piece.Health, piece.MaxHealth, piece:GetDamage())
end

function MatchClass:EnemyShoot(piece, aimX, aimY)
    if not self:HasStandingKing() then return end

    local weapon = BossAbilityService.GetKingWeapon(self.Boss)
    local originX, originY = ShotgunRules.GetKingOrigin(piece.Column, piece.Row)

    local function IsWhiteTile(column, row)
        local kingSide = self:GetWhiteKingAt(column, row)
        if kingSide then return not self:IsKingHidden(kingSide.King) end

        local target = self:GetPieceAt(column, row)
        return target ~= nil and target.Team == "White"
    end

    local pellets, hitTiles, shotType = ShotgunRules.GetFireResult(piece.Column, piece.Row, aimX, aimY, weapon, "Normal", IsWhiteTile)
    if not pellets then return end

    local damaged = {}
    -- The Altar covers several tiles of a blast but is only hit once
    local struck = {}

    for _, tile in pairs(hitTiles) do
        local target = self:GetPieceAt(tile.Column, tile.Row)
        if target and struck[target] then continue end

        if IsWhiteTile(tile.Column, tile.Row) and self:RollHit(tile.Column, tile.Row) then
            if target then
                struck[target] = true
            end

            local distance = BoardRules.GetDistance(piece.Column, piece.Row, tile.Column, tile.Row)
            -- Boss class bonuses (Reaper's High, Opportunist); Deadly Rounds loses damage per white unit passed
            local damage = ShotgunRules.GetHitDamage(weapon, shotType, distance) + BossAbilityService.GetShotBonus(self.Boss, tile.Column, tile.Row)

            if weapon.Pierces then
                damage -= ShotgunRules.CountBlockers(originX, originY, tile.Column, tile.Row, IsWhiteTile) * weapon.PierceDamageLoss
            end

            if damage > 0 then
                local health, targetId = self:DamageWhiteTile(tile.Column, tile.Row, damage)
                table.insert(damaged, {Id = targetId, Column = tile.Column, Row = tile.Row, Health = health})
            end
        end
    end

    BossAbilityService.ConsumeShotBonus(self.Boss)

    self:SendAll("EnemyShotFired", piece.Id, pellets, hitTiles, damaged)
end

-- Bleeding pieces lose health at the start of their team's turn; it counts as the other side's King's damage,
-- since only the Knife Shotty and the Ronin cause it. Against the AI, players' Kings are hurt like by any other enemy hit
function MatchClass:TickBleed(team)
    local attacker = self:GetDefender(team)

    if team == "White" and not self.isDuel then
        for _, side in ipairs(self:GetStandingSides()) do
            if side.King:IsBleeding() then
                self:HurtKing(side, side.King:TickBleed())
                self:ShowDamage(side.King)
            end
        end
    end

    for _, piece in pairs(self.Pieces) do
        local isPlayerKing = piece.Type == "King" and piece.Team == "White" and not self.isDuel

        if piece.Team == team and not isPlayerKing and piece:IsBleeding() then
            self:DamagePiece(piece, piece:TickBleed(), attacker, true, nil, true)
            self:ShowDamage(piece)
        end
    end
end

-- A fresh turn for one King: at the start of the team's turn, or when a teammate gets him back up in the middle of it
function MatchClass:StartSideTurn(side)
    side.HasMoved = false
    side.MovesMade = 0
    side.ShotsFired = 0
    side.UsedActions = {}
    side.isSkipping = false
    side.hasEndedTurn = false
    side.canResume = false

    self:CallAbility(side, "OnPlayerTurnStart")

    side:GainEnergy()
    self:ApplyTurnArtifacts(side)
end

-- Every King still standing starts his turn together (co-op has several)
function MatchClass:StartPlayerTurn()
    local whites = self:GetStandingSides()

    for _, white in ipairs(whites) do
        self:CallAbility(white, "OnEnemyTurnEnd")
    end

    for _, white in ipairs(whites) do
        white.King:TickVulnerable()
    end

    for _, piece in pairs(self.Pieces) do
        if piece.Team == "White" and piece.Type ~= "King" then
            piece:TickVulnerable()
        end
    end

    self.Phase = "PlayerTurn"
    self.Turn += 1

    -- Fallen Kings' too
    for _, teamSide in ipairs(self:GetTeamSides("White")) do
        self:CallAbility(teamSide, "OnTeamTurnStart")
    end

    for _, white in ipairs(whites) do
        self:StartSideTurn(white)
    end

    if self.Rules and self.Rules.OnPlayerTurn then
        self.Rules:OnPlayerTurn(self)
    end

    self:TickBleed("White")
    if self:CheckDefeat() then return end

    -- The Disgraced One's Altar can finish the fight as the turn starts
    if self:CheckVictory() then return end

    -- A king stunned by a boss Hunter's trap or bolas loses this turn
    local isSkipping = false

    for _, white in ipairs(whites) do
        if self:CheckStunSkip(white) then
            isSkipping = true
        end
    end

    if isSkipping and not self.isCoop then return end

    self:SendTurnState()
end

return MatchClass
