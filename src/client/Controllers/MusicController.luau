local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

-- Ambient Cinematic Score by RomanSenykMusic (art/sfx/MenuMusic.mp3)
local MENU_MUSIC = "rbxassetid://119608366540575"
local VOLUME = 0.5
local FADE_TIME = 1.5
-- Music plays while any of these screens is open and fades out in matches, Expeditions and the tutorial
local MENU_SCREENS = {"MainMenu", "SingleplayerScreen", "MultiplayerScreen", "ArmoryScreen", "ShopScreen"}

-- Background music plays through the Music group so the Music volume slider controls it
local MusicController = {}

local init = false
function MusicController.Init()
    if init then return end
    init = true

    local playerGui = Players.LocalPlayer.PlayerGui

    local music = Instance.new("Sound")
    music.Name = "MenuMusic"
    music.SoundId = MENU_MUSIC
    music.Looped = true
    music.Volume = 0
    music.SoundGroup = SoundService:WaitForChild("Music")
    music.Parent = SoundService

    local screens = {}
    for _, name in ipairs(MENU_SCREENS) do
        table.insert(screens, playerGui:WaitForChild(name))
    end

    local fade = nil
    local playing = false

    local function Refresh()
        local onMenu = false
        for _, screen in ipairs(screens) do
            if screen.Enabled then
                onMenu = true
                break
            end
        end
        if onMenu == playing then return end
        playing = onMenu

        if fade then
            fade:Cancel()
        end
        fade = TweenService:Create(music, TweenInfo.new(FADE_TIME), {Volume = onMenu and VOLUME or 0})

        -- Leaving pauses it after the fade, so coming back picks the song up where it left off
        if onMenu then
            if not music.IsPlaying then
                music:Resume()
            end
        else
            local thisFade = fade
            thisFade.Completed:Connect(function(state)
                if state == Enum.PlaybackState.Completed and thisFade == fade then
                    music:Pause()
                end
            end)
        end
        fade:Play()
    end

    for _, screen in ipairs(screens) do
        screen:GetPropertyChangedSignal("Enabled"):Connect(function()
            -- Switching between menu screens turns one off a moment before the next turns on
            task.defer(Refresh)
        end)
    end
    Refresh()
end

return MusicController
