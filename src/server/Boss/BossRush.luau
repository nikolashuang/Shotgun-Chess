local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local LoadoutService = require(ServerScriptService.Player.LoadoutService)
local ProfileService = require(ServerScriptService.Player.ProfileService)
local ExpeditionParty = require(ServerScriptService.Expedition.ExpeditionParty)

local BossRemote = ReplicatedStorage.Remotes.BossRemote
local BoardRemote = ReplicatedStorage.Remotes.BoardRemote
local DuelRemote = ReplicatedStorage.Remotes.DuelRemote

local Config = BossConfig.BossRush
local RookConfig = Config.DoctorRook

-- Boss Rush: every boss in one run, Act by Act, each Act's in a random order. Health and max health carry from fight to
-- fight, and between them Doctor Rook drives up in his Medical Wagon with a treatment for each King. A run belongs to
-- the party that started it
local BossRush = {}

BossRush.__index = BossRush

-- Player -> the run they are in
local runOf = {}

-- Set by Init: BossEventService's CreateMatch(members, bossName, mode), and main's StartMatch(player, match)
local createMatch = nil
local startMatch = nil

local function RollOrder()
    local random = Random.new()
    local order = {}

    for _, act in ipairs(Config.ACTS) do
        local bosses = table.clone(act)
        random:Shuffle(bosses)
        table.move(bosses, 1, #bosses, #order + 1, order)
    end

    return order
end

function BossRush.new(party)
    local self = setmetatable({}, BossRush)

    self.Party = party
    self.Players = table.clone(party.Members)
    self.Mode = party.Mode

    self.Order = RollOrder()
    self.Index = 0
    self.Match = nil

    -- Player -> {Shotgun, Class, Health, MaxHealth}; the health is filled in by the first fight
    self.Kings = {}
    -- Players still deciding what they want from Doctor Rook
    self.Choosing = {}
    self.Connections = {}

    self.isResting = false
    self.isOver = false

    for _, player in ipairs(self.Players) do
        local shotgun, class = LoadoutService.GetLoadout(player)
        self.Kings[player] = {Shotgun = shotgun, Class = class, Health = nil, MaxHealth = nil}
        runOf[player] = self

        -- Leaving the board while Doctor Rook is there: no fight is running to say so
        self.Connections[player] = player:GetAttributeChangedSignal("InMatch"):Connect(function()
            if self.isResting and not player:GetAttribute("InMatch") then
                self:RemovePlayer(player)
            end
        end)
    end

    return self
end

function BossRush:StartNextFight()
    self.isResting = false
    self.Index += 1

    local members = {}

    for _, player in ipairs(self.Players) do
        table.insert(members, {Player = player, Shotgun = self.Kings[player].Shotgun, Class = self.Kings[player].Class})
    end

    local bossName = self.Order[self.Index]
    local match = createMatch(members, bossName, self.Mode)
    self.Match = match

    for _, player in ipairs(self.Players) do
        local king = match:GetSide(player).King
        local saved = self.Kings[player]

        saved.MaxHealth = saved.MaxHealth or king.MaxHealth
        saved.Health = saved.Health or king.Health
        king.MaxHealth = saved.MaxHealth
        king.Health = saved.Health
    end

    match.OnLeave = function(leaver)
        self:RemovePlayer(leaver)
    end

    match.OnEnd = function(result)
        if self.isOver or self.Match ~= match then return end

        if result == "Victory" and self.Index < #self.Order then
            self:Rest(match)
        else
            self:Finish(result)
        end
    end

    -- A copy, since starting a match takes each player out of the last one
    for _, player in ipairs(table.clone(self.Players)) do
        startMatch(player, match)
        DuelRemote:FireClient(player, "DuelStarted", BossConfig[bossName].DisplayName)
    end

    match:Start()
    match:SendAll("BossAbility", nil, string.format("Boss %d of %d - %s", self.Index, #self.Order, BossConfig[bossName].DisplayName))
end

--DOCTOR ROOK--

-- The beaten boss's army scatters and the wagon rolls in. A King who fell while his party won is patched back up
function BossRush:Rest(match)
    self.isResting = true
    self.Choosing = {}

    local alive = {}

    for _, piece in pairs(match.Pieces) do
        if piece.Team == "White" then
            table.insert(alive, piece.Id)
        end
    end

    match:SendAll("BoardSwept", alive)

    for _, player in ipairs(self.Players) do
        local side = match:GetSide(player)
        local saved = self.Kings[player]
        local isStanding = not side.isOut and side.King:IsAlive()

        saved.Health = isStanding and math.min(side.King.Health, saved.MaxHealth) or math.ceil(saved.MaxHealth * Config.REVIVE_HEALTH)
        self.Choosing[player] = true
    end

    for _, player in ipairs(self.Players) do
        BossRemote:FireClient(player, "DoctorRook", {
            Beaten = self.Index,
            Total = #self.Order,
            Next = BossConfig[self.Order[self.Index + 1]].DisplayName,
            Health = self.Kings[player].Health,
            MaxHealth = self.Kings[player].MaxHealth,
        })
    end
end

function BossRush:CountChoosing()
    local count = 0

    for _ in pairs(self.Choosing) do
        count += 1
    end

    return count
end

-- Treatment heals, Vitality raises max health for the rest of the run; one or the other
function BossRush:Choose(player, choice)
    if not self.isResting or not self.Choosing[player] then return end

    local saved = self.Kings[player]

    if choice == "Treatment" then
        saved.Health = math.min(saved.Health + math.ceil(saved.MaxHealth * RookConfig.HEAL_SHARE), saved.MaxHealth)
    elseif choice == "Vitality" then
        saved.MaxHealth += RookConfig.MAX_HEALTH
        saved.Health += RookConfig.MAX_HEALTH
    else
        return
    end

    self.Choosing[player] = nil
    BossRemote:FireClient(player, "DoctorRookDone", {Choice = choice, Health = saved.Health, MaxHealth = saved.MaxHealth})
    BoardRemote:FireClient(player, "KingHealed", saved.Health, saved.MaxHealth)
    self:CheckRest()
end

-- On to the next boss once everyone has chosen
function BossRush:CheckRest()
    if not self.isResting or self.isOver then return end

    local waiting = self:CountChoosing()

    for _, player in ipairs(self.Players) do
        if not self.Choosing[player] then
            BossRemote:FireClient(player, "DoctorRookWaiting", waiting)
        end
    end

    if waiting > 0 or self.isLeaving then return end

    self.isLeaving = true

    task.delay(RookConfig.LEAVE_TIME, function()
        self.isLeaving = false
        if self.isOver then return end

        self:StartNextFight()
    end)
end

--ENDING--

function BossRush:Forget(player)
    self.Connections[player]:Disconnect()
    self.Connections[player] = nil
    self.Choosing[player] = nil
    runOf[player] = nil
end

-- The rest of the party goes on without them; the run is over once nobody is left
function BossRush:RemovePlayer(player)
    if self.isOver or runOf[player] ~= self then return end

    table.remove(self.Players, table.find(self.Players, player))
    self:Forget(player)
    if player.Parent then
        BossRemote:FireClient(player, "DoctorRookGone")
    end

    if #self.Players == 0 then
        self:Finish("Defeat")
    else
        self:CheckRest()
    end
end

-- Only a full clear pays, and only the players who were there for the last boss
function BossRush:Finish(result)
    if self.isOver then return end
    self.isOver = true

    local isVictory = result == "Victory"
    local text = isVictory and "Boss Rush cleared! All " .. #self.Order .. " bosses beaten"
        or string.format("Fell to %s\n%d of %d bosses beaten", BossConfig[self.Order[self.Index]].DisplayName, self.Index - 1, #self.Order)

    for _, player in ipairs(self.Players) do
        self:Forget(player)

        if player.Parent then
            local gold, exp = 0, 0

            if isVictory then
                local reward = Config.REWARD[self.Mode]
                gold, exp = ProfileService.AddEarned(player, reward.Gold, reward.Exp)
                ProfileService.Sync(player)
            end

            DuelRemote:FireClient(player, "Result", {Victory = isVictory, Text = text, Practice = true, Gold = gold, Exp = exp})
        end
    end

    ExpeditionParty.EndRun(self.Party)
end

function BossRush.Start(party)
    BossRush.new(party):StartNextFight()
end

-- A member who quit the party, accepted another party's invite or left the game
function BossRush.OnPartyLeft(_, player)
    if runOf[player] then
        runOf[player]:RemovePlayer(player)
    end
end

local init = false
function BossRush.Init(createMatchCallback, startMatchCallback)
    if init then return end
    init = true

    createMatch = createMatchCallback
    startMatch = startMatchCallback

    BossRemote.OnServerEvent:Connect(function(player, action, choice)
        if action ~= "DoctorRook" or not runOf[player] then return end

        runOf[player]:Choose(player, choice)
    end)
end

return BossRush
