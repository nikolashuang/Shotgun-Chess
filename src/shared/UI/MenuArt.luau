-- Asset ids for art/tools/build_ribbon.py and build_menu_art.py outputs in art/menu
local MenuArt = {
    -- Gold banner behind a hovered main menu button
    RIBBON = "rbxassetid://109756685039371",
    RIBBON_SIZE = Vector2.new(114, 34),
    -- Pixel row of the band's middle; the tails hang below it, so it sits above the image's center
    RIBBON_BAND_CENTER = 13.5,

    -- CRT filter: a scanline strip tiled over the screen and a stretched vignette
    SCANLINES = "rbxassetid://99983117090790",
    SCANLINE_PERIOD = 3,
    VIGNETTE = "rbxassetid://94290920268840",

    -- Dust and stone chips drifting in the light beam of the statue background (art/tools/build_menu_statue.py)
    -- Positions are in pixels of the 1670x942 background; motes move one 3px art pixel at a time
    BACKGROUND_SIZE = Vector2.new(1670, 942),
    ART_PIXEL = 3,
    -- The beam fans down-left from the right edge (the painting is shrunk to 85% in its frame), between these angles below the horizontal
    BEAM_APEX = Vector2.new(1670, 124),
    BEAM_ANGLES = {22, 34, 74, 88},
    -- Light fades out this far from the apex
    BEAM_REACH = 1400,
    DUST_COUNT = 130,
    -- Share of dust motes drawn 2x2 art pixels, and how much brighter than the beam itself the motes shine
    DUST_BIG_SHARE = 0.25,
    DUST_BOOST = 1.8,
    DEBRIS_COUNT = 10,
    DUST_NEAR = Color3.fromRGB(255, 214, 150),
    DUST_FAR = Color3.fromRGB(226, 84, 58),
    DEBRIS_COLOR = Color3.fromRGB(150, 92, 62),

    -- Glowing fairies wandering around the statue, half gold and half white, leaving sparkles behind
    FAIRY_COUNT = 6,
    FAIRY_CENTER = Vector2.new(1335, 540),
    FAIRY_RANGE = Vector2.new(290, 340),
    FAIRY_GOLD = Color3.fromRGB(255, 200, 80),
    FAIRY_WHITE = Color3.fromRGB(255, 248, 230),
    FAIRY_SPARK_RATE = 0.14,
    FAIRY_SPARK_LIFE = 0.8,
}

return MenuArt
