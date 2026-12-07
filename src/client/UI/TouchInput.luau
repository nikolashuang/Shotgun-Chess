local UserInputService = game:GetService("UserInputService")

local TouchInput = {}

-- Fires when the player switches between touch and mouse (touchscreen laptops, or Studio before the mouse is used)
TouchInput.Changed = UserInputService:GetPropertyChangedSignal("PreferredInput")

-- Phones and tablets, or whoever is currently playing by touch
function TouchInput.IsTouchDevice()
    return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- A phone or tablet itself (a touchscreen with no mouse), not just a player who's touching right now
-- Studio can report a PC as touch until the mouse is used, so this is for one-off checks like the mobile tutorial offer
function TouchInput.IsPhoneOrTablet()
    return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

return TouchInput
