-- The King's Advisor portrait sheet, built by art/tools/build_advisor.py from art/Advisor.blend
-- Each frame is his circle with him in it (his head rises over the ring); each animation is one row
local AdvisorConfig = {
    ASSET_ID = "rbxassetid://118598967359869",

    WIDTH = 96,
    HEIGHT = 100,
    PAD = 2,
    STRIDE_X = 100,
    STRIDE_Y = 104,

    -- Where the circle's centre sits in a frame, and its size, as shares of the frame's height
    CIRCLE_CENTER_Y = 0.62,
    CIRCLE_SIZE = 0.76,

    Anims = {
        Emerge = {Row = 0, Frames = 6, FrameTime = 0.05},
        Idle = {Row = 1, Frames = 4, FrameTime = 0.25, Looped = true},
        -- He shuts his book, then sinks back into the circle
        Close = {Row = 2, Frames = 3, FrameTime = 0.1},
        Retreat = {Row = 3, Frames = 6, FrameTime = 0.05},
    },
}

return AdvisorConfig
