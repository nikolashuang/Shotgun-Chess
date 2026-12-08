local PieceConfig = {
    Health = {
        King = 15,
        Pawn = 3,
        Knight = 5,
        Bishop = 5,
        Rook = 7,
        Queen = 9,
        -- Gravehollow Regional Encounter: fought once, then fights beside the King for the rest of the Expedition
        FallenKnight = 12,
        -- Fallen pieces have their normal piece's stats +2 health and +1 damage
        FallenPawn = 5,
        FallenBishop = 7,
        FallenRook = 9,
        -- Gravehollow Rook variant, already scaled for Act III
        Necromancer = 12,
        -- King's Throne Knight variant, already scaled for Act I
        Regent = 7,
        -- King's Throne Pawn variant
        GuardPawn = 4,
        -- Thorned Forest variants
        ArcherBishop = 5,
        ScoutPawn = 3,
        -- Regional Encounters: Deadman Walking's snipers can't be hurt, only stunned; Dangerous Payload's cart;
        -- Haunted Mansion's undead
        SniperBishop = 5,
        Payload = 30,
        Ghost = 4,
        Zombie = 8,
    },

    -- Damage a summoned piece deals when commanded onto an enemy
    Damage = {
        Pawn = 1,
        Knight = 3,
        Bishop = 3,
        Rook = 4,
        Queen = 5,
        FallenKnight = 5,
        FallenPawn = 2,
        FallenBishop = 4,
        FallenRook = 5,
        Necromancer = 3,
        Regent = 4,
        GuardPawn = 1,
        ArcherBishop = 3,
        ScoutPawn = 1,
        Ghost = 3,
        Zombie = 4,
    },

    -- Energy cost to summon
    Cost = {
        Pawn = 1,
        Knight = 2,
        Bishop = 2,
        Rook = 3,
        Queen = 6,
    },

    -- Most of a piece type a king can have active at once
    MaxActive = {
        Queen = 1,
    },

    -- Necromancers raise a fallen ally within RANGE tiles instead of acting, back on its death tile at HEALTH_SHARE
    -- of its max health (rounded up); each piece is raised once per battle
    Necromancer = {
        RANGE = 3,
        COOLDOWN = 3,
        MAX_RAISES = 2,
        HEALTH_SHARE = 0.5,
        NO_RAISE = {King = true, Queen = true, Necromancer = true},
    },

    -- Regents rally every ally within RANGE tiles (the 3x3 around them) instead of attacking: a SHIELD that lasts until
    -- the next enemy turn and DAMAGE added to their hits
    Regent = {
        RANGE = 1,
        SHIELD = 1,
        DAMAGE = 1,
    },

    -- Archer Bishops can loose an arrow along any straight or diagonal line (like a Queen) at the first unit within
    -- RANGE tiles, for their own damage, instead of attacking; COOLDOWN enemy turns before the next one
    ArcherBishop = {
        RANGE = 4,
        COOLDOWN = 3,
    },

    -- Scout Pawns hide a spike trap on a free tile within RANGE of themselves, as close to the player's King as they
    -- can, every other enemy turn; at most MAX_TRAPS hidden at once per Scout. Any white unit (King or summon)
    -- stepping on one takes DAMAGE and breaks it
    ScoutPawn = {
        RANGE = 2,
        COOLDOWN = 1,
        MAX_TRAPS = 3,
        DAMAGE = 1,
    },

    -- Pieces without their own sprite yet borrow another piece's, tinted
    SpriteStandIns = {
        SniperBishop = {Sprite = "Bishop", Tint = Color3.fromHex("C8644F")},
        Payload = {Sprite = "Rook", Tint = Color3.fromHex("D4A85A")},
        Ghost = {Sprite = "Pawn", Tint = Color3.fromHex("BFE8FF")},
        Zombie = {Sprite = "Pawn", Tint = Color3.fromHex("8FB86A")},
        -- A Knight in a red cloak, until he gets his own sprite
        Regent = {Sprite = "Knight", Tint = Color3.fromHex("D0503C")},
        GuardPawn = {Sprite = "Pawn", Tint = Color3.fromHex("A9B4C2")},
        ArcherBishop = {Sprite = "Bishop", Tint = Color3.fromHex("7FA35B")},
        ScoutPawn = {Sprite = "Pawn", Tint = Color3.fromHex("B39B5E")},
    },

    SUMMONABLE = {"Pawn", "Knight", "Bishop", "Rook", "Queen"},

    -- Singleplayer enemy pawns that reach the player's back row become one of these, by weight
    PROMOTIONS = {
        {Type = "Knight", Weight = 40},
        {Type = "Bishop", Weight = 40},
        {Type = "Rook", Weight = 20},
    },
}

return PieceConfig
