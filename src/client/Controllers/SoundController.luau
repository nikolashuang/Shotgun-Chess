local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")

local SOUND_IDS = {
    Shot = "rbxassetid://138156086422262",
    Pump = "rbxassetid://99102831132284",
    PieceMove = "rbxassetid://96500895332130",
    -- Monarch's (art/sfx/Monarch): Unyielding is a war horn
    Morale = "rbxassetid://93006697219141",
    Unyielding = "rbxassetid://116124621203431",
    -- The Monarch boss's King's Horn: one arrow striking, played for each arrow that lands
    HornArrow = "rbxassetid://93245114418325",
    -- Reaper's
    Assimilate = "rbxassetid://97245812380733",
    ReapersHigh = "rbxassetid://82069613537724",
    -- The Disgraced One's: AltarSlash plays every round his Altar stands
    Channel = "rbxassetid://138632759283505",
    Slash = "rbxassetid://92171976305382",
    GlobalSlash = "rbxassetid://73625365094426",
    AltarSlash = "rbxassetid://118421511911630",
    FlameArrowFire = "rbxassetid://92745969665392",
    FlameArrowImpact = "rbxassetid://109151173972345",
    -- The Gunslinger's (art/sfx/Gunslinger): Quickdraw's revolver and High Noon's Winchester;
    -- a revolver Reload plays the cock, then the cylinder's spin
    RevolverShot = "rbxassetid://98699619392925",
    RifleShot = "rbxassetid://81383363371701",
    RevolverCock = "rbxassetid://82697680974013",
    RevolverSpin = "rbxassetid://89377366109415",
    -- The Gunslinger boss calling High Noon: a bell
    HighNoonBell = "rbxassetid://120144861725086",
}
-- Pause between pumps when reloading several shells
local PUMP_GAP = 0.05
-- Pieces moving together (an enemy turn) play one sound instead of stacking
local REPEAT_COOLDOWN = 0.05
-- Loaded copies kept of each sound so they play the instant they're asked for (a fresh copy takes a moment to load);
-- several let the same sound overlap, like the Double Barrel's two blasts
local POOL_SIZES = {Shot = 4, Pump = 1, PieceMove = 4, Morale = 1, Unyielding = 1, HornArrow = 6, Assimilate = 1, ReapersHigh = 1, Channel = 2, Slash = 2, GlobalSlash = 1, AltarSlash = 1, FlameArrowFire = 1, FlameArrowImpact = 1, RevolverShot = 2, RifleShot = 2, RevolverCock = 1, RevolverSpin = 1, HighNoonBell = 1}

local pools = {}
local nextIndex = {}
local lastPlayed = {}
local currentReload = nil

-- Sound effects play through the Sound group so the Sound volume slider controls them
local SoundController = {}

local soundGroup = SoundService:WaitForChild("Sound")
local allSounds = {}

for name, id in pairs(SOUND_IDS) do
    pools[name] = {}
    nextIndex[name] = 1

    for i = 1, POOL_SIZES[name] do
        local sound = Instance.new("Sound")
        sound.Name = name .. i
        sound.SoundId = id
        sound.SoundGroup = soundGroup
        sound.Parent = SoundService
        table.insert(pools[name], sound)
        table.insert(allSounds, sound)
    end
end

task.spawn(function()
    ContentProvider:PreloadAsync(allSounds)
end)

-- The copy that was played longest ago is restarted
function SoundController.Play(name)
    local now = os.clock()
    if lastPlayed[name] and now - lastPlayed[name] < REPEAT_COOLDOWN then return end
    lastPlayed[name] = now

    local pool = pools[name]
    local sound = pool[nextIndex[name]]
    nextIndex[name] = nextIndex[name] % #pool + 1

    sound.TimePosition = 0
    sound:Play()
end

-- One pump for every shell loaded; each pump waits for the last to end so a slow first load can't bunch them.
-- onPump(shell) is called as each pump starts. The returned reload can be paused, and its Remaining pumps changed
function SoundController.PlayReload(shells, onPump)
    local reload = {Remaining = math.max(shells, 1)}
    local sound = pools.Pump[1]
    local pumped = 0
    local pausedUntil = 0
    local endedConnection = nil

    -- Only one reload plays at a time; a new one takes over the pump sound
    if currentReload then
        currentReload.Stop()
    end
    currentReload = reload

    function reload.Stop()
        reload.Remaining = 0
        if endedConnection then
            endedConnection:Disconnect()
        end
        if currentReload == reload then
            currentReload = nil
        end
    end

    function reload.IsPaused()
        return os.clock() < pausedUntil
    end

    -- Holds the pumps, mid-pump too, then carries on where it left off
    function reload.Pause(seconds)
        pausedUntil = math.max(pausedUntil, os.clock() + seconds)

        if sound.IsPlaying then
            sound:Pause()
        end

        task.delay(seconds, function()
            if reload.IsPaused() or currentReload ~= reload then return end

            if sound.IsPaused then
                sound:Resume()
            end
        end)
    end

    local function PlayPump()
        reload.Remaining -= 1
        pumped += 1

        if onPump then
            task.defer(onPump, pumped)
        end
        sound.TimePosition = 0
        sound:Play()
    end

    endedConnection = sound.Ended:Connect(function()
        task.wait(PUMP_GAP)

        while reload.IsPaused() do
            task.wait()
        end

        if reload.Remaining <= 0 or currentReload ~= reload then
            reload.Stop()
            return
        end

        PlayPump()
    end)

    -- Only waits if the very first reload comes before the pump has loaded
    task.spawn(function()
        if not sound.IsLoaded then
            sound.Loaded:Wait()
        end

        while reload.IsPaused() do
            task.wait()
        end
        if currentReload == reload then
            PlayPump()
        end
    end)

    return reload
end

return SoundController
