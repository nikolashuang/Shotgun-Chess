local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)

-- UI ImageLabels that show one rect from the sprite atlas, keeping its aspect ratio
local AtlasImage = {}

-- sheet is another sprite sheet's asset id and rect, for pictures that aren't in the main atlas
function AtlasImage.SetRect(image, rectName, sheet)
    local rect = sheet and sheet.Rect or SpriteConfig.Rects[rectName]

    image.Image = sheet and sheet.AssetId or SpriteConfig.ASSET_ID
    image.ImageRectOffset = Vector2.new(rect[1], rect[2])
    image.ImageRectSize = Vector2.new(rect[3], rect[4])
    image.ResampleMode = Enum.ResamplerMode.Pixelated

    local ratio = image:FindFirstChildOfClass("UIAspectRatioConstraint")
    if not ratio then
        ratio = Instance.new("UIAspectRatioConstraint")
        ratio.Parent = image
    end

    ratio.AspectRatio = rect[3] / rect[4]
end

function AtlasImage.New(name, rectName)
    local image = Instance.new("ImageLabel")
    image.Name = name
    image.BackgroundTransparency = 1
    image.Size = UDim2.fromScale(1, 1)
    AtlasImage.SetRect(image, rectName)

    return image
end

return AtlasImage
