-- Enemies listed in the Armory's Index, in card order
-- Health, damage and movement are read from PieceConfig, PieceRules and ShotgunConfig, so only the text lives here
-- Piece is the sprite and rules to use; Outfit dresses a King in a class; Region ties a King to the Expedition region he rules
local IndexConfig = {
    -- Card slots shown in the grid; empty ones wait for enemies added later
    SLOTS = 28,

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
        {Id = "GraveKnight", Name = "Grave Knight", Piece = "GraveKnight", Where = "Gravehollow",
            Notes = "Jumps and strikes like a Knight. Death's Grasp: grabs you from within 3 tiles and drags you next to him, into reach of his allies; it can't pull you through pieces (3 turn cooldown)."},
        {Id = "Regent", Name = "Regent", Piece = "Regent", Where = "King's Throne",
            Notes = "Jumps like a Knight. Instead of attacking, rallies every ally around him: a 1 health shield for a turn and +1 damage. Only attacks when no ally is near. Two of them split the board between them."},
        {Id = "GuardPawn", Name = "Guard Pawn", Piece = "GuardPawn", Where = "King's Throne",
            Notes = "Moves like a Pawn and marches in a wall of at least three. Its raised shield blocks every hit from in front; strike it from the side or from behind."},
        {Id = "ArcherBishop", Name = "Archer Bishop", Piece = "ArcherBishop", Where = "Thorned Forest",
            Notes = "Slides and strikes like a Bishop. Can instead loose an arrow in any straight or diagonal line at the first target within 4 tiles (3 turn cooldown)."},
        {Id = "ScoutPawn", Name = "Scout Pawn", Piece = "ScoutPawn", Where = "Thorned Forest",
            Notes = "Moves like a Pawn. Every other turn hides a spike trap near you, up to 3 of its traps out at once. Anything of yours that steps on one, your King or your summons, takes 1 damage and breaks it."},
        {Id = "ProwlerRook", Name = "Prowler Rook", Piece = "ProwlerRook", Where = "Cliffside",
            Notes = "Slides and strikes like a Rook. Turns invisible for 2 turns, then stays visible for 2. Your shots still land on him while he's hidden, and he gives himself away when he strikes."},
        {Id = "SkirmisherPawn", Name = "Skirmisher Pawn", Piece = "SkirmisherPawn", Where = "Cliffside",
            Notes = "Steps and strikes on any of the 3 tiles in front of it. 40% chance to sidestep a shot from your gun, then can't dodge again for 2 turns. Keeps the Dodge if it promotes."},
        {Id = "SharpshooterKnight", Name = "Sharpshooter Knight", Piece = "SharpshooterKnight", Where = "Outskirts",
            Notes = "Jumps and strikes like a Knight, or fires its revolver at the first target along any straight or diagonal line within 3 tiles."},
        {Id = "DynamiterPawn", Name = "Dynamiter Pawn", Piece = "DynamiterPawn", Where = "Outskirts",
            Notes = "Moves like a Pawn. Throws 2 lit dynamites next to you (sometimes right on you) that blow up a turn later for 3 damage around each. You can't step into a blast area, only out of one (2 turn cooldown)."},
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
