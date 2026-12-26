local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ArmoryArt = require(ReplicatedStorage.Shared.UI.ArmoryArt)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local GunSkins = require(ReplicatedStorage.Shared.Skins.GunSkins)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local AtlasImage = require(script.Parent.Parent.Parent.UI.AtlasImage)
local ArtifactTooltip = require(script.Parent.Parent.Parent.UI.ArtifactTooltip)
local ExpeditionRun = require(script.Parent.ExpeditionRun)
local ExpeditionUI = require(script.Parent.ExpeditionUI)

local ExpeditionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExpeditionRemote")

-- The King's face from the sprite atlas, as on the combat HUD's health card
local PORTRAIT_SIZE = 12
local PORTRAIT_INSET = 10
-- Cream fill split by notches in the bar's color, like the King's health on the board
local HEALTH_FILL_COLOR = Color3.fromHex("F1D4AC")
local HEALTH_DIVIDER_COLOR = Color3.fromHex("171219")

local runPanel = nil
local artifactPrompt = nil

-- The run's side panel on the map: the King, his gun, summons, upgrades, Artifacts and pouch, plus the prompt for an
-- Artifact found with every slot full
local RunPanel = {}

-- The King's health beside his portrait, the bar split into one segment per point of max health
local function DrawKingCard(run)
    local card = runPanel.KingCard
    local bar = card.HealthBar

    card.HealthText.Text = string.format("Health %d/%d", run.Health, run.MaxHealth)
    -- The class the King has equipped for the run's fights; the run keeps the one it started with
    local classText = card:FindFirstChild("ClassText")
    if classText then
        local className = run.Class or Players.LocalPlayer:GetAttribute("Class")
        classText.Text = "Class: " .. ClassConfig.GetDisplayName(className)
    end
    bar.Fill.Size = UDim2.fromScale(math.clamp(run.Health / run.MaxHealth, 0, 1), 1)
    bar.Fill.BackgroundColor3 = HEALTH_FILL_COLOR

    if bar:GetAttribute("Dividers") == run.MaxHealth then return end
    bar:SetAttribute("Dividers", run.MaxHealth)

    for _, child in ipairs(bar:GetChildren()) do
        if child.Name == "Divider" then
            child:Destroy()
        end
    end

    for i = 1, run.MaxHealth - 1 do
        local divider = Instance.new("Frame")
        divider.Name = "Divider"
        divider.BorderSizePixel = 0
        divider.BackgroundColor3 = HEALTH_DIVIDER_COLOR
        divider.AnchorPoint = Vector2.new(0.5, 0)
        divider.Position = UDim2.fromScale(i / run.MaxHealth, 0)
        divider.Size = UDim2.new(0, 1, 1, 0)
        divider.ZIndex = bar.Fill.ZIndex + 1
        divider.Parent = bar
    end
end

local function FormatDamage(value)
    return value % 1 == 0 and string.format("%d", value) or string.format("%.1f", value)
end

-- The run's shotgun damage at each tile of range, close to far, with the run's bonus in it and shown after
-- Upgrades add to each blast, so the Double Barrel gets them twice
local function DrawShotgunRow(run, upgrades)
    local shotgunName = run.Shotgun or Players.LocalPlayer:GetAttribute("Shotgun")
    if not ShotgunRules.GetWeapon(shotgunName) then
        shotgunName = ShotgunConfig.STARTER
    end

    local weapon = ShotgunRules.GetWeapon(shotgunName)
    local damages = {}

    for distance = ShotgunConfig.MIN_RANGE, weapon.MaxRange do
        table.insert(damages, FormatDamage((ShotgunRules.GetDamage(distance, weapon) + upgrades.Damage) * weapon.Blasts))
    end

    local row = runPanel.Shotgun
    AtlasImage.SetRect(row.Icon, SpriteConfig.Guns[shotgunName].Rect, GunSkins.GetSheet(shotgunName, Players.LocalPlayer:GetAttribute("GunSkin")))
    row.Amount.Text = string.format("%s dmg (%+d)", table.concat(damages, " / "), upgrades.Damage * weapon.Blasts)
end

