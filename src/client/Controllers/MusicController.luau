local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Ambient Cinematic Score by RomanSenykMusic (art/sfx/MenuMusic.mp3)
local MENU_MUSIC = "rbxassetid://119608366540575"
local VOLUME = 0.5
-- singularity_calm (art/sfx/BattleMusic.mp3), kept low so it doesn't pull focus from the board
local BATTLE_MUSIC = "rbxassetid://97606480622134"
local BATTLE_VOLUME = 0.25
local FADE_TIME = 1.5
-- Music plays while any of these screens is open and fades out in matches, Expeditions and the tutorial
local MENU_SCREENS = {"MainMenu", "SingleplayerScreen", "MultiplayerScreen", "ArmoryScreen", "ShopScreen"}

-- Background music plays through the Music group so the Music volume slider controls it
local MusicController = {}

local function NewTrack(name, soundId, volume)
    local sound = Instance.new("Sound")
    sound.Name = name
    sound.SoundId = soundId
    sound.Looped = true
    sound.Volume = 0
    sound.SoundGroup = SoundService:WaitForChild("Music")
    sound.Parent = SoundService

    local track = {Playing = false}
    local fade = nil

    function track.Set(on)
        if on == track.Playing then return end
        track.Playing = on

        if fade then
            fade:Cancel()
        end
        fade = TweenService:Create(sound, TweenInfo.new(FADE_TIME), {Volume = on and volume or 0})

        -- Leaving pauses it after the fade, so coming back picks the song up where it left off
        if on then
            if not sound.IsPlaying then
                sound:Resume()
            end
        else
            local thisFade = fade
            thisFade.Completed:Connect(function(state)
                if state == Enum.PlaybackState.Completed and thisFade == fade then
                    sound:Pause()
                end
            end)
        end
        fade:Play()
    end

    return track
end

local init = false
function MusicController.Init()
    if init then return end
    init = true

    local playerGui = Players.LocalPlayer.PlayerGui
    local hud = playerGui:WaitForChild("GameHUD")
    local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

    local menuTrack = NewTrack("MenuMusic", MENU_MUSIC, VOLUME)
    local battleTrack = NewTrack("BattleMusic", BATTLE_MUSIC, BATTLE_VOLUME)

    local screens = {}
    for _, name in ipairs(MENU_SCREENS) do
        table.insert(screens, playerGui:WaitForChild(name))
    end

    -- Set by the server for Expedition Battles and Elite Battles, cleared once the match is over
    local inBattle = false

    local function Refresh()
        local onMenu = false
        for _, screen in ipairs(screens) do
            if screen.Enabled then
                onMenu = true
                break
            end
        end

        menuTrack.Set(onMenu)
        battleTrack.Set(inBattle and hud.Enabled and not onMenu)
    end

    for _, screen in ipairs(screens) do
        screen:GetPropertyChangedSignal("Enabled"):Connect(function()
            -- Switching between menu screens turns one off a moment before the next turns on
            task.defer(Refresh)
        end)
    end
    hud:GetPropertyChangedSignal("Enabled"):Connect(function()
        task.defer(Refresh)
    end)

    BoardRemote.OnClientEvent:Connect(function(action, ...)
        if action == "MatchStarted" then
            local _, music = ...
            inBattle = music == "Battle"
            Refresh()
        elseif action == "TurnState" then
            local state = ...
            if inBattle and state and state.Phase == "Over" then
                inBattle = false
                Refresh()
            end
        end
    end)

    Refresh()
end

return MusicController
