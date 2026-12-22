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
        -- Gravehollow Knight variant
        GraveKnight = 10,
        -- Cliffside variants
        ProwlerRook = 5,
        SkirmisherPawn = 3,
        -- Outskirts variants
        SharpshooterKnight = 5,
        DynamiterPawn = 3,
        -- Regional Encounters: Deadman Walking's snipers can't be hurt, only stunned; Dangerous Payload's cart;
        -- Haunted Mansion's undead
        SniperBishop = 5,
        Payload = 30,
        Ghost = 4,
        Zombie = 8,
        -- Siege barriers in front of the base
        HeavyBarrier = 25,
        LightBarrier = 10,
        SpikedBarrier = 15,
        DetonateBarrier = 15,
        BallistaBarrier = 20,
        -- The Disgraced One's Altar of Carnage (dev class)
        Altar = 20,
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
        GraveKnight = 4,
        ProwlerRook = 5,
        SkirmisherPawn = 2,
        SharpshooterKnight = 3,
        DynamiterPawn = 3,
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

    -- A Guard Pawn's shield takes hits from in front of it until its SHIELD health runs out; the hit that breaks it is
    -- absorbed whole
    GuardPawn = {
        SHIELD = 4,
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
        CALLOUT = "Snipe",
    },

    -- Sharpshooter Knights fire a revolver the same way: the first unit down any straight or diagonal line within
    -- RANGE, instead of attacking like a Knight, with no cooldown
    SharpshooterKnight = {
        RANGE = 3,
        COOLDOWN = 0,
        CALLOUT = "Shots Fired!",
    },

    -- Grave Knights grab the player's King from within RANGE tiles at the start of the enemy turn and drag him in a
    -- straight line until he's next to them (stopping at anything in the way), then sit the turn out; COOLDOWN enemy
    -- turns before the next grab. They only grab when another enemy piece could strike the tile he's dragged to
    GraveKnight = {
        RANGE = 3,
        COOLDOWN = 3,
        -- Seconds the claw takes to grab the King and drag him in; the other enemies wait for it
        GRASP_TIME = 2.2,
    },

    -- Prowler Rooks turn invisible for STEALTH_TURNS of the player's turns, then stay visible for COOLDOWN turns
    -- before the next Stealth. Attacking reveals them early; hits still land on them while they're hidden
    ProwlerRook = {
        STEALTH_TURNS = 2,
        COOLDOWN = 2,
    },

    -- Skirmisher Pawns sidestep a shot from the King's gun (not the knife) with DODGE_CHANCE, then can't dodge again
    -- for COOLDOWN turns. They keep the Dodge when they promote
    SkirmisherPawn = {
        DODGE_CHANCE = 0.4,
        COOLDOWN = 2,
    },

    -- Dynamiter Pawns throw STICKS lit dynamites onto free tiles within 1 of a King no further than THROW_RANGE away,
    -- one of them on the King's own tile ON_KING_CHANCE of the time. They go off at the start of the next enemy turn,
    -- hitting every white unit within BLAST tiles for the Pawn's damage; a King can't step into a blast area from
    -- outside it. Throwing is the Pawn's whole turn, then COOLDOWN turns before the next throw
    DynamiterPawn = {
        STICKS = 2,
        THROW_RANGE = 4,
        ON_KING_CHANCE = 0.25,
        BLAST = 1,
        COOLDOWN = 2,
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
        SniperBishop = {Sprite = "Bishop", Tint = Color3.fromHex("7C8DA6")},
        SniperBishopAimLeft = {Sprite = "Bishop", Tint = Color3.fromHex("7C8DA6")},
        Payload = {Sprite = "Rook", Tint = Color3.fromHex("D4A85A")},
        Ghost = {Sprite = "Pawn", Tint = Color3.fromHex("BFE8FF")},
        Zombie = {Sprite = "Pawn", Tint = Color3.fromHex("8FB86A")},
        -- A Knight in a red cloak, until he gets his own sprite
        Regent = {Sprite = "Knight", Tint = Color3.fromHex("D0503C")},
        GuardPawn = {Sprite = "Pawn", Tint = Color3.fromHex("D0503C")},
        ArcherBishop = {Sprite = "Bishop", Tint = Color3.fromHex("7FA35B")},
        ScoutPawn = {Sprite = "Pawn", Tint = Color3.fromHex("7FA35B")},
        GraveKnight = {Sprite = "Knight", Tint = Color3.fromHex("9B7BC9")},
        ProwlerRook = {Sprite = "Rook", Tint = Color3.fromHex("7C8DA6")},
        SkirmisherPawn = {Sprite = "Pawn", Tint = Color3.fromHex("7C8DA6")},
        SharpshooterKnight = {Sprite = "Knight", Tint = Color3.fromHex("D8B98A")},
        DynamiterPawn = {Sprite = "Pawn", Tint = Color3.fromHex("D8B98A")},
    },

    -- Pieces bigger than one tile: tiles covered out from their own, so 1 is a 3x3
    FOOTPRINT = {
        Altar = 1,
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
