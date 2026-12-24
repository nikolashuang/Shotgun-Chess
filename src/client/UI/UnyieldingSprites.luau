local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UnyieldingIconConfig = require(ReplicatedStorage.Shared.Sprites.UnyieldingIconConfig)
local SheetSprites = require(script.Parent.SheetSprites)

-- The shield over a unit's health bar while Unyielding is on it
return SheetSprites.new(UnyieldingIconConfig)
