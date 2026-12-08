-- Enemies listed in the Armory's Index, in card order
-- Health, damage and movement are read from PieceConfig, PieceRules and ShotgunConfig, so only the text lives here
-- Piece is the sprite and rules to use; Outfit dresses a King in a class; Region ties a King to the Expedition region he rules
local IndexConfig = {
    -- Card slots shown in the grid; empty ones wait for enemies added later
    SLOTS = 20,

    Entries = {
        {Id = "Pawn", Name = "Pawn", Piece = "Pawn", Where = "Every battle",
            Notes = "Steps one tile toward you and strikes diagonally. Becomes a Knight, Bishop or Rook if it reaches your back row."},
        {Id = "Knight", Name = "Knight", Piece = "Knight", Where = "Every battle",
            Notes = "Jumps in an L shape, straight over other pieces."},
        {Id = "Bishop", Name = "Bishop", Piece = "Bishop", Where = "Every battle",
            Notes = "Slides any distance diagonally until something is in the way."},
        {Id = "Rook", Name = "Rook", Piece = "Rook", Where = "Every battle",
            Notes = "Slides any distance in straight lines until something is in the way."},
        {Id = "Queen", Name = "Queen", Piece = "Queen", Where = "Elite and Boss Battles",
            Notes = "Slides any distance in any direction. Guards every Elite and Boss Battle."},
        {Id = "Necromancer", Name = "Necromancer", Piece = "Necromancer", Where = "Gravehollow",
            Notes = "Slides like a Rook. Raises a fallen ally within 3 tiles at half health instead of acting (3 turn cooldown, twice per battle). Can't raise Kings, Queens or other Necromancers."},
        {Id = "Regent", Name = "Regent", Piece = "Regent", Where = "King's Throne",
            Notes = "Jumps like a Knight. Instead of attacking, rallies every ally around him: a 1 health shield for a turn and +1 damage. Only attacks when no ally is near."},
        {Id = "FallenKnight", Name = "Fallen Knight", Piece = "FallenKnight", Where = "Gravehollow: Fallen Knight",
            Notes = "Moves and strikes like both a King and a Knight. Beat him and he joins your Expedition."},
        {Id = "FallenPawn", Name = "Fallen Pawn", Piece = "FallenPawn", Where = "Gravehollow: Fallen Knight",
            Notes = "Fights beside the Fallen Knight. Steps forward like a Pawn, or 1 tile in any direction like a King."},
        {Id = "FallenBishop", Name = "Fallen Bishop", Piece = "FallenBishop", Where = "Gravehollow: Fallen Knight",
            Notes = "Fights beside the Fallen Knight. Slides any distance diagonally, or steps 1 tile in any direction like a King."},
        {Id = "FallenRook", Name = "Fallen Rook", Piece = "FallenRook", Where = "Gravehollow: Fallen Knight",
            Notes = "Fights beside the Fallen Knight. Slides any distance in straight lines, or steps 1 tile in any direction like a King."},
        {Id = "MonarchKing", Name = "Monarch King", Piece = "King", Outfit = "Monarch", Region = "KingsThrone"},
        {Id = "HunterKing", Name = "Hunter King", Piece = "King", Outfit = "Hunter", Region = "ThornedForest"},
        {Id = "BanditKing", Name = "Bandit King", Piece = "King", Outfit = "Outlaw", Region = "Cliffside"},
        {Id = "GunslingerKing", Name = "Gunslinger King", Piece = "King", Outfit = "Gunslinger", Region = "Outskirts"},
        {Id = "ReaperKing", Name = "Reaper King", Piece = "King", Outfit = "Reaper", Region = "Gravehollow"},
    },
}

-- The Index entry a dead enemy piece unlocks, or nil if it has none; Kings are told apart by the class they fight with
function IndexConfig.GetEntryId(pieceType, className)
    for _, entry in ipairs(IndexConfig.Entries) do
        if entry.Piece == pieceType and (pieceType ~= "King" or entry.Outfit == className) then
            return entry.Id
        end
    end

    return nil
end

return IndexConfig
