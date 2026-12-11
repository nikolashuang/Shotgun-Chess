local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local ExpeditionParty = require(script.Parent.Parent.Expedition.ExpeditionParty)

local ChatRemote = ReplicatedStorage.Remotes.ChatRemote

-- How often each player's team is looked up again, in seconds
local TEAM_REFRESH = 1

-- The game's own chat channels on top of Roblox's TextChatService, which filters every message and keeps each
-- player's chat and privacy settings. All chat is Roblox's RBXGeneral; Team is one channel that only delivers to
-- players with the same ChatTeam attribute (teammates in a match, or the co-op party); each DM is its own channel
local ChatService = {}

local teamChannel = nil
-- "lowId_highId" -> that pair's DM channel
local dmChannels = {}
-- Set by Init: the match a player is in, if any
local getMatch = nil

local function GetChannelFolder()
    return TextChatService:WaitForChild("TextChannels")
end

-- The team key a player chats with: other players on their side of the match first, then their party
local function GetTeamKey(player)
    local match = getMatch(player)

    if match then
        local side = match:GetSide(player)

        if side then
            for _, other in ipairs(match:GetTeamSides(side.Team)) do
                if other ~= side and other.Player then
                    return tostring(match) .. side.Team
                end
            end
        end
    end

    local party = ExpeditionParty.Get(player)
    if party and #party.Members > 1 then
        return "Party" .. party.Id
    end

    return nil
end

local function RefreshTeams()
    for _, player in ipairs(Players:GetPlayers()) do
        local key = GetTeamKey(player)

        if player:GetAttribute("ChatTeam") ~= key then
            player:SetAttribute("ChatTeam", key)
        end
    end
end

local function CreateTeamChannel()
    teamChannel = Instance.new("TextChannel")
    teamChannel.Name = "ShotgunTeam"
    teamChannel.Parent = GetChannelFolder()

    teamChannel.ShouldDeliverCallback = function(message, textSource)
        local sender = Players:GetPlayerByUserId(message.TextSource.UserId)
        local receiver = Players:GetPlayerByUserId(textSource.UserId)
        if not sender or not receiver then return false end

        local key = sender:GetAttribute("ChatTeam")

        return key ~= nil and receiver:GetAttribute("ChatTeam") == key
    end
end

local function GetPairKey(firstId, secondId)
    return math.min(firstId, secondId) .. "_" .. math.max(firstId, secondId)
end

-- Makes (or reuses) the DM channel between two players; Roblox refuses players whose settings block private chat
local function OpenDM(player, targetId)
    if typeof(targetId) ~= "number" then return end

    local target = Players:GetPlayerByUserId(targetId)
    if not target or target == player then return end

    local pairKey = GetPairKey(player.UserId, target.UserId)
    local channel = dmChannels[pairKey]

    if channel and channel.Parent then
        ChatRemote:FireClient(player, "DMReady", target.UserId, channel.Name)
        return
    end

    channel = Instance.new("TextChannel")
    channel.Name = "ShotgunDM_" .. pairKey
    channel:SetAttribute("UserA", player.UserId)
    channel:SetAttribute("UserB", target.UserId)
    channel.DirectChatRequester = player
    channel.Parent = GetChannelFolder()

    local isOpened = pcall(function()
        local _playerSource, playerAdded = channel:AddUserAsync(player.UserId)
        local _targetSource, targetAdded = channel:AddUserAsync(target.UserId)

        if not playerAdded or not targetAdded then
            error("Not allowed")
        end
    end)

    if not isOpened then
        channel:Destroy()
        ChatRemote:FireClient(player, "DMFailed", target.UserId, "You can't send private messages to " .. target.DisplayName .. ".")
        return
    end

    dmChannels[pairKey] = channel
    ChatRemote:FireClient(player, "DMReady", target.UserId, channel.Name)
end

local function CloseDMs(player)
    for pairKey, channel in pairs(dmChannels) do
        if channel:GetAttribute("UserA") == player.UserId or channel:GetAttribute("UserB") == player.UserId then
            channel:Destroy()
            dmChannels[pairKey] = nil
        end
    end
end

local function AddToTeamChannel(player)
    local isAdded = pcall(function()
        teamChannel:AddUserAsync(player.UserId)
    end)

    if not isAdded then
        warn("Couldn't add " .. player.Name .. " to team chat")
    end
end

local init = false
-- matchGetter(player) returns the match the player is in, if any
function ChatService.Init(matchGetter)
    if init then return end
    init = true

    getMatch = matchGetter

    CreateTeamChannel()

    Players.PlayerAdded:Connect(AddToTeamChannel)
    for _, player in ipairs(Players:GetPlayers()) do
        task.spawn(AddToTeamChannel, player)
    end

    Players.PlayerRemoving:Connect(CloseDMs)

    ChatRemote.OnServerEvent:Connect(function(player, action, value)
        if action == "OpenDM" then
            OpenDM(player, value)
        end
    end)

    task.spawn(function()
        while true do
            RefreshTeams()
            task.wait(TEAM_REFRESH)
        end
    end)
end

return ChatService
