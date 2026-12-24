-- A layer the size of the board that cuts off whatever crosses its edges, so things that come and go slip under the
-- border instead of over the rest of the HUD
local BoardClip = {}

function BoardClip.New(board, name, zIndex)
    local clip = Instance.new("Frame")
    clip.Name = name
    clip.BackgroundTransparency = 1
    clip.Size = UDim2.fromScale(1, 1)
    clip.ClipsDescendants = true
    clip.ZIndex = zIndex
    clip.Interactable = false
    clip.Parent = board

    return clip
end

return BoardClip
