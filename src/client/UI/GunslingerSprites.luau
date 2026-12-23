local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunslingerEffectsConfig = require(ReplicatedStorage.Shared.Sprites.GunslingerEffectsConfig)
local SheetSprites = require(script.Parent.SheetSprites)

-- The Gunslinger King's sheet (art/GunslingerEffects.blend): his horse, his lasso and the High Noon symbol
return SheetSprites.new(GunslingerEffectsConfig)
