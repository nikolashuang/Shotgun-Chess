-- Boss Events bosses. Formation offsets are {columns from the boss, rows toward the player}
local BossConfig = {
    -- Bosses the dev Boss Events list can start, in order
    ORDER = {"Monarch"},

    -- Bosses with an event running right now; the Boss Events screen lists only these for players
    ACTIVE = {},

    AI_RATING = 1000,
    -- The region whose AI weights the boss's army uses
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
}

function BossConfig.IsActive(name)
    return table.find(BossConfig.ACTIVE, name) ~= nil
end

return BossConfig
