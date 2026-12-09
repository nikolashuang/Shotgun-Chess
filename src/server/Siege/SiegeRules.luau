local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local EncounterRules = require(ServerScriptService.Expedition.EncounterRules)
local BossAbilityService = require(ServerScriptService.AI.BossAbilityService)

local Points = ExpeditionConfig.Enemies.Points

-- The match rules for a Siege run (MatchClass.Rules): the base and its barriers, waves on a timer, the turn timer,
-- respawns, the shared shells and the supply room
local SiegeRules = {}
SiegeRules.__index = SiegeRules

-- Enemies march on the base row rather than the King
SiegeRules.AdvanceRow = SiegeConfig.BASE_ROW

function SiegeRules.new()
    local self = setmetatable({}, SiegeRules)

    self.Random = Random.new()
    self.Wave = 1
    self.Bosses = 0
    self.BaseHealth = SiegeConfig.BASE_HEALTH
    self.Shells = SiegeConfig.TEAM_SHELLS
    -- Doctor Rook's healing items, shared by the team
    self.Stock = table.clone(SiegeConfig.START_STOCK)
    self.NextWaveAt = 0
    self.TurnEndsAt = 0
    self.KingTiles = {SiegeConfig.KING_TILE}
    -- By side: shells in the King's bag, Silver earned, respawns left, and his own healing items
    self.Kings = {}

    return self
end

function SiegeRules:GetKing(side)
    local king = self.Kings[side]

    if not king then
        -- Each King fills his bag from the team's shells
        local bag = math.min(SiegeConfig.BAG_SIZE, self.Shells)
        self.Shells -= bag
        king = {Bag = bag, Silver = 0, Respawns = SiegeConfig.RESPAWNS, Inventory = {}}

        for _, name in ipairs(SiegeConfig.ITEM_ORDER) do
            king.Inventory[name] = 0
        end

        self.Kings[side] = king
    end

    return king
end

--WAVES--

local function GetTaken(match)
    local taken = {}

    if not match then return taken end

    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            if match:IsOccupied(column, row) then
                table.insert(taken, {column, row})
            end
        end
    end

    return taken
end

-- Free tiles on the far rows, nearest the back edge first, for the wave's Queens and boss King
local function TakeBackTile(taken)
    local isTaken = {}

    for _, tile in ipairs(taken) do
        isTaken[tile[1] * 100 + tile[2]] = true
    end

    for row = BoardConfig.SIZE, ExpeditionConfig.Enemies.FIRST_ROW, -1 do
        for _, column in ipairs({5, 6, 4, 7, 3, 8, 2, 9, 1, 10}) do
            if not isTaken[column * 100 + row] then
                table.insert(taken, {column, row})
                return column, row
            end
        end
    end

    return nil
end

