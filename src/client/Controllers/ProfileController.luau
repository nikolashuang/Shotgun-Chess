local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ProfileRemote")

local listeners = {}

-- Latest snapshot of the server profile; Gold, Level and Exp are read from player attributes instead
local ProfileController = {}

ProfileController.Data = {
    Shotguns = {},
    Classes = {},
    Expedition = nil,
    Settings = {},
    Skins = {Board = {}, Shotgun = {}, Piece = {}},
    -- Index entry id -> true for every enemy kind the player has killed
    IndexKills = {},
    -- Artifact name -> true for every Artifact the player has held
    IndexItems = {},
}

function ProfileController.OnChanged(callback)
    table.insert(listeners, callback)
end

local init = false
function ProfileController.Init()
    if init then return end
    init = true

    ProfileRemote.OnClientEvent:Connect(function(action, data)
        if action ~= "Profile" then return end

        ProfileController.Data = data

        for _, callback in ipairs(listeners) do
            callback()
        end
    end)

    ProfileRemote:FireServer("Request")
end

return ProfileController
