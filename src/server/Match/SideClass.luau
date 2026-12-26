local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Combat.CombatConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)

local EnergyConfig = CombatConfig.Energy

-- One player's half of a match: their king, energy, ultimate, class and turn usage
-- Expedition matches have a single White side (one per player in co-op); duels have a White and a Black side, 2v2 two
-- of each
local SideClass = {}

SideClass.__index = SideClass

function SideClass.new(match, player, team, king, className)
    local self = setmetatable({}, SideClass)

    self.Match = match
    self.Player = player
    -- Key in match.Sides: the team, or "White2"/"Black2" for the second 2v2 player
    self.Key = team

    self.Team = team
    self.EnemyTeam = team == "White" and "Black" or "White"

    self.King = king
    self.ClassName = className
    -- Class component, set by the match once the side exists
    self.Ability = nil

    self.HasMoved = false
    -- Steps taken this turn (Winged Boots allow two), and free ones left (Worn Cleats)
    self.MovesMade = 0
    self.FreeMoves = 0
    -- Shots this turn, for the Silver and Golden Stocks
    self.ShotsFired = 0
    -- Each action can be used once per turn
    self.UsedActions = {}

    -- Turns this side has started, counting the first, and energy owed on the next one (Guardian Totem)
    self.TurnsTaken = 1
    self.BonusEnergy = 0

    self.Energy = EnergyConfig.START_ENERGY
    -- Lowered by Expedition upgrades (Blessing of Power's cost)
    self.MaxEnergy = EnergyConfig.MAX_ENERGY
    self.UltimateCharge = 0
    -- Extra damage on every hit of the next shot (Reaper's High, Ambush)
    self.NextShotBonus = 0

    -- Seconds left on the duel chess clock; nil outside duels
    self.Clock = nil
    -- A stunned duel King's turn is being skipped
    self.isSkipping = false

    -- 2v2: the player ended their part of the team's turn, is out (king dead, clock out or left), left the match,
    -- or voted to surrender
    self.hasEndedTurn = false
    -- Siege co-op: the turn his King last fell on
    self.DownedTurn = nil
    self.isOut = false
    self.isDisconnected = false
    self.wantsSurrender = false

    -- Expedition: the player's Artifacts (name -> true), what they did this fight for the run to keep, and the run's
    -- {Health, Damage} added to every piece this side summons
    self.Artifacts = {}
    self.ArtifactLog = {GuardianReady = false, GuardianUsed = false, TotemUsed = false, GluttonKills = 0, LanternKills = 0, SouvenirKills = 0}
    self.SummonBonus = nil

    -- Practice AI sides only: AIConfig rating key and the piece it is saving energy for
    self.AIRating = nil
    self.AISummonGoal = nil

    return self
end

function SideClass:AddEnergy(amount)
    self.Energy = math.min(self.Energy + amount, self.MaxEnergy)
end

-- Power Clasps (Siege) replace the turn's usual gain
function SideClass:GainEnergy()
    local clasps = self.Artifacts.PowerClasps and ExpeditionConfig.Artifacts.Pool.PowerClasps
    self:AddEnergy(clasps and clasps.ENERGY or EnergyConfig.ENERGY_PER_TURN)
end

-- Sends to this side's player only
function SideClass:Send(action, ...)
    self.Match:SendTo(self, action, ...)
end

return SideClass
