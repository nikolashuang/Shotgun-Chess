local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunSkins = require(ReplicatedStorage.Shared.Skins.GunSkins)

local SOUND_IDS = {
    -- Any heal, in every mode (was Assimilate's until Dec 25 2026)
    Heal = "rbxassetid://97245812380733",
    Shot = "rbxassetid://138156086422262",
    Pump = "rbxassetid://99102831132284",
    PieceMove = "rbxassetid://96500895332130",
    -- Any piece striking another, and any piece or King hurt but still standing (art/sfx/Pieces)
    PieceAttack = "rbxassetid://83009470148482",
    PieceHurt = "rbxassetid://118963367266438",
    -- Monarch's (art/sfx/Monarch): Morale is a shield forming, played for every shield in the game; Unyielding is a war horn
    Morale = "rbxassetid://93006697219141",
    Unyielding = "rbxassetid://116124621203431",
    -- The Monarch boss's: RoyalDecree is him raising his scepter and thumping it (MonarchEffectsController's DECREE_THUMP)
    ScepterWhack = "rbxassetid://102528151440862",
    RoyalDecree = "rbxassetid://123972684562536",
    InfantrysJudgement = "rbxassetid://124737113643358",
    MaidensPlan = "rbxassetid://125488237275227",
    -- His King's Horn: one arrow striking, played for each arrow that lands
    HornArrow = "rbxassetid://93245114418325",
    -- Reaper's: DeathsGrasp is the Grave Knight's too
    DeathsGrasp = "rbxassetid://121501875380571",
    Resurrection = "rbxassetid://97711620851033",
    Assimilate = "rbxassetid://106791876539097",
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
    -- The Hunter's (art/sfx/Hunter): his claws, bear traps being set, a trap's jaws, and the bolas' throw, which is the Gunslinger boss's lasso too
    ClawSlash = "rbxassetid://97865708532193",
    TrapSet = "rbxassetid://99433283464834",
    TrapSnap = "rbxassetid://92006241377919",
    RopeWhoosh = "rbxassetid://129572809541143",
    -- The Bandit boss's (art/sfx/Bandit): the chain rattles as it's thrown and clanks as it catches a King
    DaggerThrow = "rbxassetid://90513775136380",
    ChainThrow = "rbxassetid://84900367377657",
    ChainCatch = "rbxassetid://84844344787022",
    -- Every puff someone vanishes or appears in, and the Bandit class's Ambush; a smoke bomb going off, and his Conceal
    SmokePop = "rbxassetid://133360530333074",
    SmokeBomb = "rbxassetid://103289465484340",
    -- The Gunslinger boss calling High Noon: a bell
    HighNoonBell = "rbxassetid://120144861725086",
    -- His dynamite throw, and any blast (art/sfx/Gunslinger)
    DynamiteThrow = "rbxassetid://79023484036146",
    DynamiteBlast = "rbxassetid://120615788015186",
}
-- Pause between pumps when reloading several shells
local PUMP_GAP = 0.05
-- Pieces moving together (an enemy turn) play one sound instead of stacking
local REPEAT_COOLDOWN = 0.05
local PUMP_VOLUME = 0.5
-- Most copies of one sound that can play at once
local MAX_COPIES = 8
-- Loaded copies kept of each sound so they play the instant they're asked for (a fresh copy takes a moment to load);
-- several let the same sound overlap, like the Double Barrel's two blasts
local POOL_SIZES = {Heal = 2, Shot = 4, Pump = 1, PieceMove = 4, PieceAttack = 3, PieceHurt = 4, Morale = 1, Unyielding = 1, ScepterWhack = 1, RoyalDecree = 1, InfantrysJudgement = 1, MaidensPlan = 1, HornArrow = 6, DeathsGrasp = 2, Resurrection = 1, Assimilate = 1, ReapersHigh = 1, Channel = 2, Slash = 2, GlobalSlash = 1, AltarSlash = 1, FlameArrowFire = 1, FlameArrowImpact = 1, RevolverShot = 2, RifleShot = 2, RevolverCock = 1, RevolverSpin = 1, ClawSlash = 1, TrapSet = 1, TrapSnap = 2, RopeWhoosh = 1, DaggerThrow = 1, ChainThrow = 1, ChainCatch = 1, SmokePop = 2, SmokeBomb = 3, HighNoonBell = 1, DynamiteThrow = 1, DynamiteBlast = 2}

