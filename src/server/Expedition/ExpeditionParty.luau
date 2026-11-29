local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)

local PartyRemote = ReplicatedStorage.Remotes.PartyRemote

local CoopConfig = ExpeditionConfig.Coop

-- Co-op Expedition parties: the Multiplayer lobby (invites, mode, start), the votes on where the party goes and
-- whether it fights, and who is still making their own choice on the node. The run itself is played by ExpeditionService, which hands in how a party starts and how a vote
-- that has won is carried out
local ExpeditionParty = {}

-- Player -> the party they are in
local partyOf = {}
-- Player -> the party that invited them
local invites = {}
local nextId = 1

-- Set by ExpeditionService.Init
local onStart = nil
local onVoteWon = nil
local onLeft = nil

function ExpeditionParty.Get(player)
    return partyOf[player]
end

-- The party whose run the player is in, if it has started
function ExpeditionParty.GetStarted(player)
    local party = partyOf[player]

    return party and party.isStarted and party or nil
end

--LOBBY--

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
        Mode = party.Mode,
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

local function Create(player)
    if partyOf[player] then return end

    local party = {
        Id = nextId,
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
    }
    nextId += 1

    partyOf[player] = party
    ExpeditionParty.Send(party)
end

local function Invite(player, target)
    local party = partyOf[player]
    if not party or party.Host ~= player or party.isStarted then return end
    if typeof(target) ~= "Instance" or not target:IsA("Player") or target == player or not target.Parent then return end
    if partyOf[target] then return end
    if #party.Members >= CoopConfig.MAX_PLAYERS then return end

    invites[target] = party
    PartyRemote:FireClient(target, "Invited", player.DisplayName)
end

local function Accept(player)
    local party = invites[player]
    invites[player] = nil

    if not party or not table.find(party.Members, party.Host) then return end
    if partyOf[player] or party.isStarted then return end
    if #party.Members >= CoopConfig.MAX_PLAYERS then return end

    table.insert(party.Members, player)
    partyOf[player] = party
    ExpeditionParty.Send(party)
end

function ExpeditionParty.Leave(player)
    invites[player] = nil

    local party = partyOf[player]
    if not party then return end

    partyOf[player] = nil
    table.remove(party.Members, table.find(party.Members, player))
    party.Votes[player] = nil
    party.Done[player] = nil

    PartyRemote:FireClient(player, "Party", nil)

    -- The run goes on without them; their share of it is dropped
    if party.isStarted and onLeft then
        onLeft(party, player)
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

    party.isStarted = true
    ExpeditionParty.ClearVotes(party)
    onStart(party)
    ExpeditionParty.Send(party)
end

-- The run is over (won or lost); the party stays together in the lobby
function ExpeditionParty.EndRun(party)
    party.isStarted = false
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

-- Everyone is done and the party moves on
function ExpeditionParty.ClearDone(party)
    party.Done = {}
    ExpeditionParty.Send(party)
end

--VOTES--

function ExpeditionParty.ClearVotes(party)
    party.Votes = {}
    party.VoteEnds = nil
    party.VoteRound += 1
end

-- The choice with the most votes wins; a tie is settled by a coin flip between the tied choices
local function Tally(party)
    local counts = {}
    local byKey = {}

    for _, vote in pairs(party.Votes) do
        counts[vote.Key] = (counts[vote.Key] or 0) + 1
        byKey[vote.Key] = vote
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

-- key names the choice (votes with the same key are for the same thing); action and args are what's done if it wins
-- A player can change their vote until it's decided
function ExpeditionParty.Vote(player, key, action, ...)
    local party = ExpeditionParty.GetStarted(player)
    if not party then return end

    party.Votes[player] = {Key = key, Action = action, Args = table.pack(...)}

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

local init = false
function ExpeditionParty.Init(startCallback, voteWonCallback, leftCallback)
    if init then return end
    init = true

    onStart = startCallback
    onVoteWon = voteWonCallback
    onLeft = leftCallback

    PartyRemote.OnServerEvent:Connect(function(player, action, first)
        if action == "Create" then
            Create(player)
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
