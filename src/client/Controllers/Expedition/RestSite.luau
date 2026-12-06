local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ExpeditionUI = require(script.Parent.ExpeditionUI)

local ExpeditionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExpeditionRemote")

local REST_TEXT = {
    Rest = "You rest by the fire and recover %d health.",
    GunMaintenance = "You service your shotgun. +%d ammo capacity.",
}

local restPanel = nil
local restFire = nil
-- The node this Rest Site is on, sent with the choice
local restNode = nil

-- The Rest Site's campfire scene: Rest heals, Gun Maintenance adds ammo
local RestSite = {}

-- Ammo a Gun Maintenance adds for the run's shotgun (the Double Barrel gets enough for a whole shot)
-- The run keeps the loadout equipped when it started, whatever the Armory has now
local function GetMaintenanceAmmo(run)
    local restConfig = ExpeditionConfig.Rest
    local shotgunName = run and run.Shotgun or Players.LocalPlayer:GetAttribute("Shotgun")

    return restConfig.AmmoByShotgun[shotgunName] or restConfig.AMMO
end

-- The campfire plays its frames while the Rest Site is open; the Fallen Knight sits by the fire once he has joined
function RestSite.Show(run, nodeId)
    local row = ExpeditionArt.RestFireRow[run.Companion and "Knight" or "Party"]
    local frameSize = ExpeditionArt.REST_FIRE_FRAME

    restNode = nodeId
    restPanel.Health.Text = string.format("Health %d/%d", run.Health, run.MaxHealth)
    restPanel.Subtitle.Text = run.Mode == "Normal" and "Choosing saves a checkpoint here" or "Elite Expeditions have no checkpoints"

    -- Rest heals a share of the health the King is missing, not of his max health
    local healShare = ExpeditionConfig.Rest.HEAL_MISSING
    if ExpeditionRules.HasArtifact(run, "KingsPillow") then
        healShare += ExpeditionConfig.Artifacts.Pool.KingsPillow.HEAL_MISSING
    end

    local choices = restPanel.Choices
    choices.Rest.Description.Text = string.format("Heal %d%% of your missing health", math.round(healShare * 100))
    choices.GunMaintenance.Label.Text = "Gun Maintenance"
    choices.GunMaintenance.Description.Text = string.format("+%d ammo capacity", GetMaintenanceAmmo(run))
    restPanel.Visible = true

    task.spawn(function()
        local frame = 0

        while restPanel.Visible do
            local column = frame % ExpeditionArt.REST_FIRE_COLUMNS
            local line = row + frame // ExpeditionArt.REST_FIRE_COLUMNS
            restFire.ImageRectOffset = Vector2.new(column * frameSize.X, line * frameSize.Y)

            frame = (frame + 1) % ExpeditionArt.REST_FIRE_FRAMES
            task.wait(ExpeditionArt.REST_FIRE_TIME)
        end
    end)
end

function RestSite.Hide()
    restPanel.Visible = false
end

-- What the choice did, for the notice after the Rest Site closes
function RestSite.GetResultText(summary, run)
    local text = string.format(REST_TEXT[summary.Choice], summary.Choice == "Rest" and (summary.Healed or 0) or GetMaintenanceAmmo(run))

    return text .. (summary.Checkpoint and "\nCheckpoint saved." or "")
end

function RestSite.Init(playerGui)
    restPanel = playerGui:WaitForChild("RestScreen"):WaitForChild("Root")

    -- The camp covers the whole screen and keeps its shape, cropping whichever edges overflow
    local restScene = restPanel:WaitForChild("Scene")

    local function FitRestScene()
        local size = restPanel.AbsoluteSize
        local width = math.max(size.X, size.Y * ExpeditionArt.REST_ASPECT)
        restScene.Size = UDim2.fromOffset(width, width / ExpeditionArt.REST_ASPECT)
    end

    restPanel:GetPropertyChangedSignal("AbsoluteSize"):Connect(FitRestScene)
    FitRestScene()

    restScene:WaitForChild("Background").Image = ExpeditionArt.REST_BACKGROUND
    restFire = restScene:WaitForChild("Fire")
    restFire.Image = ExpeditionArt.REST_FIRE
    restFire.ImageRectSize = ExpeditionArt.REST_FIRE_FRAME
    local fireRect = ExpeditionArt.REST_FIRE_RECT
    restFire.Position = UDim2.fromScale(fireRect[1], fireRect[2])
    restFire.Size = UDim2.fromScale(fireRect[3], fireRect[4])

    local restChoices = restPanel:WaitForChild("Choices")

    for choice in pairs(REST_TEXT) do
        local card = restChoices:WaitForChild(choice)
        card.Image = ExpeditionArt.REST_CARDS
        card.ImageRectSize = ExpeditionArt.REST_CARD_SIZE
        card.ImageRectOffset = Vector2.new(ExpeditionArt.RestCardOrder[choice] * ExpeditionArt.REST_CARD_SIZE.X, 0)

        local cardScale = card:WaitForChild("UIScale")
        card.MouseEnter:Connect(function()
            TweenService:Create(cardScale, TweenInfo.new(0.12), {Scale = 1.06}):Play()
        end)
        card.MouseLeave:Connect(function()
            TweenService:Create(cardScale, TweenInfo.new(0.12), {Scale = 1}):Play()
        end)

        card.Activated:Connect(function()
            cardScale.Scale = 1
            ExpeditionRemote:FireServer("Choose", restNode, choice)
        end)
    end

    restPanel:WaitForChild("CloseButton").Activated:Connect(function()
        restPanel.Visible = false
    end)
    ExpeditionUI.AddHover(restPanel.CloseButton)
end

return RestSite
