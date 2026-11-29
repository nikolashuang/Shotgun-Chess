local BoardConfig = {
    -- Size of the board in play: 10 normally, bigger in co-op Expeditions. Every match sets it whenever it runs
    -- (MatchClass:UseBoard), and the client sets it when a match starts
    SIZE = 10,
    DEFAULT_SIZE = 10,
    COLUMNS = "ABCDEFGHIJKLMNOP",

    KING_START_COLUMN = 5,
    KING_START_ROW = 1,

    -- Max tile distance from the king when summoning
    SUMMON_RANGE = 1,
}

-- Tiles laid out for the 10x10 board are moved to the same spot on a bigger one: columns stay centred and rows
-- count from the near (row 1) or far (row 10) edge, whichever is closer
function BoardConfig.Shift(column, row)
    local extra = BoardConfig.SIZE - BoardConfig.DEFAULT_SIZE
    if extra == 0 then return column, row end

    local half = BoardConfig.DEFAULT_SIZE / 2
    local newRow = row > half and row + extra or row

    return column + extra // 2, newRow
end

return BoardConfig
