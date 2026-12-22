local PieceConfig = require(script.Parent.Parent.Board.PieceConfig)

-- Boss Events bosses. Formation offsets are {columns from the boss, rows toward the player}
local BossConfig = {
    -- Bosses the dev Boss Events list can start, in order
    ORDER = {"Monarch", "Reaper", "Bandit"},

    -- Bosses with an event running right now; the Boss Events screen lists only these for players
    ACTIVE = {},

    -- By the party's mode
    AI_RATING = {Normal = 2000, Elite = 2500},

    -- A fight can be started alone, unlike the other co-op modes
    MIN_PLAYERS = 1,
    -- Added to the boss's and his army's numbers for every player past the first; the board stays the same size
    SCALE_PER_PLAYER = 0.25,
    -- Columns from the usual starting tile, in party order
    KING_OFFSETS = {0, 1, -1, 2},

    -- The region whose AI weights the boss's army uses, unless the boss sets its own
    REGION = "KingsThrone",

    Monarch = {
        DisplayName = "The Monarch",
        Class = "Monarch",
        HEALTH = 20,
        -- Back row, the Expedition boss King's tile
        TILE = {6, 10},
        -- Most points of allied pieces on the board; Monarch himself doesn't count
        ARMY_LIMIT = 40,
        -- Phase 2 starts at or below this share of his health (7 of 20)
        PHASE_TWO_HEALTH = 0.35,

        Scepter = {
            DAMAGE = 4,
            PHASE_TWO_DAMAGE = 6,
        },

        -- Turn 1, then every 5 turns
        Decree = {
            FIRST_TURN = 1,
            EVERY = 5,
            FORMATIONS = {"RoyalGuards", "BishopArtillery", "RoyalEscort"},
        },

        Formations = {
            RoyalGuards = {
                DisplayName = "Royal Guards",
                Pieces = {
                    {"Rook", -1, 0}, {"Rook", 1, 0},
                    {"Regent", -2, 1}, {"Regent", 2, 1},
                },
            },
            BishopArtillery = {
                DisplayName = "Bishop Artillery",
                Pieces = {
                    {"Bishop", -2, 0}, {"Bishop", 2, 0},
                    {"Bishop", -2, 1}, {"Bishop", 2, 1},
                },
            },
            RoyalEscort = {
                DisplayName = "Royal Escort",
                Pieces = {
                    {"Knight", -1, 0}, {"Knight", 1, 0},
                    {"GuardPawn", -2, 1}, {"GuardPawn", -1, 1}, {"GuardPawn", 0, 1}, {"GuardPawn", 1, 1}, {"GuardPawn", 2, 1},
                },
            },
            MaidensPlan = {
                DisplayName = "Maiden's Plan",
                Pieces = {
                    {"Queen", -1, 0},
                    {"Knight", -2, 0}, {"Knight", 1, 0},
                    {"Bishop", -2, 1}, {"Bishop", 1, 1},
                },
            },
        },

        MaidensPlan = {
            SHIELD = 15,
            -- Enemy turns before what's left of the shield expires
            SHIELD_TURNS = 2,
        },

        Morale = {
            FIRST_TURN = 2,
            EVERY = 2,
            RANGE = 2,
            -- Flat SHIELD plus SHIELD_PERCENT of the piece's max health (rounded up)
            SHIELD = 2,
            SHIELD_PERCENT = 0.2,
            DAMAGE = 1,
        },

        -- Every turn, up to MAX_PIECES pieces mark the tiles around a King they could hit, and strike them next turn
        Judgement = {
            MAX_PIECES = 3,
        },

        Horn = {
            FIRST_TURN = 3,
            EVERY = 3,
            -- Tiles from the center: 1 makes a 3x3
            RADIUS = 1,
            -- Enemy turns until the arrows land
            TURNS = 2,
            DAMAGE = 6,
            PHASE_TWO_DAMAGE = 8,
        },

        Unyielding = {
            -- Casts when at least SHARE of his pieces are below LOW_HEALTH of their max health
            LOW_HEALTH = 0.35,
            SHARE = 0.5,
            COOLDOWN = 5,
            DAMAGE = 2,
            TURNS = 2,
            HEAL = 0.1,
        },
    },

    -- Damage, cooldowns, ranges and the heal are placeholders until they're balanced
    Reaper = {
        DisplayName = "The Reaper",
        Class = "Reaper",
        REGION = "Gravehollow",
        HEALTH = 50,
        TILE = {6, 10},
        -- Most points of allied pieces on the board; Reaper himself doesn't count
        ARMY_LIMIT = 50,
        -- A King counts for this many summons when he picks an attack
        KING_VALUE = 3,

        -- 50 points: {type, column, row}
        StartingArmy = {
            {"Necromancer", 3, 10}, {"Queen", 5, 10}, {"Queen", 7, 10}, {"Necromancer", 9, 10},
            {"GraveKnight", 4, 9}, {"GraveKnight", 8, 9},
            {"Pawn", 2, 8}, {"Pawn", 3, 8}, {"Pawn", 4, 8}, {"Pawn", 5, 8}, {"Pawn", 6, 8}, {"Pawn", 7, 8}, {"Pawn", 8, 8}, {"Pawn", 9, 8},
        },

        -- What each player past the first adds to it (63, 75, then 88 points)
        ExtraArmy = {
            {{"GraveKnight", 6, 9}, {"Rook", 10, 10}, {"Knight", 2, 9}},
            {{"Necromancer", 4, 10}, {"Rook", 2, 10}},
            {{"GraveKnight", 5, 9}, {"Rook", 8, 10}, {"Knight", 10, 9}},
        },

        SoulBar = {
            START = 0,
            MAX = 40,
            -- Per point of health his own attacks take from a player's King
            PER_DAMAGE = 1,
        },

        -- Souls are worth their piece's points
        Harvest = {
            RANGE = 2,
        },

        Undead = {
            -- Rounded to the nearest point
            HEALTH_SHARE = 0.8,
            -- Of the piece's points, when he absorbs its soul
            SOUL_SHARE = 0.5,
        },

        Resurrection = {
            POINTS = 40,
            -- Not cast when ARMY_LIMIT leaves room for less than this
            MIN_POINTS = 20,
            -- Max is per cast
            POOL = {
                {Type = "Queen", Weight = 1, Max = 1},
                {Type = "Rook", Weight = 2, Max = 2},
                {Type = "Necromancer", Weight = 2, Max = 2},
                {Type = "GraveKnight", Weight = 2, Max = 2},
                {Type = "Knight", Weight = 3, Max = 4},
                {Type = "Bishop", Weight = 3, Max = 4},
                {Type = "Pawn", Weight = 4, Max = math.huge},
            },
        },

        SoulConsumption = {
            HEAL = 15,
            -- Chosen over Resurrection at or below LOW_HEALTH of his max while he still has MIN_ARMY points of pieces
            LOW_HEALTH = 0.5,
            MIN_ARMY = 15,
        },

        -- Cooldowns are the enemy turns he waits before using it again
        Slash = {
            PATTERN = "DoubleBarrel",
            DAMAGE = 5,
        },

        Cleave = {
            -- Tiles from Reaper: 2 makes a 5x5
            RADIUS = 2,
            DAMAGE = 4,
            COOLDOWN = 3,
        },

        Grasp = {
            RANGE = 3,
            COOLDOWN = 3,
            -- Kings pulled at once
            MAX_TARGETS = 2,
        },

        Assimilate = {
            COOLDOWN = 3,
            -- What ending up within reach of a King is worth, against souls' points and damage he could take
            ATTACK_VALUE = 10,
            -- How much better than staying put the move has to be
            MIN_GAIN = 3,
        },
    },

    -- He fights alone until Backup. Values in AI are weights for choosing, not rules of the fight
    Bandit = {
        DisplayName = "The Bandit King",
        -- The Bandit class's key
        Class = "Outlaw",
        REGION = "Cliffside",
        HEALTH = 50,
        TILE = {6, 10},
        KING_VALUE = 3,

        -- Per turn, like the Knife Shotty's; doesn't grow with the party
        BLEED_DAMAGE = 1,

        Opportunist = {
            BONUS = 0.25,
            -- A target with no ally this close is isolated
            RADIUS = 2,
        },

        Stab = {
            DAMAGE = 5,
            RANGE = 3,
            BLEED_TURNS = 3,
        },

        -- Falls off with distance like the shotgun whose spread it uses
        Throw = {
            PATTERN = "Pump",
            DAMAGE = 4,
            BLEED_TURNS = 2,
        },

        -- Cooldowns are the enemy turns he waits before using it again
        Cripple = {
            DAMAGE = 3,
            RANGE = 2,
            BLEED_TURNS = 2,
            TURNS = 2,
            COOLDOWN = 3,
        },

        -- Stealth follows PieceConfig.ProwlerRook

        Smoke = {
            COUNT = 3,
            -- Tiles from the center: 1 makes a 3x3
            RADIUS = 1,
            TURNS = 3,
            -- Once the smoke is gone
            COOLDOWN = 3,
            -- Of the hit that finds him in smoke
            DAMAGE_SHARE = 0.5,
        },

        Doppelganger = {
            CLONES = 3,
            -- How far from him they appear
            RANGE = 2,
            COOLDOWN = 4,
        },

        Chain = {
            DAMAGE = 1,
            RANGE = 3,
            ANGLES = {90, 180},
            COOLDOWN = 4,
        },

        Backup = {
            -- Called once, when he drops below this share of his health (17 of 50)
            HEALTH = 0.35,
            PIECE = "ProwlerRook",
            COUNT = 3,
            -- Tiles kept between them, when there's room
            GAP = 4,
        },

        AI = {
            -- Chance a King who can step away is still caught, before counting the marked tiles around him
            MIN_HOLD = 0.35,
            SUMMON_HOLD = 0.7,
            CRIPPLE_VALUE = 4,
            CRIPPLE_BACKUP_VALUE = 2,
            -- Cutting a King off from each ally, and from the last of them
            SEPARATE_VALUE = 2,
            ISOLATE_VALUE = 4,
            CHAIN_CLONE_SHARE = 0.5,
            -- The least an ability has to be worth
            MIN_ABILITY = 5,
            -- Per tile from the nearest King when no attack reaches one
            APPROACH = 2,
            -- How much possible damage puts him off a tile, healthy, below half and below Backup's threshold
            CAUTION = 0.6,
            HURT_CAUTION = 1,
            LOW_CAUTION = 1.8,
            SMOKE_COVER = 0.5,
            TELEPORT_COST = 1,
            -- Tiles from a King where he wants the second smoke bomb
            SMOKE_KING_DISTANCE = 2,
            JITTER = 0.15,
        },
    },
}

-- A boss King's piece only carries his class
function BossConfig.GetByClass(className)
    for _, name in ipairs(BossConfig.ORDER) do
        if BossConfig[name].Class == className then return BossConfig[name] end
    end

    return nil
end

function BossConfig.GetScale(playerCount)
    return 1 + BossConfig.SCALE_PER_PLAYER * (playerCount - 1)
end

function BossConfig.Scale(value, scale)
    return math.round(value * scale)
end

-- A piece in the boss's army: its max health and what's added to its damage
function BossConfig.GetPieceStats(pieceType, scale)
    local damage = PieceConfig.Damage[pieceType] or 0

    return {
        MaxHealth = BossConfig.Scale(PieceConfig.Health[pieceType], scale),
        DamageBonus = BossConfig.Scale(damage, scale) - damage,
    }
end

function BossConfig.IsActive(name)
    return table.find(BossConfig.ACTIVE, name) ~= nil
end

return BossConfig
