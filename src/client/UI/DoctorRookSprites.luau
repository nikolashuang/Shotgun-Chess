local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DoctorRookConfig = require(ReplicatedStorage.Shared.Sprites.DoctorRookConfig)
local SheetSprites = require(script.Parent.SheetSprites)

-- Doctor Rook's sheet (art/GunslingerEffects.blend): himself, his horse and Medical Wagon, and his two treatments
return SheetSprites.new(DoctorRookConfig)
