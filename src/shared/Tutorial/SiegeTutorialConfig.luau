local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)

-- The Siege tutorial's lessons, in the same shape as TutorialConfig's (which holds the curtains, the timings and what
-- each Steps field means). SiegeLessons checks when each one is done; TutorialController shows it
-- Stages can also wait on Shown (that HUD piece is up), Tool (Build Mode's tool) and Placing (the barrier picked)
-- What the Gunsmith's first upgrade costs, which the Advisor hands over for his lesson
local UPGRADE_SILVER = SiegeConfig.GetUpgradePrice(0, "Damage")

local SiegeTutorialConfig = {
    UPGRADE_SILVER = UPGRADE_SILVER,
    -- The walls start with a hole here, for the Build Mode lesson (SiegeConfig.Templates.Tutorial leaves it out)
    GAP_TILE = {4, 5},
    -- The one enemy: a Pawn diagonal to the hole, so it can strike the new barrier
    ENEMY = {Type = "Pawn", Column = 5, Row = 6},
    -- The tile past the inner gate the King walks out to; one hit with the starter shotgun kills the Pawn from there
    GATE_EXIT = {5, 4},
    -- Shells left in the bag by the time the King goes to restock
    LOW_BAG = 4,

    -- The Advisor's box goes over the board's far rows, clear of the wave and base info above it. Lessons with isInRoom
    -- keep it at the top of the screen
    isBoxOnBoard = true,

    -- What can't be clicked unless the lesson allows one of its Actions, on top of the action buttons
    Blocks = {
        {Target = "Ready", Actions = {"SetReady"}},
        {Target = "BuildMode", Actions = {"PlaceBarrier", "Repair"}},
        {Target = "Door", Actions = {"EnterSupply"}},
        {Target = "AmmoCabinet", Actions = {"SupplyAmmo"}},
        {Target = "DoctorRook", Actions = {"SupplyItem"}},
        {Target = "Gunsmith", Actions = {"UpgradeShotgun"}},
        -- Too dear for the Silver he's given
        {Target = "BagUpgrade", Actions = {}},
        {Target = "ExitDoor", Actions = {"LeaveSupply"}},
    },

    ORDER = {
        "SiegeIntroduction",
        "Building",
        "Waves",
        "Walls",
        "Gates",
        "Shooting",
        "ReturnToBase",
        "EnterSupply",
        "AmmoCabinet",
        "DoctorRook",
        "Gunsmith",
        "LeaveSupply",
        "Inventory",
        "Repairing",
        "Completion",
    },

    Steps = {
        SiegeIntroduction = {
            isDialogue = true,
            Lines = {
                "Welcome to the Siege, Your Majesty. Waves of enemies march on our base, and we must hold it for as long as we can.",
                "This is the health of our base. It can never be repaired, and at zero, the Siege is over.",
                "These yellow tiles are the doors to our base. Enemies who reach them will strike at its health, so keep them away!",
                string.format("Should you fall, you will rise again beside the doors, but only %d times.", SiegeConfig.RESPAWNS),
                string.format("In multiplayer there are no respawns. Instead, a teammate standing next to a fallen King can revive him for %d energy.", SiegeConfig.REVIVE_COST),
            },
            Allowed = {},
            Stages = {},
            LineHighlights = {[2] = {"BaseHealth"}, [3] = {"Tiles:Doors"}, [4] = {"Respawns"}, [5] = {"Respawns"}},
        },

        Building = {
            Lines = {
                "Someone has left a hole in our wall! Luckily, we have time to build before the first wave.",
                "Click Build Mode, pick the Heavy Barrier, then click the hole to fill it.",
            },
            Allowed = {"PlaceBarrier"},
            PromptLine = 2,
            LineHighlights = {[1] = {"Tiles:Gap"}},
            Stages = {
                {Outline = {"BuildMode"}},
                {When = {Shown = "BuildPanel"}, Outline = {"PlaceTool"}},
                {When = {Tool = "Place"}, Outline = {"HeavyBarrier"}},
                {When = {Placing = "HeavyBarrier"}, Outline = {"Tiles:Gap"}},
            },
        },

        Waves = {
            Lines = {
                string.format("In a real Siege, a new wave comes every %d seconds, even if the last one still stands. Each of your turns lasts %d seconds.", SiegeConfig.WAVE_TIME, SiegeConfig.TURN_TIME),
                string.format("Every %dth wave brings a boss or a Queen. Defeat it and we earn an intermission: time to rebuild, and to visit the merchants.", SiegeConfig.BIG_EVERY),
                "There is no clock in this lesson. Click Ready to face the first wave.",
            },
            Allowed = {"SetReady"},
            PromptLine = 3,
            LineHighlights = {[1] = {"SiegeInfo"}, [2] = {"SiegeInfo"}},
            Stages = {
                {Outline = {"Ready"}},
            },
        },

        Walls = {
            Lines = {
                "Here they come! That Pawn wants our base, but your new barrier stands in its way.",
                "Past the outer wall, enemies can only move and attack one tile at a time.",
                "End your turn and see how the wall holds. Click End Turn or press {key:EndTurn}.",
            },
            Allowed = {"EndTurn"},
            PromptLine = 3,
            LineHighlights = {[1] = {"Tiles:Enemy", "Tiles:Gap"}},
            LineLit = {[2] = {"Tiles:Zone"}},
            Stages = {
                {Outline = {"EndTurn"}},
            },
        },

        Gates = {
            Lines = {
                "The wall held, though it took some damage. Now, to strike back!",
                "These gates are Light Barriers. They block enemies, but you can walk straight through them.",
                "Click the Move box or press {key:Move}, then choose the tile past the gate.",
            },
            Allowed = {"Move"},
            PromptLine = 3,
            LineHighlights = {[1] = {"Tiles:Gap"}, [2] = {"Tiles:Gates"}},
            Stages = {
                {Outline = {"Move"}},
                {When = {Action = "Move"}, Outline = {"Tiles:Exit"}, Lit = {"Tiles:King", "Tiles:Gates"}},
            },
        },

        Shooting = {
            Lines = {
                "Your shots fly over our barriers, so you can fight from behind them.",
                "Click the Shoot box or press {key:Fire}, then aim at the Pawn and click to fire.",
            },
            Allowed = {"Fire"},
            PromptLine = 2,
            Stages = {
                {Outline = {"Fire"}},
                {When = {Action = "Fire"}, Outline = {"Tiles:Enemy"}, Shade = false},
            },
            Retry = "The Pawn is unharmed, Your Majesty. Aim at it and fire again.",
        },

        ReturnToBase = {
            Lines = {
                "Well done! Every kill pays you Silver, which buys upgrades and supplies.",
                "Your gun reloads from this bag, and you are running low on shells.",
                "With no enemies left, moving is free. Click Move or press {key:Move}, and walk back through the gate.",
            },
            Allowed = {"Move"},
            PromptLine = 3,
            LineHighlights = {[1] = {"Silver"}, [2] = {"Bag"}},
            Stages = {
                {Outline = {"Move"}},
                {When = {Action = "Move"}, Outline = {"Tiles:Inside"}, Lit = {"Tiles:King", "Tiles:Gates"}},
            },
        },

        EnterSupply = {
            Lines = {
                "Our supply room lies below. You can go down whenever you stand between the inner walls. Click Enter.",
            },
            Allowed = {"EnterSupply"},
            Stages = {
                {Outline = {"Door"}},
            },
        },

        AmmoCabinet = {
            isInRoom = true,
            Lines = {
                "Enemies cannot harm you down here, but the battle above carries on without you.",
                "Click the Ammo Cabinet to fill your bag and your shotgun. Its shells are limited, so aim well.",
            },
            Allowed = {"SupplyAmmo"},
            PromptLine = 2,
            Stages = {
                {Outline = {"AmmoCabinet"}},
            },
        },

        DoctorRook = {
            isInRoom = true,
            Lines = {
                "Doctor Rook looks after our medical supplies. Click him, then take a Bandage.",
            },
            Allowed = {"SupplyItem"},
            Stages = {
                {Outline = {"DoctorRook"}},
                {When = {Shown = "DoctorPanel"}, Outline = {"Bandage"}},
            },
        },

        Gunsmith = {
            isInRoom = true,
            Lines = {
                "The Gunsmith upgrades your shotgun for Silver: more damage, more ammo or a bigger bag. The damage helps your abilities too.",
                string.format("His work is not cheap, so I have given you %d Silver for your first upgrade.", UPGRADE_SILVER),
                "Click the Gunsmith, pick Damage or Ammo capacity, then click Yes.",
            },
            Allowed = {"UpgradeShotgun"},
            PromptLine = 3,
            LineHighlights = {[1] = {"Gunsmith"}, [2] = {"RoomSilver"}},
            Stages = {
                {Outline = {"Gunsmith"}},
                {When = {Shown = "GunsmithPanel"}, Outline = {"DamageUpgrade", "AmmoUpgrade"}},
                {When = {Shown = "GunsmithConfirm"}, Outline = {"GunsmithYes"}},
            },
        },

        LeaveSupply = {
            isInRoom = true,
            Lines = {
                "These planks are our repair materials. A barrier that breaks is gone for good, so we spend them to mend it before it falls.",
                "Click the door to return to the battlefield.",
            },
            Allowed = {"LeaveSupply"},
            PromptLine = 2,
            LineHighlights = {[1] = {"PlankPile"}},
            Stages = {
                {Outline = {"ExitDoor"}},
            },
        },

        Inventory = {
            isDialogue = true,
            Lines = {
                "Your Bandage is in your Inventory. When you are hurt, click it, then click Use.",
                "You can also drag items into quick select, and use them with {key:QuickSlot1} and {key:QuickSlot2}.",
            },
            Allowed = {},
            Stages = {},
            LineHighlights = {[1] = {"Inventory"}, [2] = {"QuickSlot1", "QuickSlot2"}},
        },

        Repairing = {
            Lines = {
                "One last thing: that damaged wall. Barriers can only be repaired during an intermission, so let us pretend this is one.",
                "Click Build Mode, pick Repair, then click the damaged barrier. It costs one repair material.",
            },
            Allowed = {"Repair"},
            PromptLine = 2,
            LineHighlights = {[1] = {"Tiles:Gap"}},
            Stages = {
                {Outline = {"BuildMode"}},
                {When = {Shown = "BuildPanel"}, Outline = {"RepairTool"}},
                {When = {Tool = "Repair"}, Outline = {"Tiles:Gap"}},
            },
        },

        Completion = {
            Lines = {
                "Splendid, Your Majesty. You are ready to defend the base.",
                "Should you need a reminder, you will find this lesson in Practice, under Tutorials. Now, hold the line!",
            },
            Allowed = {},
            Stages = {},
        },
    },
}

return SiegeTutorialConfig
