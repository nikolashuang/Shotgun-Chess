-- Expedition: a replayable three-Act run. One region is rolled from each Act's pool when the run starts
local ExpeditionConfig = {
    MODES = {"Normal", "Elite"},

    Acts = {
        {Pool = {"KingsThrone", "ThornedForest"}, StartPoints = 6},
        {Pool = {"Cliffside", "Outskirts"}, StartPoints = 12},
        {Pool = {"Gravehollow"}, StartPoints = 18},
    },

    Elite = {
        -- Added to every Act's starting point allocation
        START_POINTS_BONUS = 5,
    },

    --MAP--

    -- A full grid like the old Campaign map: WIDTH lanes, a node on every layer of each (40 nodes plus the Boss)
    Map = {
        LAYERS = 10,
        WIDTH = 4,
        -- Chance a node also links into a neighboring lane, and that the branch replaces its straight link
        BRANCH_CHANCE = 0.4,
        MERGE_CHANCE = 0.35,
        -- At least this many links join the two middle lanes, so the map never splits down the middle (routes never cross)
        MIN_CENTER_LINKS = 3,

        -- Generation weights, not guaranteed counts; the first layer is always Battle and the Boss is added on top
        Weights = {
            Battle = 25,
            -- Includes the 20% that was Regional: Regional Encounters are rolled from the Mystery pool
            Mystery = 45,
            Elite = 15,
            Shop = 10,
            Rest = 5,
        },

        -- Never back to back with the same type along a path
        NO_REPEAT = {Rest = true, Elite = true},
        -- Every Act gets at least one of each
        REQUIRED = {"Rest", "Shop"},
        -- The last layer before the Boss is all Rest Sites, and every route to the Boss passes at least this many
        -- Rest Sites in total (that last one included)
        MIN_RESTS_PER_ROUTE = 2,
        -- and never more than this many
        MAX_RESTS_PER_ROUTE = 3,
    },

    TypeNames = {
        Battle = "Battle",
        Elite = "Elite Battle",
        Boss = "Boss Battle",
        Mystery = "Mystery",
        Shop = "Shop",
        Rest = "Rest Site",
    },

    --REWARDS--

    -- Gold and XP go in the pouch and are paid out when Act III is beaten; Silver is spent during the run
    Rewards = {
        Battle = {Gold = 100, Exp = 50, Silver = 15},
        Elite = {Gold = 200, Exp = 100, Silver = 30},
        Boss = {Gold = 500, Exp = 250, Silver = 50},
        -- Fights started by Mystery encounters
        EncounterFight = {Gold = 100, Exp = 50, Silver = 10},
        Encounter = {Gold = 0, Exp = 25, Silver = 0},
        Rest = {Gold = 0, Exp = 20, Silver = 0},
        Shop = {Gold = 0, Exp = 0, Silver = 0},
    },
    -- Pouch Gold and XP multiplied by the Act it was earned in, 1x / 1.5x / 2x
    ACT_REWARD_SCALE = {1, 1.5, 2},

    --ENEMIES--

    Enemies = {
        Points = {Pawn = 1, Knight = 3, Bishop = 3, Rook = 5, Queen = 9, King = 0, Necromancer = 7, Regent = 4, GuardPawn = 2, ArcherBishop = 3, ScoutPawn = 2, GraveKnight = 5, ProwlerRook = 5, SkirmisherPawn = 2, SharpshooterKnight = 5, DynamiterPawn = 3, FallenPawn = 1, FallenBishop = 3, FallenRook = 5},

        ELITE_BONUS = 6,
        -- Winning a Normal or Elite Battle raises the allocation; encounter fights don't
        POINTS_PER_BATTLE = 3,

        RESERVED_PAWNS = 2,
        MAX_PAWNS = 5,
        -- How often each major is picked from the region's pool (anything missing is 1); Rooks are rarer so armies
        -- mix in Knights and Bishops, and the region's own Necromancers and Regents show up often
        MajorWeights = {Knight = 4, Bishop = 4, Rook = 2, FallenBishop = 4, FallenRook = 2, Necromancer = 5, Regent = 5, ArcherBishop = 5, GuardPawn = 3, ScoutPawn = 3,
            GraveKnight = 5, ProwlerRook = 4, SkirmisherPawn = 3, SharpshooterKnight = 5, DynamiterPawn = 4},

        -- Enemies spawn from FIRST_ROW to the back row
        FIRST_ROW = 7,
        QUEEN_TILE = {5, 10},

        -- Most of a unique piece one encounter can field
        MaxCount = {Queen = 1, Necromancer = 2, Regent = 2, GuardPawn = 5, ArcherBishop = 3, ScoutPawn = 3, GraveKnight = 2,
            ProwlerRook = 2, SkirmisherPawn = 5, SharpshooterKnight = 3, DynamiterPawn = 3},
        -- Bought before anything else, as many as the budget allows
        MinCount = {Regent = 2},
        -- Pieces that join an army in a group the first time they're picked (Guard Pawns form a wall), then one at a time
        GroupSize = {GuardPawn = 3},
    },

    -- Enemies get stronger every Act; Act I uses the base stats
    Scaling = {
        -- Share of base health added in each Act, rounded up
        HealthByAct = {0, 0.2, 0.4},
        -- Boss fights grow by these instead, in each Act: the boss's and his whole army's health and damage
        BossHealthByAct = {1, 1.5, 2},
        BossDamageByAct = {1, 1.25, 1.5},
        -- Damage added in each Act
        DamageByAct = {0, 1, 2},
        -- Variants with their own stats are never scaled
        FIXED = {Necromancer = true, Regent = true, GuardPawn = true, ArcherBishop = true, ScoutPawn = true,
            GraveKnight = true, ProwlerRook = true, SkirmisherPawn = true, SharpshooterKnight = true, DynamiterPawn = true, FallenKnight = true, SniperBishop = true, Ghost = true, Zombie = true},
    },

    -- Enemy AI rating for every Expedition battle (a key of AIConfig.Ratings)
    AI_RATING = 1000,
    -- Elite runs play against a stronger AI
    ELITE_AI_RATING = 2000,

    --UPGRADES--

    Rest = {
        -- Share of missing health restored
        HEAL_MISSING = 0.7,
        AMMO = 1,
        -- The Double Barrel gets this instead of AMMO
        AmmoByShotgun = {DoubleBarrel = 2},
    },

    -- name -> {DisplayName, Description, Price, Cursed, tuning}; prices are placeholders until the Shop is tuned
    -- Cursed Dolls are only sold at Minsky's Market and never dropped; SiegeOnly ones never show up in Expeditions
    Artifacts = {
        MAX = 5,
        -- An artifact's rarity comes from its price, like Siege's: the highest one whose MinPrice it reaches. Weight is
        -- the chance of each Shop slot, Elite drop and Artifact chest rolling that rarity. Cursed Dolls have none
        RARITY_ORDER = {"Common", "Rare", "Epic", "Legendary"},
        Rarities = {
            Common = {MinPrice = 0, Weight = 50},
            Rare = {MinPrice = 60, Weight = 30},
            Epic = {MinPrice = 80, Weight = 12},
            Legendary = {MinPrice = 100, Weight = 8},
        },
        Pool = {
            EnchantedBead = {DisplayName = "Enchanted Bead", Description = "Begin each combat with +1 energy.", Price = 50, ENERGY = 1},
            HornFlute = {DisplayName = "Horn Flute", Description = "Command more than once per turn.", Price = 120},
            GuardianToken = {DisplayName = "Guardian Token", Description = "When a hit would kill you, gain a 7 health shield first. Recharges after 3 Battles.",
                Price = 70, SHIELD = 7, COOLDOWN = 3},
            GuardianTotem = {DisplayName = "Guardian Totem", Description = "When a hit would kill you, revive at 50% health with +1 energy next turn. Shatters after one use.",
                Price = 100, HEALTH_SHARE = 0.5, ENERGY = 1},
            HandcraftedScope = {DisplayName = "Handcrafted Scope", Description = "Shotgun +1 range, and its spread is 1 tile narrower.", Price = 80, RANGE = 1, WIDTH = 1},
            CavalryDrape = {DisplayName = "Cavalry Drape", Description = "Summon more than once per turn.", Price = 120},
            Bandolier = {DisplayName = "Bandolier", Description = "Carry +1 ammo (+2 with the Double Barrel, enough for one more shot).", Price = 40, AMMO = 1},
            MagicEmblem = {DisplayName = "Magic Emblem", Description = "Start each combat with a 2 health shield that lasts until broken.", Price = 50, SHIELD = 2},
            StealthCloth = {DisplayName = "Stealth Cloth", Description = "Your kills turn you invisible for a turn. Summons' kills don't count.", Price = 85},
            KingsPillow = {DisplayName = "King's Pillow", Description = "Resting heals 15% more.", Price = 40, HEAL_MISSING = 0.15},
            BellowingTrumpet = {DisplayName = "Bellowing Trumpet", Description = "Commands cost 1 energy per 5 tiles.", Price = 60, TILES_PER_ENERGY = 5},
            BadgeOfHonor = {DisplayName = "Badge of Honor", Description = "Your Pawns promote to a Knight or Bishop on the last row.", Price = 60,
                PROMOTIONS = {"Knight", "Bishop"}},
            WingedBoots = {DisplayName = "Winged Boots", Description = "Move twice per turn.", Price = 80, MOVES = 2},
            SilverHorseshoe = {DisplayName = "Silver Horseshoe", Description = "Gain 25% more Silver.", Price = 50, SILVER = 0.25},
            GoldenToad = {DisplayName = "Golden Toad", Description = "Gain 10% more Gold.", Price = 40, GOLD = 0.1},
            PristinePocketWatch = {DisplayName = "Pristine Pocket Watch", Description = "Gain +1 energy every 3 turns.", Price = 50, EVERY = 3, ENERGY = 1},
            RoyalBloodVial = {DisplayName = "Royal Blood Vial", Description = "+3 max health when picked up.", Price = 50, HEALTH = 3},
            WornCleats = {DisplayName = "Worn Cleats", Description = "Your first move each turn is free.", Price = 60},

            DoubleEdgedDoll = {DisplayName = "Minsky's Double Edged Doll", Description = "Take +1 damage from every hit. Your King's shots and abilities and your summons deal +1 damage.",
                Price = 50, Cursed = true, TAKEN = 1, DEALT = 1},
            StrawDoll = {DisplayName = "Minsky's Straw Doll", Description = "Damage to your King or summons is shared between your allies, at least 2 each. Kings share first.",
                Price = 50, Cursed = true, MIN_SHARE = 2},
            -- Burn ticks like a bleed at the start of the burning piece's turn; the gun can't fire at MAX_HEAT, and one
            -- Reload clears all its heat instead of loading
            FlameDoll = {DisplayName = "Minsky's Flame Doll", Description = "Your pellets burn (1 damage for 2 turns). Each shot heats your gun, up to 4. Reloading a hot gun cools it instead of loading.",
                Price = 50, Cursed = true, BURN_DAMAGE = 1, BURN_TURNS = 2, MAX_HEAT = 4},
            GluttonousDoll = {DisplayName = "Minsky's Gluttonous Doll", Description = "+1 max health every 3 kills. All healing is reduced by 75%.",
                Price = 50, Cursed = true, KILLS = 3, HEALTH = 1, HEALING = 0.25},
            ShackledDoll = {DisplayName = "Minsky's Shackled Doll", Description = "Moving costs 2 energy. +2 damage to your King's shots and abilities.",
                Price = 50, Cursed = true, MOVE_COST = 2, DAMAGE = 2},
            -- Every command costs one energy however far it goes; summons never drop below 1 damage
            PuppeteerDoll = {DisplayName = "Minsky's Puppeteer Doll", Description = "Every Command costs 1 energy. Summons deal 1 less damage.",
                Price = 50, Cursed = true, DAMAGE = 1},

            InfantryBadge = {DisplayName = "Infantry Badge", Description = "Summon Pawns, Knights and Bishops.", SiegeOnly = true,
                SUMMONS = {"Pawn", "Knight", "Bishop"}},
            RoyalInfantryPendant = {DisplayName = "Royal Infantry Pendant", Description = "Summon Rooks and Queens.", SiegeOnly = true,
                SUMMONS = {"Rook", "Queen"}},
            HardHat = {DisplayName = "Hard Hat", Description = "Repairs restore 50% for 1 material.", SiegeOnly = true, SHARE = 0.5, MATERIALS = 1},
            SluggishDoll = {DisplayName = "Minsky's Sluggish Doll", Description = "+2 shotgun range. Moving costs 2 energy.",
                Cursed = true, SiegeOnly = true, MOVE_COST = 2, RANGE = 2},
            ResourceDoll = {DisplayName = "Minsky's Resource Doll", Description = "With an empty bag, reload with your health: 1 health per shell, down to 1.",
                Cursed = true, SiegeOnly = true},
            LiegeDoll = {DisplayName = "Minsky's Liege Doll", Description = "Summoning costs half. Your shotgun deals 5% less damage.",
                Cursed = true, SiegeOnly = true, COST_SHARE = 0.5},
            SilverStock = {DisplayName = "Silver Stock", Description = "Your first shot each turn is free.", Price = 60},
            GoldenStock = {DisplayName = "Golden Stock", Description = "Shoot twice per turn.", Price = 100, SHOTS = 2},
            PowerClasps = {DisplayName = "Power Clasps", Description = "Gain 3 energy per turn instead of 2.", SiegeOnly = true, ENERGY = 3},
            PieceOffering = {DisplayName = "Piece Offering", Description = "Your summons' kills give you back 1 energy.", SiegeOnly = true, ENERGY = 1},
            -- Each stack takes STACK_KILLS more kills than the last (10, 20, 30, 40, 50) and adds DAMAGE to the King's
            -- shots and abilities
            HuntersSouvenir = {DisplayName = "Hunter's Souvenir", Description = "Each stack is +10% damage for your King, up to 5 stacks. The first takes 10 kills, and each one after takes 10 more than the last.",
                SiegeOnly = true, STACK_KILLS = 10, MAX_STACKS = 5, DAMAGE = 0.1},
            SoulLantern = {DisplayName = "Soul Lantern", Description = "Every 3 kills by you or your summons give you back 1 energy.", SiegeOnly = true, KILLS = 3, ENERGY = 1},
        },
    },

    Shop = {
        INVENTORY_SIZE = 3,
        -- Chance a Shop is Minsky's Market, which only sells Cursed Dolls
        MINSKY_CHANCE = 0.2,
    },

    -- Mystery encounters, rolled on entry and never the same one twice in a row
    -- The current region's Regional Encounters join this pool, each at most once per run
    Mystery = {
        ENCOUNTERS = {"Gunsmith", "Ambush", "Altar", "Treasure", "Barracks", "Doctor", "HolyRook", "Gambler"},

        Gunsmith = {COST = 50, DAMAGE = 1},
        Ambush = {
            DAMAGE = 3,
            KING_TILE = {5, 5},
            RING_MIN = 2,
            RING_MAX = 3,
        },
        Altar = {BLOOD_COST = 4, BLOOD_HEALTH = 2, ROYAL_COST = 6, ROYAL_DAMAGE = 2},
        Treasure = {
            SIZE = 9,
            DIGS = 5,
            DIG_SIZE = 3,
            -- Silver for finding it on dig 1, 2, 3...
            Rewards = {60, 50, 40, 30, 20},
            CONSOLATION = 5,
        },
        Barracks = {HEALTH = 1, DAMAGE = 1},
        Doctor = {VITALITY = 2},
        HolyRook = {POWER_CHARGE = 25, POWER_HEALTH = 2, VITALITY_HEAL = 2, VITALITY_ENERGY = 1},
        -- One wager, paid in either pouch Gold or Silver
        Gambler = {WAGER = 50, CURRENCIES = {"Gold", "Silver"}, WIN_CHANCE = 0.5},
    },

    --REGIONS--

    -- Exclusives are the region's Regional Encounters: Mysteries that can only roll in that region
    -- Enabled = false keeps an encounter out of the pool until its content is designed
    -- Tiles are {column, row}; Rows and Columns are inclusive ranges
    Exclusives = {
        -- Cross a 2 wide cliff path to the far end while two Sniper Bishops on the board's edges shell it
        DeadmanWalking = {
            Region = "Cliffside",
            Enabled = true,
            -- The only columns the King can stand on; he starts at the near end and wins at the far one
            PATH_COLUMNS = {5, 6},
            KING_TILE = {5, 1},
            -- One sniper on each edge column, each on a random row from SNIPER_ROWS (never the same row), rolled every fight
            SNIPER_COLUMNS = {1, 10},
            SNIPER_ROWS = {3, 8},
            -- Each sniper marks this many path tiles every enemy turn and fires on them the next one
            MARKS_PER_SNIPER = 2,
            -- Marks land on path rows from this far behind the King to this far ahead
            MARK_BEHIND = 1,
            MARK_AHEAD = 2,
            SNIPER_DAMAGE = 3,
            -- Chance a volley pins the King down instead: the first sniper covers his row, the second the row ahead, so
            -- he has to step back or stun a sniper. Never two in a row, and never while he's on the first row
            PIN_CHANCE = 0.35,
            -- A sniper hit by a summoned piece skips this many turns instead of taking damage
            STUN_TURNS = 1,
            SUMMONABLE = {"Rook", "Queen"},
        },
        -- Escort a payload up the board while Rooks and Bishops throw themselves at it
        DangerousPayload = {
            Region = "Outskirts",
            Enabled = true,
            PAYLOAD_TILE = {5, 1},
            KING_TILE = {4, 1},
            -- It rolls one row every ROLL_TURNS enemy turns and is delivered on the roll after reaching the far row
            ROLL_TURNS = 2,
            -- The army is only Rooks and Bishops, bought with the allocation; a fresh wave worth WAVE_SHARE of it
            -- arrives on the back rows every WAVE_TURNS enemy turns
            POOL = {"Rook", "Bishop"},
            WAVE_SHARE = 0.5,
            WAVE_TURNS = 3,
            HUNTERS = {Rook = true, Bishop = true},
            -- Walking away from the payload costs this much pouch Gold (never below 0)
            LEAVE_GOLD = 100,
        },
        FallenKnight = {
            Region = "Gravehollow",
            Enabled = true,
            -- He takes a Knight's share of the allocation; the rest buys his supporting army
            POINTS = 3,
            TILE = {5, 10},
            ArmyBonus = {Health = 2, Damage = 1},
            -- His army is only Fallen pieces: no Kings, Queens or plain pieces
            POOL = {"FallenPawn", "FallenBishop", "FallenRook"},
        },
        -- A dark maze of walls haunted by Ghosts and Zombies, with chests of Gold along the way
        HauntedMansion = {
            Region = "Gravehollow",
            Enabled = true,
            KING_TILE = {1, 1},
            -- The King wins by stepping onto any of these
            EXITS = {{10, 10}},
            -- Rows of the maze from row 10 at the top down to row 1; # is a wall, G a Ghost, Z a Zombie,
            -- $ a chest of Gold, A an Artifact chest, . empty
            LAYOUT = {
                "..#...Z#..",
                ".G#.##.#.#",
                ".##..#...#",
                "...#.#.#G.",
                "$#.#...#.#",
                ".#..##Z#..",
                ".##..#..#A",
                "..Z#.G.##.",
                "#.##.#....",
                "....$#.##.",
            },
            -- Pouch Gold in a $ chest; an A chest gives an Artifact, or ARTIFACT_SILVER when none are left to find
            CHEST_GOLD = 50,
            ARTIFACT_SILVER = 30,
            -- Tiles further than this from the King are dark
            LIGHT_RANGE = 2,
        },
    },

    -- AIWeights multiply the enemy AI's directive weights; Risk scales how much pieces fear losing health
    Regions = {
        KingsThrone = {
            DisplayName = "King's Throne",
            Act = 1,
            BossClass = "Monarch",
            EnemyPool = {"Pawn", "Knight", "Bishop", "Rook", "Regent", "GuardPawn"},
            Exclusives = {},
            AIWeights = {Defend = 1.3, Teamwork = 1.15, Attack = 0.9},
            Risk = 1.25,
        },

        ThornedForest = {
            DisplayName = "Thorned Forest",
            Act = 1,
            BossClass = "Hunter",
            EnemyPool = {"Pawn", "Knight", "Bishop", "Rook", "ArcherBishop", "ScoutPawn"},
            Exclusives = {},
            AIWeights = {Position = 1.4, Teamwork = 1.4},
            Risk = 1,
        },

        Cliffside = {
            DisplayName = "Cliffside",
            Act = 2,
            BossClass = "Outlaw",
            EnemyPool = {"Pawn", "Knight", "Bishop", "Rook", "ProwlerRook", "SkirmisherPawn"},
            Exclusives = {"DeadmanWalking"},
            AIWeights = {Position = 1.5, Advance = 1.2, Attack = 0.9},
            Risk = 1,
        },

        Outskirts = {
            DisplayName = "Outskirts",
            Act = 2,
            BossClass = "Gunslinger",
            EnemyPool = {"Pawn", "Knight", "Bishop", "Rook", "SharpshooterKnight", "DynamiterPawn"},
            Exclusives = {"DangerousPayload"},
            AIWeights = {Attack = 1.4, Evade = 0.7, Defend = 0.8},
            Risk = 0.7,
        },

        Gravehollow = {
            DisplayName = "Gravehollow",
            Act = 3,
            BossClass = "Reaper",
            EnemyPool = {"Pawn", "Knight", "Bishop", "Rook", "Necromancer", "GraveKnight"},
            Exclusives = {"FallenKnight", "HauntedMansion"},
            AIWeights = {Defend = 1.2, Attack = 1.1},
            Risk = 0.85,
        },
    },

    -- The Fallen Knight companion starts each battle this many columns right of the King
    COMPANION_OFFSET = 1,

    --CO-OP--

    -- Up to 4 players run an Expedition together from a Multiplayer lobby, fighting on one board with team turns
    Coop = {
        MAX_PLAYERS = 4,
        -- A co-op run can't start with fewer (solo runs are on the Singleplayer screen)
        MIN_PLAYERS = 2,
        -- The board grows by this many tiles each way for every player past the first (10, 12, 14, 16)
        BOARD_GROWTH = 2,
        -- Every enemy budget (start, growth, Elite and Boss) is multiplied by the party size's entry, rounded half up
        BUDGET_MULTIPLIER = {1, 1.75, 2.5, 3.25},
        -- A King who fell in a won fight comes back with this share of his max health, rounded up
        REVIVE_HEALTH = 0.5,
        -- The party votes on map nodes and on these Mysteries, which can end in a fight (fight or walk away); every
        -- other choice (Rest Sites, Shops, Treasure Hunts, the other Mysteries) each player makes for themselves, and
        -- the party moves on once everyone is done
        VOTED_ENCOUNTERS = {Ambush = true, FallenKnight = true, DeadmanWalking = true, DangerousPayload = true, HauntedMansion = true},
        -- Once someone has voted, the rest have this long before the votes cast decide
        VOTE_TIME = 30,
    },
}

return ExpeditionConfig
