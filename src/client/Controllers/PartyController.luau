local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PartyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PartyRemote")

-- The player's co-op party as the server last sent it: {Members, Kind ("Expedition", "Siege" or "Boss"), Mode, Boss,
-- Started, Votes, VoteEnds}. Shared by the Multiplayer lobby and the Expedition map's vote bar
local PartyController = {}

PartyController.State = nil

local changedListeners = {}
local invitedListeners = {}

function PartyController.OnChanged(callback)
    table.insert(changedListeners, callback)
end

-- callback(hostName, kind) when someone invites the player
function PartyController.OnInvited(callback)
    table.insert(invitedListeners, callback)
end

-- action is "Create" (value: "Expedition" or "Siege"), "Invite", "Accept", "Decline", "Leave", "SetMode" or "Start"
function PartyController.Send(action, value)
    PartyRemote:FireServer(action, value)
end

function PartyController.IsHost()
    local state = PartyController.State
    if not state then return false end

    for _, member in ipairs(state.Members) do
        if member.IsHost then
            return member.UserId == game:GetService("Players").LocalPlayer.UserId
        end
    end

    return false
end

local init = false
function PartyController.Init()
    if init then return end
    init = true

    PartyRemote.OnClientEvent:Connect(function(action, data, kind)
        if action == "Party" then
            PartyController.State = data

            for _, callback in ipairs(changedListeners) do
                callback(data)
            end
        elseif action == "Invited" then
            for _, callback in ipairs(invitedListeners) do
                callback(data, kind)
            end
        end
    end)
end

return PartyController
