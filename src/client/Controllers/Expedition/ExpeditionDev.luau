local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local ExpeditionRun = require(script.Parent.ExpeditionRun)
local EncounterText = require(script.Parent.EncounterText)
local RunPanel = require(script.Parent.RunPanel)
local ResultScreen = require(script.Parent.ResultScreen)

local ExpeditionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExpeditionRemote")

local devBar = nil
local devMapsButton = nil
local devEncountersButton = nil
local previewRegions = {}
local previewIndex = 1
-- Redraws the map from scratch whenever the stand-in run comes or goes
local onPreviewChanged = nil

-- Dev only: a map browser that shows any region's map on a stand-in run, and a list that opens any encounter
local ExpeditionDev = {}

local function ShowPreview(seed)
    local region = previewRegions[previewIndex]
    local act = ExpeditionConfig.Regions[region].Act

    local previewRun = ExpeditionRules.NewRun("Normal", Random.new(seed))
    previewRun.Act = act
    previewRun.Regions[act] = region
    previewRun.Seeds[act] = seed
    previewRun.Points = ExpeditionRules.GetStartPoints("Normal", act)
    ExpeditionRun.Preview = previewRun

    devBar.Region.Text = ExpeditionConfig.Regions[region].DisplayName
    devBar.Visible = true
    devMapsButton.Visible = false
    devEncountersButton.Visible = false
    RunPanel.SetAbandonVisible(false)

    onPreviewChanged()
end

function ExpeditionDev.ExitPreview()
    if not ExpeditionRun.Preview then return end

    ExpeditionRun.Preview = nil
    devBar.Visible = false
    devMapsButton.Visible = true
    devEncountersButton.Visible = true
    RunPanel.SetAbandonVisible(true)

    onPreviewChanged()
end

local function NewPreviewSeed()
    return Random.new():NextInteger(1, 2 ^ 30)
end

local function InitDevMaps(root)
    devMapsButton = root:WaitForChild("DevMapsButton")
    devBar = root:WaitForChild("MapView"):WaitForChild("DevBar")

    if not DevConfig.IsDev(Players.LocalPlayer) then
        devMapsButton:Destroy()
        devBar:Destroy()
        devMapsButton = nil
        devBar = nil
        return
    end

    for _, actConfig in ipairs(ExpeditionConfig.Acts) do
        for _, region in ipairs(actConfig.Pool) do
            table.insert(previewRegions, region)
        end
    end

    devMapsButton.Visible = true

    devMapsButton.Activated:Connect(function()
        ShowPreview(NewPreviewSeed())
    end)

    devBar.PrevButton.Activated:Connect(function()
        previewIndex = (previewIndex - 2) % #previewRegions + 1
        ShowPreview(NewPreviewSeed())
    end)

    devBar.NextButton.Activated:Connect(function()
        previewIndex = previewIndex % #previewRegions + 1
        ShowPreview(NewPreviewSeed())
    end)

    devBar.RerollButton.Activated:Connect(function()
        ShowPreview(NewPreviewSeed())
    end)

    devBar.ExitButton.Activated:Connect(ExpeditionDev.ExitPreview)
end

-- Every encounter the dev panel can open, in order: {name sent to the server, label, what kind it is}
local function GetDevEncounters()
    local encounters = {
        {"Battle", "Battle", "Battle"},
        {"Elite", "Elite Battle", "Battle"},
    }

    -- Every region's Boss, sent by its region's name
    for act, actConfig in ipairs(ExpeditionConfig.Acts) do
        for _, regionName in ipairs(actConfig.Pool) do
            local bossRegion = ExpeditionConfig.Regions[regionName]
            local bossName = ClassConfig.GetDisplayName(bossRegion.BossClass) .. " King"
            table.insert(encounters, {regionName, bossName, string.format("Boss: %s (Act %d)", bossRegion.DisplayName, act)})
        end
    end

    for _, name in ipairs(ExpeditionConfig.Mystery.ENCOUNTERS) do
        local text = EncounterText.Panels[name]
        table.insert(encounters, {name, text and text.Title or "Treasure Hunt", "Mystery"})
    end

    local regional = {}

    for name, exclusive in pairs(ExpeditionConfig.Exclusives) do
        local region = ExpeditionConfig.Regions[exclusive.Region]
        table.insert(regional, {name, EncounterText.Panels[name].Title, "Regional: " .. region.DisplayName, region.Act})
    end

    table.sort(regional, function(a, b)
        if a[4] ~= b[4] then return a[4] < b[4] end
        return a[2] < b[2]
    end)

    table.move(regional, 1, #regional, #encounters + 1, encounters)
    table.insert(encounters, {"Rest", "Rest Site", "Rest"})
    table.insert(encounters, {"Shop", "Shop", "Shop"})
    table.insert(encounters, {"MinskyMarket", "Minsky's Market", "Shop"})

    return encounters
end

-- Opens any encounter straight away on the run's next node, for playtesting
local function InitDevEncounters(root)
    devEncountersButton = root:WaitForChild("DevEncountersButton")
    local panel = root:WaitForChild("DevEncountersPanel")

    if not DevConfig.IsDev(Players.LocalPlayer) then
        devEncountersButton:Destroy()
        panel:Destroy()
        devEncountersButton = nil
        return
    end

    local list = panel:WaitForChild("List")
    local template = panel:WaitForChild("EncounterTemplate")

    for order, encounter in ipairs(GetDevEncounters()) do
        local button = template:Clone()
        button.Name = encounter[1]
        button.LayoutOrder = order
        button.Label.Text = encounter[2]
        button.Kind.Text = encounter[3]
        button.Visible = true
        button.Parent = list

        button.Activated:Connect(function()
            panel.Visible = false

            if not ExpeditionRun.Get() then
                ResultScreen.ShowNotice("Dev Encounters", "Start an Expedition first.")
                return
            end

            ExpeditionRemote:FireServer("DevOpen", encounter[1])
        end)
    end

    devEncountersButton.Visible = true

    devEncountersButton.Activated:Connect(function()
        panel.Visible = not panel.Visible
    end)

    panel:WaitForChild("CloseButton").Activated:Connect(function()
        panel.Visible = false
    end)
end

-- onPreviewChangedCallback() redraws the map once the stand-in run is shown or put away
function ExpeditionDev.Init(root, onPreviewChangedCallback)
    onPreviewChanged = onPreviewChangedCallback

    InitDevMaps(root)
    InitDevEncounters(root)
end

return ExpeditionDev
