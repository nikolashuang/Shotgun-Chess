local CombatConfig = require(script.Parent.CombatConfig)

local ClassConfig = {
    -- Equipped until the player picks another in the Armory; only the tutorial plays without a class
    STARTER = "Classic",
    ORDER = {"Classic", "Monarch", "Reaper", "Hunter", "Gunslinger", "Outlaw", "Ronin", "HonoredOne", "DisgracedOne"},

    -- Text is display only; the numbers each ability uses sit beside its text
    -- Distances are in tiles (chess king distance), durations in enemy turns
    Classes = {
        -- The King every player starts with; he has no outfit, so he keeps the classic look
        Classic = {
            DisplayName = "Classic",
            Passive = "Resolve: Your King takes 1 + 5% less damage from every hit.",
            Special = "Stomp: Attack an enemy next to your King for 5 damage. If it dies, your King takes its spot.",
            Ultimate = "Castle: Swap places with any allied piece on the board, your teammates' Kings and pieces included.",

            -- Each hit loses Flat plus Share of itself, down to MinDamage (ClassConfig.ReduceDamage)
            Resolve = {
                Flat = 1,
                Share = 0.05,
                MinDamage = 1,
            },

            Stomp = {
                -- Tiles from the King, the same reach as his step
                Range = 1,
                Damage = 5,
            },
        },

        Monarch = {
            DisplayName = "Monarch",
            Passive = "Loyalty: Queens always cost you 4 energy.",
            Special = "Morale: Every allied King and piece gains a shield of 2 + 20% of their max health for 2 turns.",
            Ultimate = "Unyielding: The next attack of every allied King and piece deals 50% more damage, abilities included.",

            Loyalty = {
                QueenCost = 4,
            },

            -- The shield soaks up damage before health and is gone at the start of your Turns-th turn after casting
            -- Each unit gets Shield plus ShieldShare of its max health (rounded up)
            Morale = {
                Shield = 2,
                ShieldShare = 0.2,
                Turns = 2,
            },

            -- Share of its own damage each unit's next attack gains (shots, commands and abilities), rounded up
            Unyielding = {
                DamageShare = 0.5,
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
            SpecialCost = 1,
            Passive = "Deadly Rounds: Shotgun blasts pass through everything. -2 damage for every enemy passed through.",
            Special = "Quickdraw: Pull out your revolver and fire through everything in a 4 tile straight line for 3 damage. 6 bullets; Reload while it's out loads the revolver.",
            Ultimate = "High Noon: Pull out a Winchester loaded with 2 bullets and fire through everything in a 5 tile straight line for 7 damage, one shot a turn. No charge builds until both bullets are spent.",

            -- Blasts aren't stopped by anything; each enemy passed on the way to a target costs this much damage
            DeadlyRounds = {
                DamageLossPerEnemy = 2,
            },

            -- Sidearms fire down one of the 8 directions and pierce like Deadly Rounds; each is out while its ability is selected
            -- Sprite is the gun sprite held on the board (SpriteConfig.Guns); the revolver's shot costs SpecialCost, the Winchester's is free
            Quickdraw = {
                DisplayName = "Revolver",
                Sprite = "Revolver",
                Range = 4,
                Damage = 3,
                Bullets = 6,
            },

            HighNoon = {
                DisplayName = "Winchester",
                Sprite = "Winchester",
                Range = 5,
                Damage = 7,
                Bullets = 2,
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

        Ronin = {
            DisplayName = "Ronin",
            Passive = "Wanderer's Path: Deal 15% more damage while no allied King or summon is within 2 tiles of you. The first damage you take raises a shield worth 15% of your max health that absorbs it and lasts 1 turn. It comes back after 6 turns.",
            -- The HUD's info card has less room
            ShortPassive = "Wanderer's Path: +15% damage with no ally within 2 tiles. A shield meets the first hit.",
            Special = "Steel Thrust / Tempered Wind: Draw your katana. Steel Thrust (1 energy) stabs up to 3 tiles away for 3 damage and 3 turns of bleed. Land 2 and it becomes Tempered Wind once, for the same cost: a dash through the nearest enemy in a line within 4 tiles for 6 damage and 2 turns of bleed.",
            Ultimate = "Wind Weaver: Send a tornado 3 tiles wide and 5 tiles long the way you aim. It deals 3 damage and 1 turn of bleed. All the bleed stacks on each enemy hit at once. Enemies in the middle are pushed 1 tile back and enemies on its sides 1 tile aside, Kings included.",

            -- Steel Thrust until enough of them have landed, then Tempered Wind once (RoninRules.GetSpecialMode); the player can't
            -- swap them
            SPECIAL_MODES = {"SteelThrust", "TemperedWind"},
            IsAutoSpecial = true,

            -- In his hands while the Special or Ultimate is selected and through its cuts, in the shotgun's place
            Katana = {DisplayName = "Katana", Sprite = "Katana"},

            WanderersPath = {
                Range = 2,
                DamageShare = 0.15,
                -- His bleeds' share of max health a turn while alone (CombatConfig.Bleed.SHARE otherwise)
                BleedShare = 0.1,
                -- The shield that meets a hit, as a share of his max health, and his turns until it's ready again
                ShieldShare = 0.15,
                ShieldTurns = 6,
            },

            TemperedWind = {
                Text = "Tempered Wind: Dash through the nearest enemy in a straight line within 4 tiles for 6 damage and 2 turns of bleed. Becomes Steel Thrust again afterwards.",
                Cost = 1,
                Range = 4,
                Damage = 6,
                BleedTurns = 2,
                -- Steel Thrusts he has to land for each one
                Thrusts = 2,
            },

            SteelThrust = {
                Text = "Steel Thrust: Stab the first enemy in a straight line within 3 tiles for 3 damage and 3 turns of bleed. Land 2 to ready Tempered Wind.",
                Cost = 1,
                Range = 3,
                Damage = 3,
                BleedTurns = 3,
            },

            WindWeaver = {
                -- Tiles long; it's always 3 wide (RoninRules.GetWindWeaver)
                Range = 5,
                -- Tiles each enemy is moved
                Tiles = 1,
                Damage = 3,
                -- Added before every turn of bleed on the enemy is dealt at once
                BleedTurns = 1,
            },
        },

        -- Developer-only class: only DevConfig accounts own or can equip it, and it skips balance on purpose
        HonoredOne = {
            DisplayName = "Honored One",
            DevOnly = true,
            -- His weapon, Singularity, is shown on the Armory's weapon side (ShotgunRules gives it to him)
            Passive = "Absolute Barrier: Your King takes no damage from anything.",
            Special = "Repulsion / Max Singularity: Right Click swaps. Repulsion (4 energy) fires a 5 tile wide blast to the board's edge for 30 damage, knocking enemies 2 tiles back. Max Singularity (2 energy) rolls a massive orb once around you through the 5x5 for 15 damage, pulling enemies 1 tile in; a kill leaves an orb where it ends. Fire Repulsion through that orb for Oblivion: every enemy on the board is wiped out.",
            Ultimate = "Cognitive Overload: Stun every enemy on the board for 3 turns.",

            -- Right Click swaps the Special between these two; each has its own Cost
            SPECIAL_MODES = {"Repulsion", "MaxSingularity"},

            Repulsion = {
                Text = "Repulsion: Fire a 5 tile wide blast to the board's edge for 30 damage, knocking enemies 2 tiles back. Fire it through a Max Singularity orb for Oblivion. Right Click swaps to Max Singularity.",
                Cost = 4,
                Damage = 30,
                -- Tiles wide; odd, so it's centered on the King
                Width = 5,
                -- Tiles each enemy is pushed back, away from the King along the blast
                Knockback = 2,
                -- The red orb's speed (tiles per second), near instant; the server times Oblivion with it when it runs into
                -- a Max orb
                BallSpeed = 60,
            },

            -- Takes the shotgun's place (Fire): this shotgun's spread with Range more tiles of reach
            Singularity = {
                Weapon = "Pump",
                Range = 1,
                Damage = 8,
                Pull = 1,
                -- His ammo, like the Disgraced One's Slash: one per Singularity, and Channel (his Reload) brings them all back
                Charges = 5,
            },

            -- A massive Singularity rolls one lap around the King, starting and ending where he aims
            MaxSingularity = {
                Text = "Max Singularity: Roll a massive orb once around you through the 5x5 for 15 damage, pulling enemies 1 tile in. A kill leaves an orb where it ends. Right Click swaps to Repulsion.",
                Cost = 2,
                Damage = 15,
                -- Tiles from the King, so 2 covers the 5x5 around him
                Radius = 2,
                Pull = 1,
                -- Seconds for the lap on players' screens
                RollTime = 0.9,
                -- Enemy turns the orb a kill leaves stays on the board
                OrbTurns = 3,
            },

            -- Hits every enemy on the board; allies are spared
            Oblivion = {
                Damage = 1000,
                -- Seconds the slow impact frame holds before the board blows, for suspense
                ImpactHold = 0.1,
                -- Seconds before players see the pieces vaporize, so the blast plays first (merge, impact frame,
                -- explosion); counted from when Repulsion's orb reaches the Max orb
                RevealDelay = 0.7,
            },

            CognitiveOverload = {
                StunTurns = 3,
            },
        },

        -- Developer-only class, like the Honored One
        DisgracedOne = {
            DisplayName = "Disgraced One",
            DevOnly = true,
            -- His weapon, Slash, is shown on the Armory's weapon side (ShotgunRules gives it to him)
            Passive = "Intimidate: Enemies within 2 tiles can't move.",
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

-- What a hit on a King of this class deals after his passive (Classic's Resolve), to a tenth of a point
function ClassConfig.ReduceDamage(className, amount)
    local class = className and ClassConfig.Classes[className]
    local resolve = class and class.Resolve
    if not resolve or amount <= resolve.MinDamage then return amount end

    local reduced = amount - resolve.Flat - amount * resolve.Share

    return math.max(math.round(reduced * 10) / 10, resolve.MinDamage)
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
