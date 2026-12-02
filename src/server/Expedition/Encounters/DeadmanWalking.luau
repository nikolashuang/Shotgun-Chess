local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)

local Config = ExpeditionConfig.Exclusives.DeadmanWalking

-- Cliffside Regional Encounter: the King crosses a narrow cliff path to the far end while Sniper Bishops on the
-- board's edges mark path tiles each enemy turn and fire on them the next. Summoned Rooks and Queens can stun them
-- Co-op: the path is one 2-wide lane per King on the bigger board, there are two snipers per King (each aims at
-- one King), and every King still standing has to reach the far end
local DeadmanWalking = {}
DeadmanWalking.__index = DeadmanWalking

local LANE_WIDTH = #Config.PATH_COLUMNS
-- Two for a solo King, and two more for every player who joins
local SNIPERS_PER_KING = 2

-- The path's columns, centred on the board: one lane per King
local function GetPathColumns(kings)
    local width = LANE_WIDTH * kings
    local first = Config.PATH_COLUMNS[1] + (BoardConfig.SIZE - BoardConfig.DEFAULT_SIZE) // 2 - LANE_WIDTH * (kings - 1) // 2
    local columns = {}

    for column = first, first + width - 1 do
        table.insert(columns, column)
    end

    return columns
end

-- Snipers alternate between the two edges, each on its own random row
function DeadmanWalking.GetEnemies(run)
    local random = Random.new()
    local enemies = {}
    local rows = {}
    local count = run.PartySize or 1
    local extra = BoardConfig.SIZE - BoardConfig.DEFAULT_SIZE

    for row = Config.SNIPER_ROWS[1], Config.SNIPER_ROWS[2] + extra do
        table.insert(rows, row)
    end

    random:Shuffle(rows)

    for index = 1, SNIPERS_PER_KING * count do
        local edge = Config.SNIPER_COLUMNS[(index - 1) % 2 + 1]

        table.insert(enemies, {
            Type = "SniperBishop",
            Column = edge == 1 and 1 or BoardConfig.SIZE,
            Row = rows[index],
            MaxHealth = PieceConfig.Health.SniperBishop,
            DamageBonus = 0,
        })
    end

    return enemies
end

function DeadmanWalking.new(_, kings)
    local self = setmetatable({}, DeadmanWalking)

    kings = kings or 1

    self.Path = GetPathColumns(kings)
    -- Each King starts at the near end of his own lane
    self.KingTiles = {}

    for index = 1, kings do
        table.insert(self.KingTiles, {self.Path[(index - 1) * LANE_WIDTH + 1], Config.KING_TILE[2]})
    end

    self.Summonable = Config.SUMMONABLE
    -- Path tiles the snipers will fire on next enemy turn, as {Column, Row, SniperId}
    self.Marks = {}
    -- King -> whether his last volley was a pin
    self.WasPinned = {}
    self.Match = nil
    self.Random = Random.new()

    return self
end

function DeadmanWalking:IsPath(column)
    return table.find(self.Path, column) ~= nil
end

function DeadmanWalking:CanKingEnter(_, column)
    return self:IsPath(column)
end

-- Summons land on the path too, never out on the cliff
function DeadmanWalking:CanSummonAt(_, column)
    return self:IsPath(column)
end

function DeadmanWalking:GetSnipers(match)
    local snipers = {}

    for _, piece in pairs(match.Pieces) do
        if piece.Type == "SniperBishop" then
            table.insert(snipers, piece)
        end
    end

    table.sort(snipers, function(a, b)
        return a.Id < b.Id
    end)

    return snipers
end

-- Kings still standing, in a fixed order so each keeps the same snipers
function DeadmanWalking:GetKings(match)
    local kings = {}

    for _, side in ipairs(match:GetStandingSides()) do
        table.insert(kings, side.King)
    end

    table.sort(kings, function(a, b)
        return (a.Id or 0) < (b.Id or 0)
    end)

    return kings
end

function DeadmanWalking:Setup(match)
    self.Match = match

    for _, sniper in ipairs(self:GetSnipers(match)) do
        sniper.isStatic = true
        sniper.isImmune = true
        sniper.StunOnHit = Config.STUN_TURNS
    end

    self:Aim(match)
