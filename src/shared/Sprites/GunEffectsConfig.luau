-- Firing effects drawn by art/tools/build_gun_effects.py, in white so each gun skin tints them (Effects in SkinConfig)
-- Everything is in sheet pixels; frames sit Pitch apart
local GunEffectsConfig = {
    ASSET_ID = "rbxassetid://126631187636786",

    -- One row per kind of puff
    Smoke = {X = 0, Y = 0, Size = 40, Pitch = 42, Frames = 8, Kinds = 3},
    -- The flash's frames, then the same ones smaller for its hot center. Muzzle is where the barrel's tip sits in a frame
    Flash = {X = 0, Y = 126, Width = 40, Height = 32, Pitch = 42, Frames = 3, FrameTime = 0.035, Muzzle = Vector2.new(5, 16)},
}

return GunEffectsConfig
