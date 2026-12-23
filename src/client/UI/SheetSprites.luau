local SpeedController = require(script.Parent.Parent.Controllers.SpeedController)

-- Images off a boss's effects sheet (config is its generated EffectsConfig): single symbols, or animations played through
local SheetSprites = {}

function SheetSprites.new(config)
    local sprites = {}

    function sprites.SetFrame(image, effectName, frame)
        local rect = config.Effects[effectName].Rects[frame]
        image.ImageRectOffset = Vector2.new(rect[1], rect[2])
        image.ImageRectSize = Vector2.new(rect[3], rect[4])
    end

    function sprites.GetFrameCount(effectName)
        return #config.Effects[effectName].Rects
    end

    -- Width and height in tiles at the pieces' pixel scale
    function sprites.GetSize(effectName)
        local rect = config.Effects[effectName].Rects[1]
        return rect[3] / config.TILE_PIXELS, rect[4] / config.TILE_PIXELS
    end

    -- tileScale is what one tile measures in the parent: 1 inside a piece's rig, 1 / board size on the board
    function sprites.New(effectName, parent, position, tileScale, zIndex)
        local width, height = sprites.GetSize(effectName)

        local image = Instance.new("ImageLabel")
        image.Name = effectName
        image.BackgroundTransparency = 1
        image.Image = config.ASSET_ID
        image.ResampleMode = Enum.ResamplerMode.Pixelated
        image.AnchorPoint = Vector2.new(0.5, 0.5)
        image.Position = position
        image.Size = UDim2.fromScale(width * tileScale, height * tileScale)
        image.ZIndex = zIndex
        image.Interactable = false
        sprites.SetFrame(image, effectName, 1)
        image.Parent = parent

        return image
    end

    -- Runs through frames first to last, then calls onDone; stops if the image is gone
    function sprites.Play(image, effectName, first, last, onDone)
        local frameTime = config.Effects[effectName].FrameTime

        task.spawn(function()
            for frame = first, last do
                if not image.Parent then return end

                sprites.SetFrame(image, effectName, frame)
                task.wait(SpeedController.Scale(frameTime))
            end

            if onDone and image.Parent then
                onDone()
            end
        end)
    end

    function sprites.PlayOnce(effectName, parent, position, tileScale, zIndex, rotation)
        local image = sprites.New(effectName, parent, position, tileScale, zIndex)
        image.Rotation = rotation or 0

        sprites.Play(image, effectName, 1, sprites.GetFrameCount(effectName), function()
            image:Destroy()
        end)

        return image
    end

    function sprites.GetAssetId()
        return config.ASSET_ID
    end

    return sprites
end

return SheetSprites
