local CombatConfig = require(script.Parent.CombatConfig)

local ClassConfig = {
    -- Equipped until the player picks another in the Armory; only the tutorial plays without a class
    STARTER = "Monarch",
    ORDER = {"Monarch", "Reaper", "Hunter", "Gunslinger", "Outlaw"},

    -- Text is display only; the numbers each ability uses sit beside its text
    -- Distances are in tiles (chess king distance), durations in enemy turns
    Classes = {
        Monarch = {
            DisplayName = "Monarch",
            Passive = "Loyalty: Your first Queen each match costs 4 energy.",
            Special = "Morale: Your King and all your pieces gain a 2 health shield for 2 turns.",
            Ultimate = "Unyielding: Your King and all your pieces deal +2 damage on their next attack.",

            Loyalty = {
                QueenCost = 4,
            },

            -- The shield soaks up damage before health and is gone at the start of your Turns-th turn after casting
            Morale = {
                Shield = 2,
                Turns = 2,
            },

            Unyielding = {
                Damage = 2,
            },
        },

        Reaper = {
            DisplayName = "Reaper",
            Passive = "Reap: Every piece that dies leaves a soul on the board, allies included.",
            Special = "Assimilate: Use up a soul for a bonus move like its piece. Works even after the king has moved.",
            Ultimate = "Reaper's High: Absorb every soul. Heal 2 per soul (up to 8) and +1 damage per soul on your next shot.",

            -- Kings end the match when they die, so they never leave a soul
            NO_SOUL = {King = true},

            ReapersHigh = {
                HealPerSoul = 2,
                -- Most health one Reaper's High can restore
                MaxHeal = 8,
                DamagePerSoul = 1,
            },
        },

        Hunter = {
            DisplayName = "Hunter",
            SpecialCost = 3,
            Passive = "Collector: Dead enemies have a 25% chance to drop 1 energy.",
            Special = "Trap Layout: Lay 2 bear traps enemies can't see. 1 damage and a 1 turn stun. Knights jump over them.",
            Ultimate = "Hunting Strike: Throw bolas in a Pump spread (3 tiles). Every enemy hit is stunned for 3 turns, Kings for 1.",

            Collector = {
                Chance = 0.25,
                Energy = 1,
            },

            Traps = {
                Count = 2,
                Range = 2,
                Damage = 1,
                StunTurns = 1,
            },

            -- Thrown with this shotgun's aim and hitbox (cone, range, line of sight, point blank); deals no damage
            HuntingStrike = {
                Weapon = "Pump",
                StunTurns = 3,
                KingStunTurns = 1,
            },
        },

        Gunslinger = {
            DisplayName = "Gunslinger",
            SpecialCost = 3,
            Passive = "Deadly Rounds: Shotgun blasts pass through everything. -2 damage for every enemy passed through.",
            Special = "Fan the Hammer: Fire 6 revolver shots down a 4 tile line. 60% to hit, 1.5 damage each.",
            Ultimate = "High Noon's Bounty: Mark 2 enemies. Gain 2 energy when each one dies.",

            -- Blasts aren't stopped by anything; each enemy passed on the way to a target costs this much damage
            DeadlyRounds = {
                DamageLossPerEnemy = 2,
            },

            FanTheHammer = {
                Shots = 6,
                Range = 4,
                HitChance = 0.6,
                Damage = 1.5,
            },

            Bounty = {
                Marks = 2,
                Energy = 2,
            },
        },

        -- Shown to players as the Bandit; the key stays Outlaw so saved unlocks and loadouts still match
        Outlaw = {
            DisplayName = "Bandit",
            Passive = "Opportunist: +2 damage to enemies with no ally next to them.",
            Special = "Conceal: Throw a 3x3 smoke bomb up to 3 tiles away for 1 turn. Nothing inside it can be hurt by enemy attacks or shots.",
            Ultimate = "Ambush: Jump to any empty tile next to an enemy.",
            SpecialCost = 4,

            Opportunist = {
                Damage = 2,
            },

            Conceal = {
                Range = 3,
                -- Tiles from the center, so 1 makes a 3x3 cloud
                Radius = 1,
                Turns = 1,
                -- Every enemy attack, knife swing or shotgun hit on a target inside the cloud; 0 so the smoke is reliable
                HitChance = 0,
            },

            Ambush = {
                -- The landing tile must be within this many tiles of at least one enemy
                MaxEnemyDistance = 1,
            },
        },
    },
}

-- "None" for a King with no class
function ClassConfig.GetDisplayName(className)
    local class = className and ClassConfig.Classes[className]
    return class and class.DisplayName or "None"
end

-- slot is "Passive", "Special" or "Ultimate"; returns the ability's name and what it does, split from its text
function ClassConfig.GetAbility(className, slot)
    local class = className and ClassConfig.Classes[className]
    local text = class and class[slot]
    if not text then return nil, nil end

    local name, description = string.match(text, "^(.-):%s*(.*)$")
    return name or text, description or ""
end

-- Specials cost CombatConfig.ActionCost.Special unless the class sets its own SpecialCost
function ClassConfig.GetSpecialCost(className)
    local class = className and ClassConfig.Classes[className]
    return class and class.SpecialCost or CombatConfig.ActionCost.Special
end

return ClassConfig
