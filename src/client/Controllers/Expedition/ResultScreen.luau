local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local SkinConfig = require(ReplicatedStorage.Shared.Skins.SkinConfig)
local ArtifactTooltip = require(script.Parent.Parent.Parent.UI.ArtifactTooltip)
local ExpeditionRun = require(script.Parent.ExpeditionRun)
local ExpeditionUI = require(script.Parent.ExpeditionUI)
local TouchInput = require(script.Parent.Parent.Parent.UI.TouchInput)

local ExpeditionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExpeditionRemote")

-- The Rewards text shrinks to make room for an Elite's drop
local LOOT_REWARDS_HEIGHT = 0.08

local resultOverlay = nil
local resultTitle = nil
local resultRewards = nil
local rewardsHeight = nil
local resultLoot = nil
local isLootTaken = false
local noticePanel = nil
-- A co-op run just ended (won or lost) in battle; Continue takes the party back to the main menu
local isPartyRunOver = false

-- What a fight or encounter paid out: the battle result over the board, an Elite's Artifact drop, and the notice
-- popup on the map
local ResultScreen = {}

function ResultScreen.GetRewardLines(summary)
    local lines = {}

    if summary.Failed then
        table.insert(lines, "The payload was destroyed. No reward.")
    elseif summary.Victory then
        if summary.Gold > 0 or summary.Exp > 0 or summary.Silver > 0 then
            table.insert(lines, string.format("+%d Gold  +%d XP  +%d Silver", summary.Gold, summary.Exp, summary.Silver))
        end

        if summary.Companion then
            table.insert(lines, "The Fallen Knight joins your Expedition")
        end

        if summary.Artifact then
            local artifact = ExpeditionConfig.Artifacts.Pool[summary.Artifact]
            table.insert(lines, "Artifact found: " .. (artifact and artifact.DisplayName or summary.Artifact))
        end

        if summary.ExpeditionComplete then
            table.insert(lines, string.format("Expedition complete! Pouch opened: +%d Gold  +%d XP", summary.PaidGold, summary.PaidExp))
        elseif summary.ActComplete then
            table.insert(lines, string.format("%s complete. Next: %s", ExpeditionUI.ACT_NAMES[summary.Act], ExpeditionConfig.Regions[summary.NextRegion].DisplayName))
        end
    elseif summary.Checkpoint then
        table.insert(lines, "Back to your last Rest Site")
    else
        table.insert(lines, "Expedition lost. Everything in the pouch is gone.")
    end

    -- A co-op party moves on once everyone has made their own choice here
    if summary.Waiting then
        table.insert(lines, "Waiting for the rest of the party.")

        if summary.Type == "Shop" then
            table.insert(lines, (TouchInput.IsTouchDevice() and "Tap" or "Click") .. " the Shop on the map to go back in.")
        end
    end

    return lines
end

local function SetLootTaken(isTaken)
    isLootTaken = isTaken
    resultLoot.TakeButton.Label.Text = isTaken and "Taken" or "Take"
    resultLoot.TakeButton:SetAttribute("Enabled", not isTaken)
end

-- An Elite's Artifact waits on the result screen: take it, or leave it behind by continuing
local function ShowLoot(summary)
    local name = summary.Loot
    resultLoot.Visible = name ~= nil
    resultRewards.Size = UDim2.new(resultRewards.Size.X, UDim.new(name and LOOT_REWARDS_HEIGHT or rewardsHeight, 0))
    if not name then return end

    local artifact = ExpeditionConfig.Artifacts.Pool[name]
    resultLoot.Item:SetAttribute("Artifact", name)
    ExpeditionArt.SetArtifactIcon(resultLoot.Item, name)
    resultLoot.Title.Text = artifact and artifact.DisplayName or name
    resultLoot.Title.TextColor3 = SkinConfig.Rarities[ExpeditionRules.GetArtifactRarity(name) or "Common"].Color
    resultLoot.Hint.Text = summary.LootFull and "Artifacts full: taking it swaps one out" or "Hover to read it"
    SetLootTaken(false)
end

-- A battle's result over the board
function ResultScreen.ShowBattle(summary, lines)
    isPartyRunOver = ExpeditionRun.IsParty() and (summary.ExpeditionComplete or not summary.Victory and not summary.Checkpoint)
    resultTitle.Text = summary.Failed and "Payload Lost" or summary.Victory and "Victory!" or "Defeat"
    resultRewards.Text = table.concat(lines, "\n")
    ShowLoot(summary)
    resultOverlay.Visible = true
end

function ResultScreen.ShowNotice(title, body)
    noticePanel.Title.Text = title
    noticePanel.Body.Text = body
    noticePanel.Visible = true
end

local function HideResult()
    -- Going on without taking the Elite's drop leaves it behind
    if resultLoot.Visible and not isLootTaken then
        ExpeditionRemote:FireServer("Loot", "Leave")
    end

    resultLoot.Visible = false
    resultOverlay.Visible = false
end

-- Puts any result away without going on from it (the player left for a party)
function ResultScreen.Dismiss()
    HideResult()
    isPartyRunOver = false
    noticePanel.Visible = false
end

-- onContinue(isPartyRunOver) runs when the battle result is dismissed, once the Elite's drop has been taken or left
function ResultScreen.Init(root, hud, onContinue)
    noticePanel = root:WaitForChild("NoticePanel")
    noticePanel:WaitForChild("CloseButton").Activated:Connect(function()
        noticePanel.Visible = false
    end)

    resultOverlay = hud:WaitForChild("ResultOverlay")
    local resultPanel = resultOverlay:WaitForChild("ResultPanel")
    resultTitle = resultPanel:WaitForChild("Title")
    resultRewards = resultPanel:WaitForChild("Rewards")
    rewardsHeight = resultRewards.Size.Y.Scale

    resultLoot = resultPanel:WaitForChild("Loot")
    resultLoot.Visible = false
    ArtifactTooltip.Bind(resultLoot:WaitForChild("Item"))
    ExpeditionUI.AddHover(resultLoot.Item)

    resultLoot:WaitForChild("TakeButton").Activated:Connect(function()
        if isLootTaken then return end

        SetLootTaken(true)
        ExpeditionRemote:FireServer("Loot", "Take")
    end)
    ExpeditionUI.AddHover(resultLoot.TakeButton)

    resultPanel:WaitForChild("ContinueButton").Activated:Connect(function()
        HideResult()

        local wasPartyRunOver = isPartyRunOver
        isPartyRunOver = false
        onContinue(wasPartyRunOver)
    end)
end

return ResultScreen
