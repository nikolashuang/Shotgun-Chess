-- Enemies listed in the Armory's Index, in card order
-- Health, damage and movement are read from PieceConfig, PieceRules and ShotgunConfig, so only the text lives here
-- Piece is the sprite and rules to use; Outfit dresses a King in a class. Region ties a King to the Expedition region he
-- rules; Boss is his BossConfig entry, which his health and damage come from: Attacks lists {label, BossConfig key} for
-- the ones with a DAMAGE, and Moves is a piece he moves like instead of a King. Shoots marks a piece that can also fire
-- along any straight or diagonal line, up to its RANGE in PieceConfig, and Throws one that can reach every tile within
-- its THROW_RANGE
local IndexConfig = {
    -- Card slots shown in the grid; empty ones wait for enemies added later
    SLOTS = 28,

    Entries = {
        {Id = "Pawn", Name = "Pawn", Piece = "Pawn", Where = "Every battle",
            Notes = "Steps one tile forward and strikes the two tiles diagonally ahead. Becomes a Knight, Bishop or Rook if it reaches your back row."},
        {Id = "Knight", Name = "Knight", Piece = "Knight", Where = "Every battle",
            Notes = "Jumps in an L shape, straight over other pieces."},
        {Id = "Bishop", Name = "Bishop", Piece = "Bishop", Where = "Every battle",
            Notes = "Slides any distance diagonally until something is in the way."},
        {Id = "Rook", Name = "Rook", Piece = "Rook", Where = "Every battle",
            Notes = "Slides any distance in straight lines until something is in the way."},
        {Id = "Queen", Name = "Queen", Piece = "Queen", Where = "Elite Battles, Boss Battles, Siege",
            Notes = "Slides any distance in any direction. Guards every Elite Battle, and fights for the Monarch and the Reaper."},
        {Id = "Necromancer", Name = "Necromancer", Piece = "Necromancer", Where = "Gravehollow, Siege, Boss Rush",
            Notes = "Slides and strikes like a Rook. Raises a fallen ally within 3 tiles at half health instead of acting (3 turn cooldown, twice per battle). Can't raise Kings, Queens or other Necromancers."},
        {Id = "GraveKnight", Name = "Grave Knight", Piece = "GraveKnight", Where = "Gravehollow, Siege, Boss Rush",
            Notes = "Jumps and strikes like a Knight. Death's Grasp: grabs you from 2 tiles away and drags you next to him, into reach of his allies; it can't pull you through pieces (3 turn cooldown)."},
        {Id = "Regent", Name = "Regent", Piece = "Regent", Where = "King's Throne, Siege, Boss Rush",
            Notes = "Jumps and strikes like a Knight. Instead of attacking, rallies every ally around him: a 1 health shield for a turn and +1 damage. Only attacks when no ally is near. Two of them split the board between them."},
        {Id = "GuardPawn", Name = "Guard Pawn", Piece = "GuardPawn", Where = "King's Throne, Siege, Boss Rush",
            Notes = "Moves and strikes like a Pawn, often in a wall of three or more. Its shield takes hits from in front until its 4 health runs out; strike from the side or behind to get past it."},
        {Id = "ArcherBishop", Name = "Archer Bishop", Piece = "ArcherBishop", Shoots = true, Where = "Thorned Forest, Siege, Boss Rush",
            Notes = "Slides and strikes like a Bishop. Can instead loose an arrow in any straight or diagonal line at the first target within 4 tiles (3 turn cooldown)."},
        {Id = "ScoutPawn", Name = "Scout Pawn", Piece = "ScoutPawn", Where = "Thorned Forest, Siege, Boss Rush",
            Notes = "Moves and strikes like a Pawn. Every other turn hides a spike trap within 2 tiles of itself, up to 3 of its traps out at once. Anything of yours that steps on one, your King or your summons, takes 1 damage and breaks it."},
        {Id = "ProwlerRook", Name = "Prowler Rook", Piece = "ProwlerRook", Where = "Cliffside, Siege, Boss Rush",
            Notes = "Slides and strikes like a Rook, but hits harder and breaks easier. Invisible for 2 turns, then visible for 2. Your hits still land while he's hidden and make him flash, and striking gives him away early."},
        {Id = "SkirmisherPawn", Name = "Skirmisher Pawn", Piece = "SkirmisherPawn", Where = "Cliffside, Siege",
            Notes = "Steps and strikes on any of the 3 tiles in front of it. 40% chance to sidestep a shot from your gun, then can't dodge again for 2 turns. Keeps the Dodge if it promotes."},
        {Id = "SharpshooterKnight", Name = "Sharpshooter Knight", Piece = "SharpshooterKnight", Shoots = true, Where = "Outskirts, Siege, Boss Rush",
            Notes = "Jumps and strikes like a Knight, or fires its revolver at the first target along any straight or diagonal line within 3 tiles."},
        {Id = "DynamiterPawn", Name = "Dynamiter Pawn", Piece = "DynamiterPawn", Throws = true, Where = "Outskirts, Siege",
            Notes = "Moves and strikes like a Pawn. If you're within 4 tiles in any direction, throws 2 lit dynamites next to you or on you that blow up a turn later for 3 damage around each. You can't step into a blast area, only out of one (2 turn cooldown)."},
        {Id = "FallenKnight", Name = "Fallen Knight", Piece = "FallenKnight", Where = "Gravehollow: Fallen Knight",
            Notes = "Moves and strikes like both a King and a Knight. Beat him and he joins your Expedition."},
        {Id = "FallenPawn", Name = "Fallen Pawn", Piece = "FallenPawn", Where = "Gravehollow: Fallen Knight",
            Notes = "Fights beside the Fallen Knight. Steps and strikes 1 tile in any direction, like a King."},
        {Id = "FallenBishop", Name = "Fallen Bishop", Piece = "FallenBishop", Where = "Gravehollow: Fallen Knight",
            Notes = "Fights beside the Fallen Knight. Moves and strikes any distance diagonally, or 1 tile in any direction like a King."},
        {Id = "FallenRook", Name = "Fallen Rook", Piece = "FallenRook", Where = "Gravehollow: Fallen Knight",
            Notes = "Fights beside the Fallen Knight. Moves and strikes any distance in straight lines, or 1 tile in any direction like a King."},
        {Id = "MonarchKing", Name = "Monarch", Piece = "King", Outfit = "Monarch", Region = "KingsThrone", Boss = "Monarch",
            Attacks = {{"Scepter", "Scepter"}, {"King's Horn", "Horn"}},
            Notes = "Swings his scepter up to 2 tiles in any direction. Calls in formations, shields nearby pieces and orders attacks on marked tiles. King's Horn drops arrows on you 2 turns later. Badly hurt, he brings in a Queen and a shield."},
        {Id = "HunterKing", Name = "Hunter King", Piece = "King", Outfit = "Hunter", Region = "ThornedForest", Boss = "Hunter",
            Attacks = {{"Claws", "Claw"}, {"Bare Fangs", "Fangs"}},
            Notes = "Hides in bushes, and so can you (not in Siege). Lunges behind you in a straight line and leaves you Vulnerable, lays hidden traps that Cripple, and throws bolas that stun."},
        {Id = "BanditKing", Name = "Bandit King", Piece = "King", Outfit = "Outlaw", Region = "Cliffside", Boss = "Bandit",
            Attacks = {{"Stab", "Stab"}, {"Daggers", "Throw"}, {"Cripple", "Cripple"}},
            Notes = "Hits harder when you stand alone, and makes you Bleed. Hides in smoke, sends out harmless copies of himself, Cripples without warning and swings you round on his chain. Calls Prowler Rooks when hurt."},
        {Id = "GunslingerKing", Name = "Gunslinger King", Piece = "King", Outfit = "Gunslinger", Region = "Outskirts", Boss = "Gunslinger", Moves = "FallenKnight",
            Notes = "Rides like a King and a Knight. Fires in straight lines through everyone, throws dynamite, and his lasso Cripples you and drags you behind him. High Noon makes his guns hit you harder."},
        {Id = "ReaperKing", Name = "Reaper", Piece = "King", Outfit = "Reaper", Region = "Gravehollow", Boss = "Reaper",
            Attacks = {{"Slash", "Slash"}, {"Cleave", "Cleave"}},
            Notes = "Gathers souls from the dead and from the damage he deals you, then spends them on an undead army or to heal. Drags you in from 2 tiles away, and moves like any piece whose soul he uses up."},
    },

    -- The Effects page, in card order. Every one is shown from the start; the symbols are in IndexController
    Effects = {
        {Id = "Bleeding", Name = "Bleeding", From = "Knife Shotty, Ronin, Bandit King",
            Notes = "Loses 5% of max health per turn, never less than 1. Can stack turns."},
        {Id = "Crippled", Name = "Crippled", From = "Bandit King, Hunter King, Gunslinger King",
            Notes = "Only movement is restricted."},
        {Id = "Vulnerable", Name = "Vulnerable", From = "Hunter King",
            Notes = "Takes 25% more damage. Can stack turns."},
        {Id = "Stunned", Name = "Stunned", From = "Hunter, Hunter King",
            Notes = "Can't do anything, turn is automatically skipped."},
        {Id = "Poisoned", Name = "Poisoned", From = "Venomous Slugs (Siege)",
            Notes = "Deals damage equal to number of turns stacked."},
        {Id = "HighNoon", Name = "High Noon", From = "Gunslinger King",
            Notes = "Takes 25% more damage from the Gunslinger King's arsenal."},
        {Id = "Unyielding", Name = "Unyielding", From = "Monarch",
            Notes = "The next attack's damage is boosted by 50%."},
        {Id = "Shielded", Name = "Shielded", From = "Monarch, Ronin, Regents, some Artifacts",
            Notes = "The shield soaks up damage before health does."},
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
