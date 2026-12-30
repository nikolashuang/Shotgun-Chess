local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local EarlyAccessConfig = require(ReplicatedStorage.Shared.Player.EarlyAccessConfig)

local GiftRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GiftRemote")

local TEXT_COLOR = Color3.fromHex("E9E3D6")
local MUTED_COLOR = Color3.fromHex("D49A77")
local NOTICE_TIME = 6

local picker = nil
local template = nil
local notice = nil
local noticeCount = 0

-- Picks a player in this server to gift the Early Access pass to, and tells both players once it's sent
local GiftController = {}

local function Refresh()
    if not picker.Visible then return end

    local list = picker.Panel.List

    for _, child in pairs(list:GetChildren()) do
        if child:IsA("Frame") then
            child:Destroy()
        end
    end

    local count = 0

    for _, other in ipairs(Players:GetPlayers()) do
        if other == Players.LocalPlayer then continue end

        count += 1

        local hasAccess = EarlyAccessConfig.HasAccess(other)
        local row = template:Clone()
        row.Name = other.Name
        row.LayoutOrder = count
        row.NameLabel.Text = other.DisplayName
        row.UserLabel.Text = "@" .. other.Name
        row.GiftButton.Label.Text = hasAccess and "Has It" or "Gift"
        row.GiftButton.Label.TextColor3 = hasAccess and MUTED_COLOR or TEXT_COLOR

        row.GiftButton.Activated:Connect(function()
            if EarlyAccessConfig.HasAccess(other) then return end

            picker.Panel.Status.Text = "Opening the purchase..."
            GiftRemote:FireServer("Gift", other)
        end)

        row.Visible = true
        row.Parent = list
    end

    picker.Panel.EmptyLabel.Visible = count == 0
end

local function ShowNotice(text)
    noticeCount += 1
    local current = noticeCount

    notice.Message.Text = text
    notice.Visible = true

    task.delay(NOTICE_TIME, function()
        if noticeCount == current then
            notice.Visible = false
        end
    end)
end

function GiftController.Open()
    picker.Panel.Status.Text = ""
    picker.Visible = true
    Refresh()
end

local init = false
function GiftController.Init()
    if init then return end
    init = true

    local screen = Players.LocalPlayer.PlayerGui:WaitForChild("GiftScreen")
    picker = screen:WaitForChild("Picker")
    template = screen:WaitForChild("PlayerTemplate")
    notice = screen:WaitForChild("Notice")

    picker.Panel.Close.Activated:Connect(function()
        picker.Visible = false
    end)

    local function WatchPlayer(other)
        other:GetAttributeChangedSignal("EarlyAccess"):Connect(Refresh)
        Refresh()
    end

    Players.PlayerAdded:Connect(WatchPlayer)
    Players.PlayerRemoving:Connect(function()
        task.defer(Refresh)
    end)

    for _, other in ipairs(Players:GetPlayers()) do
        WatchPlayer(other)
    end

    GiftRemote.OnClientEvent:Connect(function(action, text)
        if action == "Status" then
            picker.Panel.Status.Text = text
        elseif action == "Sent" then
            picker.Visible = false
            ShowNotice("You gifted Early Access to " .. text .. "!")
        elseif action == "Received" then
            ShowNotice(text .. " gifted you Early Access!")
        end
    end)
end

return GiftController
