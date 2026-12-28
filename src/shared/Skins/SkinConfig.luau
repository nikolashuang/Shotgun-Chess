local ClockworkConfig = require(script.Parent.Parent.Sprites.ClockworkConfig)

-- Cosmetic skins and the crates that drop them. Skins never change stats, hitboxes or timings
-- Board skins color the light and dark tiles; Epic and Legendary boards also show one pixel image of the whole board
-- (art/skins/boards, 16 pixels per tile, row 10 at the top), each tile cut to its own square; 0 until uploaded
local SkinConfig = {
    DEFAULT_BOARD = "Classic",
    DEFAULT_GUN = "Default",

    -- Lowest to highest
    RARITY_ORDER = {"Common", "Rare", "Epic", "Legendary"},
    Rarities = {
        Common = {DisplayName = "Common", Color = Color3.fromHex("E9E3D6")},
        Rare = {DisplayName = "Rare", Color = Color3.fromHex("6FA8DC")},
        Epic = {DisplayName = "Epic", Color = Color3.fromHex("B07CD8")},
        Legendary = {DisplayName = "Legendary", Color = Color3.fromHex("F2B544")},
    },

    -- Duplicates refund this share of the gold paid for that crate
    DUPLICATE_REFUND = 0.1,

    -- Every crate is its own roll: it has its own Odds and only drops skins of its own Kind. A crate without Odds stays
    -- closed (King skins, variants of the classes, aren't made yet). A rarity its Kind has no skins for drops the next one down
    CRATE_ORDER = {"Gameboard", "Shotgun", "King"},
    Crates = {
        Gameboard = {DisplayName = "Gameboard Crate", Kind = "Board", Price = 1000, TenPrice = 8000,
            Odds = {Common = 80, Rare = 15, Epic = 4.5, Legendary = 0.5}},
        Shotgun = {DisplayName = "Gun Skin Crate", Kind = "Shotgun", Price = 1000, TenPrice = 8000,
            Odds = {Common = 80, Rare = 15, Epic = 4.5, Legendary = 0.5}},
        King = {DisplayName = "King Skin Crate", Kind = "King", Price = 1000, TenPrice = 8000},
    },

    -- Painted by art/tools/build_gun_skins.py over the guns' own sprites. Detail is sheet pixels per sprite pixel
    GUN_SHEETS = {
        Basic = {AssetId = "rbxassetid://70386594881702", Detail = 1},
        Rare = {AssetId = "rbxassetid://86959423485930", Detail = 4},
        Epic = {AssetId = "rbxassetid://102028358505255", Detail = 4},
        Legendary = {AssetId = "rbxassetid://75212491221199", Detail = 4},
    },
    -- In sprite pixels: each gun's X on a sheet, and the height of a row. A skin's Row is a pair: unflipped, then flipped
    GUN_SHEET_LAYOUT = {
        Columns = {Pump = 0, DoubleBarrel = 42, BuckBarrel = 78, LongBarrel = 124, KnifeShotty = 180},
        RowHeight = 18,
    },

    -- Kind -> skin list
    Skins = {
        Board = {
            Classic = {DisplayName = "Classic", Rarity = "Common", Starter = true},

            Crimson = {DisplayName = "Crimson", Rarity = "Common", Light = Color3.fromHex("D98C7E"), Dark = Color3.fromHex("8E3B36")},
            Azure = {DisplayName = "Azure", Rarity = "Common", Light = Color3.fromHex("9DB7D5"), Dark = Color3.fromHex("3D5A80")},
            Onyx = {DisplayName = "Onyx", Rarity = "Common", Light = Color3.fromHex("5E5864"), Dark = Color3.fromHex("1E1B22")},
            Moss = {DisplayName = "Moss", Rarity = "Common", Light = Color3.fromHex("B7C98F"), Dark = Color3.fromHex("4F6B3A")},

            -- Accent is a thin inner border on every tile
            BlackGold = {DisplayName = "Black & Gold", Rarity = "Rare", Light = Color3.fromHex("D9B04C"), Dark = Color3.fromHex("1C1A1F"), Accent = Color3.fromHex("8C6A22")},
            IvoryCrimson = {DisplayName = "Ivory & Crimson", Rarity = "Rare", Light = Color3.fromHex("EDE4D0"), Dark = Color3.fromHex("8C1C2B"), Accent = Color3.fromHex("C9A66B")},
            Buckshot = {DisplayName = "Royal Buckshot", Rarity = "Rare", Light = Color3.fromHex("C9C2B8"), Dark = Color3.fromHex("3B3544"), Accent = Color3.fromHex("B8342F")},

            Ruined = {DisplayName = "Ruined Chessboard", Rarity = "Epic", Light = Color3.fromHex("A89C88"), Dark = Color3.fromHex("4A4038"), Image = 88505947358700,
                Images = {[12] = 96429733727401, [14] = 118896527762423, [16] = 102970228687199}},
            Castle = {DisplayName = "Abandoned Castle", Rarity = "Epic", Light = Color3.fromHex("8F8678"), Dark = Color3.fromHex("3E3A3F"), Image = 86416065989327,
                Images = {[12] = 90854799828740, [14] = 115432348358555, [16] = 92674930490793}},

            -- Legendary boards are animated (LegendaryBoardController): Frame is the strip sheet of the frame around the
            -- board while waiting (Idle) and on your turn (Turn); Glow lights single runes, on the GlowTiles printed by
            -- build_shrine_sheets.py. Everything is keyed by board size
            Shrine = {DisplayName = "Enchanted Shrine", Rarity = "Legendary", Light = Color3.fromHex("999B89"), Dark = Color3.fromHex("37433E"), Image = 121569563904996,
                Images = {[12] = 84791289661273, [14] = 125864096250682, [16] = 98136342729039},
                Frame = {
                    Frames = 24,
                    Fps = 10,
                    Idle = {[10] = 118621110681531, [12] = 86132106226729, [14] = 102532281105550, [16] = 114506031559792},
                    Turn = {[10] = 94014114495346, [12] = 78427884702792, [14] = 74852437699268, [16] = 101695710143167},
                },
                Glow = {[10] = 140538075556043, [12] = 93635264724341, [14] = 76872383824700, [16] = 83252544716376},
                GlowTiles = {
                    [10] = {{1, 10}, {2, 8}, {3, 3}, {4, 1}, {4, 5}, {4, 9}, {6, 2}, {6, 4}, {7, 7}, {9, 8}, {10, 2}, {10, 10}},
                    [12] = {{1, 6}, {1, 10}, {3, 1}, {3, 9}, {3, 11}, {4, 4}, {5, 11}, {6, 2}, {6, 4}, {7, 12}, {9, 5}, {9, 9}, {9, 11}, {10, 2}, {11, 4}, {11, 12}, {12, 7}},
                    [14] = {{1, 7}, {1, 11}, {1, 13}, {2, 1}, {3, 4}, {3, 8}, {3, 10}, {4, 6}, {4, 14}, {5, 1}, {6, 6}, {6, 10}, {7, 3}, {7, 13}, {9, 6}, {9, 13}, {10, 2}, {10, 8}, {10, 11}, {11, 14}, {12, 1}, {12, 10}, {14, 9}, {14, 11}},
                    [16] = {{1, 3}, {1, 5}, {1, 15}, {2, 7}, {2, 9}, {3, 4}, {3, 14}, {4, 2}, {6, 1}, {6, 4}, {6, 9}, {6, 13}, {7, 7}, {7, 15}, {8, 9}, {8, 11}, {9, 3}, {10, 9}, {11, 1}, {11, 3}, {11, 7}, {11, 15}, {13, 5}, {13, 13}, {14, 2}, {14, 7}, {15, 11}, {15, 14}, {16, 2}, {16, 5}, {16, 8}},
                },
            },
        },
        -- A gun skin fits every shotgun. Sheet and Row say where it's painted; Colors recolors the moving parts' filler
        -- pixels (GunPartsConfig), original hex -> the skin's. Guns = {Pump = {...}} overrides any of them for one gun
        -- Effects (Epic and up) is how it fires, every part optional; whatever is left out stays as the plain gun's:
        --   MuzzleFlash {Color, CoreColor}, Tracer {HeadColor, TailColor}, Impact {Color, Count per pellet, Bounces (the Projectile ricochets)},
        --   Smoke {Color, FadeColor, Puffs per blast, MinTime, MaxTime}, FireSound (an asset id),
        --   Sparks {Color, Count} at the muzzle (with a CoolColor, sparks are hot streaks that fall and cool), Projectile {AssetId, Rect, Size in tiles, Spin in degrees per second}
        -- Rig (Legendary) is a config of moving parts that replaces the sprite wherever the gun is seen (MechGunClass); the
        -- sheet is still used for small icons. Its Effects can have Steam {Color, FirePuffs, CrankPuffs, LockPuffs}, and Sounds are
        -- its moving parts': Click (letting go and packed), Crank (each shell), Lock and Steam (back together),
        -- Vent (steam after a shot). Any can be left out
        Shotgun = {
            Default = {DisplayName = "Default", Rarity = "Common", Starter = true},

            Crimson = {DisplayName = "Crimson", Rarity = "Common", Sheet = "Basic", Row = 0},
            Azure = {DisplayName = "Azure", Rarity = "Common", Sheet = "Basic", Row = 1},
            Onyx = {DisplayName = "Onyx", Rarity = "Common", Sheet = "Basic", Row = 2,
                Colors = {["4E566B"] = "4A4654", ["8A93A6"] = "706B7A"}},
            Moss = {DisplayName = "Moss", Rarity = "Common", Sheet = "Basic", Row = 3},
            Violet = {DisplayName = "Violet", Rarity = "Common", Sheet = "Basic", Row = 4},
            Ember = {DisplayName = "Ember", Rarity = "Common", Sheet = "Basic", Row = 5},

            Battleworn = {DisplayName = "Battleworn", Rarity = "Rare", Sheet = "Basic", Row = 6,
                Colors = {["171D32"] = "1F1D22", ["4E566B"] = "55524F", ["8A93A6"] = "7D7B78"}},
            Gilded = {DisplayName = "Gilded", Rarity = "Rare", Sheet = "Basic", Row = 7,
                Colors = {["171D32"] = "2A1A14", ["4E566B"] = "C08A2A", ["8A93A6"] = "F0BE4A"}},
            Jade = {DisplayName = "Jade", Rarity = "Rare", Sheet = "Basic", Row = 8,
                Colors = {["171D32"] = "0F2420", ["4E566B"] = "1F7355", ["8A93A6"] = "3FA277"}},

            Porcelain = {DisplayName = "Porcelain", Rarity = "Rare", Sheet = "Rare", Row = 0,
                Colors = {["171D32"] = "18234A", ["4E566B"] = "E4E4E2", ["8A93A6"] = "9DB6E4"}},
            DragonEtching = {DisplayName = "Dragon Etching", Rarity = "Rare", Sheet = "Rare", Row = 1,
                Colors = {["171D32"] = "15131A", ["4E566B"] = "2B2B35", ["8A93A6"] = "E3AE3E"}},
            Sovereign = {DisplayName = "Sovereign", Rarity = "Rare", Sheet = "Rare", Row = 2,
                Colors = {["171D32"] = "141219", ["4E566B"] = "2A2B37", ["8A93A6"] = "D8A83F"}},

            BloodMoon = {DisplayName = "Blood Moon", Rarity = "Epic", Sheet = "Epic", Row = 0,
                Colors = {["171D32"] = "110F15", ["4E566B"] = "211F28", ["8A93A6"] = "F0283F"},
                Effects = {
                    MuzzleFlash = {Color = "E0203A", CoreColor = "FFD0C4"},
                    Tracer = {HeadColor = "FF8A7C", TailColor = "B3122A"},
                    Impact = {Color = "FF5560", Count = 2},
                    Smoke = {Color = "DC2440", FadeColor = "6A1022", Puffs = 6, MinTime = 1, MaxTime = 1.5},
                    FireSound = "rbxassetid://98316307137465",
                }},

            -- Its sounds are cut from Nikolas's files (art/sfx/GunSkins)
            Clockwork = {DisplayName = "Clockwork", Rarity = "Legendary", Sheet = "Legendary", Row = 0, Rig = ClockworkConfig,
                Sounds = {
                    Click = "rbxassetid://76078215271456",
                    Crank = "rbxassetid://86674652264369",
                    -- The steam is mixed into it
                    Lock = "rbxassetid://120760744549620",
                    Vent = "rbxassetid://81110289347791",
                },
                Effects = {
                    FireSound = "rbxassetid://104614197993688",
                    MuzzleFlash = {Color = "F2912B", CoreColor = "FFF0BE"},
                    Tracer = {HeadColor = "FFE2A0", TailColor = "B0641E"},
                    Projectile = {AssetId = ClockworkConfig.ASSET_ID, Rect = ClockworkConfig.Rects.GearShot, Size = 0.26, Spin = 1100},
                    Sparks = {Color = "FFDC78", CoolColor = "E0561A", Count = 9},
                    Impact = {Color = "FFDC78", CoolColor = "E0561A", Count = 3, Bounces = true},
                    Steam = {Color = "F4F1EA", FirePuffs = 6, CrankPuffs = 1, LockPuffs = 8},
                }},
        },
        King = {},
    },

    -- Display order in the Armory, by rarity then this list
    BOARD_IMAGE_TILE = 16,
    -- Image is drawn for the 10x10 board; Images holds art for the co-op sizes. A size without its own art repeats
    -- the 10x10 one
    BOARD_IMAGE_TILES = 10,

    BOARD_ORDER = {"Classic", "Crimson", "Azure", "Onyx", "Moss", "BlackGold", "IvoryCrimson", "Buckshot", "Ruined", "Castle", "Shrine"},
    GUN_ORDER = {"Default", "Crimson", "Azure", "Onyx", "Moss", "Violet", "Ember", "Battleworn", "Gilded", "Jade", "Porcelain", "DragonEtching", "Sovereign", "BloodMoon", "Clockwork"},
}

-- Starter skins are owned by everyone and never drop
function SkinConfig.GetDroppable(kind, rarity)
    local names = {}

    for name, skin in pairs(SkinConfig.Skins[kind] or {}) do
        if skin.Rarity == rarity and not skin.Starter then
            table.insert(names, name)
        end
    end

    table.sort(names)

    return names
end

function SkinConfig.CanOpen(crateId)
    local crate = SkinConfig.Crates[crateId]
    if not crate or not crate.Odds then return false end

    for _, rarity in ipairs(SkinConfig.RARITY_ORDER) do
        if #SkinConfig.GetDroppable(crate.Kind, rarity) > 0 then return true end
    end

    return false
end

-- roll is in [0, 1); returns the skin name
function SkinConfig.Roll(crateId, rarityRoll, skinRoll)
    local crate = SkinConfig.Crates[crateId]
    local total = 0

    for _, rarity in ipairs(SkinConfig.RARITY_ORDER) do
        total += crate.Odds[rarity] or 0
    end

    -- Highest rarity first, so the rare end of the roll is checked against the smallest weights
    local picked = SkinConfig.RARITY_ORDER[1]
    local threshold = total

    for i = #SkinConfig.RARITY_ORDER, 1, -1 do
        local rarity = SkinConfig.RARITY_ORDER[i]
        local weight = crate.Odds[rarity]
        if not weight then continue end

        threshold -= weight

        if rarityRoll * total >= threshold then
            picked = rarity
            break
        end
    end

    local index = table.find(SkinConfig.RARITY_ORDER, picked)

    for i = index, 1, -1 do
        local names = SkinConfig.GetDroppable(crate.Kind, SkinConfig.RARITY_ORDER[i])

        if #names > 0 then
            return names[math.floor(skinRoll * #names) + 1]
        end
    end

    return nil
end

return SkinConfig
