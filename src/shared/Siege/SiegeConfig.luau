-- Siege: hold the base on the near edge of the board against waves of pieces marching down from the far edge
-- Numbers marked "assumed" aren't in the design notes yet and are first guesses to tune
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)

local SiegeConfig = {
    -- The run ends when the base or every King falls
    BASE_HEALTH = 200,
    -- The near row is the base; enemies that reach it crash into it for their remaining health (assumed) and are gone
    BASE_ROW = 1,
    -- The supply room's doors: a King standing on one can go down into the room
    DOOR_TILES = {{5, 1}, {6, 1}},
    -- A King anywhere inside the L walls can go down too: {first column, top row, last column}
    ROOM_AREA = {4, 2, 7},
    KING_TILE = {5, 2},

    -- Solo Kings come back this many times before the run ends; in co-op the others revive him instead
    RESPAWNS = 3,

    -- Co-op: the board grows like co-op Expedition's (12x12, 14x14, 16x16). The base, the L walls and the doors stay
    -- in the middle of the near rows, the outer wall on row OUTER_ROW stretches to both edges with an OUTER_GAP wide
    -- gap of Light Barriers, and the far rows (the enemies' side) move out to the far edge
    OUTER_ROW = 5,
    COOP_OUTER_GAP = 3,
    -- Co-op Kings start side by side on row 2 between the L walls, in this order (columns on the 10x10 board)
    COOP_KING_COLUMNS = {5, 6, 4, 7},
    -- Co-op: a King who falls lies on his tile, out of the fight, until a teammate within REVIVE_RANGE revives him
    -- for REVIVE_COST energy; he gets up with REVIVE_HEALTH of his health
    REVIVE_COST = 1,
    REVIVE_HEALTH = 0.75,
    REVIVE_RANGE = 1,
    -- Co-op Ready, at the intermission or to start a wave early: more than this share of the Kings still in the run
    READY_SHARE = 0.5,
    -- After an early clear and during the intermission only moving, reloading, repairing, reviving and the Inventory's
    -- items can be used
    FREE_PLAY_ACTIONS = {Move = true, Reload = true, Revive = true},
    -- A King hops through up to this many Light Barriers stacked in a line in one move
    PASS_GATES = 2,

    -- The intermission's camp on the 10x10 board, solid while it's up: the wagon tavern on D8-F9 (WAGON_TILE is the
    -- middle of its front) with the merchants standing in front of it
    WAGON_TILE = {5, 8},
    WAGON_TILES = {{4, 8}, {5, 8}, {6, 8}, {4, 9}, {5, 9}, {6, 9}},
    MERCHANT_TILES = {Minsky = {4, 7}, Markel = {6, 7}},

    -- Shells the whole team shares, and the most one King carries in his bag on top of what's in the gun
    TEAM_SHELLS = 200,
    BAG_SIZE = 20,
    -- The Gunsmith's bag upgrade: BAG_STEP more room each time, up to MAX_BAG, the price doubling from BAG_PRICE
    BAG_STEP = 5,
    MAX_BAG = 40,
    BAG_PRICE = 400,
    -- Past the outer barrier row is the base zone: enemies there (or stepping in) move and attack only 1 tile, so
    -- Rooks, Bishops and Queens can't snipe the base from across the board. Jumpers step like a King inside it
    BASE_ZONE_TOP = 4,

    -- Every King carries his own healing items; Doctor Rook hands them out from the team's stock, one at a time
    -- Stock before Markel's first restock and how many of each a King can carry are assumed
    Items = {
        Bandage = {
            DisplayName = "Bandage",
            Description = "Heals 15% of your health, but not past 75%. Free.",
            Cost = 0,
            HEAL = 0.15,
            CAP = 0.75,
            MAX_CARRIED = 5,
        },
        MedicalKit = {
            DisplayName = "Medical Kit",
            Description = "Heals you to full. Costs 1 energy.",
            Cost = 1,
            MAX_CARRIED = 2,
        },
        VigorPotion = {
            DisplayName = "Vigor Potion",
            Description = "Heals 12% at the start of your next 3 turns, and you take 10% less damage until then. Free.",
            Cost = 0,
            REGEN = 0.12,
            GUARD = 0.1,
            TURNS = 3,
            MAX_CARRIED = 2,
        },
        StimShot = {
            DisplayName = "Stim Shot",
            Description = "+2 energy at the start of your next 4 turns. Free.",
            Cost = 0,
            ENERGY = 2,
            TURNS = 4,
            MAX_CARRIED = 2,
        },
    },
    -- Vigor Potions and Stim Shots work at the start of each of the next TURNS turns, and stack. They wait while the
    -- board is clear
    ITEM_ORDER = {"Bandage", "MedicalKit", "VigorPotion", "StimShot"},
    -- Doctor Rook's stock at the start of a run, for each player
    START_STOCK_PER_PLAYER = {Bandage = 5, MedicalKit = 1},

    -- Seconds: each turn (the supply room too) and the time between waves
    TURN_TIME = 30,
    WAVE_TIME = 60,
    -- Every WAVE_TIME_EVERY waves the team gets through, the time between waves drops by WAVE_TIME_STEP, down to
    -- MIN_WAVE_TIME (60, 50, 40, 30)
    WAVE_TIME_EVERY = 20,
    WAVE_TIME_STEP = 10,
    MIN_WAVE_TIME = 30,

    -- Wave point budgets: the first wave has FIRST_POINTS and each wave after adds POINTS_PER_WAVE
    FIRST_POINTS = 5,
    POINTS_PER_WAVE = 2,
    -- Every 10th wave is big: a boss on wave 10 and every 20 waves after (30, 50...), an Elite wave with a Queen on
    -- the rest (20, 40...), with 2 Queens from TWO_QUEENS_FROM on
    BIG_EVERY = 10,
    FIRST_BOSS = 10,
    BOSS_EVERY = 20,
    TWO_QUEENS_FROM = 40,
    -- From this wave every big wave is a boss, with LATE_BOSS_QUEENS Queens beside him (no more Elite waves)
    LATE_BOSS_FROM = 100,
    LATE_BOSS_QUEENS = 3,
    -- The Boss Events bosses by their class, each with his own army on top of the wave's points: the first three follow
    -- the Acts (either region's boss), then each is a random one of the five
    BOSS_ORDER = {{"Monarch", "Hunter"}, {"Outlaw", "Gunslinger"}, {"Reaper"}},
    BOSS_CLASSES = {"Monarch", "Hunter", "Outlaw", "Gunslinger", "Reaper"},
    -- What a boss deals to a barrier in his way or the base's doors when he can't reach a King; grows with the party
    BOSS_STRIKE = 5,
    -- Taken off what a boss takes from a Detonate Barrier, a Ballista, and Explosive and Venomous Slugs (not the shot itself)
    BOSS_RESISTANCE = 0.7,
    -- The enemies every wave starts from; beating a boss adds all of his region's pieces for the rest of the run
    POOL = {"Pawn", "Knight", "Bishop", "Rook"},
    -- From wave SCALE_FROM, every SCALE_EVERY waves (11, 21, 31...) enemies get SCALE_HEALTH more health (each step
    -- adding at most SCALE_HEALTH_CAP) and SCALE_DAMAGE more damage. Bosses get the health only
    SCALE_FROM = 11,
    SCALE_EVERY = 10,
    SCALE_HEALTH = 0.25,
    SCALE_HEALTH_CAP = 15,
    SCALE_DAMAGE = 2,
    -- Each step also makes every piece worth this many more points (a Pawn 1, 2, 3...): they take more of the wave's
    -- budget, so fewer come, and their kills pay more Silver
    SCALE_POINTS = 1,
    -- A respawned King comes back with this share of his health
    RESPAWN_HEALTH = 0.75,
    -- The enemies' AI rating goes up by AI_RATING_STEP every AI_RATING_EVERY waves (20, 40, 60, 80), up to AI_RATING_MAX
    -- Every rating it lands on must be a key of AIConfig.Ratings
    AI_RATING = 1000,
    AI_RATING_STEP = 500,
    AI_RATING_EVERY = 20,
    AI_RATING_MAX = 3000,
    -- The army marches on the base far harder than Expedition armies chase the King
    AI_WEIGHTS = {Advance = 4},

    -- Silver for each enemy killed, SILVER_PER_POINT for each of its wave points (a Pawn is 1 point);
    -- a boss King pays BOSS_SILVER
    SILVER_PER_POINT = 3,
    BOSS_SILVER = 25,

    -- Gold and XP for every wave the base held (assumed)
    REWARD_PER_WAVE = {Gold = 20, Exp = 10},
    -- The most each King earns for pressing Ready on a clear board to start the next wave early; it shrinks with the
    -- wave timer, down to nothing
    EARLY_BONUS = {Gold = 100, Silver = 150},

    Barriers = {
        -- Players shoot through every barrier but the Ballista; enemies can't move through any of them
        HeavyBarrier = {DisplayName = "Heavy Barrier", Description = "Blocks enemies. You can shoot through it but not walk through it."},
        LightBarrier = {DisplayName = "Light Barrier", Description = "Blocks enemies. You can shoot and walk through it.", Passable = true},
        -- Barrier damage is a flat part plus a share of the enemy's max health, rounded up (SiegeConfig.GetPercentDamage)
        -- An enemy takes THORNS of its max health every time it attacks it
        SpikedBarrier = {DisplayName = "Spiked Barrier", Description = "Blocks enemies. Enemies take 15% of their max health every time they hit it.", THORNS = 0.15},
        -- Destroyed by an enemy, it blows up on every enemy within BLAST tiles for BLAST_DAMAGE + BLAST_SHARE of its max health
        DetonateBarrier = {DisplayName = "Detonate Barrier", Description = "Blocks enemies. When an enemy destroys it, it explodes in a 3x3 for 5 damage + 85% of each enemy's max health. Bosses take 70% less.",
            BLAST = 1, BLAST_DAMAGE = 5, BLAST_SHARE = 0.85},
        -- A King next to it fires a bolt RANGE tiles straight up the board, DAMAGE + SHARE of each enemy's max health to
        -- every enemy on the way, then it reloads for COOLDOWN of his turns. Players can't shoot through it
        BallistaBarrier = {DisplayName = "Ballista", Description = "Blocks enemies and your shots. Stand next to it and click it to fire 6 tiles up the board for 10 damage + 75% of each enemy's max health. Bosses take 70% less. 1 energy, then 3 turns to reload.",
            BlocksShots = true, RANGE = 6, DAMAGE = 10, SHARE = 0.75, COST = 1, COOLDOWN = 3},
    },
    -- The Gunsmith in the supply room: each upgrade is +DAMAGE shotgun damage or room for AMMO more shots for that King.
    -- Each has its own price, which doubles every time that one is bought (50, 100, 200, 400...) up to MAX_PRICE
    Gunsmith = {PRICE = 50, MAX_PRICE = 2000, DAMAGE = 1, AMMO = 1},

    -- Special shells sold by Markel, carried in the Inventory apart from the bag. A picked slug is what Reload loads
    Slugs = {
        -- Poison is a burn of POISON of the piece's max health a turn: a new hit restarts it
        Venomous = {DisplayName = "Venomous Slugs", Description = "Poisons what it hits: 20% of its max health a turn for 3 turns. A new hit restarts it. Bosses take 70% less.", POISON = 0.2, TURNS = 3},
        -- Every piece hit blows up: itself for HIT_DAMAGE + HIT_SHARE of its max health, the enemies around it for
        -- BLAST_DAMAGE + BLAST_SHARE of theirs plus the shot's damage on the piece hit
        Explosive = {DisplayName = "Explosive Slugs", Description = "Every piece hit explodes: it takes 10 + 75% of its max health on top of the shot, and enemies around it take 5 + 50% of their max health + the shot's damage. Bosses take 70% less from the explosion.",
            BLAST = 1, HIT_DAMAGE = 10, HIT_SHARE = 0.75, BLAST_DAMAGE = 5, BLAST_SHARE = 0.5},
        -- Each Heavy shell does SHARE more of its own damage, rounded up
        Heavy = {DisplayName = "Heavy Slugs", Description = "+50% shotgun damage.", SHARE = 0.5},
    },
    SLUG_ORDER = {"Venomous", "Explosive", "Heavy"},

    -- Markel restocks the team for free at every intermission, then sells hardware for Silver. Chance is how likely he
    -- is to have something that visit; barriers are limited for the whole team, medical items (which go to Doctor
    -- Rook) come MEDICAL_MIN to MEDICAL_MAX of each, the Vial is one per player and slugs one bundle per player
    Markel = {
        SHELLS = 75,
        SHELLS_PER_EXTRA_PLAYER = 50,
        BANDAGES_PER_PLAYER = 1,
        BARRIER_ORDER = {"HeavyBarrier", "LightBarrier", "SpikedBarrier", "DetonateBarrier", "BallistaBarrier"},
        Barriers = {
            HeavyBarrier = {Price = 75, Limit = 5, Chance = 1},
            LightBarrier = {Price = 50, Limit = 5, Chance = 1},
            SpikedBarrier = {Price = 150, Limit = 3, Chance = 0.4},
            DetonateBarrier = {Price = 150, Limit = 3, Chance = 0.4},
            BallistaBarrier = {Price = 200, Limit = 1, Chance = 0.1},
        },
        Medical = {
            Bandage = {Price = 5, Chance = 1},
            MedicalKit = {Price = 20, Chance = 1},
            VigorPotion = {Price = 15, Chance = 0.4},
            StimShot = {Price = 25, Chance = 0.4},
        },
        MEDICAL_MIN = 2,
        MEDICAL_MAX = 5,
        Vial = {Price = 75, Chance = 1},
        Slugs = {Price = 40, Chance = 0.1, COUNT = 20},
        -- Always stocked, as many as the team can pay for; each buy adds COUNT to the team's shells
        Shells = {Price = 30, COUNT = 20, DisplayName = "Shells", Description = "20 shells for the team's Ammo Cabinet."},
        -- Always stocked, as many as the team can pay for; each buy adds COUNT to the plank pile
        Materials = {Price = 30, COUNT = 5, DisplayName = "Repair Materials", Description = "5 repair materials for the team's plank pile."},
    },

    -- Minsky offers each player his own STOCK artifacts, and sometimes one hand sewn doll. What they do is in
    -- ExpeditionConfig.Artifacts.Pool; a King holds at most its MAX, dolls included
    Minsky = {
        STOCK = 3,
        -- Selling an artifact back pays SELL_SHARE of what he sells it for
        SELL_SHARE = 0.5,
        -- A King starts with room for ExpeditionConfig.Artifacts.MAX artifacts; each bag upgrade adds one, up to
        -- MAX_SLOTS, the price doubling from SLOT_PRICE up to SLOT_MAX_PRICE
        MAX_SLOTS = 10,
        SLOT_PRICE = 150,
        SLOT_MAX_PRICE = 2000,
        DOLL_CHANCE = 0.25,
        -- Prices set by Nikolas, Dec 18 2026, some changed Dec 25
        Artifacts = {
            StealthCloth = 235, WingedBoots = 210, GuardianTotem = 250, GuardianToken = 175, HandcraftedScope = 200,
            SilverHorseshoe = 75, PristinePocketWatch = 100, InfantryBadge = 100, RoyalInfantryPendant = 150, HardHat = 90,
            SilverStock = 150, GoldenStock = 250, WornCleats = 150, PowerClasps = 400, CavalryDrape = 500, HornFlute = 500,
            HuntersSouvenir = 400, SoulLantern = 175, PieceOffering = 200,
        },
        -- An artifact's rarity comes from its price: the highest one whose MinPrice it reaches. Weight is each stock
        -- slot's chance of rolling that rarity
        RARITY_ORDER = {"Common", "Rare", "Epic", "Legendary"},
        Rarities = {
            Common = {MinPrice = 0, Weight = 50},
            Rare = {MinPrice = 150, Weight = 30},
            Epic = {MinPrice = 200, Weight = 12},
            Legendary = {MinPrice = 250, Weight = 8},
        },
        Dolls = {DoubleEdgedDoll = 150, SluggishDoll = 120, ResourceDoll = 120, LiegeDoll = 90, PuppeteerDoll = 90},
        -- Where Siege's version differs from Expedition's
        GUARDIAN_SHIELD = 10,
        -- Dolls that scale damage by a share instead of a flat amount: Shot (the King's own hits), Summon (his summons'
        -- attacks) and Taken (every hit on him). Hits are rounded to the nearest point and never drop below 1
        Scales = {
            DoubleEdgedDoll = {Shot = 1.1, Summon = 1.1, Taken = 1.1},
            LiegeDoll = {Shot = 0.95},
            PuppeteerDoll = {Shot = 0.95, Summon = 0.9},
        },
        Descriptions = {
            GuardianToken = "When a hit would kill you, gain a 10 health shield first. Recharges every intermission.",
            WornCleats = "Your first move each turn is free.",
            DoubleEdgedDoll = "Deal and take 10% more damage from every source.",
            PuppeteerDoll = "Every Command costs 1 energy. Summons deal 10% less damage and your shotgun 5% less.",
        },
    },
    -- Seconds per tile as a King walks through the camp by himself during the intermission
    CAMP_STEP_TIME = 0.16,

    -- Seconds between a King's walks in the supply room that teammates are told about
    ROOM_WALK_COOLDOWN = 0.1,

    -- Build Mode's Repair (intermission only) takes REPAIR_MATERIALS from the team's plank pile and restores REPAIR_SHARE
    -- of a barrier's health
    REPAIR_MATERIALS = 1,
    REPAIR_SHARE = 0.25,

    -- Repair materials: one pool for the team, the plank pile, that every King repairs from
    TEAM_MATERIALS = 30,
    -- The pile gets MATERIALS_RESTOCK more at the start of every MATERIALS_RESTOCK_EVERY-th wave
    MATERIALS_RESTOCK = 10,
    MATERIALS_RESTOCK_EVERY = 10,

    -- Two layers, Heavy with Light Barriers filling their gaps: a straight outer wall across row 5, and the last line,
    -- an L-shaped wall on each side of the doors with its own gap on row 3
    Layout = {
        {Type = "HeavyBarrier", Row = 5, Columns = {1, 2, 3, 4, 7, 8, 9, 10}},
        {Type = "LightBarrier", Row = 5, Columns = {5, 6}},
        {Type = "HeavyBarrier", Row = 3, Columns = {3, 4, 7, 8}},
        {Type = "HeavyBarrier", Row = 2, Columns = {3, 8}},
        {Type = "HeavyBarrier", Row = 1, Columns = {3, 8}},
        {Type = "LightBarrier", Row = 3, Columns = {5, 6}},
    },

    -- Practice's Base Builder starts from one of these, in this order; Custom is an empty board
    TEMPLATE_ORDER = {"Classic", "Stronghold", "TwinGates", "Custom"},
    TEMPLATE_NAMES = {Classic = "Classic", Stronghold = "Stronghold", TwinGates = "Twin Gates", Custom = "Custom"},
}

-- Base Builder templates on the 10x10 board. Build Mode's stock is always the Classic layout's barriers, less the
-- ones a template puts up
SiegeConfig.Templates = {
    Classic = SiegeConfig.Layout,
    -- The outer wall, then two pillars running down to the base with Light Barriers on row 2
    Stronghold = {
        {Type = "HeavyBarrier", Row = 5, Columns = {1, 2, 3, 4, 7, 8, 9, 10}},
        {Type = "LightBarrier", Row = 5, Columns = {5, 6}},
        {Type = "HeavyBarrier", Row = 4, Columns = {4, 7}},
        {Type = "HeavyBarrier", Row = 3, Columns = {4, 7}},
        {Type = "LightBarrier", Row = 2, Columns = {4, 7}},
        {Type = "HeavyBarrier", Row = 1, Columns = {4, 7}},
    },
    -- A two-thick middle with a pair of Light gates on each side, and side walls bending in toward the base
    TwinGates = {
        {Type = "HeavyBarrier", Row = 5, Columns = {1, 4, 5, 6, 7, 10}},
        {Type = "LightBarrier", Row = 5, Columns = {2, 3, 8, 9}},
        {Type = "HeavyBarrier", Row = 4, Columns = {1, 4, 5, 6, 7, 10}},
        {Type = "HeavyBarrier", Row = 3, Columns = {1, 10}},
        {Type = "HeavyBarrier", Row = 2, Columns = {2, 9}},
    },
    Custom = {},
    -- The Siege tutorial's walls: Classic with a hole on D5 for the player to fill. Never offered to pick
    Tutorial = {
        {Type = "HeavyBarrier", Row = 5, Columns = {1, 2, 3, 7, 8, 9, 10}},
        {Type = "LightBarrier", Row = 5, Columns = {5, 6}},
        {Type = "HeavyBarrier", Row = 3, Columns = {3, 4, 7, 8}},
        {Type = "HeavyBarrier", Row = 2, Columns = {3, 8}},
        {Type = "HeavyBarrier", Row = 1, Columns = {3, 8}},
        {Type = "LightBarrier", Row = 3, Columns = {5, 6}},
    },
}

function SiegeConfig.IsBarrier(pieceType)
    return SiegeConfig.Barriers[pieceType] ~= nil
end

-- The name and description of anything the Inventory or Markel lists: items, barriers and slugs
function SiegeConfig.GetGoods(name)
    return SiegeConfig.Items[name] or SiegeConfig.Barriers[name] or SiegeConfig.Slugs[name]
        or (name == "Materials" and SiegeConfig.Markel.Materials or nil)
        or (name == "Shells" and SiegeConfig.Markel.Shells or nil)
end

function SiegeConfig.IsPassable(pieceType)
    local barrier = SiegeConfig.Barriers[pieceType]
    return barrier ~= nil and barrier.Passable == true
end

function SiegeConfig.IsInBaseZone(row)
    return row <= SiegeConfig.BASE_ZONE_TOP
end

-- The doors on the board in play (they stay in the middle of a bigger co-op board)
function SiegeConfig.GetDoorTiles()
    local tiles = {}

    for _, tile in ipairs(SiegeConfig.DOOR_TILES) do
        table.insert(tiles, {BoardConfig.Shift(tile[1], tile[2])})
    end

    return tiles
end

-- Barriers are only built on the players' half of the board (rows 1-5 solo, more on co-op's bigger boards)
function SiegeConfig.IsBuildRow(row)
    return row >= 1 and row <= BoardConfig.SIZE // 2
end

function SiegeConfig.IsDoor(column, row)
    for _, tile in ipairs(SiegeConfig.GetDoorTiles()) do
        if tile[1] == column and tile[2] == row then return true end
    end

    return false
end

-- Inside the last line: between the L walls, below their row 3, a King can go down into the supply room, so the whole
-- team fits in at once rather than two on the doors
function SiegeConfig.IsRoomTile(column, row)
    local left, top = BoardConfig.Shift(SiegeConfig.ROOM_AREA[1], SiegeConfig.ROOM_AREA[2])
    local right = BoardConfig.Shift(SiegeConfig.ROOM_AREA[3], SiegeConfig.ROOM_AREA[2])

    return column >= left and column <= right and row >= 1 and row <= top
end

-- Where a solo King starts and gets back up, on the board in play
function SiegeConfig.GetKingTile()
    return BoardConfig.Shift(SiegeConfig.KING_TILE[1], SiegeConfig.KING_TILE[2])
end

function SiegeConfig.GetWagonTile()
    return BoardConfig.Shift(SiegeConfig.WAGON_TILE[1], SiegeConfig.WAGON_TILE[2])
end

function SiegeConfig.GetMerchantTile(name)
    local tile = SiegeConfig.MERCHANT_TILES[name]

    return BoardConfig.Shift(tile[1], tile[2])
end

-- Every tile the camp takes up, on the board in play
function SiegeConfig.GetCampTiles()
    local tiles = {}

    for _, tile in ipairs(SiegeConfig.WAGON_TILES) do
        table.insert(tiles, {BoardConfig.Shift(tile[1], tile[2])})
    end

    for name in pairs(SiegeConfig.MERCHANT_TILES) do
        table.insert(tiles, {SiegeConfig.GetMerchantTile(name)})
    end

    return tiles
end

-- Where each of count co-op Kings starts: side by side on the solo King's row between the L walls
function SiegeConfig.GetKingTiles(count)
    local tiles = {}

    for i = 1, count do
        local column = SiegeConfig.COOP_KING_COLUMNS[(i - 1) % #SiegeConfig.COOP_KING_COLUMNS + 1]
        table.insert(tiles, {BoardConfig.Shift(column, SiegeConfig.KING_TILE[2])})
    end

    return tiles
end

-- The walls for the board in play: Layout as it is on the 10x10 board; on a bigger board shifted to the middle,
-- with the outer wall stretched to both edges around a COOP_OUTER_GAP wide gap
function SiegeConfig.GetLayout()
    local size = BoardConfig.SIZE
    if size == BoardConfig.DEFAULT_SIZE then return SiegeConfig.Layout end

    local layout = {}

    for _, layer in ipairs(SiegeConfig.Layout) do
        if layer.Row ~= SiegeConfig.OUTER_ROW then
            local columns = {}
            local row = layer.Row

            for _, column in ipairs(layer.Columns) do
                local shifted
                shifted, row = BoardConfig.Shift(column, layer.Row)
                table.insert(columns, shifted)
            end

            table.insert(layout, {Type = layer.Type, Row = row, Columns = columns})
        end
    end

    local gap = SiegeConfig.COOP_OUTER_GAP
    local first = size // 2 - (gap - 1) // 2
    local heavy, light = {}, {}

    for column = 1, size do
        table.insert((column >= first and column < first + gap) and light or heavy, column)
    end

    table.insert(layout, {Type = "HeavyBarrier", Row = SiegeConfig.OUTER_ROW, Columns = heavy})
    table.insert(layout, {Type = "LightBarrier", Row = SiegeConfig.OUTER_ROW, Columns = light})

    return layout
end

-- A template's walls for the board in play. On co-op's bigger boards Classic is GetLayout, and the others are shifted
-- to the middle with their outer wall carried on to both edges in Heavy Barriers
function SiegeConfig.GetTemplateLayout(template)
    if template == "Classic" then return SiegeConfig.GetLayout() end

    local layers = SiegeConfig.Templates[template] or {}
    local size = BoardConfig.SIZE
    if size == BoardConfig.DEFAULT_SIZE then return layers end

    local layout = {}
    local first = BoardConfig.Shift(1, 1)
    local last = BoardConfig.Shift(BoardConfig.DEFAULT_SIZE, 1)

    for _, layer in ipairs(layers) do
        local columns = {}
        local row = layer.Row

        for _, column in ipairs(layer.Columns) do
            local shifted
            shifted, row = BoardConfig.Shift(column, layer.Row)
            table.insert(columns, shifted)
        end

        table.insert(layout, {Type = layer.Type, Row = row, Columns = columns})
    end

    -- Only when the template's outer wall reaches the edges, so it stays closed on the wider board
    local edges = {}
    for _, layer in ipairs(layers) do
        if layer.Row == SiegeConfig.OUTER_ROW then
            edges[1] = edges[1] or table.find(layer.Columns, 1) ~= nil
            edges[2] = edges[2] or table.find(layer.Columns, BoardConfig.DEFAULT_SIZE) ~= nil
        end
    end

    if edges[1] and edges[2] then
        local columns = {}

        for column = 1, size do
            if column < first or column > last then
                table.insert(columns, column)
            end
        end

        table.insert(layout, 1, {Type = "HeavyBarrier", Row = SiegeConfig.OUTER_ROW, Columns = columns})
    end

    return layout
end

-- Build Mode's barriers at the start of a run: enough for any template on the board in play, the most of each type
-- any of them uses
function SiegeConfig.GetTemplateStock()
    local stock = {}

    for _, template in ipairs(SiegeConfig.TEMPLATE_ORDER) do
        local counts = {}

        for _, layer in ipairs(SiegeConfig.GetTemplateLayout(template)) do
            counts[layer.Type] = (counts[layer.Type] or 0) + #layer.Columns
        end

        for name, count in pairs(counts) do
            stock[name] = math.max(stock[name] or 0, count)
        end
    end

    return stock
end

-- A King walks through passable barriers in a straight or diagonal line, up to PASS_GATES of them stacked, landing on
-- the tile right behind the last. Returns the passed barriers' tiles ({column, row}) when the move is a pass-through
function SiegeConfig.GetPassThrough(fromColumn, fromRow, toColumn, toRow, getTypeAt)
    local columnStep, rowStep = toColumn - fromColumn, toRow - fromRow
    local reach = math.max(math.abs(columnStep), math.abs(rowStep))
    if reach < 2 or reach > SiegeConfig.PASS_GATES + 1 then return nil end
    if columnStep ~= 0 and math.abs(columnStep) ~= reach then return nil end
    if rowStep ~= 0 and math.abs(rowStep) ~= reach then return nil end

    local columnDirection, rowDirection = math.sign(columnStep), math.sign(rowStep)
    local gates = {}

    for step = 1, reach - 1 do
        local column, row = fromColumn + columnDirection * step, fromRow + rowDirection * step
        if not SiegeConfig.IsPassable(getTypeAt(column, row)) then return nil end

        table.insert(gates, {column, row})
    end

    return gates
end

-- A summon's moves, carried through Light Barriers like the King: slides keep going past them, and a 1-tile step onto
-- one carries on in that line over up to PASS_GATES of them, landing right behind. It never stops on one
function SiegeConfig.GetSummonMoves(pieceType, team, column, row, isOccupied, getTypeAt)
    local function IsBlocked(blockColumn, blockRow)
        if SiegeConfig.IsPassable(getTypeAt(blockColumn, blockRow)) then return false end

        return isOccupied(blockColumn, blockRow)
    end

    local moves = {}
    local listed = {}

    local function Add(addColumn, addRow)
        local key = addColumn .. "," .. addRow
        if listed[key] or isOccupied(addColumn, addRow) then return end

        listed[key] = true
        table.insert(moves, {Column = addColumn, Row = addRow})
    end

    for _, move in ipairs(PieceRules.GetMoves(pieceType, team, column, row, IsBlocked)) do
        local columnStep, rowStep = move.Column - column, move.Row - row

        if not SiegeConfig.IsPassable(getTypeAt(move.Column, move.Row)) then
            Add(move.Column, move.Row)
        elseif math.max(math.abs(columnStep), math.abs(rowStep)) == 1 then
            for step = 2, SiegeConfig.PASS_GATES + 1 do
                local landColumn, landRow = column + columnStep * step, row + rowStep * step
                if not BoardRules.IsOnBoard(landColumn, landRow) then break end

                if not SiegeConfig.IsPassable(getTypeAt(landColumn, landRow)) then
                    Add(landColumn, landRow)
                    break
                end
            end
        end
    end

    return moves
end

function SiegeConfig.IsBossWave(wave)
    if wave >= SiegeConfig.LATE_BOSS_FROM then
        return wave % SiegeConfig.BIG_EVERY == 0
    end

    return wave >= SiegeConfig.FIRST_BOSS and (wave - SiegeConfig.FIRST_BOSS) % SiegeConfig.BOSS_EVERY == 0
end

function SiegeConfig.IsEliteWave(wave)
    return wave % SiegeConfig.BIG_EVERY == 0 and not SiegeConfig.IsBossWave(wave)
end

-- Queens a big wave adds on top of its points
function SiegeConfig.GetWaveQueens(wave)
    if SiegeConfig.IsBossWave(wave) then
        return wave >= SiegeConfig.LATE_BOSS_FROM and SiegeConfig.LATE_BOSS_QUEENS or 0
    elseif SiegeConfig.IsEliteWave(wave) then
        return wave >= SiegeConfig.TWO_QUEENS_FROM and 2 or 1
    end

    return 0
end

-- players is how many are still in the run (1 solo); co-op waves grow like co-op Expedition's budgets, rounded half up
function SiegeConfig.GetWavePoints(wave, players)
    local points = SiegeConfig.FIRST_POINTS + SiegeConfig.POINTS_PER_WAVE * (wave - 1)
    local multipliers = ExpeditionConfig.Coop.BUDGET_MULTIPLIER
    local multiplier = multipliers[math.clamp(players or 1, 1, #multipliers)]

    return math.floor(points * multiplier + 0.5)
end

-- Silver for a King's next Gunsmith upgrade of a kind, after the ones of that kind he already has. The bag has its own
-- prices and a last size (nil once it's full)
function SiegeConfig.GetUpgradePrice(upgrades, kind)
    if kind == "Bag" then
        if SiegeConfig.GetBagSize(upgrades) >= SiegeConfig.MAX_BAG then return nil end

        return SiegeConfig.BAG_PRICE * 2 ^ upgrades
    end

    return math.min(SiegeConfig.Gunsmith.PRICE * 2 ^ upgrades, SiegeConfig.Gunsmith.MAX_PRICE)
end

function SiegeConfig.GetBagSize(upgrades)
    return math.min(SiegeConfig.BAG_SIZE + SiegeConfig.BAG_STEP * upgrades, SiegeConfig.MAX_BAG)
end

-- How many artifacts a King can hold after this many of Minsky's bag upgrades
function SiegeConfig.GetArtifactSlots(upgrades)
    return math.min(ExpeditionConfig.Artifacts.MAX + upgrades, SiegeConfig.Minsky.MAX_SLOTS)
end

-- Silver for Minsky's next bag upgrade, nil once it's full
function SiegeConfig.GetSlotPrice(upgrades)
    if SiegeConfig.GetArtifactSlots(upgrades) >= SiegeConfig.Minsky.MAX_SLOTS then return nil end

    return math.min(SiegeConfig.Minsky.SLOT_PRICE * 2 ^ upgrades, SiegeConfig.Minsky.SLOT_MAX_PRICE)
end

-- nil for the dolls, which roll on their own
function SiegeConfig.GetArtifactRarity(name)
    local price = SiegeConfig.Minsky.Artifacts[name]
    local rarity = nil
    if not price then return nil end

    for _, tier in ipairs(SiegeConfig.Minsky.RARITY_ORDER) do
        if price >= SiegeConfig.Minsky.Rarities[tier].MinPrice then
            rarity = tier
        end
    end

    return rarity
end

-- The Hunter's Souvenir after this many kills: its stacks, the kills towards the next one, and how many that one takes
-- (nil at full stacks)
function SiegeConfig.GetSouvenirStacks(kills)
    local souvenir = ExpeditionConfig.Artifacts.Pool.HuntersSouvenir
    local stacks = 0
    local needed = souvenir.STACK_KILLS

    while stacks < souvenir.MAX_STACKS and kills >= needed do
        kills -= needed
        stacks += 1
        needed += souvenir.STACK_KILLS
    end

    return stacks, kills, stacks < souvenir.MAX_STACKS and needed or nil
end

-- What Minsky pays back for an artifact he sells for price
function SiegeConfig.GetSellPrice(name)
    local price = SiegeConfig.Minsky.Artifacts[name] or SiegeConfig.Minsky.Dolls[name] or 0

    return math.floor(price * SiegeConfig.Minsky.SELL_SHARE)
end

-- What the Heavy shells in a shot add to a hit; damage is the whole shot's, split evenly between its shells
function SiegeConfig.GetHeavyDamage(damage, heavyShells, shells)
    return math.ceil(math.max(damage, 0) / shells * SiegeConfig.Slugs.Heavy.SHARE) * math.min(heavyShells or 0, shells)
end

-- Barrier and slug damage: flat + share of the piece's max health, rounded up
function SiegeConfig.GetPercentDamage(piece, flat, share)
    return (flat or 0) + math.ceil(piece.MaxHealth * (share or 0))
end

-- Seconds until the next wave once this wave is on the board
function SiegeConfig.GetWaveTime(wave)
    local completed = wave - 1
    local steps = completed // SiegeConfig.WAVE_TIME_EVERY

    return math.max(SiegeConfig.WAVE_TIME - steps * SiegeConfig.WAVE_TIME_STEP, SiegeConfig.MIN_WAVE_TIME)
end

-- Gold and Silver for starting the next wave now, with timeLeft seconds still on this wave's timer
function SiegeConfig.GetEarlyBonus(wave, timeLeft)
    local share = math.clamp(timeLeft / SiegeConfig.GetWaveTime(wave), 0, 1)

    return math.round(SiegeConfig.EARLY_BONUS.Gold * share), math.round(SiegeConfig.EARLY_BONUS.Silver * share)
end

-- How many scaling steps the wave has had (0 before SCALE_FROM)
function SiegeConfig.GetScaleSteps(wave)
    if wave < SiegeConfig.SCALE_FROM then return 0 end

    return (wave - SiegeConfig.SCALE_FROM) // SiegeConfig.SCALE_EVERY + 1
end

function SiegeConfig.GetAIRating(wave)
    local steps = wave // SiegeConfig.AI_RATING_EVERY

    return math.min(SiegeConfig.AI_RATING + SiegeConfig.AI_RATING_STEP * steps, SiegeConfig.AI_RATING_MAX)
end

-- Points every enemy of the wave is worth on top of its normal ones
function SiegeConfig.GetExtraPoints(wave)
    return SiegeConfig.SCALE_POINTS * SiegeConfig.GetScaleSteps(wave)
end

-- Health after a number of growth steps, each adding share of the current health, at most cap, rounded up
function SiegeConfig.Grow(health, steps, share, cap)
    for _ = 1, steps do
        health += math.min(math.ceil(health * share), cap)
    end

    return health
end

function SiegeConfig.IsFreePlayAction(action)
    return SiegeConfig.FREE_PLAY_ACTIONS[action] == true or SiegeConfig.Items[action] ~= nil
end

return SiegeConfig
