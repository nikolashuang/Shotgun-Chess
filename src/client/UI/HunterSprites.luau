local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HunterEffectsConfig = require(ReplicatedStorage.Shared.Sprites.HunterEffectsConfig)
local SheetSprites = require(script.Parent.SheetSprites)

-- The Hunter King's sheet (art/HunterEffects.blend): his effects and bushes, and the Vulnerable and Rooted symbols
return SheetSprites.new(HunterEffectsConfig)
