-- Asset ids for art/tools/build_supply_room_art.py outputs in art/siege
local SiegeArt = {
    -- The supply room players retreat into from the Siege battlefield; the still interactables are full-canvas layers over it
    SUPPLY_ROOM = "rbxassetid://103622321637956",
    -- Open crates of shells by the left wall (still called the Ammo Cabinet in code)
    AMMO_CABINET = "rbxassetid://132711598656514",
    AMMO_CABINET_HOVER = "rbxassetid://117533049664678",
    PLANK_PILE = "rbxassetid://80278555324174",
    PLANK_PILE_HOVER = "rbxassetid://96884631797709",
    -- Doctor Rook grinding medicine and the Gunsmith hammering loop through sheets of frames, each frame the size of
    -- their box, SHEET_COLUMNS across at SHEET_SCALE pixels per cell
    DOCTOR_ROOK_SHEET = "rbxassetid://84104655074535",
    DOCTOR_ROOK_SHEET_HOVER = "rbxassetid://100951105967305",
    GUNSMITH_SHEET = "rbxassetid://100182486534848",
    GUNSMITH_SHEET_HOVER = "rbxassetid://101376825090980",
    SHEET_FRAMES = 8,
    SHEET_COLUMNS = 4,
    SHEET_SCALE = 2,
    SHEET_FRAME_TIME = 0.12,

    -- The King walking around the room in each class outfit; Kings of other classes use the Classic sheet.
    -- Every frame is KING_FRAME cells with his feet at KING_FEET, KING_COLUMNS across; each animation in KING_ANIMS
    -- starts at frame Start (counting from 0, left to right, top to bottom) and runs on through the next rows
    KING_SHEETS = {
        Classic = "rbxassetid://75662739132172",
        Monarch = "rbxassetid://126606873891130",
        Hunter = "rbxassetid://122964361782854",
        Outlaw = "rbxassetid://72008393218930",
        Gunslinger = "rbxassetid://93437608947543",
        Reaper = "rbxassetid://72034626405765",
        HonoredOne = "rbxassetid://100088684271121",
        -- build_supply_ronin.py
        Ronin = "rbxassetid://128572909800169",
    },
    KING_FRAME = Vector2.new(61, 67),
    KING_FEET = Vector2.new(28, 64.7),
    KING_COLUMNS = 4,
    KING_ANIMS = {WalkRight = {Start = 0, Frames = 8, FrameTime = 0.09}, WalkLeft = {Start = 8, Frames = 8, FrameTime = 0.09},
        Idle = {Start = 16, Frames = 4, FrameTime = 0.25}},

    -- The intermission's camp (build_tavern_atlas.py, build_merchant_atlas.py): CAMP_FRAMES idle frames side by side,
    -- CAMP_PAD pixels of gutter round each, drawn at the pieces' pixel scale
    TAVERN_SHEET = "rbxassetid://94318098660673",
    TAVERN_FRAME = Vector2.new(80, 64),
    MERCHANT_SHEET = "rbxassetid://125743680781129",
    MERCHANT_FRAME = Vector2.new(32, 32),
    MERCHANT_ROWS = {Minsky = 0, Markel = 1},
    -- The tavern's wheels turning (build_tavern_wheels.py), rolling left: the inside of one wheel's rim, laid over each
    -- wheel at its middle in the tavern's frame
    TAVERN_WHEEL_SHEET = "rbxassetid://128785847735006",
    TAVERN_WHEEL_FRAME = Vector2.new(14, 13),
    TAVERN_WHEELS = {Vector2.new(20, 53.5), Vector2.new(60, 53.5)},
    TAVERN_WHEEL_FRAME_TIME = 0.06,
    CAMP_FRAMES = 4,
    CAMP_FRAME_TIME = 0.3,
    CAMP_PAD = 2,

    -- The supply room's status icons, SUPPLY_ICON_SIZE pixels square side by side in this order
    SUPPLY_ICONS = "rbxassetid://123215746935773",
    SUPPLY_ICON_SIZE = 64,
    SUPPLY_ICON_ORDER = {Shells = 0, Materials = 1, Hourglass = 2},

    -- The art is this many cells; the boxes below are in cells (left, top, width, height)
    SUPPLY_ROOM_CELLS = Vector2.new(400, 225),
    AMMO_CABINET_BOX = {25, 125, 37, 50},
    DOCTOR_ROOK_BOX = {264, 84, 47, 44},
    PLANK_PILE_BOX = {37, 160, 89, 34},
    GUNSMITH_BOX = {45, 62, 75, 54},
    -- The open door in the back wall leads back up to the battlefield
    EXIT_DOOR_BOX = {182, 38, 36, 60},
}

return SiegeArt
