local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local SkinConfig = require(ReplicatedStorage.Shared.Skins.SkinConfig)

local DevRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DevRemote")

-- Shows the dev menu button to dev accounts; the panel itself opens through MenuController like other panels
local DevPanelController = {}

-- Armory order of each kind's skins, and what tells a gun skin from a board of the same name in the picker
local ORDERS = {Board = SkinConfig.BOARD_ORDER, Shotgun = SkinConfig.GUN_ORDER}
local SUFFIXES = {Shotgun = " (Gun)"}

-- Every skin of every kind, in their Armory order
local function GetGiftableSkins()
    local list = {}

    for kind, skins in pairs(SkinConfig.Skins) do
        local names = {}
        for name in pairs(skins) do
            table.insert(names, name)
        end

        local order = ORDERS[kind]
        table.sort(names, function(a, b)
            local orderA = order and table.find(order, a) or math.huge
            local orderB = order and table.find(order, b) or math.huge
            if orderA ~= orderB then return orderA < orderB end
            return a < b
        end)

        for _, name in ipairs(names) do
            table.insert(list, {Kind = kind, Name = name, DisplayName = skins[name].DisplayName .. (SUFFIXES[kind] or "")})
        end
    end

    return list
end

-- Gift gold, any skin or the Early Access pass to a player in this server; the server answers with what happened
local function BindGifts(panel, status)
    local nameBox = panel:WaitForChild("GiftName")
    local amountBox = panel:WaitForChild("GiftGoldAmount")
    local picker = panel:WaitForChild("SkinPicker")
    local skins = GetGiftableSkins()
    local index = 1

    local function ShowSkin()
        local skin = skins[index]
        picker.SkinName.Text = skin and skin.DisplayName or "No skins"
    end

    local function Step(direction)
        if #skins == 0 then return end
        index = (index - 1 + direction) % #skins + 1
        ShowSkin()
    end

    picker.LeftButton.Activated:Connect(function()
        Step(-1)
    end)
    picker.RightButton.Activated:Connect(function()
        Step(1)
    end)

    panel:WaitForChild("GiftGoldButton").Activated:Connect(function()
        DevRemote:FireServer("GiftGold", nameBox.Text, tonumber(amountBox.Text))
        status.Text = "Sending..."
    end)

    panel:WaitForChild("GiftSkinButton").Activated:Connect(function()
        local skin = skins[index]
        if not skin then return end

        DevRemote:FireServer("GiftSkin", nameBox.Text, skin.Kind, skin.Name)
        status.Text = "Sending..."
    end)

    -- Apart from the rest, so a place without the button yet still starts up
    task.spawn(function()
        panel:WaitForChild("GiftPassButton").Activated:Connect(function()
            DevRemote:FireServer("GiftPass", nameBox.Text)
            status.Text = "Sending..."
        end)
    end)

    DevRemote.OnClientEvent:Connect(function(action, message)
        if action == "GiftResult" then
            status.Text = message
        end
    end)

    ShowSkin()
end

local init = false
function DevPanelController.Init()
    if init then return end
    init = true

    local player = Players.LocalPlayer
    local root = player.PlayerGui:WaitForChild("MainMenu"):WaitForChild("Root")
    local button = root:WaitForChild("Options"):WaitForChild("DevButton")
    local panel = root:WaitForChild("DevPanel")

    button.Visible = DevConfig.IsDev(player)
    if not button.Visible then
        panel:Destroy()
        return
    end

    local status = panel:WaitForChild("Status")

    for _, actionButton in pairs(panel:GetChildren()) do
        local action = actionButton:GetAttribute("DevAction")
        if not action then continue end

        actionButton.Activated:Connect(function()
            DevRemote:FireServer(action)
            status.Text = actionButton:GetAttribute("Done")
        end)
    end

    BindGifts(panel, status)
end

return DevPanelController
