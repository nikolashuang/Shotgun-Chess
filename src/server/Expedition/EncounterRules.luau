local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)

local EnemyConfig = ExpeditionConfig.Enemies
local Points = EnemyConfig.Points

-- Rolls a fresh enemy army from a point budget, different every battle
local EncounterRules = {}

local function GetKey(column, row)
    return column .. "," .. row
end

-- Where the ambushed King stands: KING_TILE on the 10x10 board, the same middle spot on a bigger co-op board
function EncounterRules.GetAmbushTile()
    local tile = ExpeditionConfig.Mystery.Ambush.KING_TILE
    local extra = (BoardConfig.SIZE - BoardConfig.DEFAULT_SIZE) // 2

    return tile[1] + extra, tile[2] + extra
end

-- Tiles RING_MIN to RING_MAX steps from the King (counting diagonals as one), nearest ring first, each ring shuffled
local function GetAmbushTiles(ambush, random)
    local king = {EncounterRules.GetAmbushTile()}
    local tiles = {}

    for distance = ambush.RING_MIN, ambush.RING_MAX do
        local ring = {}

        for column = king[1] - distance, king[1] + distance do
            for row = king[2] - distance, king[2] + distance do
                local isOnRing = math.max(math.abs(column - king[1]), math.abs(row - king[2])) == distance
                local isOnBoard = column >= 1 and column <= BoardConfig.SIZE and row >= 1 and row <= BoardConfig.SIZE

                if isOnRing and isOnBoard then
                    table.insert(ring, {column, row})
                end
            end
        end

        random:Shuffle(ring)
        table.move(ring, 1, #ring, #tiles + 1, tiles)
    end

    return tiles
end

-- Each major is picked by its MajorWeights share
local function PickMajor(random, options)
    local total = 0
    local weights = {}

    for i, pieceType in ipairs(options) do
        weights[i] = EnemyConfig.MajorWeights[pieceType] or 1
        total += weights[i]
    end

    local roll = random:NextNumber() * total

    for i, pieceType in ipairs(options) do
        roll -= weights[i]
        if roll <= 0 then return pieceType end
    end

    return options[#options]
end

-- kind is "Battle", "Elite" or "Boss"; returns a list of {Type, Column, Row}
-- settings: Pool (piece types the region fields), Ambush (Mystery.Ambush: the army surrounds the King instead of
-- lining the back rows), Taken (tiles already used, as {column, row}), NoMinimums (skip MinCount, for Siege waves),
-- ExtraPoints (added to every piece's cost, for buffed Siege waves)
function EncounterRules.Generate(points, kind, random, settings)
    random = random or Random.new()
    settings = settings or {}

    local pool = settings.Pool or {"Pawn", "Knight", "Bishop", "Rook"}
    -- The Fallen Knight's army fills with Fallen Pawns instead
    local pawnType = table.find(pool, "FallenPawn") and "FallenPawn" or "Pawn"
    local ambush = settings.Ambush
    local extraPoints = settings.ExtraPoints or 0

    local enemies = {}
    local taken = {}
    local counts = {}

    for _, tile in ipairs(settings.Taken or {}) do
        taken[GetKey(tile[1], tile[2])] = true
    end

    local function GetCost(pieceType)
        return Points[pieceType] + extraPoints
    end

    local function Place(pieceType, column, row)
        table.insert(enemies, {Type = pieceType, Column = column, Row = row})
        taken[GetKey(column, row)] = true
    end

    -- Elites and Bosses always field the Queen on her own tile, paid from the budget; the Boss King is free
    if kind == "Elite" or kind == "Boss" then
        Place("Queen", BoardConfig.Shift(EnemyConfig.QUEEN_TILE[1], EnemyConfig.QUEEN_TILE[2]))
        points -= GetCost("Queen")
    end

    if kind == "Boss" then
        Place("King", BoardConfig.Shift(EnemyConfig.KING_TILE[1], EnemyConfig.KING_TILE[2]))
    end

    -- Hold back a couple of pawns, spend most of the rest on the region's majors, then fill with pawns
    local hasPawns = table.find(pool, pawnType) ~= nil
    local reserved = hasPawns and EnemyConfig.RESERVED_PAWNS * GetCost(pawnType) or 0
    local spend = math.max(points - reserved, 0)
    local majors = {}

    -- A Guard Pawn wall joins in one piece the first time, then grows a Pawn at a time
    local function GetGroup(pieceType)
        return (counts[pieceType] or 0) == 0 and EnemyConfig.GroupSize[pieceType] or 1
    end

    local function CanBuy(pieceType)
        local group = GetGroup(pieceType)
        local cap = EnemyConfig.MaxCount[pieceType]

        return GetCost(pieceType) * group <= spend and (not cap or (counts[pieceType] or 0) + group <= cap)
    end

    local function Buy(pieceType)
        for _ = 1, GetGroup(pieceType) do
            table.insert(majors, pieceType)
            counts[pieceType] = (counts[pieceType] or 0) + 1
            spend -= GetCost(pieceType)
        end
    end

    -- Pieces every army of the region fields (King's Throne's two Regents) come first
    for _, pieceType in ipairs(pool) do
        local minimum = not settings.NoMinimums and EnemyConfig.MinCount[pieceType] or 0

        while (counts[pieceType] or 0) < minimum and CanBuy(pieceType) do
            Buy(pieceType)
        end
    end

    -- Once a Guard Pawn wall stands, it grows to its full size before anything else is bought
    local function HasWall()
        return (counts.GuardPawn or 0) > 0
    end

    while true do
        if HasWall() and CanBuy("GuardPawn") then
            Buy("GuardPawn")
            continue
        end

        local options = {}

        for _, pieceType in ipairs(pool) do
            local isMajor = pieceType ~= pawnType and pieceType ~= "Queen" and pieceType ~= "King"

            if isMajor and CanBuy(pieceType) then
                table.insert(options, pieceType)
            end
        end

        if #options == 0 then break end

        Buy(PickMajor(random, options))
    end

    -- Guard Pawns are Pawns, so a wall can also take the points held back for Pawns
    if HasWall() then
        spend += reserved
        reserved = 0

        while CanBuy("GuardPawn") do
            Buy("GuardPawn")
        end
    end

    local pawns = hasPawns and math.clamp((spend + reserved) // GetCost(pawnType), 0, EnemyConfig.MAX_PAWNS) or 0

    local free = {}

    if ambush then
        for _, tile in ipairs(GetAmbushTiles(ambush, random)) do
            if not taken[GetKey(tile[1], tile[2])] then
                table.insert(free, tile)
            end
        end
    else
        -- The same back rows on a bigger co-op board
        local firstRow = EnemyConfig.FIRST_ROW + BoardConfig.SIZE - BoardConfig.DEFAULT_SIZE

        for row = firstRow, BoardConfig.SIZE do
            for column = 1, BoardConfig.SIZE do
                if not taken[GetKey(column, row)] then
                    table.insert(free, {column, row})
                end
            end
        end

        random:Shuffle(free)
    end

    -- Takes the first free tile that passes the check
    local function TakeTile(check)
        for i, tile in ipairs(free) do
            if not check or check(tile) then
                table.remove(free, i)
                return tile
            end
        end

        return nil
    end

    -- In an ambush the pawns take the tiles above the King, where their forward attacks reach him
    local _, ambushRow = EncounterRules.GetAmbushTile()

    local function IsAboveKing(candidate)
        return ambush ~= nil and candidate[2] > ambushRow
    end

    -- Guard Pawns stand side by side in one row, as far forward as there's room for the whole wall
    local guards = counts.GuardPawn or 0

    if guards > 0 and not ambush then
        local firstRow = EnemyConfig.FIRST_ROW + BoardConfig.SIZE - BoardConfig.DEFAULT_SIZE
        local isFree = {}

        for _, tile in ipairs(free) do
            isFree[GetKey(tile[1], tile[2])] = true
        end

        for row = firstRow, BoardConfig.SIZE do
            local starts = {}

            for start = 1, BoardConfig.SIZE - guards + 1 do
                local fits = true

                for column = start, start + guards - 1 do
                    if not isFree[GetKey(column, row)] then
                        fits = false
                        break
                    end
                end

                if fits then table.insert(starts, start) end
            end

            if #starts > 0 then
                local start = starts[random:NextInteger(1, #starts)]

                for column = start, start + guards - 1 do
                    TakeTile(function(candidate)
                        return candidate[1] == column and candidate[2] == row
                    end)
                    Place("GuardPawn", column, row)
                end

                guards = 0
                break
            end
        end
    end

    -- Bishops alternate square colors so neither color is safe from them
    local bishops = 0
    -- Each Regent watches his own half of the board
    local regents = 0
    local half = BoardConfig.SIZE // 2

    for _, pieceType in ipairs(majors) do
        local tile = nil

        if pieceType == "GuardPawn" then
            -- Already standing in the wall
            if guards == 0 then continue end
            guards -= 1
        end

        if pieceType == "Regent" then
            local isLeft = regents % 2 == 0
            tile = TakeTile(function(candidate)
                return (candidate[1] <= half) == isLeft and not IsAboveKing(candidate)
            end)
            regents += 1
        end

        if pieceType == "Bishop" or pieceType == "FallenBishop" or pieceType == "ArcherBishop" then
            local color = bishops % 2
            tile = TakeTile(function(candidate)
                return (candidate[1] + candidate[2]) % 2 == color
            end)
            bishops += 1
        end

        tile = tile or TakeTile(function(candidate)
            return not IsAboveKing(candidate)
        end) or TakeTile()
        if not tile then break end

        Place(pieceType, tile[1], tile[2])
    end

    for _ = 1, pawns do
        local tile = ambush and TakeTile(IsAboveKing) or TakeTile()
        if not tile then break end

        Place(pawnType, tile[1], tile[2])
    end

    return enemies
end

return EncounterRules