-- {Type, Column, Row, Class, MaxHealth} for every piece of the wave; match is nil for the first wave
function SiegeRules:RollWave(wave, match)
    local taken = GetTaken(match)
    local extras = {}

    if SiegeConfig.IsBossWave(wave) then
        local column, row = TakeBackTile(taken)

        if column then
            local classes = SiegeConfig.BOSS_CLASSES
            table.insert(extras, {
                Type = "King",
                Column = column,
                Row = row,
                Class = classes[self.Random:NextInteger(1, #classes)],
                MaxHealth = SiegeConfig.BOSS_HEALTH + SiegeConfig.BOSS_HEALTH_PER_BOSS * self.Bosses,
            })
            self.Bosses += 1
        end
    elseif SiegeConfig.IsEliteWave(wave) then
        local queens = wave >= SiegeConfig.TWO_QUEENS_FROM and 2 or 1

        for _ = 1, queens do
            local column, row = TakeBackTile(taken)
            if column then
                table.insert(extras, {Type = "Queen", Column = column, Row = row})
            end
        end
    end

    local enemies = EncounterRules.Generate(SiegeConfig.GetWavePoints(wave), "Battle", self.Random, {
        Pool = SiegeConfig.GetPool(wave),
        Taken = taken,
        -- Siege waves only field Regents when they're rolled, not a pair in every wave
        NoMinimums = true,
    })

    table.move(extras, 1, #extras, #enemies + 1, enemies)

    return enemies
end

function SiegeRules:GetFirstWave()
    return self:RollWave(1, nil)
end

function SiegeRules:SendWave(match)
    self.Wave += 1
    self.NextWaveAt = time() + SiegeConfig.WAVE_TIME

    for _, enemy in ipairs(self:RollWave(self.Wave, match)) do
        local stats = enemy.MaxHealth and {MaxHealth = enemy.MaxHealth} or nil
        local piece = match:AddPiece(enemy.Type, "Black", enemy.Column, enemy.Row, nil, nil, enemy.Class, stats)
        -- They arrive this enemy turn but only start acting on the next
        piece.isResting = true
    end

    -- A boss King brings his class's abilities with him
    if SiegeConfig.IsBossWave(self.Wave) then
        match.HasEnemyKing = true
        match.Boss = BossAbilityService.New(match)
    end

    local call = SiegeConfig.IsBossWave(self.Wave) and "Boss Wave %d" or SiegeConfig.IsEliteWave(self.Wave) and "Elite Wave %d" or "Wave %d"
    match:SendAll("SiegeCall", string.format(call, self.Wave))
end

--TURNS--

-- A turn the player sits on for TURN_TIME ends by itself, supply room included
function SiegeRules:StartTurnTimer(match)
    local turn = match.Turn
    self.TurnEndsAt = time() + SiegeConfig.TURN_TIME

    task.delay(SiegeConfig.TURN_TIME, function()
        if not match.isActive or match.Turn ~= turn or match.Phase ~= "PlayerTurn" then return end

        match:UseBoard()

        for _, side in ipairs(match:GetTeamSides("White")) do
            match:EndTurn(side)
        end
    end)
end

function SiegeRules:Setup(match)
    for _, layer in ipairs(SiegeConfig.Layout) do
        for _, column in ipairs(layer.Columns) do
            if not match:IsOccupied(column, layer.Row) then
                local barrier = match:AddPiece(layer.Type, "White", column, layer.Row)
                -- Barriers stand where they're built; nobody commands them
                barrier.isEscorted = true
                barrier.isStructure = true
            end
        end
    end

    for _, side in ipairs(match:GetTeamSides("White")) do
        self:GetKing(side)
    end

    self.NextWaveAt = time() + SiegeConfig.WAVE_TIME
    self:StartTurnTimer(match)
end

function SiegeRules:OnPlayerTurn(match)
    self:StartTurnTimer(match)
end

-- A new wave arrives once WAVE_TIME has passed, or as soon as the last one is wiped out
function SiegeRules:OnEnemyTurn(match)
    if time() >= self.NextWaveAt or match:CountTeam("Black") == 0 then
        self:SendWave(match)
    end
end

--BASE--

-- An enemy reaching the base row crashes into it for its remaining health, and is gone
function SiegeRules:OnBaseReached(match, piece)
    self.BaseHealth = math.max(self.BaseHealth - piece.Health, 0)
    match.Pieces[piece.Id] = nil

    if match.Boss and match.Boss.King == piece then
        match.Boss = nil
    end

    match:SendAll("PieceDamaged", piece.Id, 0)
    match:SendAll("SiegeCall", string.format("The base took %d damage!", piece.Health))
    match:SendTurnState()
end

function SiegeRules:CheckResult()
    if self.BaseHealth <= 0 then return "BaseFallen" end

    return nil
end

-- A fallen King gets back up beside the base while he has respawns left
function SiegeRules:Respawn(match, side)
    local king = self:GetKing(side)
    if king.Respawns <= 0 then return false end

    king.Respawns -= 1

    -- Off the board while the free tile is found, so his own body doesn't block his start tile
    side.King:SetTile(0, 0)
    local column, row = match:GetNearestFreeTile(SiegeConfig.KING_TILE[1], SiegeConfig.KING_TILE[2])
    side.King.Health = side.King.MaxHealth
    side.King:SetTile(column, row)

    match:SendKingMoved(side, "KingMoved")
    side:Send("KingHealed", side.King.Health)
    side:Send("SiegeCall", king.Respawns == 1 and "Respawned! 1 respawn left" or string.format("Respawned! %d respawns left", king.Respawns))
    match:SendTurnState()

    return true
end

function SiegeRules:IsZoneMove(fromRow, toRow)
    return SiegeConfig.IsInBaseZone(fromRow) or SiegeConfig.IsInBaseZone(toRow)
end

-- The base zone: an enemy move or attack that starts or lands in it only reaches 1 tile
function SiegeRules:AllowsEnemyMove(fromColumn, fromRow, toColumn, toRow)
    if not self:IsZoneMove(fromRow, toRow) then return true end

    return BoardRules.GetDistance(fromColumn, fromRow, toColumn, toRow) <= 1
end

--KILLS--

function SiegeRules:OnPieceKilled(match, piece, attacker)
    if piece.Team ~= "Black" or not attacker then return end

    local king = self:GetKing(attacker)
    local silver = piece.Type == "King" and SiegeConfig.BOSS_SILVER or (Points[piece.Type] or 1) * SiegeConfig.SILVER_PER_POINT
    king.Silver += silver

    if match.Boss and match.Boss.King == piece then
        match.Boss = nil
    end
end

--KING--

-- Walking through a Light Barrier: two tiles in a line with the barrier in the middle
function SiegeRules:CanPassThrough(match, king, column, row)
    if not BoardRules.IsOnBoard(column, row) or match:IsOccupied(column, row) then return false end

    local middle = SiegeConfig.GetPassThrough(king.Column, king.Row, column, row, function(checkColumn, checkRow)
        local piece = match:GetPieceAt(checkColumn, checkRow)
        return piece and piece.Type
    end)

    return middle ~= nil
end

function SiegeRules:OnKingMoved(match, side)
    if SiegeConfig.IsDoor(side.King.Column, side.King.Row) then
        side:Send("SupplyRoom", true)
    end
end

-- The gun loads from the King's bag; returns how many shells it gets
function SiegeRules:TakeShells(side, missing)
    local king = self:GetKing(side)
    local shells = math.min(missing, king.Bag)
    king.Bag -= shells

    return shells
end

--ACTIONS--

function SiegeRules:Repair(match, side, pieceId)
    if not match:CanAct(side, SiegeConfig.REPAIR_COST, "Repair") then return end

    local piece = match.Pieces[pieceId]
    if not piece or piece.Team ~= "White" or not SiegeConfig.IsBarrier(piece.Type) then return end
    if piece.Health >= piece.MaxHealth then return end
    if BoardRules.GetDistance(side.King.Column, side.King.Row, piece.Column, piece.Row) > SiegeConfig.REPAIR_RANGE then return end

    piece.Health = math.min(piece.Health + math.ceil(piece.MaxHealth * SiegeConfig.REPAIR_SHARE), piece.MaxHealth)
    match:SpendEnergy(side, SiegeConfig.REPAIR_COST, "Repair")
    match:SendAll("PieceRepaired", piece.Id, piece.Health)
    match:FinishEvent()
end

-- kind is "Ammo" (the Ammo Cabinet) or an item name (Doctor Rook hands one over); only from the supply room, during
-- the player's turn
function SiegeRules:Supply(match, side, kind)
    if not match:IsSideTurn(side) then return end
    if not SiegeConfig.IsDoor(side.King.Column, side.King.Row) then return end

    local state = self:GetKing(side)

    if kind == "Ammo" then
        local shells = math.min(SiegeConfig.BAG_SIZE - state.Bag, self.Shells)
        if shells <= 0 then return end

        state.Bag += shells
        self.Shells -= shells
    else
        local item = SiegeConfig.Items[kind]
        if not item or (self.Stock[kind] or 0) <= 0 or state.Inventory[kind] >= item.MAX_CARRIED then return end

        self.Stock[kind] -= 1
        state.Inventory[kind] += 1
    end

    match:SendTurnState()
end

-- Uses a healing item from the King's inventory, on the battlefield or in the supply room
function SiegeRules:UseItem(match, side, name)
    local item = SiegeConfig.Items[name]
    if not item then return end

    local state = self:GetKing(side)
    if state.Inventory[name] <= 0 then return end
    if not match:CanAct(side, item.Cost, name) then return end

    local king = side.King
    local cap = item.CAP and math.floor(king.MaxHealth * item.CAP) or king.MaxHealth
    if king.Health >= cap then return end

    local heal = item.HEAL and math.ceil(king.MaxHealth * item.HEAL) or king.MaxHealth
    king.Health = math.min(king.Health + heal, cap)
    state.Inventory[name] -= 1

    -- Items can be used more than once a turn while they last
    match:SpendEnergy(side, item.Cost, name)
    side.UsedActions[name] = nil

    side:Send("KingHealed", king.Health)
    match:FinishEvent()
end

--STATE--

function SiegeRules:GetState(match, side)
    local king = self:GetKing(side)

    return {
        Wave = self.Wave,
        BaseHealth = self.BaseHealth,
        BaseMaxHealth = SiegeConfig.BASE_HEALTH,
        WaveIn = math.max(math.ceil(self.NextWaveAt - time()), 0),
        TurnLeft = match.Phase == "PlayerTurn" and math.max(math.ceil(self.TurnEndsAt - time()), 0) or nil,
        Bag = king.Bag,
        Shells = self.Shells,
        Inventory = king.Inventory,
        Stock = self.Stock,
        Silver = king.Silver,
        Respawns = king.Respawns,
        OnDoor = SiegeConfig.IsDoor(side.King.Column, side.King.Row),
    }
end

-- The base row with the doors down to the supply room, and the base zone
function SiegeRules:GetTerrain()
    local tiles = {}

    -- The base zone in front of it, where enemies only move 1 tile
    for row = SiegeConfig.BASE_ROW + 1, SiegeConfig.BASE_ZONE_TOP do
        for column = 1, BoardConfig.SIZE do
            table.insert(tiles, {column, row, "BaseZone"})
        end
    end

    for column = 1, BoardConfig.SIZE do
        local row = SiegeConfig.BASE_ROW
        table.insert(tiles, {column, row, SiegeConfig.IsDoor(column, row) and "BaseDoor" or "Base"})
    end

    return {Tiles = tiles}
end

return SiegeRules
