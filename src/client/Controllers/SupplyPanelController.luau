local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local SiegeUI = require(script.Parent.Parent.UI.SiegeUI)
local SupplyRoomController = require(script.Parent.SupplyRoomController)
local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

-- Over the room's hotspots (20) and status row (21), so a click on a panel never lands on what's behind it
local PANEL_Z = 30

-- The supply room's panels: Doctor Rook's stock, and the Gunsmith's three upgrades with a prompt below to pay for the
-- picked one
local SupplyPanelController = {}

local doctorPanel = nil
local doctorRows = {}
local gunsmithPanel = nil
local confirmPanel = nil
-- "Damage", "Ammo" or "Bag" -> its button; the one picked and waiting on the prompt
local upgradeButtons = {}
local pickedUpgrade = nil
-- The latest turn state's Siege part
local siege = nil

--DOCTOR ROOK--

local function UpdateDoctor()
    for name, row in pairs(doctorRows) do
        local item = SiegeConfig.Items[name]
        local stock = siege.Stock[name] or 0
        local carried = siege.Inventory[name] or 0

        row.Stock.Text = string.format("%d in stock", stock)
        row.Carried.Text = string.format("You have %d/%d", carried, item.MAX_CARRIED)
        SiegeUI.SetEnabled(row, stock > 0 and carried < item.MAX_CARRIED)
    end
end

local function BuildDoctor(art)
    doctorPanel = SiegeUI.NewPanel(art, "DoctorPanel", UDim2.fromScale(0.28, 0.2), UDim2.fromScale(0.37, 0.44), PANEL_Z)
    SiegeUI.NewText(doctorPanel, "Title", "Doctor Rook", UDim2.fromScale(0.05, 0.03), UDim2.fromScale(0.7, 0.15), SiegeUI.TITLE_COLOR, Enum.TextXAlignment.Left)
    SiegeUI.AddClose(doctorPanel, UDim2.fromScale(0.87, 0.04), UDim2.fromScale(0.09, 0.13), SupplyPanelController.Close)

    local step = 0.79 / #SiegeConfig.ITEM_ORDER

    for i, name in ipairs(SiegeConfig.ITEM_ORDER) do
        local displayName, description = SiegeUI.GetInfo(name)
        local row = SiegeUI.NewButton(doctorPanel, name .. "Row", UDim2.fromScale(0.04, 0.2 + (i - 1) * step), UDim2.fromScale(0.92, step - 0.025))
        SiegeUI.NewText(row, "ItemName", displayName, UDim2.fromScale(0.03, 0.15), UDim2.fromScale(0.35, 0.7), nil, Enum.TextXAlignment.Left)
        SiegeUI.NewText(row, "Stock", "", UDim2.fromScale(0.4, 0.2), UDim2.fromScale(0.25, 0.6), SiegeUI.DIM_COLOR)
        SiegeUI.NewText(row, "Carried", "", UDim2.fromScale(0.67, 0.2), UDim2.fromScale(0.3, 0.6), SiegeUI.DIM_COLOR, Enum.TextXAlignment.Right)

        row.Activated:Connect(function()
            if row:GetAttribute("Enabled") then
                BoardRemote:FireServer("Supply", name)
            end
        end)
        row.MouseEnter:Connect(function()
            ArtifactTooltip.ShowText(displayName, description, row)
        end)
        row.MouseLeave:Connect(function()
            ArtifactTooltip.Hide(row)
        end)

        doctorRows[name] = row
    end
end

--GUNSMITH--

local function UpdateGunsmith()
    local damage = SiegeConfig.Gunsmith.DAMAGE

    -- The Double Barrel gets it on both shells, and his abilities only once
    if siege.DamageUpgrade > damage then
        upgradeButtons.Damage.Detail.Text = string.format("+%d to shots, +%d to abilities\nNow +%d a shot", siege.DamageUpgrade, damage, siege.GunDamage)
    else
        upgradeButtons.Damage.Detail.Text = string.format("+%d to shots and abilities\nNow +%d", damage, siege.GunDamage)
    end

    upgradeButtons.Ammo.Detail.Text = string.format("+%d shell%s in your gun\nNow %d", siege.AmmoUpgrade, siege.AmmoUpgrade == 1 and "" or "s", siege.MaxAmmo)
    upgradeButtons.Bag.Detail.Text = siege.UpgradePrices.Bag and string.format("+%d room in your bag\nNow %d", SiegeConfig.BAG_STEP, siege.BagSize)
        or string.format("Your bag is full size\n%d", siege.BagSize)

    for kind, button in pairs(upgradeButtons) do
        SiegeUI.SetPicked(button, kind == pickedUpgrade)
        SiegeUI.SetEnabled(button, siege.UpgradePrices[kind] ~= nil)
    end

    if pickedUpgrade and not siege.UpgradePrices[pickedUpgrade] then
        pickedUpgrade = nil
    end

    confirmPanel.Visible = gunsmithPanel.Visible and pickedUpgrade ~= nil
    if not pickedUpgrade then return end

    local price = siege.UpgradePrices[pickedUpgrade]
    local canPay = siege.Silver >= price
    local upgrade = pickedUpgrade == "Damage" and "more damage" or pickedUpgrade == "Bag" and "a bigger bag" or "more ammo"
    confirmPanel.Question.Text = canPay and string.format("Spend %d Silver on %s?", price, upgrade)
        or string.format("That costs %d Silver. You have %d.", price, siege.Silver)
    SiegeUI.SetEnabled(confirmPanel.YesButton, canPay)