-- Casts that heal and have a sound of their own, which the Heal sound would only talk over: it's skipped for this many
-- seconds after them (Reaper's High heals once its last soul lands). It waits a moment first, since the cast can arrive
-- just after the heal
local HEALING_CASTS = {"ReapersHigh", "Unyielding"}
local HEALING_CAST_TIME = 2.5
local HEAL_DELAY = 0.05

local pools = {}
local nextIndex = {}
local lastPlayed = {}
local currentReload = nil

-- Sound effects play through the Sound group so the Sound volume slider controls them
local SoundController = {}

local soundGroup = SoundService:WaitForChild("Sound")
local allSounds = {}

local function AddCopy(name, id)
    local copy = Instance.new("Sound")
    copy.Name = name .. #pools[name] + 1
    copy.SoundId = id
    copy.SoundGroup = soundGroup
    copy.Parent = SoundService
    table.insert(pools[name], copy)

    return copy
end

local function AddPool(name, id, size)
    pools[name] = {}
    nextIndex[name] = 1

    for _ = 1, size do
        table.insert(allSounds, AddCopy(name, id))
    end
end

for name, id in pairs(SOUND_IDS) do
    AddPool(name, id, POOL_SIZES[name])
end

-- Gun skins' own sounds, kept under their asset ids
for _, id in ipairs(GunSkins.GetAllSounds()) do
    AddPool(id, id, POOL_SIZES.Shot)
end

task.spawn(function()
    ContentProvider:PreloadAsync(allSounds)
end)

-- A copy that isn't playing, so no sound is cut off by the next one; another is made while they're all busy.
-- Only at MAX_COPIES is one restarted
local function GetFreeCopy(name)
    local pool = pools[name]

    for _, copy in ipairs(pool) do
        if not copy.IsPlaying then return copy end
    end

    if #pool < MAX_COPIES then
        return AddCopy(name, pool[1].SoundId)
    end

    local busyCopy = pool[nextIndex[name]]
    nextIndex[name] = nextIndex[name] % #pool + 1

    return busyCopy
end

function SoundController.Play(name)
    local now = os.clock()
    if lastPlayed[name] and now - lastPlayed[name] < REPEAT_COOLDOWN then return end
    lastPlayed[name] = now

    local sound = GetFreeCopy(name)
    sound.TimePosition = 0
    sound:Play()
end

-- A shotgun firing: soundId is its skin's own sound. The plain shot plays without one, or when it couldn't be loaded
function SoundController.PlayShot(soundId)
    local pool = soundId and pools[soundId]

    SoundController.Play(pool and pool[1].IsLoaded and soundId or "Shot")
end

-- A gun skin's moving parts: nothing plays for a sound that isn't set
function SoundController.PlaySkinSound(soundId)
    if soundId and pools[soundId] then
        SoundController.Play(soundId)
    end
end

-- Cuts a sound off, for one that started before its effect did
function SoundController.Stop(name)
    lastPlayed[name] = nil

    for _, copy in ipairs(pools[name]) do
        copy:Stop()
    end
end

function SoundController.PlayHeal()
    task.delay(HEAL_DELAY, function()
        for _, cast in ipairs(HEALING_CASTS) do
            if lastPlayed[cast] and os.clock() - lastPlayed[cast] < HEALING_CAST_TIME then return end
        end

        SoundController.Play("Heal")
    end)
end

-- One pump for every shell loaded; each pump waits for the last to end so a slow first load can't bunch them.
-- onPump(shell) is called as each pump starts; isSilent still paces the reload by the pumps, but a skin's crank is heard
-- instead. The returned reload can be paused, and its Remaining pumps changed
function SoundController.PlayReload(shells, onPump, isSilent)
    local reload = {Remaining = math.max(shells, 1)}
    local sound = pools.Pump[1]
    sound.Volume = isSilent and 0 or PUMP_VOLUME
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
