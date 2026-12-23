local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)

local PartyRemote = ReplicatedStorage.Remotes.PartyRemote

local CoopConfig = ExpeditionConfig.Coop

-- Co-op parties from the Multiplayer screen: the lobby (invites, mode, start) for co-op Expedition, co-op Siege and
-- Boss Events (the party's Kind), and for Expedition the votes on where the party goes and whether it fights, and who
-- is still making their own choice on the node. The runs are played by ExpeditionService, SiegeService and
-- BossEventService, which hand in how a party starts (and, for Expedition, how a vote that has won is carried out)
local ExpeditionParty = {}

-- Player -> the party they are in
local partyOf = {}
-- Player -> the party that invited them
local invites = {}
local nextId = 1

-- Set by SiegeService.Init: starting a Siege party's run, and a member leaving it
local onSiegeStart = nil
local onSiegeLeft = nil

-- Set by BossEventService.Init: starting a Boss party's fight, and whether a player can host one for that boss
local onBossStart = nil
local canHostBoss = nil
-- And a member leaving it, for Boss Rush
local onBossLeft = nil

-- Set by main: takes a player out of their party, 2v2 lobby, queue and match before they join another party
local leaveCurrent = nil

-- Set by ExpeditionService.Init
local onStart = nil
local onVoteWon = nil
local onLeft = nil
local canVote = nil

function ExpeditionParty.Get(player)
    return partyOf[player]
end

-- The party whose run the player is in, if it has started
function ExpeditionParty.GetStarted(player)
    local party = partyOf[player]

    return party and party.isStarted and party or nil
end

--LOBBY--

-- The PartyKind attribute lets every client show which kind of party a player is in. InCoopRun marks a co-op
-- Expedition under way, between its fights too (a Siege run is one match, which InMultiplayer covers)
local function SetParty(player, party)
    partyOf[player] = party
    player:SetAttribute("PartyKind", party and party.Kind or nil)
    player:SetAttribute("InCoopRun", party and party.isStarted and party.Kind == "Expedition" or nil)
end

-- In a multiplayer match or co-op run, which other players are counting on, so no party can take them out of it
function ExpeditionParty.IsBusy(player)
    return player:GetAttribute("InMultiplayer") == true or player:GetAttribute("InCoopRun") == true
end

local function GetState(party)
    local members = {}

    for _, member in ipairs(party.Members) do
        table.insert(members, {Name = member.DisplayName, UserId = member.UserId, IsHost = member == party.Host})
    end

    local votes = {}

    for member, vote in pairs(party.Votes) do
        table.insert(votes, {Name = member.DisplayName, UserId = member.UserId, Key = vote.Key})
    end

    -- Once someone has finished their own choice on the node, the names of those still choosing
    local waiting = nil

    if next(party.Done) then
        waiting = {}

        for _, member in ipairs(party.Members) do
            if not party.Done[member] then
                table.insert(waiting, member.DisplayName)
            end
        end
    end

    return {
        Members = members,
        Kind = party.Kind,
        Mode = party.Mode,
        Boss = party.Boss,
        Started = party.isStarted,
        Votes = votes,
        VoteEnds = party.VoteEnds,
        Waiting = waiting,
    }
end

function ExpeditionParty.Send(party)
    local state = GetState(party)

    for _, member in ipairs(party.Members) do
        PartyRemote:FireClient(member, "Party", state)
    end
end

-- kind is "Expedition", "Siege" or "Boss" (with which boss it fights)
local function Create(player, kind, bossName)
    if partyOf[player] then return end

    local party = {
        Id = nextId,
        Kind = kind,
        Boss = bossName,
        Host = player,
        Members = {player},
        Mode = ExpeditionConfig.MODES[1],
        isStarted = false,
        -- Member -> {Key, Action, Args}
        Votes = {},
        VoteEnds = nil,
        -- Bumped whenever the votes are cleared, so an old timer can't decide a newer vote
        VoteRound = 0,
        -- Members who have made their own choice on the current node (Rest Site, Shop, Mystery)
        Done = {},
        -- Votes waiting to be counted, one at a time, and whether they're being counted now
        VoteQueue = {},
        isCounting = false,
        -- A fight is under way; no votes until it ends
        isFighting = false,
    }
    nextId += 1

    SetParty(player, party)
    ExpeditionParty.Send(party)
end

-- Picking a boss makes a party for it, or switches the one the player is hosting to it
function ExpeditionParty.PickBoss(player, bossName)
    local party = partyOf[player]

    if not party then
        Create(player, "Boss", bossName)
    elseif party.Kind == "Boss" and party.Host == player and not party.isStarted then
        party.Boss = bossName
        ExpeditionParty.Send(party)
    end
end

-- Anyone who isn't in a multiplayer game can be invited; accepting takes them out of their game or party
local function Invite(player, target)
    local party = partyOf[player]
    if not party or party.Host ~= player or party.isStarted then return end
    if typeof(target) ~= "Instance" or not target:IsA("Player") or target == player or not target.Parent then return end
    if partyOf[target] == party or ExpeditionParty.IsBusy(target) then return end
    if #party.Members >= CoopConfig.MAX_PLAYERS then return end

    invites[target] = party
    PartyRemote:FireClient(target, "Invited", player.DisplayName, party.Kind)
end

local function Accept(player)
    local party = invites[player]
    invites[player] = nil

    if not party or not table.find(party.Members, party.Host) then return end
    if partyOf[player] == party or party.isStarted or ExpeditionParty.IsBusy(player) then return end
    if #party.Members >= CoopConfig.MAX_PLAYERS then return end

    leaveCurrent(player)

    table.insert(party.Members, player)
    SetParty(player, party)
    ExpeditionParty.Send(party)
end

function ExpeditionParty.Leave(player)
    invites[player] = nil

    local party = partyOf[player]
    if not party then return end

    SetParty(player, nil)
    table.remove(party.Members, table.find(party.Members, player))
    party.Votes[player] = nil
    party.Done[player] = nil

    PartyRemote:FireClient(player, "Party", nil)

    -- The run goes on without them; their share of it is dropped
    if party.isStarted and party.Kind == "Siege" then
        onSiegeLeft(party, player)
    elseif party.isStarted and party.Kind == "Expedition" then
        onLeft(party, player)
    elseif party.isStarted and party.Kind == "Boss" then
        onBossLeft(party, player)
    end

    if #party.Members == 0 then return end

    if party.Host == player then
        party.Host = party.Members[1]
    end

    ExpeditionParty.Send(party)
    ExpeditionParty.CheckVotes(party)
end

local function SetMode(player, mode)
    local party = partyOf[player]
    if not party or party.Host ~= player or party.isStarted then return end
    if not table.find(ExpeditionConfig.MODES, mode) then return end

    party.Mode = mode
    ExpeditionParty.Send(party)
end

local function Start(player)
    local party = partyOf[player]
    if not party or party.Host ~= player or party.isStarted then return end

    if party.Kind == "Boss" then
        if #party.Members < BossConfig.MIN_PLAYERS or not canHostBoss(player, party.Boss) then return end
    elseif #party.Members < CoopConfig.MIN_PLAYERS then
        return
    end

    party.isStarted = true
    for _, member in ipairs(party.Members) do
        SetParty(member, party)
    end

    ExpeditionParty.ClearVotes(party)
    if party.Kind == "Siege" then
        onSiegeStart(party)
    elseif party.Kind == "Boss" then
        onBossStart(party)
    else
        onStart(party)
    end
    ExpeditionParty.Send(party)
end

-- The run is over (won or lost); the party stays together in the lobby
function ExpeditionParty.EndRun(party)
    party.isStarted = false
    for _, member in ipairs(party.Members) do
        SetParty(member, party)
    end

    party.isFighting = false
    party.Done = {}
    ExpeditionParty.ClearVotes(party)
    ExpeditionParty.Send(party)
end

--OWN CHOICES--

-- The player has made their own choice on the node; the others see who is still choosing
function ExpeditionParty.SetDone(party, player)
    party.Done[player] = true
    ExpeditionParty.Send(party)
end

-- The player went back into a Shop, so the party waits for them again
function ExpeditionParty.SetNotDone(party, player)
    party.Done[player] = nil
    ExpeditionParty.Send(party)
end

-- Everyone is done and the party moves on
function ExpeditionParty.ClearDone(party)
    party.Done = {}
    ExpeditionParty.Send(party)
end

--VOTES--

-- Votes are queued and handled one at a time. Each is checked against the run as it is when its turn comes, so one
-- that arrives just after its choice was decided (or once a fight has started) is dropped instead of starting a new
-- vote. party.Votes is the log of each member's current vote; the decision is made from it

function ExpeditionParty.ClearVotes(party)
    party.Votes = {}
    party.VoteEnds = nil
    party.VoteRound += 1
end

local function IsValid(party, vote)
    return party.isStarted and not party.isFighting and canVote(party, vote.Action, table.unpack(vote.Args))
end

-- The choice with the most votes wins; a tie is settled by a coin flip between the tied choices
-- Votes that are no longer possible don't count
local function Tally(party)
    local counts = {}
    local byKey = {}

    for _, vote in pairs(party.Votes) do
        if IsValid(party, vote) then
            counts[vote.Key] = (counts[vote.Key] or 0) + 1
            byKey[vote.Key] = vote
        end
    end

    local best, tied = 0, {}

    for key, count in pairs(counts) do
        if count > best then
            best, tied = count, {key}
        elseif count == best then
            table.insert(tied, key)
        end
    end

    if #tied == 0 then return nil end

    table.sort(tied)

    return byKey[tied[Random.new():NextInteger(1, #tied)]]
end

local function Resolve(party)
    local vote = Tally(party)
    ExpeditionParty.ClearVotes(party)
    ExpeditionParty.Send(party)

    if vote then
        onVoteWon(party, vote.Action, table.unpack(vote.Args))
    end
end

-- Everyone has voted: decide now
function ExpeditionParty.CheckVotes(party)
    if not party.isStarted or not next(party.Votes) then return end

    for _, member in ipairs(party.Members) do
        if not party.Votes[member] then return end
    end

    Resolve(party)
end

-- Records one queued vote, if it still makes sense
local function CastVote(party, vote)
    if not table.find(party.Members, vote.Player) then return end
    if not IsValid(party, vote) then return end

    party.Votes[vote.Player] = vote

    -- The first vote starts the clock for everyone else
    if not party.VoteEnds then
        party.VoteEnds = workspace:GetServerTimeNow() + CoopConfig.VOTE_TIME

        local round = party.VoteRound

        task.delay(CoopConfig.VOTE_TIME, function()
            if party.VoteRound ~= round or not party.isStarted then return end

            Resolve(party)
        end)
    end

    ExpeditionParty.Send(party)
    ExpeditionParty.CheckVotes(party)
end

-- key names the choice (votes with the same key are for the same thing); action and args are what's done if it wins
-- A player can change their vote until it's decided
function ExpeditionParty.Vote(player, key, action, ...)
    local party = ExpeditionParty.GetStarted(player)
    if not party then return end

    table.insert(party.VoteQueue, {Player = player, Key = key, Action = action, Args = table.pack(...)})

    -- Already working through the queue (this vote came in while one was being decided)
    if party.isCounting then return end
    party.isCounting = true

    while #party.VoteQueue > 0 do
        local vote = table.remove(party.VoteQueue, 1)
        local ok, err = pcall(CastVote, party, vote)

        if not ok then
            warn("[ExpeditionParty] Vote failed: " .. tostring(err))
        end
    end

    party.isCounting = false
end

-- No votes while the party is in a fight; the fight's own result moves the run on
function ExpeditionParty.SetFighting(party, isFighting)
    party.isFighting = isFighting
    party.VoteQueue = {}
    ExpeditionParty.ClearVotes(party)
    ExpeditionParty.Send(party)
end

function ExpeditionParty.SetSiege(startCallback, leftCallback)
    onSiegeStart = startCallback
    onSiegeLeft = leftCallback
end

function ExpeditionParty.SetBossEvents(startCallback, canHostCallback, leftCallback)
    onBossStart = startCallback
    canHostBoss = canHostCallback
    onBossLeft = leftCallback
end

function ExpeditionParty.SetLeaveCurrent(callback)
    leaveCurrent = callback
end

local init = false
-- canVoteCallback(party, action, ...) says whether a vote is still possible on the run as it is now
function ExpeditionParty.Init(startCallback, voteWonCallback, leftCallback, canVoteCallback)
    if init then return end
    init = true

    onStart = startCallback
    onVoteWon = voteWonCallback
    onLeft = leftCallback
    canVote = canVoteCallback

    PartyRemote.OnServerEvent:Connect(function(player, action, first)
        if action == "Create" then
            Create(player, first == "Siege" and "Siege" or "Expedition")
        elseif action == "Invite" then
            Invite(player, first)
        elseif action == "Accept" then
            Accept(player)
        elseif action == "Decline" then
            invites[player] = nil
        elseif action == "Leave" then
            ExpeditionParty.Leave(player)
        elseif action == "SetMode" then
            SetMode(player, first)
        elseif action == "Start" then
            Start(player)
        end
    end)

    Players.PlayerRemoving:Connect(ExpeditionParty.Leave)
end

return ExpeditionParty
