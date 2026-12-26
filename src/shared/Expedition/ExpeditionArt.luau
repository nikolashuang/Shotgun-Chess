-- Uploaded images; Expedition map trims are built by art/tools/build_expedition_art.py into art/expedition/,
-- the encounter icons are art/expedition/expedition_encounter_icons.png (from expedition_encounter_icons.blend)
local ExpeditionArt = {
    LOGO = "rbxassetid://139446323379736",

    -- Encounter badges as 32x32 Hi-Bit sprites drawn at 3x in NODE_TILE slots, side by side; built by art/tools/build_hibit.py
    -- (Dec 1 2026; the painted originals are rbxassetid://89137194701392)
    NODE_ICONS = "rbxassetid://132163261141340",
    NODE_TILE = 100,
    NodeOrder = {Battle = 0, Elite = 1, Boss = 2, Mystery = 3, Shop = 4, Rest = 5},
    LEGEND_ORDER = {"Battle", "Elite", "Boss", "Mystery", "Shop", "Rest"},

    -- Nikolas's painted parchment, cut by art/tools/build_parchment.py. The legend sits on the page itself,
    -- 768x1024 and nine-sliced so the torn corners keep their shape
    PARCHMENT = "rbxassetid://123931404078644",
    PARCHMENT_SLICE = Rect.new(140, 160, 628, 864),
    PARCHMENT_SLICE_SCALE = 0.6,
    -- The map's tall sheet, scrolled through with the routes: the page with its middle repeated, stacked top to
    -- bottom from pieces this many pixels tall (Roblox images stop at 1024)
    PARCHMENT_TALL = {
        {Image = "rbxassetid://86405203233553", Height = 983},
        {Image = "rbxassetid://73465450365465", Height = 983},
        {Image = "rbxassetid://136746616646670", Height = 981},
    },

    -- Ink is the writing and icons, Faint the routes not walked, Accent the route walked and the selected node,
    -- Paper the parchment's color for outlining text over it
    Themes = {
        KingsThrone = {
            Paper = Color3.fromHex("DDB07A"),
            Ink = Color3.fromHex("1F1A24"),
            Faint = Color3.fromHex("8C8378"),
            Accent = Color3.fromHex("B8892E"),
        },

        ThornedForest = {
            Paper = Color3.fromHex("DDB07A"),
            Ink = Color3.fromHex("2C3519"),
            Faint = Color3.fromHex("8A8A62"),
            Accent = Color3.fromHex("5E7F2E"),
        },

        Cliffside = {
            Paper = Color3.fromHex("DDB07A"),
            Ink = Color3.fromHex("3A2A20"),
            Faint = Color3.fromHex("97826A"),
            Accent = Color3.fromHex("8E5A36"),
        },

        Outskirts = {
            Paper = Color3.fromHex("DDB07A"),
            Ink = Color3.fromHex("3B2416"),
            Faint = Color3.fromHex("A08766"),
            Accent = Color3.fromHex("A3412C"),
        },

        Gravehollow = {
            Paper = Color3.fromHex("DDB07A"),
            Ink = Color3.fromHex("22163A"),
            Faint = Color3.fromHex("5E4D7A"),
            Accent = Color3.fromHex("7FE0BE"),
        },
    },

    -- World map islands rendered by art/tools/build_islands.py, ISLAND_SIZE pixels square
    -- Row 0 is the islands in color, row 1 the same islands grayed out, row 2 the chain and padlock layers
    -- Still used for the Singleplayer cards and their locks
    ISLANDS = "rbxassetid://123273613803193",
    ISLAND_SIZE = 160,
    IslandColumn = {KingsThrone = 0, ThornedForest = 1, Cliffside = 2, Outskirts = 3, Gravehollow = 4},
    LockColumn = {ChainA = 0, ChainB = 1, Lock = 2},

    -- Rest Site campfire, built by art/tools/build_rest_camp.py and build_rest_art.py
    -- The fire sheet plays over the background; each version (party, or the Fallen Knight) has its own rows
    REST_BACKGROUND = "rbxassetid://87954953985177",
    REST_FIRE = "rbxassetid://92262622151197",
    REST_FIRE_FRAME = Vector2.new(195, 100),
    REST_FIRE_FRAMES = 12,
    REST_FIRE_COLUMNS = 4,
    REST_FIRE_TIME = 0.09,
    RestFireRow = {Party = 0, Knight = 3},
    -- Where the fire sheet sits on the background, as fractions of it: x, y, width, height
    REST_FIRE_RECT = {480 / 1672, 250 / 941, 780 / 1672, 400 / 941},
    REST_ASPECT = 1672 / 941,
    -- The Rest Site's choice cards, built by art/tools/build_rest_cards.py; Train's card is no longer offered
    REST_CARDS = "rbxassetid://98292634582200",
    REST_CARD_SIZE = Vector2.new(96, 72),
    RestCardOrder = {Rest = 0, Train = 1, GunMaintenance = 2},

    -- Treasure Hunt's shovel cursor, rendered by art/tools/build_shovel.py and outlined by build_shovel_cursor.py
    -- A 32px drawing shown at SHOVEL_SIZE pixels; SHOVEL_TIP is where the blade's tip sits in it, which follows the mouse
    SHOVEL_CURSOR = "rbxassetid://73142338910871",
    SHOVEL_SIZE = 64,
    SHOVEL_TIP = Vector2.new(0.203, 0.797),

    -- Treasure Hunt dig sites per region and the sprites laid over dug tiles, rendered by
    -- art/tools/build_treasure_board.py. Sprites sit side by side, one tile each, in the order of TREASURE_SPRITES
    TREASURE_BOARDS = {
        KingsThrone = "rbxassetid://139017247500547",
        ThornedForest = "rbxassetid://87208530571822",
        Cliffside = "rbxassetid://77736149041429",
        Outskirts = "rbxassetid://111604690110577",
        Gravehollow = "rbxassetid://118128328632839",
    },
    -- The dig sites are drawn as 10x10 grids of 32 pixel tiles; a smaller board shows only its bottom left corner
    TREASURE_BOARD_TILES = 10,
    TREASURE_BOARD_TILE_PIXELS = 32,
    -- The crater a dig leaves, drawn DIG_SIZE tiles wide
    TREASURE_CRATER = "rbxassetid://82028002856508",
    TREASURE_SPRITE_SHEET = "rbxassetid://86318257929615",
    TREASURE_SPRITE_SIZE = 32,
    TREASURE_SPRITES = {Dirt = 0, Hole = 1, Chest = 2},

    -- Mystery encounter screens, built by art/tools/build_mystery_art.py; every background is pixelated to the same
    -- 418x235 cell grid and shared palette, laid over 1672x941 like the camp
    -- Encounters without their own art yet use FALLBACK_BACKGROUND
    MysteryBackgrounds = {
        Altar = "rbxassetid://103660825327735",
        Ambush = "rbxassetid://125952694016914",
        Gunsmith = "rbxassetid://117609356314175",
        FallenKnight = "rbxassetid://100929267353577",
        Doctor = "rbxassetid://111263005537830",
        Barracks = "rbxassetid://93960663697222",
        HolyRook = "rbxassetid://73538782835580",
        DangerousPayload = "rbxassetid://80665128740207",
        DeadmanWalking = "rbxassetid://110025872483924",
        HauntedMansion = "rbxassetid://84526685601620",
        Gambler = "rbxassetid://136907737789594",
    },
    FALLBACK_BACKGROUND = "rbxassetid://87954953985177",
    MYSTERY_ASPECT = 1672 / 941,
    -- Characters looping over their encounter's background, each packed by art/tools/build_mystery_art.py into a
    -- sheet of Frames frames, Columns wide; Rect is x, y, width, height as fractions of the background
    MysteryAnimations = {
        -- The bishop at the anvil, built by art/tools/build_gunsmith.py
        Gunsmith = {
            Sheet = "rbxassetid://123028714952301",
            Frame = Vector2.new(100, 100),
            Frames = 8,
            Columns = 4,
            Time = 0.11,
            Rect = {520 / 1672, 220 / 941, 400 / 1672, 400 / 941},
        },
        -- The rook in his coat with a mortar floating in front of him that grinds medicine on its own, built by
        -- art/tools/build_doctor.py
        Doctor = {
            Sheet = "rbxassetid://137252616508290",
            Frame = Vector2.new(100, 72),
            Frames = 8,
            Columns = 4,
            Time = 0.11,
            Rect = {688 / 1672, 468 / 941, 400 / 1672, 288 / 941},
        },
    },
    -- The Fallen Knight's eye traced in teal, laid exactly over his eye on the background when he wakes
    -- Rect is x, y, width, height as fractions of the background; matches EYE_CELLS in build_mystery_art.py
    EYE_WAKE = "rbxassetid://125934817771274",
    EYE_RECT = {944 / 1672, 460 / 941, 48 / 1672, 40 / 941},

    -- Artifact icons: 32x32 Hi-Bit sprites drawn at 3x in ARTIFACT_TILE slots, ARTIFACT_COLUMNS to a row, each
    -- ARTIFACT_PAD in from its slot's corner; built by art/tools/build_artifacts.py (Dec 1 2026). The Siege-only row
    -- (24-29) and the redrawn Badge of Honor, Double Edged and Shackled Dolls come from art/tools/pixelate_siege_artifacts.py
    -- (Dec 18 2026), and the Dec 18 Siege artifacts (30-33) from build_siege_artifacts.py + pixelate_siege_artifacts.py (Dec 19 2026; 34-35, Dec 25)
    ARTIFACT_ICONS = "rbxassetid://87363830095565",
    ARTIFACT_TILE = 100,
    ARTIFACT_SPRITE = 96,
    ARTIFACT_PAD = 2,
    ARTIFACT_COLUMNS = 6,
    ArtifactOrder = {
        EnchantedBead = 0, HornFlute = 1, GuardianToken = 2, GuardianTotem = 3, HandcraftedScope = 4, CavalryDrape = 5,
        Bandolier = 6, MagicEmblem = 7, StealthCloth = 8, KingsPillow = 9, BellowingTrumpet = 10, BadgeOfHonor = 11,
        WingedBoots = 12, SilverHorseshoe = 13, GoldenToad = 14, PristinePocketWatch = 15, RoyalBloodVial = 16, WornCleats = 17,
        DoubleEdgedDoll = 18, FlameDoll = 19, StrawDoll = 20, GluttonousDoll = 21, ShackledDoll = 22, PuppeteerDoll = 23,
        InfantryBadge = 24, RoyalInfantryPendant = 25, HardHat = 26, SluggishDoll = 27, ResourceDoll = 28, LiegeDoll = 29,
        SilverStock = 30, GoldenStock = 31, PowerClasps = 32, HuntersSouvenir = 33, SoulLantern = 34, PieceOffering = 35,
    },
}

-- Shows an Artifact's icon in a square Icon image centered in parent (made the first time), or hides it for nil.
-- Returns whether an icon is showing, so the caller can drop the name label it would otherwise show
function ExpeditionArt.SetArtifactIcon(parent, name, size)
    local icon = parent:FindFirstChild("Icon")
    local index = name and ExpeditionArt.ArtifactOrder[name]

    if not icon then
        icon = Instance.new("ImageLabel")
        icon.Name = "Icon"
        icon.BackgroundTransparency = 1
        icon.AnchorPoint = Vector2.new(0.5, 0.5)
        icon.Position = UDim2.fromScale(0.5, 0.5)
        icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
        icon.Image = ExpeditionArt.ARTIFACT_ICONS
        icon.ImageRectSize = Vector2.new(ExpeditionArt.ARTIFACT_SPRITE, ExpeditionArt.ARTIFACT_SPRITE)
        icon.ResampleMode = Enum.ResamplerMode.Pixelated
        icon.Parent = parent
    end

    icon.Size = UDim2.fromScale(size or 0.9, size or 0.9)
    icon.Visible = index ~= nil
    if not index then return false end

    local tile = ExpeditionArt.ARTIFACT_TILE
    local columns = ExpeditionArt.ARTIFACT_COLUMNS
    icon.ImageRectOffset = Vector2.new((index % columns) * tile, math.floor(index / columns) * tile) + Vector2.one * ExpeditionArt.ARTIFACT_PAD

    return true
end

return ExpeditionArt
