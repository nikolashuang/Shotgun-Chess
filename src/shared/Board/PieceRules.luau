local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)

local ORTHOGONAL = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
local DIAGONAL = {{1, 1}, {1, -1}, {-1, 1}, {-1, -1}}
local KNIGHT = {{1, 2}, {2, 1}, {2, -1}, {1, -2}, {-1, -2}, {-2, -1}, {-2, 1}, {-1, 2}}
local KING = table.move(DIAGONAL, 1, #DIAGONAL, #ORTHOGONAL + 1, table.clone(ORTHOGONAL))

-- Haunted Mansion: Ghosts drift up to 2 tiles in a straight line, passing through walls and pieces on the way;
-- Zombies shamble one tile like a King (every other turn, see HauntedMansion)
local GHOST = {}
for _, direction in ipairs(KING) do
    table.insert(GHOST, direction)
    table.insert(GHOST, {direction[1] * 2, direction[2] * 2})
end

local STEPS = {
    Ghost = GHOST,
    Zombie = KING,
    -- Knight variants jump like a Knight (King's Throne, Gravehollow, Outskirts)
    Regent = KNIGHT,
    GraveKnight = KNIGHT,
    SharpshooterKnight = KNIGHT,
}

-- Pawn variants step forward and strike diagonally like a Pawn
local PAWNS = {Pawn = true, FallenPawn = true, GuardPawn = true, ScoutPawn = true, DynamiterPawn = true}

-- Cliffside's Skirmisher Pawn moves and strikes on any of the 3 tiles in front of it
local SKIRMISHERS = {SkirmisherPawn = true}

-- Knight-moving pieces leap over traps on the way
local JUMPERS = {Knight = true, Regent = true, GraveKnight = true, SharpshooterKnight = true}

local SLIDES = {
    Rook = ORTHOGONAL,
    -- Rook variants (Gravehollow, Cliffside)
    Necromancer = ORTHOGONAL,
    ProwlerRook = ORTHOGONAL,
    Bishop = DIAGONAL,
    -- Thorned Forest's Bishop variant
    ArcherBishop = DIAGONAL,
    -- The Fallen Knight's army
    FallenRook = ORTHOGONAL,
    FallenBishop = DIAGONAL,
    Queen = table.move(DIAGONAL, 1, #DIAGONAL, #ORTHOGONAL + 1, table.clone(ORTHOGONAL)),
}

-- Every Fallen piece also steps 1 tile in any direction like a King, on top of its own movement
local KING_STEPPERS = {FallenPawn = true, FallenBishop = true, FallenRook = true}

local PieceRules = {}

-- Whether a piece standing on pieceColumn, pieceRow covers the tile; only the Altar of Carnage covers more than its own
function PieceRules.CoversTile(pieceType, pieceColumn, pieceRow, column, row)
    if pieceColumn == column and pieceRow == row then return true end

    local footprint = PieceConfig.FOOTPRINT[pieceType]
    return footprint ~= nil and BoardRules.GetDistance(pieceColumn, pieceRow, column, row) <= footprint
end

-- Pieces covering several tiles are never captured: nobody takes their place when they fall
function PieceRules.IsWide(pieceType)
    return PieceConfig.FOOTPRINT[pieceType] ~= nil
end

function PieceRules.IsPawn(pieceType)
    return PAWNS[pieceType] == true
end

-- Enemy pieces that promote on the player's back row (Fallen Pawns never do)
function PieceRules.CanPromote(pieceType)
    return (PAWNS[pieceType] or SKIRMISHERS[pieceType]) == true and pieceType ~= "FallenPawn"
end

function PieceRules.IsJumper(pieceType)
    return JUMPERS[pieceType] == true
end

function PieceRules.IsSlider(pieceType)
    return SLIDES[pieceType] ~= nil
end

function PieceRules.GetForward(team)
    return team == "White" and 1 or -1
end

-- isBlocked(column, row) returns true for any occupied tile
function PieceRules.GetMoves(pieceType, team, column, row, isBlocked)
    local moves = {}

    local function TryAdd(toColumn, toRow)
        if not BoardRules.IsOnBoard(toColumn, toRow) then return false end
        if isBlocked(toColumn, toRow) then return false end

        table.insert(moves, {Column = toColumn, Row = toRow})
        return true
    end

    if PAWNS[pieceType] then
        TryAdd(column, row + PieceRules.GetForward(team))
    elseif SKIRMISHERS[pieceType] then
        local forward = PieceRules.GetForward(team)

        for deltaColumn = -1, 1 do
            TryAdd(column + deltaColumn, row + forward)
        end
    elseif pieceType == "Knight" then
        for _, offset in pairs(KNIGHT) do
            TryAdd(column + offset[1], row + offset[2])
        end
    elseif pieceType == "FallenKnight" then
        for _, offset in pairs(KNIGHT) do
            TryAdd(column + offset[1], row + offset[2])
        end

        for _, offset in pairs(KING) do
            TryAdd(column + offset[1], row + offset[2])
        end
    elseif pieceType == "King" then
        for _, offset in pairs(KING) do
            TryAdd(column + offset[1], row + offset[2])
        end
    elseif STEPS[pieceType] then
        for _, offset in pairs(STEPS[pieceType]) do
            TryAdd(column + offset[1], row + offset[2])
        end
    elseif SLIDES[pieceType] then
        for _, direction in pairs(SLIDES[pieceType]) do
            local toColumn = column + direction[1]
            local toRow = row + direction[2]

            while TryAdd(toColumn, toRow) do
                toColumn += direction[1]
                toRow += direction[2]
            end
        end
    end

    if KING_STEPPERS[pieceType] then
        for _, offset in pairs(KING) do
            local toColumn, toRow = column + offset[1], row + offset[2]
            local isListed = false

            for _, move in ipairs(moves) do
                if move.Column == toColumn and move.Row == toRow then
                    isListed = true
                    break
                end
            end

            if not isListed then TryAdd(toColumn, toRow) end
        end
    end

    return moves
end

-- Enemy tiles a piece can attack, using chess capture rules
-- isEnemy(column, row) returns true for tiles holding an enemy piece
function PieceRules.GetAttacks(pieceType, team, column, row, isBlocked, isEnemy)
    local attacks = {}

    local function TryAttack(toColumn, toRow)
        if not BoardRules.IsOnBoard(toColumn, toRow) then return end
        if not isEnemy(toColumn, toRow) then return end

        table.insert(attacks, {Column = toColumn, Row = toRow})
    end

    if PAWNS[pieceType] then
        local forward = PieceRules.GetForward(team)
        TryAttack(column - 1, row + forward)
        TryAttack(column + 1, row + forward)
    elseif SKIRMISHERS[pieceType] then
        local forward = PieceRules.GetForward(team)

        for deltaColumn = -1, 1 do
            TryAttack(column + deltaColumn, row + forward)
        end
    elseif pieceType == "Knight" then
        for _, offset in pairs(KNIGHT) do
            TryAttack(column + offset[1], row + offset[2])
        end
    elseif pieceType == "FallenKnight" then
        for _, offset in pairs(KNIGHT) do
            TryAttack(column + offset[1], row + offset[2])
        end

        for _, offset in pairs(KING) do
            TryAttack(column + offset[1], row + offset[2])
        end
    elseif STEPS[pieceType] then
        for _, offset in pairs(STEPS[pieceType]) do
            TryAttack(column + offset[1], row + offset[2])
        end
    elseif SLIDES[pieceType] then
        -- Sliding pieces can only hit the first piece in each direction
        for _, direction in pairs(SLIDES[pieceType]) do
            local toColumn = column + direction[1]
            local toRow = row + direction[2]

            while BoardRules.IsOnBoard(toColumn, toRow) and not isBlocked(toColumn, toRow) do
                toColumn += direction[1]
                toRow += direction[2]
            end

            TryAttack(toColumn, toRow)
        end
    end

    if KING_STEPPERS[pieceType] then
        for _, offset in pairs(KING) do
            local toColumn, toRow = column + offset[1], row + offset[2]
            local isListed = false

            for _, attack in ipairs(attacks) do
                if attack.Column == toColumn and attack.Row == toRow then
                    isListed = true
                    break
                end
            end

            if not isListed then TryAttack(toColumn, toRow) end
        end
    end

    return attacks
end

function PieceRules.IsValidAttack(pieceType, team, column, row, toColumn, toRow, isBlocked, isEnemy)
    for _, attack in pairs(PieceRules.GetAttacks(pieceType, team, column, row, isBlocked, isEnemy)) do
        if attack.Column == toColumn and attack.Row == toRow then return true end
    end

    return false
end

-- A Guard Pawn's shield faces the way it marches: hits from any tile in front of it are blocked while it has health
function PieceRules.IsShieldBlocked(pieceType, team, row, fromRow, shieldHealth)
    if pieceType ~= "GuardPawn" then return false end
    if (shieldHealth or 0) <= 0 then return false end

    return (fromRow - row) * PieceRules.GetForward(team) > 0
end

function PieceRules.IsValidMove(pieceType, team, column, row, toColumn, toRow, isBlocked)
    for _, move in pairs(PieceRules.GetMoves(pieceType, team, column, row, isBlocked)) do
        if move.Column == toColumn and move.Row == toRow then return true end
    end

    return false
end

return PieceRules