end

local function HasMark(marks, column, row)
    for _, mark in ipairs(marks) do
        if mark.Column == column and mark.Row == row then return true end
    end

    return false
end

-- The path columns nearest the King, nearest first
function DeadmanWalking:GetNearColumns(king)
    local columns = table.clone(self.Path)

    table.sort(columns, function(a, b)
        local distanceA, distanceB = math.abs(a - king.Column), math.abs(b - king.Column)
        if distanceA ~= distanceB then return distanceA < distanceB end

        return a < b
    end)

    return columns
end

-- A pinning volley: the King's first sniper covers his row, the second the row ahead, leaving only the tiles
-- behind him safe unless a sniper is stunned
function DeadmanWalking:Pin(match, king, snipers, marks)
    local columns = self:GetNearColumns(king)

    for index, sniper in ipairs(snipers) do
        local row = king.Row + math.min(index, 2) - 1

        if not sniper:IsStunned() and BoardRules.IsOnBoard(king.Column, row) then
            for shot, column in ipairs(columns) do
                if shot > Config.MARKS_PER_SNIPER then break end
                table.insert(marks, {Column = column, Row = row, SniperId = sniper.Id})
            end
        end
    end

    -- Warn the players, unless stuns left nothing to pin him with
    if #marks > 0 then
        match:SendAll("BossAbility", marks[#marks].SniperId, "Pinned Down")
    end
end

-- One King's volley: his first sniper always marks where he stands, the others the rows ahead, so standing still or
-- walking straight in is punished. Sometimes they pin him down instead (see Pin)
function DeadmanWalking:AimAt(match, king, snipers, marks)
    local isPinned = king.Row > 1 and not self.WasPinned[king] and self.Random:NextNumber() < Config.PIN_CHANCE
    self.WasPinned[king] = isPinned

    if isPinned then
        self:Pin(match, king, snipers, marks)
        return
    end

    local near = {}
    local ahead = {}

    for row = king.Row - Config.MARK_BEHIND, king.Row + Config.MARK_AHEAD do
        for _, column in ipairs(self.Path) do
            if math.abs(column - king.Column) <= 1 and BoardRules.IsOnBoard(column, row) then
                local tile = {Column = column, Row = row}
                table.insert(row > king.Row and ahead or near, tile)
            end
        end
    end

    self.Random:Shuffle(near)
    self.Random:Shuffle(ahead)

    local function Take(list, sniper)
        for i, tile in ipairs(list) do
            if not HasMark(marks, tile.Column, tile.Row) then
                table.remove(list, i)
                table.insert(marks, {Column = tile.Column, Row = tile.Row, SniperId = sniper.Id})
                return
            end
        end
    end

    for index, sniper in ipairs(snipers) do
        if not sniper:IsStunned() then
            for shot = 1, Config.MARKS_PER_SNIPER do
                if index == 1 and shot == 1 then
                    if not HasMark(marks, king.Column, king.Row) then
                        table.insert(marks, {Column = king.Column, Row = king.Row, SniperId = sniper.Id})
                    end
                else
                    Take(index == 1 and near or ahead, sniper)
                end
            end
        end
    end
end

-- At least one tile the King can reach next turn (or his own) is always left safe; returns whether a mark was lifted
function DeadmanWalking:KeepEscape(match, king, marks)
    local reach = {{Column = king.Column, Row = king.Row}}

    for columnOffset = -1, 1 do
        for rowOffset = -1, 1 do
            local column, row = king.Column + columnOffset, king.Row + rowOffset

            if (columnOffset ~= 0 or rowOffset ~= 0) and BoardRules.IsOnBoard(column, row) and self:IsPath(column)
                and not match:IsOccupied(column, row) then
                table.insert(reach, {Column = column, Row = row})
            end
        end
    end

    for _, tile in ipairs(reach) do
        if not HasMark(marks, tile.Column, tile.Row) then return end
    end

    -- Every escape covered: lift the mark from one tile he can reach, never his own
    for i = #marks, 1, -1 do
        local mark = marks[i]
        local isOwn = mark.Column == king.Column and mark.Row == king.Row

        if not isOwn and HasMark(reach, mark.Column, mark.Row) then
            table.remove(marks, i)
            return
        end
    end
end

-- Snipers are dealt out between the Kings still standing; each King's snipers aim at him
function DeadmanWalking:Aim(match)
    local kings = self:GetKings(match)
    local snipers = self:GetSnipers(match)
    local marks = {}

    if #kings == 0 then
        self.Marks = marks
        return
    end

    for index, king in ipairs(kings) do
        local own = {}

        for sniperIndex, sniper in ipairs(snipers) do
            if (sniperIndex - 1) % #kings + 1 == index then
                table.insert(own, sniper)
            end
        end

        self:AimAt(match, king, own, marks)
    end

    for _, king in ipairs(kings) do
        self:KeepEscape(match, king, marks)
    end

    self.Marks = marks
end

-- A sniper stunned since it took aim drops its marks
function DeadmanWalking:IsLive(match, mark)
    local sniper = match.Pieces[mark.SniperId]

    return sniper ~= nil and not sniper:IsStunned()
end

-- The marked tiles from last turn are shelled: whatever white unit stands there is hit, each sniper's shot drawn
-- from its own tile
function DeadmanWalking:Fire(match)
    local shots = {}

    for _, mark in ipairs(self.Marks) do
        if not self:IsLive(match, mark) then continue end

        local sniper = match.Pieces[mark.SniperId]
        shots[sniper] = shots[sniper] or {Pellets = {}, Tiles = {}, Damaged = {}}

        local shot = shots[sniper]
        table.insert(shot.Pellets, {X = mark.Column - 0.5, Y = mark.Row - 0.5})
        table.insert(shot.Tiles, {Column = mark.Column, Row = mark.Row})

        -- The Bandit's smoke (Conceal) shields whatever stands inside it, like any other enemy attack
        local health, targetId = nil, nil

        if match:RollHit(mark.Column, mark.Row) then
            health, targetId = match:DamageWhiteTile(mark.Column, mark.Row, Config.SNIPER_DAMAGE)
        end

        if health then
            table.insert(shot.Damaged, {Id = targetId, Column = mark.Column, Row = mark.Row, Health = health})
        end
    end

    for sniper, shot in pairs(shots) do
        match:SendAll("EnemyShotFired", sniper.Id, shot.Pellets, shot.Tiles, shot.Damaged)
    end
end

-- Snipers stunned during the player's turn are still stunned here, so they skip this volley and the next aim
function DeadmanWalking:OnEnemyTurn(match)
    self:Fire(match)
    self:Aim(match)
    match:SendTerrain()
end

-- Won once every King still standing has reached the far end
function DeadmanWalking:CheckResult(match)
    local kings = self:GetKings(match)
    if #kings == 0 then return nil end

    for _, king in ipairs(kings) do
        if king.Row < BoardConfig.SIZE then return nil end
    end

    return "Victory"
end

function DeadmanWalking:GetTerrain()
    local tiles = {}

    for row = 1, BoardConfig.SIZE do
        for column = 1, BoardConfig.SIZE do
            if not self:IsPath(column) then
                table.insert(tiles, {column, row, "Cliff"})
            elseif row == BoardConfig.SIZE then
                table.insert(tiles, {column, row, "Goal"})
            end
        end
    end

    -- Snipers in a fixed order, so each mark names the sniper shooting it by its index here
    local snipers = {}
    local sniperIndex = {}

    for index, sniper in ipairs(self:GetSnipers(self.Match)) do
        table.insert(snipers, {sniper.Column, sniper.Row, sniper:IsStunned()})
        sniperIndex[sniper.Id] = index
    end

    local marks = {}

    for _, mark in ipairs(self.Marks) do
        if self:IsLive(self.Match, mark) then
            table.insert(marks, {mark.Column, mark.Row, sniperIndex[mark.SniperId]})
        end
    end

    return {
        Tiles = tiles,
        Marks = marks,
        Snipers = snipers,
        Summonable = self.Summonable,
        SummonOnPath = true,
    }
end

return DeadmanWalking
