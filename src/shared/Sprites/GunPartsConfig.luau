-- The moving part of each held shotgun, cut out of its sprite in SpriteConfig's atlas
-- Rects are {x, y, width, height} in pixels inside the unflipped sprite; points are pixel corners
local GunPartsConfig = {
    Guns = {
        -- Pump actions: Slide racks back SlideBack pixels; Patches fill in what the slide covered
        -- LoadPort is where shells are pushed in from underneath
        Pump = {
            Action = "Pump",
            Slide = {21, 9, 9, 3},
            Patches = {{21, 9, 9, 1, "171D32"}},
            SlideBack = 4,
            LoadPort = Vector2.new(16, 11),
        },
        BuckBarrel = {
            Action = "Pump",
            Slide = {26, 8, 9, 2},
            Patches = {{26, 8, 9, 1, "171D32"}},
            -- Grip ridges on the slide, so the dark slide reads when it moves
            SlideMarks = {{2, 0, 1, 1, "8A93A6"}, {4, 0, 1, 1, "8A93A6"}, {6, 0, 1, 1, "8A93A6"}},
            SlideBack = 4,
            LoadPort = Vector2.new(18, 9),
        },
        KnifeShotty = {
            Action = "Pump",
            Slide = {18, 6, 7, 3},
            Patches = {{18, 6, 7, 1, "4E566B"}, {18, 7, 7, 1, "171D32"}},
            SlideBack = 4,
            LoadPort = Vector2.new(12, 8),
        },

        -- Break actions: everything from Hinge's column forward swings down around Hinge
        -- Shells slide into Chambers while it's open
        DoubleBarrel = {
            Action = "Break",
            Hinge = Vector2.new(17, 9),
            Chambers = {Vector2.new(17, 5), Vector2.new(17, 7)},
        },
        LongBarrel = {
            Action = "Break",
            Hinge = Vector2.new(22, 9),
            Chambers = {Vector2.new(22, 7)},
        },
    },

    -- A shell lying along the gun, brass end first, as {x, y, width, height, color} pixel boxes
    Shell = {
        Size = Vector2.new(6, 4),
        Boxes = {
            {0, 1, 6, 2, "171D32"},
            {1, 0, 4, 4, "171D32"},
            {1, 1, 1, 2, "E6C47C"},
            {2, 1, 3, 2, "D9544D"},
        },
    },
}

return GunPartsConfig
