-- Siege: hold the base on the near edge of the board against waves of pieces marching down from the far edge
-- Numbers marked "assumed" aren't in the design notes yet and are first guesses to tune
local SiegeConfig = {
    -- The run ends when the base or every King falls
    BASE_HEALTH = 200,
    -- The near row is the base; enemies that reach it crash into it for their remaining health (assumed) and are gone
    BASE_ROW = 1,
    -- Stepping onto one of these base tiles takes the King down into the supply room
    DOOR_TILES = {{5, 1}, {6, 1}},
    KING_TILE = {5, 2},

    -- Solo Kings come back this many times before the run ends; in co-op the others revive him instead (Phase 3)
    RESPAWNS = 3,

    -- Shells the whole team shares, and the most one King carries in his bag on top of what's in the gun
    TEAM_SHELLS = 200,
    BAG_SIZE = 20,
    -- Past the outer barrier row is the base zone: enemies there (or stepping in) move and attack only 1 tile, so
    -- Rooks, Bishops and Queens can't snipe the base from across the board. Jumpers step like a King inside it
    BASE_ZONE_TOP = 3,

    -- Every King carries his own healing items; Doctor Rook hands them out from the team's stock, one at a time
    -- Stock before Markel's first restock and how many of each a King can carry are assumed
    Items = {
        Bandage = {
            DisplayName = "Bandage",
            Description = "Heals 15% of your health, but not past 65%. Free.",
            Cost = 0,
            HEAL = 0.15,
            CAP = 0.65,
            MAX_CARRIED = 5,
        },
        MedicalKit = {
            DisplayName = "Medical Kit",
            Description = "Heals you to full. Costs 1 energy.",
            Cost = 1,
            MAX_CARRIED = 2,
        },
    },
    ITEM_ORDER = {"Bandage", "MedicalKit"},
    START_STOCK = {Bandage = 3, MedicalKit = 1},

    -- Seconds: each turn (the supply room too) and the time between waves
    TURN_TIME = 30,
    WAVE_TIME = 60,

    -- Wave point budgets: the first wave has FIRST_POINTS and each wave after adds POINTS_PER_WAVE
    FIRST_POINTS = 5,
    POINTS_PER_WAVE = 2,
    -- Every 10th wave is big: a boss on wave 10 and every 20 waves after (30, 50...), an Elite wave with a Queen on
    -- the rest (20, 40...), with 2 Queens from TWO_QUEENS_FROM on
    BIG_EVERY = 10,
    FIRST_BOSS = 10,
    BOSS_EVERY = 20,
    TWO_QUEENS_FROM = 40,
    -- Boss Kings fight with a class's abilities like Expedition bosses; health grows with each boss (assumed)
    BOSS_CLASSES = {"Monarch", "Reaper", "Hunter", "Gunslinger", "Outlaw"},
    BOSS_HEALTH = 30,
    BOSS_HEALTH_PER_BOSS = 15,
    -- Each 10 waves bring a new enemy into the pool, from the wave listed
    POOL = {"Pawn", "Knight", "Bishop", "Rook"},
    Unlocks = {
        {Wave = 11, Type = "Regent"},
        {Wave = 21, Type = "Necromancer"},
    },
    AI_RATING = 1000,
    -- The army marches on the base far harder than Expedition armies chase the King
    AI_WEIGHTS = {Advance = 4},

    -- Silver for each enemy killed, by its wave points (a Pawn is 1); a boss King pays BOSS_SILVER
    SILVER_PER_POINT = 1,
    BOSS_SILVER = 25,

    -- Gold and XP for every wave the base held (assumed)
    REWARD_PER_WAVE = {Gold = 20, Exp = 10},

    Barriers = {
        -- Players shoot through every barrier but the Ballista; enemies can't move through any of them
        HeavyBarrier = {DisplayName = "Heavy Barrier", Description = "Blocks enemies. You can shoot through it but not walk through it."},
        LightBarrier = {DisplayName = "Light Barrier", Description = "Blocks enemies. You can shoot and walk through it.", Passable = true},
    },
    -- Repairing a barrier next to the King costs REPAIR_COST energy and restores REPAIR_SHARE of its health, once a turn
    REPAIR_COST = 1,
    REPAIR_SHARE = 0.25,
    REPAIR_RANGE = 1,

    -- Two layers in front of the base, all Heavy but 4 Light Barriers: the outer row has gaps, and the inner row's
    -- Light Barriers sit right behind them so the King can walk out through a gap
    Layout = {
        {Type = "HeavyBarrier", Row = 4, Columns = {1, 2, 4, 7, 9, 10}},
        {Type = "HeavyBarrier", Row = 3, Columns = {1, 2, 4, 7, 9, 10}},
        {Type = "LightBarrier", Row = 3, Columns = {3, 5, 6, 8}},
    },
}

function SiegeConfig.IsBarrier(pieceType)
    return SiegeConfig.Barriers[pieceType] ~= nil
end

function SiegeConfig.IsPassable(pieceType)
    local barrier = SiegeConfig.Barriers[pieceType]
    return barrier ~= nil and barrier.Passable == true
end

function SiegeConfig.IsInBaseZone(row)
    return row <= SiegeConfig.BASE_ZONE_TOP
end

function SiegeConfig.IsDoor(column, row)
    for _, tile in ipairs(SiegeConfig.DOOR_TILES) do
        if tile[1] == column and tile[2] == row then return true end
    end

    return false
end

-- A King walks through a passable barrier: two tiles in a straight or diagonal line, the barrier in the middle
-- Returns the middle tile when the move is a pass-through
function SiegeConfig.GetPassThrough(fromColumn, fromRow, toColumn, toRow, getTypeAt)
    local columnStep, rowStep = toColumn - fromColumn, toRow - fromRow
    if math.max(math.abs(columnStep), math.abs(rowStep)) ~= 2 then return nil end
    if columnStep % 2 ~= 0 or rowStep % 2 ~= 0 then return nil end

    local middleColumn, middleRow = fromColumn + columnStep / 2, fromRow + rowStep / 2
    if not SiegeConfig.IsPassable(getTypeAt(middleColumn, middleRow)) then return nil end

    return middleColumn, middleRow
end

function SiegeConfig.IsBossWave(wave)
    return wave >= SiegeConfig.FIRST_BOSS and (wave - SiegeConfig.FIRST_BOSS) % SiegeConfig.BOSS_EVERY == 0
end

function SiegeConfig.IsEliteWave(wave)
    return wave % SiegeConfig.BIG_EVERY == 0 and not SiegeConfig.IsBossWave(wave)
end

function SiegeConfig.GetWavePoints(wave)
    return SiegeConfig.FIRST_POINTS + SiegeConfig.POINTS_PER_WAVE * (wave - 1)
end

function SiegeConfig.GetPool(wave)
    local pool = table.clone(SiegeConfig.POOL)

    for _, unlock in ipairs(SiegeConfig.Unlocks) do
        if wave >= unlock.Wave then
            table.insert(pool, unlock.Type)
        end
    end

    return pool
end

return SiegeConfig
