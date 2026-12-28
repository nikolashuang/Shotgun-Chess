-- First-time player tutorial: the lessons in order, what the King's Advisor says in each, what the player may do and
-- which HUD pieces light up. TutorialService checks when each lesson is done; TutorialController shows it
local TutorialConfig = {
    -- Players whose profile has finished an older version (or none) go through it once more; bump to show it again
    VERSION = 1,

    -- Restart Tutorial button under Skip, for playtesters; turn off for release
    SHOW_RESTART = true,

    -- Studio playtests always start with the tutorial, so it can be tested without wiping the profile
    ALWAYS_IN_STUDIO = false,

    -- OuterForge Games logo with its background cut away, shown on black before the curtains every session
    -- (art/tools/build_intro_logo.py)
    LOGO_IMAGE = "rbxassetid://122577130794425",

    -- The bobbing pointer over the first highlight (art/intro/TutorialArrow.png)
    ARROW_IMAGE = "rbxassetid://89896406518676",

    -- Opening curtains (art/tools/build_curtains.py): frames left to right, top to bottom
    CURTAIN_IMAGE = "rbxassetid://125533159634680",
    CURTAIN_FRAME = Vector2.new(192, 108),
    CURTAIN_PAD = 2,
    CURTAIN_COLUMNS = 4,
    CURTAIN_FRAMES = 14,
    CURTAIN_FRAME_TIME = 0.07,
    -- Seconds the curtains stay shut before parting (at the start, and on the menu after the tutorial)
    CURTAIN_HOLD = 0.8,

    -- Seconds the dummies' empty turn lasts (normal dummy matches wait MatchConfig.ENEMY_TURN_TIME)
    ENEMY_TURN_TIME = 1.2,

    SUMMON_PIECE = "Queen",

    -- Shells the King starts with, so the first shot is what empties the gun
    START_AMMO = 1,

    -- Seconds the Advisor waits after finishing a line before moving on, once the player switches Auto on
    LINE_TIME = 4,
    -- Auto starts switched off: lines wait for a click until the player turns it on
    AUTO_ON = false,

    -- Tiles from the King the first training dummy stands (inside the starter shotgun's range)
    DUMMY_DISTANCE = 2,
    -- Tiles from the Queen the second dummy stands, furthest first, so the command shows a bigger cost
    COMMAND_DISTANCES = {3, 2},

    ORDER = {
        "AdvisorIntroduction",
        "Movement",
        "EnergyAndTurns",
        "Shooting",
        "Summoning",
        "Commanding",
        "Reloading",
        "Completion",
    },

    -- {key:Action} in a line is replaced with the player's current key for that action
    -- Allowed: actions the server lets through during the lesson (none means it's only dialogue)
    -- Stages: what's highlighted, one thing at a time. Stage 1 shows first; a later stage takes over while its When
    -- holds (Action: that action is selected; Piece: that summon card is picked; Commanding: a piece is picked to
    -- command), so the highlight follows the player's input. Outline pulses, Lit is only kept out of the darkness,
    -- Shade = false lifts the darkness, and Label puts a "Click here" beside what it names. Names are HUD pieces,
    -- or "Tiles:Group" for a tile group from the server
    -- PromptLine (optional): the line telling the player which box or key to press; before it only LineHighlights show
    -- LineHighlights (optional): line number -> what stage 1 outlines once he reaches that line
    -- LineLit (optional): the same, but only kept out of the darkness (before PromptLine)
    -- isDialogue (optional): nothing to do, so the next lesson starts once he's done talking
    -- Everything else on screen is darkened
    Steps = {
        AdvisorIntroduction = {
            isDialogue = true,
            Lines = {
                "Greetings, Your Majesty! I shall be your advisor throughout your conquest.",
                "Although that weapon of yours is rather unconventional, I suppose we can make it work.",
                "Do remember, Your Majesty: each of your actions may be used only once per turn.",
            },
            Allowed = {},
            Stages = {},
        },

        Movement = {
            Lines = {
                "First, Your Majesty, you must learn to navigate the battlefield.",
                "Click the Move box or press {key:Move}, then choose any tile beside you.",
            },
            Allowed = {"Move"},
            PromptLine = 2,
            Stages = {
                {Outline = {"Move"}},
                {When = {Action = "Move"}, Outline = {"Tiles:Moves"}, Lit = {"Tiles:King"}},
            },
        },

        EnergyAndTurns = {
            Lines = {
                "Movement consumes one energy. You regain two energy at the beginning of each turn, so spend it wisely.",
                "End your turn, Your Majesty, and watch your energy return. Click End Turn or press {key:EndTurn}.",
            },
            Allowed = {"EndTurn"},
            Stages = {
                {Outline = {"Energy"}},
            },
            -- The highlight moves to End Turn when he asks for it
            LineHighlights = {[2] = {"EndTurn"}},
        },

        Shooting = {
            Lines = {
                "Traditionally, a King relies upon his subjects to eliminate enemies.",
                "But given your choice of weaponry, perhaps we can disregard tradition.",
                "Click the Shoot box or press {key:Fire}, then aim at the target and click to fire.",
            },
            -- Phones and tablets aim by dragging, so the Advisor walks through it before asking for the shot
            TouchLines = {
                "Traditionally, a King relies upon his subjects to eliminate enemies.",
                "But given your choice of weaponry, perhaps we can disregard tradition.",
                "Tap the Shoot box, then tap where you wish to fire. For a finer aim, drag your finger across the board; the blast follows it.",
                "Lift your finger to fire. Should you reconsider, drag your finger back onto your King and the shotgun is lowered.",
            },
            TouchPromptLine = 4,
            Allowed = {"Fire"},
            PromptLine = 3,
            Stages = {
                {Outline = {"Fire"}},
                -- No darkness while aiming, so the shotgun's hit area is easy to see
                {When = {Action = "Fire"}, Outline = {"Tiles:Target"}, Shade = false},
            },
            Retry = "The target appears unharmed, Your Majesty. Perhaps aim at it this time.",
        },

        Summoning = {
            Lines = {
                "Even with that formidable weapon, a King cannot conquer a kingdom alone.",
                "Summon a Queen to assist you on the battlefield.",
                "Click the Summon box or press {key:Summon}, pick the Queen, then place her on a tile beside you.",
            },
            Allowed = {"Summon"},
            PromptLine = 3,
            Stages = {
                {Outline = {"Summon"}},
                -- The whole summon panel, not one card, so the player looks the pieces over themselves
                {When = {Action = "Summon"}, Outline = {"SummonPanel"}},
                {When = {Action = "Summon", Piece = "Queen"}, Outline = {"Tiles:Place"}, Lit = {"Tiles:King"}},
            },
        },

        Commanding = {
            Lines = {
                "Your subjects await your orders, Your Majesty.",
                "Command your Queen to deal with that target.",
                "Pay attention to the energy required before issuing an order.",
                "The farther your subject must travel, the more energy the order costs. A long charge can leave you with nothing for the rest of your turn.",
                "Click the Command box or press {key:Command}, select your Queen, then click the target.",
            },
            Allowed = {"Command"},
            PromptLine = 5,
            -- The energy bar lights up while he explains what orders cost
            LineHighlights = {[3] = {"Energy"}, [4] = {"Energy"}},
            Stages = {
                {Outline = {"Command"}},
                -- Everything on the Queen, with a "Click here" beside her
                {When = {Action = "Command"}, Outline = {"Tiles:Queen"}, Label = "Tiles:Queen"},
                -- Darkness lifted so her moves show, and the pointer goes to the dummy
                {When = {Action = "Command", Commanding = true}, Outline = {"Tiles:Target"}, Shade = false},
            },
        },

        Reloading = {
            Lines = {
                "Ah. It appears you've exhausted your ammunition.",
                "A shotgun without ammunition is merely an expensive club, Your Majesty.",
                "Always keep track of your remaining shells, and reload when necessary.",
                "Click the Reload box or press {key:Reload}.",
            },
            Allowed = {"Reload"},
            Stages = {
                {Outline = {"Ammo"}},
            },
            -- The highlight moves to Reload when he says how
            LineHighlights = {[4] = {"Reload"}},
        },

        Completion = {
            Lines = {
                "Excellent, Your Majesty. You appear to have mastered the fundamentals.",
                "The kingdoms await your arrival. Let the conquest begin!",
            },
            Allowed = {},
            Stages = {},
        },
    },
}

return TutorialConfig