function RunPanel.Update(run)
    local region = ExpeditionRules.GetRegion(run)
    local upgrades = run.Upgrades
    local isParty = ExpeditionRun.IsParty()

    runPanel.Region.Text = string.format("%s  -  %s", ExpeditionUI.ACT_NAMES[run.Act], region.DisplayName)
    runPanel.Mode.Text = (isParty and "Co-op " or "") .. (run.Mode == "Elite" and "Elite Expedition" or "Expedition")
    -- Abandoning a party's run means leaving the party
    runPanel.AbandonButton.Label.Text = isParty and "Leave Party" or "Abandon"

    DrawKingCard(run)
    runPanel.Silver.Amount.Text = string.format("%d Silver", run.Silver)

    DrawShotgunRow(run, upgrades)
    runPanel.Summons.Amount.Text = string.format("Summons %+d HP  %+d dmg", upgrades.SummonHealth, upgrades.SummonDamage)

    local lines = {}

    if upgrades.Ammo > 0 then
        table.insert(lines, string.format("+%d Gun Maintenance", upgrades.Ammo))
    end

    if upgrades.StartCharge > 0 then
        table.insert(lines, string.format("Start with %d Ultimate", upgrades.StartCharge))
    end

    if upgrades.HealAfterBattle > 0 then
        table.insert(lines, string.format("Heal %d after battles", upgrades.HealAfterBattle))
    end

    if upgrades.Energy < 0 then
        table.insert(lines, string.format("%d max energy", upgrades.Energy))
    end

    if run.Companion then
        table.insert(lines, string.format("Fallen Knight %d/%d", run.Companion.Health, run.Companion.MaxHealth))
    end

    if run.HasCheckpoint then
        table.insert(lines, "Checkpoint saved")
    end

    runPanel.Stats.Text = table.concat(lines, "  ·  ")

    runPanel.Artifacts.Text = string.format("Artifacts %d/%d", #run.Artifacts, ExpeditionConfig.Artifacts.MAX)

    -- One slot per Artifact the run can hold, showing its icon (the name only if it has no icon yet)
    for i = 1, ExpeditionConfig.Artifacts.MAX do
        local slot = runPanel.ArtifactSlots["Slot" .. i]
        local name = run.Artifacts[i]
        local artifact = name and ExpeditionConfig.Artifacts.Pool[name]
        local hasIcon = ExpeditionArt.SetArtifactIcon(slot, name)

        slot.Title.Text = (name and not hasIcon) and (artifact and artifact.DisplayName or name) or ""
        slot.BackgroundTransparency = name and 0 or 0.5
        slot:SetAttribute("Artifact", name)
    end

    local pouch = runPanel.Pouch
    pouch.Gold.Text = string.format("%d Gold", run.Gold)
    pouch.Exp.Text = string.format("%d XP", run.Exp)
end

function RunPanel.ShowArtifactPrompt(run)
    artifactPrompt.Visible = run.PendingArtifact ~= nil
    if not run.PendingArtifact then return end

    local artifact = ExpeditionConfig.Artifacts.Pool[run.PendingArtifact]
    artifactPrompt.Body.Text = string.format("You found %s, but your Artifacts are full. Replace one, or leave it behind.",
        artifact and artifact.DisplayName or run.PendingArtifact)

    local slots = artifactPrompt.Slots

    for i = 1, ExpeditionConfig.Artifacts.MAX do
        local slot = slots["Slot" .. i]
        local name = run.Artifacts[i]
        local held = name and ExpeditionConfig.Artifacts.Pool[name]

        slot.Visible = name ~= nil
        local hasIcon = ExpeditionArt.SetArtifactIcon(slot, name)
        slot.Label.Text = hasIcon and "" or (held and held.DisplayName or (name or ""))
        slot:SetAttribute("Artifact", name)
    end
end

-- The dev map browser hides Abandon while it shows a stand-in run
function RunPanel.SetAbandonVisible(isVisible)
    runPanel.AbandonButton.Visible = isVisible
end

-- The map sets this label's font with the legend's
function RunPanel.GetRegionLabel()
    return runPanel.Region
end

function RunPanel.Init(root)
    local mapView = root:WaitForChild("MapView")

    runPanel = mapView:WaitForChild("RunPanel")
    ArmoryArt.SetIcon(runPanel:WaitForChild("Pouch"):WaitForChild("Icon"), "Pouch")

    -- A white Pawn stands for the run's summons
    local summonIcon = runPanel:WaitForChild("Summons"):WaitForChild("Icon")
    summonIcon.Image = SpriteConfig.ASSET_ID
    summonIcon.ImageRectOffset = Vector2.new(SpriteConfig.Teams.White, SpriteConfig.Pieces.Pawn.Idle)
    summonIcon.ImageRectSize = Vector2.new(SpriteConfig.CELL, SpriteConfig.CELL)
    summonIcon.ResampleMode = Enum.ResamplerMode.Pixelated
    runPanel:WaitForChild("Shotgun")

    local portrait = runPanel:WaitForChild("KingCard"):WaitForChild("PortraitFrame"):WaitForChild("Portrait")
    portrait.Image = SpriteConfig.ASSET_ID
    portrait.ImageRectOffset = Vector2.new(SpriteConfig.Teams.White + PORTRAIT_INSET,
        SpriteConfig.Pieces.King.Idle + SpriteConfig.HeadRows.King)
    portrait.ImageRectSize = Vector2.new(PORTRAIT_SIZE, PORTRAIT_SIZE)

    local abandonPanel = root:WaitForChild("AbandonPanel")

    runPanel:WaitForChild("AbandonButton").Activated:Connect(function()
        abandonPanel.Visible = true
    end)

    abandonPanel:WaitForChild("ConfirmButton").Activated:Connect(function()
        abandonPanel.Visible = false
        ExpeditionRemote:FireServer("Abandon")
    end)

    abandonPanel:WaitForChild("CancelButton").Activated:Connect(function()
        abandonPanel.Visible = false
    end)

    artifactPrompt = root:WaitForChild("ArtifactPrompt")

    for i = 1, ExpeditionConfig.Artifacts.MAX do
        local promptSlot = artifactPrompt:WaitForChild("Slots"):WaitForChild("Slot" .. i)

        promptSlot.Activated:Connect(function()
            ArtifactTooltip.Hide()
            ExpeditionRemote:FireServer("Artifact", "Replace", i)
        end)

        ArtifactTooltip.Bind(promptSlot)
        ExpeditionUI.AddHover(promptSlot)
        ArtifactTooltip.Bind(runPanel:WaitForChild("ArtifactSlots"):WaitForChild("Slot" .. i))
    end

    artifactPrompt:WaitForChild("DeclineButton").Activated:Connect(function()
        ExpeditionRemote:FireServer("Artifact", "Decline")
    end)
    ExpeditionUI.AddHover(artifactPrompt.DeclineButton)
end

return RunPanel
