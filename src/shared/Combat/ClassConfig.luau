local CombatConfig = require(script.Parent.CombatConfig)

local ClassConfig = {
    -- Equipped until the player picks another in the Armory; only the tutorial plays without a class
    STARTER = "Monarch",
    ORDER = {"Monarch", "Reaper", "Hunter", "Gunslinger", "Outlaw", "HonoredOne", "DisgracedOne"},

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

        -- Developer-only class: only DevConfig accounts own or can equip it, and it skips balance on purpose
        HonoredOne = {
            DisplayName = "Honored One",
            DevOnly = true,
            Passive = "Absolute Barrier: Your King takes no damage from anything.",
            Special = "Repulsion / Singularity: Right Click swaps. Repulsion fires a line to the board's edge for 10 damage, pushing enemies aside. Singularity pulls enemies in a 4 tile Pump spread 1 tile closer for 8 damage; a kill leaves an orb for 3 turns. Fire Repulsion through the orb for Oblivion.",
            Ultimate = "Cognitive Overload: Stun every enemy on the board for 3 turns.",

            -- Right Click swaps the Special between these two; the button shows the one in use
            SPECIAL_MODES = {"Repulsion", "Singularity"},

            Repulsion = {
                Text = "Repulsion: Fire a line to the board's edge. 10 damage, and each enemy is pushed 1 tile left or right. Right Click swaps to Singularity.",
                Damage = 10,
                -- Tiles pushed sideways off the line, left or right at 50/50
                Knockback = 1,
                -- The ball's speed (tiles per second) and the impact frame before it launches (seconds); the server
                -- uses them to time Oblivion when the ball runs into the orb
                BallSpeed = 18,
                ImpactHold = 0.12,
            },

            -- Aims and hits like this shotgun with Range more tiles of reach
            Singularity = {
                Text = "Singularity: Pull enemies in a 4 tile Pump spread 1 tile closer for 8 damage. A kill leaves an orb for 3 turns; Repulsion through it sets off Oblivion. Right Click swaps to Repulsion.",
                Weapon = "Pump",
                Range = 1,
                Damage = 8,
                Pull = 1,
                -- Enemy turns the orb stays on the board
                OrbTurns = 3,
            },

            Oblivion = {
                -- Tiles from the orb, so 2 makes a 5x5 blast; it hits everyone in it
                Radius = 2,
                Damage = 1000,
                -- Seconds before players see the pieces fall, so the blast plays first (merge, impact frame, explosion);
                -- counted from when Repulsion's ball reaches the orb
                RevealDelay = 0.75,
            },

            CognitiveOverload = {
                StunTurns = 3,
            },
        },

        -- Developer-only class, like the Honored One
        DisgracedOne = {
            DisplayName = "Disgraced One",
            DevOnly = true,
            Passive = "Intimidate and Slash: Enemies within 2 tiles can't move. Slash replaces your shotgun: 8 damage through everything in a 4 tile Pump spread. Each one spends 1 of your 5 energy; Channel brings it all back.",
            Special = "Global Slash / Flame Arrow: Right Click swaps. Global Slash (4 energy) cuts everything in front of you, 10 tiles wide to the board's edge, for 1000 damage. Flame Arrow (2 energy) flies at the first enemy in a line and blows up in a 5x5 for 10 damage.",
            Ultimate = "Altar of Carnage: Raise a 3x3 Altar with 20 health behind your King. Every enemy takes 5 damage at the start of each of your turns until it's destroyed.",

            -- Right Click swaps the Special between these two; each has its own Cost
            SPECIAL_MODES = {"GlobalSlash", "FlameArrow"},

            Intimidate = {
                -- Tiles from the King, so 2 covers the 5x5 around him
                Radius = 2,
            },

            -- Takes the shotgun's place: this shotgun's spread with Range more tiles of reach, through everything
            Slash = {
                Weapon = "Pump",
                Range = 1,
                Damage = 8,
                -- His ammo: one orb per Slash, and Channel (his Reload) lights them all again
                Orbs = 5,
            },

            GlobalSlash = {
                Text = "Global Slash: Cut everything in front of you, 10 tiles wide to the board's edge, for 1000 damage. Right Click swaps to Flame Arrow.",
                Cost = 4,
                Width = 10,
                Damage = 1000,
                -- Seconds before the cut leaves the King and its speed (tiles per second); the server times the reveals with them
                Windup = 0.2,
                Speed = 22,
            },

            FlameArrow = {
                Text = "Flame Arrow: Fire at the first enemy in a straight line. It blows up in a 5x5 for 10 damage. Right Click swaps to Global Slash.",
                Cost = 2,
                Damage = 10,
                -- Tiles from the enemy it hits, so 2 makes a 5x5 blast
                Radius = 2,
                Windup = 0.1,
                Speed = 18,
                -- Seconds into the blast before players see the damage
                RevealDelay = 0.1,
            },

            -- The Altar's health is PieceConfig.Health.Altar
            AltarOfCarnage = {
                Damage = 5,
                -- Seconds into the small slices before players see the damage
                RevealDelay = 0.15,
            },
        },
    },
}

-- "None" for a King with no class
function ClassConfig.GetDisplayName(className)
    local class = className and ClassConfig.Classes[className]
    return class and class.DisplayName or "None"
end

function ClassConfig.IsDevOnly(className)
    local class = className and ClassConfig.Classes[className]
    return class ~= nil and class.DevOnly == true
end

-- slot is "Passive", "Special" or "Ultimate"; returns the ability's name and what it does, split from its text
function ClassConfig.GetAbility(className, slot)
    local class = className and ClassConfig.Classes[className]
    local text = class and class[slot]
    if not text then return nil, nil end

    local name, description = string.match(text, "^(.-):%s*(.*)$")
    return name or text, description or ""
end

-- Specials cost CombatConfig.ActionCost.Special unless the class sets its own SpecialCost, or the mode in use its own Cost
function ClassConfig.GetSpecialCost(className, mode)
    local class = className and ClassConfig.Classes[className]

    if class and class.SPECIAL_MODES and table.find(class.SPECIAL_MODES, mode) and class[mode].Cost then
        return class[mode].Cost
    end

    return class and class.SpecialCost or CombatConfig.ActionCost.Special
end

return ClassConfig
