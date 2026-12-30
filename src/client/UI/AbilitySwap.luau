local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SettingsConfig = require(ReplicatedStorage.Shared.Player.SettingsConfig)
local TouchInput = require(script.Parent.TouchInput)

local changed = Instance.new("BindableEvent")

-- How "Right Click swaps" reads to touch players in each mode
local TOUCH_WORDS = {
    Swipe = "Swiping its button",
    Arrow = "The arrow beside its button",
}

-- How touch players swap an ability's mode, since they have no right click: "Swipe" its button or tap an "Arrow" on it
-- (a mobile setting)
local AbilitySwap = {}

AbilitySwap.Mode = SettingsConfig.DEFAULTS.AbilitySwap
AbilitySwap.Changed = changed.Event

function AbilitySwap.SetMode(mode)
    if mode == AbilitySwap.Mode or not table.find(SettingsConfig.OPTIONS.AbilitySwap, mode) then return end

    AbilitySwap.Mode = mode
    changed:Fire()
end

-- Ability text says "Right Click"; touch players read what they do instead
function AbilitySwap.GetText(text)
    if not TouchInput.IsTouchDevice() then return text end

    local words = TOUCH_WORDS[AbilitySwap.Mode]
    text = string.gsub(text, "Right Click while it's selected", words)

    return (string.gsub(text, "Right Click", words))
end

return AbilitySwap
