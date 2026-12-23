local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BanditEffectsConfig = require(ReplicatedStorage.Shared.Sprites.BanditEffectsConfig)
local SheetSprites = require(script.Parent.SheetSprites)

-- The Bandit King's sheet (art/BanditEffects.blend): his effects, and the Bleed and Crippled symbols any unit can show
return SheetSprites.new(BanditEffectsConfig)
