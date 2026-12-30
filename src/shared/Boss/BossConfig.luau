local PieceConfig = require(script.Parent.Parent.Board.PieceConfig)
local ShotgunConfig = require(script.Parent.Parent.Combat.ShotgunConfig)
local ShotgunRules = require(script.Parent.Parent.Combat.ShotgunRules)

-- Boss Events bosses. Formation offsets are {columns from the boss, rows toward the player}
local BossConfig = {
    -- Bosses the dev Boss Events list can start, in order
    ORDER = {"Monarch", "Reaper", "Bandit", "Hunter", "Gunslinger"},

    -- Bosses with an event running right now; the Boss Events screen lists only these for players
    ACTIVE = {},

    -- By the party's mode
    AI_RATING = {Normal = 2000, Elite = 2500},

    -- A fight can be started alone, unlike the other co-op modes
    MIN_PLAYERS = 1,
    -- Added to the boss's and his army's numbers for every player past the first, his own health aside; the board
    -- stays the same size
    SCALE_PER_PLAYER = 0.25,
    -- Share of his solo health the boss gains for every player past the first (35, 70, 105, 140)
    HEALTH_PER_PLAYER = 1,
    -- Columns from the usual starting tile, in party order
    KING_OFFSETS = {0, 1, -1, 2},

    -- The region whose AI weights the boss's army uses, unless the boss sets its own
    REGION = "KingsThrone",

    -- The swing the Monarch's scepter, the Reaper's scythe and the Hunter's claws share, in any direction: the Double
    -- Barrel's cone at the range it had before 0.10, 2 tiles deep and 3 wide. Its own RANGE, so balancing the shotgun
    -- doesn't change the bosses
    Swing = {
        PATTERN = "DoubleBarrel",
        RANGE = 2,
    },

    Monarch = {
        DisplayName = "The Monarch",
        Class = "Monarch",
        HEALTH = 35,
        -- Back row, the Expedition boss King's tile
        TILE = {6, 10},
        -- Most points of allied pieces on the board; Monarch himself doesn't count
        ARMY_LIMIT = 40,
        -- Phase 2 starts at or below this share of his health (12 of 35)
        PHASE_TWO_HEALTH = 0.35,
        -- A King counts for this many summons when he aims the scepter
        KING_VALUE = 3,

        Scepter = {
            DAMAGE = 4,
            PHASE_TWO_DAMAGE = 6,
        },

        -- Turn 1, then every 5 turns
        Decree = {
            FIRST_TURN = 1,
            EVERY = 5,
            FORMATIONS = {"RoyalGuards", "BishopArtillery", "RoyalEscort"},
            -- Seconds his army waits before moving, while he thumps his scepter (MonarchEffectsController)
            CAST_TIME = 1,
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
        HEALTH = 35,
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
            -- He needs this much to cast Resurrection or Soul Consumption, then pays for what he uses
            MIN_CAST = 20,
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
            -- Each point of undead costs a Soul Point. Not cast when ARMY_LIMIT leaves room for less than this
            MIN_POINTS = 10,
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
            -- Health per Soul Point: 20 for a full bar
            HEAL_PER_SOUL = 0.5,
            -- Chosen over Resurrection at or below LOW_HEALTH of his max while he still has MIN_ARMY points of pieces
            LOW_HEALTH = 0.5,
            MIN_ARMY = 15,
        },

        -- Cooldowns are the enemy turns he waits before using it again
        Slash = {
            DAMAGE = 5,
            -- Counted from the turn it lands. Cleave waits for it, and starts it too
            COOLDOWN = 1,
        },

        -- Between attacks he sometimes walks off to a better tile instead of standing over a King
        Reposition = {
            CHANCE = 0.5,
            -- King steps he can take at once
            STEPS = 2,
        },

        Cleave = {
            -- Tiles from Reaper: 2 makes a 5x5
            RADIUS = 2,
            DAMAGE = 4,
            COOLDOWN = 3,
        },

        Grasp = {
            RANGE = 2,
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
        HEALTH = 35,
        TILE = {6, 10},
        KING_VALUE = 3,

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

        -- Lands at once, without a mark. Cooldowns are the enemy turns he waits before using it again
        Cripple = {
            DAMAGE = 3,
            RANGE = 2,
            BLEED_TURNS = 2,
            TURNS = 2,
            COOLDOWN = 5,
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
            -- Called once, when he drops below this share of his health (12 of 35)
            HEALTH = 0.35,
            PIECE = "ProwlerRook",
            COUNT = 3,
            -- Tiles kept between them, when there's room
            GAP = 4,
        },

        AI = {
            -- Chance a King who can step away is still caught, before counting the marked tiles around him
            MIN_HOLD = 0.6,
            SUMMON_HOLD = 0.7,
            CRIPPLE_VALUE = 7,
            CRIPPLE_BACKUP_VALUE = 2,
            -- Ending his step where Cripple would reach a King next turn
            CRIPPLE_LINE_VALUE = 6,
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

    -- Values in AI are weights for choosing, not rules of the fight
    Hunter = {
        DisplayName = "The Hunter King",
        Class = "Hunter",
        REGION = "ThornedForest",
        HEALTH = 35,
        TILE = {6, 10},
        KING_VALUE = 3,

        -- Scouts and Archers: {type, column, row}
        StartingArmy = {
            {"ArcherBishop", 3, 10}, {"ArcherBishop", 9, 10}, {"ArcherBishop", 5, 9}, {"ArcherBishop", 7, 9},
            {"ScoutPawn", 3, 8}, {"ScoutPawn", 6, 8}, {"ScoutPawn", 9, 8},
        },

        -- Any unit with it takes this much more from every hit; reapplying adds turns, never damage
        Vulnerable = {
            DAMAGE = 0.25,
        },

        -- He slashes at whoever is within REACH; the tiles hit are Swing's
        Claw = {
            DAMAGE = 4,
            REACH = 2,
        },

        -- Cooldowns are the enemy turns he waits before using it again
        Fangs = {
            DAMAGE = 5,
            RANGE = 4,
            VULNERABLE_TURNS = 2,
            COOLDOWN = 4,
        },

        Traps = {
            COUNT = 3,
            RADIUS = 2,
            MAX_ACTIVE = 9,
            -- Of the max health of whoever steps on it, at least 1
            HEALTH_SHARE = 0.1,
            CRIPPLE_TURNS = 1,
            VULNERABLE_TURNS = 2,
            COOLDOWN = 3,
        },

        -- The Pump's spread at the Long Barrel's range
        Strike = {
            PATTERN = "Pump",
            RANGE = 4,
            STUN_TURNS = 1,
            COOLDOWN = 6,
        },

        -- Per half of the board, laid out anew every fight
        Bushes = {
            CLUSTERS = 2,
            CLUSTER_SIZE = {3, 5},
            SINGLES = 2,
            -- Different bush drawings
            LOOKS = 3,
        },

        AI = {
            KILL_VALUE = 20,
            VULNERABLE_VALUE = 2,
            STUN_KING_VALUE = 5,
            STUN_SUMMON_VALUE = 1,
            -- Catching a King he still has to walk up to
            CLOSE_IN_VALUE = 3,
            TRAP_VALUE = 3,
            TRAP_NEAR = 4,
            TRAP_ESCAPE = 1.5,
            TRAP_BUSH = 1,
            TRAP_JITTER = 0.6,
            -- The least an ability has to be worth
            MIN_ABILITY = 3,
            -- Per tile from the nearest King he sees
            APPROACH = 2.5,
            REACH_VALUE = 5,
            LINE_VALUE = 3,
            COVER_VALUE = 1.5,
            -- Share of a tile's danger that still counts inside a bush
            COVER_DANGER = 0.5,
            CAUTION = 0.2,
            -- Below HURT_HEALTH of his max
            HURT_CAUTION = 0.8,
            HURT_HEALTH = 0.35,
            JITTER = 0.15,
        },
    },

    -- His guns are the playable Gunslinger's Quickdraw and High Noon (ClassConfig) with their own damage, and his sticks
    -- the Dynamiter Pawn's (PieceConfig). Values in AI are weights for choosing, not rules of the fight
    Gunslinger = {
        DisplayName = "The Gunslinger King",
        Class = "Gunslinger",
        REGION = "Outskirts",
        HEALTH = 35,
        TILE = {6, 10},

        -- {type, column, row}
        StartingArmy = {
            {"SharpshooterKnight", 3, 9}, {"SharpshooterKnight", 5, 9}, {"SharpshooterKnight", 7, 9}, {"SharpshooterKnight", 9, 9},
        },

        -- A quarter of the playable Gunslinger's 3 and 7, to the nearest point
        GUN_DAMAGE = {Revolver = 1, Rifle = 2},

        -- Cooldowns are the enemy turns he waits before using it again
        Lasso = {
            RANGE = 3,
            -- The players' turns the rope holds for
            TURNS = 2,
            -- Each time he rides off; doesn't grow with the party
            DRAG_DAMAGE = 1,
            COOLDOWN = 5,
        },

        Dynamite = {
            COOLDOWN = 4,
        },

        HighNoon = {
            TARGETS = 2,
            BONUS = 0.25,
            -- His turns after the one he casts it on
            TURNS = 3,
            COOLDOWN = 6,
        },

        AI = {
            -- Per point of damage a bullet deals
            DAMAGE_VALUE = 3.5,
            KING_VALUE = 2,
            KILL_VALUE = 20,
            MARK_VALUE = 1.5,
            SUMMON_SHARE = 0.4,
            SUMMON_KILL_VALUE = 1,
            -- Firing the same gun again; keeps him switching between the two
            REPEAT_COST = 4,
            -- The right gun for the distance: the revolver within CLOSE_RANGE, the rifle past it
            RANGE_VALUE = 1.5,
            CLOSE_RANGE = 2,

            RELOAD_VALUE = 4,
            RELOAD_SHARE = {Revolver = 0.3, Rifle = 0.7},
            EMPTY_VALUE = 9,

            LASSO_VALUE = 7,
            HOLD_VALUE = 1,
            SEPARATE_VALUE = 0.5,
            FRIEND_RADIUS = 2,
            DRAG_VALUE = 1.5,
            RESCUE_COST = 4,

            DYNAMITE_KING_VALUE = 5,
            -- On a King who can't walk out of it
            DYNAMITE_HELD_SCALE = 1.4,
            DYNAMITE_SUMMON_VALUE = 1.2,
            DYNAMITE_BLOCK_VALUE = 0.5,
            MIN_DYNAMITE = 3,

            -- Tiles from a King he marks, and the bullets he wants left to use on the mark
            MARK_RANGE = 6,
            MIN_MARK_AMMO = 2,

            -- Tiles from the nearest King he likes to shoot from
            DISTANCE = 3,
            DISTANCE_COST = 1,
            CLOSE_COST = 2,
            STAY_COST = 1.5,
            -- How much possible damage puts him off a tile
            CAUTION = 0.3,
            JITTER = 0.15,
        },
    },

    -- Every boss in one run, with Doctor Rook between the fights
    BossRush = {
        DisplayName = "Boss Rush",
        -- Open to players; otherwise only developers can start one
        ACTIVE = true,
        -- Fought in this order, each Act's bosses shuffled
        ACTS = {{"Monarch", "Hunter"}, {"Gunslinger", "Bandit"}, {"Reaper"}},
        -- Gold and XP each player gets for beating every boss in one run; nothing for less
        REWARD = {Normal = {Gold = 2000, Exp = 1000}, Elite = {Gold = 3000, Exp = 1500}},
        -- Share of max health a fallen King gets back up with when his party wins
        REVIVE_HEALTH = 0.5,

        -- Each King picks one
        DoctorRook = {
            -- Treatment: share of max health healed
            HEAL_SHARE = 1,
            -- Vitality: added to max health and health for the rest of the run
            MAX_HEALTH = 3,
            -- Seconds between the last King's pick and the next fight, for the wagon to roll off
            LEAVE_TIME = 2.8,
        },
    },
}

-- A boss King's piece, an Expedition region and a Siege boss wave only carry his class
function BossConfig.GetNameByClass(className)
    for _, name in ipairs(BossConfig.ORDER) do
        if BossConfig[name].Class == className then return name end
    end

    return nil
end

function BossConfig.GetByClass(className)
    return BossConfig[BossConfig.GetNameByClass(className)]
end

function BossConfig.GetSwingWeapon()
    local swing = BossConfig.Swing
    return ShotgunRules.GetWeapon(swing.PATTERN, nil, {Range = swing.RANGE - ShotgunConfig.Shotguns[swing.PATTERN].MaxRange, Width = 0})
end

function BossConfig.GetScale(playerCount)
    return 1 + BossConfig.SCALE_PER_PLAYER * (playerCount - 1)
end

function BossConfig.GetBossHealth(health, playerCount)
    return BossConfig.Scale(health, 1 + BossConfig.HEALTH_PER_PLAYER * (playerCount - 1))
end

function BossConfig.Scale(value, scale)
    return math.round(value * scale)
end

-- A piece in the boss's army: its max health and what's added to its damage. damageScale is only for damage that grows
-- differently from health
function BossConfig.GetPieceStats(pieceType, scale, damageScale)
    local damage = PieceConfig.Damage[pieceType] or 0

    return {
        MaxHealth = BossConfig.Scale(PieceConfig.Health[pieceType], scale),
        DamageBonus = BossConfig.Scale(damage, damageScale or scale) - damage,
    }
end

function BossConfig.IsActive(name)
    if name == "BossRush" then return BossConfig.BossRush.ACTIVE end

    return table.find(BossConfig.ACTIVE, name) ~= nil
end

return BossConfig