end

local function PickUpgrade(kind)
    pickedUpgrade = kind
    UpdateGunsmith()
end

local function BuildGunsmith(art)
    gunsmithPanel = SiegeUI.NewPanel(art, "GunsmithPanel", UDim2.fromScale(0.3, 0.2), UDim2.fromScale(0.36, 0.34), PANEL_Z)
    SiegeUI.NewText(gunsmithPanel, "Title", "Gunsmith", UDim2.fromScale(0.05, 0.04), UDim2.fromScale(0.7, 0.2), SiegeUI.TITLE_COLOR, Enum.TextXAlignment.Left)
    SiegeUI.NewText(gunsmithPanel, "Prompt", "What should I work on?", UDim2.fromScale(0.05, 0.24), UDim2.fromScale(0.9, 0.13), SiegeUI.DIM_COLOR, Enum.TextXAlignment.Left)
    SiegeUI.AddClose(gunsmithPanel, UDim2.fromScale(0.87, 0.05), UDim2.fromScale(0.09, 0.16), SupplyPanelController.Close)

    for i, info in ipairs({{"Damage", "Damage"}, {"Ammo", "Ammo capacity"}, {"Bag", "Ammo bag"}}) do
        local kind, title = table.unpack(info)
        local button = SiegeUI.NewButton(gunsmithPanel, kind .. "Button", UDim2.fromScale(0.04 + (i - 1) * 0.31, 0.42), UDim2.fromScale(0.29, 0.51))
        SiegeUI.NewText(button, "Label", title, UDim2.fromScale(0.05, 0.07), UDim2.fromScale(0.9, 0.36), SiegeUI.TITLE_COLOR)
        SiegeUI.NewText(button, "Detail", "", UDim2.fromScale(0.05, 0.46), UDim2.fromScale(0.9, 0.46))

        button.Activated:Connect(function()
            if button:GetAttribute("Enabled") then
                PickUpgrade(kind)
            end
        end)
        upgradeButtons[kind] = button
    end

    confirmPanel = SiegeUI.NewPanel(art, "GunsmithConfirm", UDim2.fromScale(0.3, 0.56), UDim2.fromScale(0.36, 0.17), PANEL_Z)
    SiegeUI.NewText(confirmPanel, "Question", "", UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.36))

    local yes = SiegeUI.NewButton(confirmPanel, "YesButton", UDim2.fromScale(0.08, 0.52), UDim2.fromScale(0.4, 0.38), "Yes")
    yes.Activated:Connect(function()
        if not yes:GetAttribute("Enabled") or not pickedUpgrade then return end

        BoardRemote:FireServer("Gunsmith", pickedUpgrade)
        -- The new totals show on the buttons once the server answers
        PickUpgrade(nil)
    end)

    local no = SiegeUI.NewButton(confirmPanel, "NoButton", UDim2.fromScale(0.52, 0.52), UDim2.fromScale(0.4, 0.38), "No")
    no.Activated:Connect(function()
        PickUpgrade(nil)
    end)
end

--BOTH--

function SupplyPanelController.Close()
    pickedUpgrade = nil
    doctorPanel.Visible = false
    gunsmithPanel.Visible = false
    confirmPanel.Visible = false
end

local function Open(panel)
    if not siege then return end

    SupplyPanelController.Close()
    panel.Visible = true
    SupplyPanelController.Update(siege)
end

function SupplyPanelController.Update(newSiege)
    siege = newSiege
    UpdateDoctor()
    UpdateGunsmith()
end

local init = false
function SupplyPanelController.Init()
    if init then return end
    init = true

    local art = SupplyRoomController.GetArt()
    BuildDoctor(art)
    BuildGunsmith(art)

    SupplyRoomController.OnDoctorRook = function()
        Open(doctorPanel)
    end
    SupplyRoomController.OnGunsmith = function()
        Open(gunsmithPanel)
    end
    -- Walking off (or over to something else) puts the panel away
    SupplyRoomController.OnWalkStarted = SupplyPanelController.Close
end

return SupplyPanelController
