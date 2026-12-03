"""Elite Artifact loot drop + mouse-following Artifact tooltip.
Usage: python apply_loot_patch.py <project root> <ArtifactTooltip.luau>
Every edit must match exactly once; nothing is written unless all of them do."""
import pathlib
import shutil
import sys

root = pathlib.Path(sys.argv[1])
module_source = pathlib.Path(sys.argv[2])


def find(stem):
    hits = [p for p in root.rglob(stem + ".lua*")
            if p.suffix in (".lua", ".luau") and "art" not in p.relative_to(root).parts[:1]
            and "node_modules" not in p.parts and ".git" not in p.parts]
    if len(hits) != 1:
        sys.exit(f"expected one {stem} file, found {hits}")
    return hits[0]


TOOLTIP_REQUIRE = "local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)\n"

EDITS = {
    "ExpeditionController": [
        ("local ScreenPages = require(script.Parent.Parent.UI.ScreenPages)\n",
         "local ScreenPages = require(script.Parent.Parent.UI.ScreenPages)\n" + TOOLTIP_REQUIRE),
        ("local artifactTooltip = nil\n",
         "local resultLoot = nil\nlocal isLootTaken = false\n"),
        ('''--ARTIFACT TOOLTIP--

local TOOLTIP_GAP = 6

-- Hovering a held Artifact shows what it does, just under the slot
local function ShowArtifactTooltip(slot)
    local name = slot and slot:GetAttribute("Artifact")
    local artifact = name and ExpeditionConfig.Artifacts.Pool[name]

    if not artifact then
        artifactTooltip.Visible = false
        return
    end

    local root = artifactTooltip.Parent
    artifactTooltip.Title.Text = artifact.DisplayName
    artifactTooltip.Body.Text = artifact.Description
    artifactTooltip.Position = UDim2.fromOffset(slot.AbsolutePosition.X - root.AbsolutePosition.X,
        slot.AbsolutePosition.Y + slot.AbsoluteSize.Y + TOOLTIP_GAP - root.AbsolutePosition.Y)
    artifactTooltip.Visible = true
end

local function BindArtifactTooltip(slot)
    slot.MouseEnter:Connect(function()
        ShowArtifactTooltip(slot)
    end)

    slot.MouseLeave:Connect(function()
        ShowArtifactTooltip(nil)
    end)

    -- A slot can empty out or close while it's hovered
    slot:GetPropertyChangedSignal("Visible"):Connect(function()
        if not slot.Visible then ShowArtifactTooltip(nil) end
    end)
end

''', ""),
        ('''local function ShowNotice(title, body)
''', '''--LOOT--

-- The Rewards text shrinks to make room for an Elite's drop
local LOOT_REWARDS_HEIGHT = 0.16
local rewardsHeight = nil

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
    resultLoot.Hint.Text = summary.LootFull and "Artifacts full: taking it swaps one out" or "Hover to read it"
    SetLootTaken(false)
end

local function ShowNotice(title, body)
'''),
        ('''        resultRewards.Text = table.concat(lines, "\\n")
        resultOverlay.Visible = true
''', '''        resultRewards.Text = table.concat(lines, "\\n")
        ShowLoot(summary)
        resultOverlay.Visible = true
'''),
        ('''    artifactTooltip = root:WaitForChild("ArtifactTooltip")
    artifactTooltip.Visible = false
''', ""),
        ('''            ShowArtifactTooltip(nil)
            ExpeditionRemote:FireServer("Artifact", "Replace", i)''',
         '''            ArtifactTooltip.Hide()
            ExpeditionRemote:FireServer("Artifact", "Replace", i)'''),
        ("        BindArtifactTooltip(promptSlot)\n", "        ArtifactTooltip.Bind(promptSlot)\n"),
        ('        BindArtifactTooltip(runPanel:WaitForChild("ArtifactSlots"):WaitForChild("Slot" .. i))\n',
         '        ArtifactTooltip.Bind(runPanel:WaitForChild("ArtifactSlots"):WaitForChild("Slot" .. i))\n'),
        ('''    resultRewards = resultPanel:WaitForChild("Rewards")
''', '''    resultRewards = resultPanel:WaitForChild("Rewards")
    rewardsHeight = resultRewards.Size.Y.Scale

    resultLoot = resultPanel:WaitForChild("Loot")
    resultLoot.Visible = false
    ArtifactTooltip.Bind(resultLoot:WaitForChild("Item"))
    AddHover(resultLoot.Item)

    resultLoot:WaitForChild("TakeButton").Activated:Connect(function()
        if isLootTaken then return end

        SetLootTaken(true)
        ExpeditionRemote:FireServer("Loot", "Take")
    end)
    AddHover(resultLoot.TakeButton)
'''),
        ('''    resultPanel:WaitForChild("ContinueButton").Activated:Connect(function()
        resultOverlay.Visible = false
''', '''    resultPanel:WaitForChild("ContinueButton").Activated:Connect(function()
        -- Continuing without taking the Elite's drop leaves it behind
        if resultLoot.Visible and not isLootTaken then
            ExpeditionRemote:FireServer("Loot", "Leave")
        end

        resultLoot.Visible = false
        resultOverlay.Visible = false
'''),
    ],
    "InfoCardController": [
        ("local CombatHudController = require(script.Parent.CombatHudController)\n",
         "local CombatHudController = require(script.Parent.CombatHudController)\n" + TOOLTIP_REQUIRE),
        ("local artifactTooltip = nil\n", ""),
        ('''-- Hovering one shows what it does, just above the card
local function ShowArtifactTooltip(slot)
    local name = slot and slot:GetAttribute("Artifact")
    local artifact = name and ExpeditionConfig.Artifacts.Pool[name]

    artifactTooltip.Visible = artifact ~= nil and artifactRow.Visible
    if not artifact then return end

    artifactTooltip.Title.Text = artifact.DisplayName
    artifactTooltip.Body.Text = artifact.Description
end

''', ""),
        ('''    artifactRow = card:FindFirstChild("Artifacts")
    artifactTooltip = root:FindFirstChild("ArtifactTooltip")

    if artifactRow and artifactTooltip then
        artifactTooltip.Visible = false

        for i = 1, ExpeditionConfig.Artifacts.MAX do
            local slot = artifactRow:WaitForChild("Slot" .. i)

            slot.MouseEnter:Connect(function()
                ShowArtifactTooltip(slot)
            end)
            slot.MouseLeave:Connect(function()
                ShowArtifactTooltip(nil)
            end)
        end

        artifactRow:GetPropertyChangedSignal("Visible"):Connect(function()
            if not artifactRow.Visible then ShowArtifactTooltip(nil) end
        end)
    else
        artifactRow = nil
    end
''', '''    artifactRow = card:FindFirstChild("Artifacts")

    if artifactRow then
        for i = 1, ExpeditionConfig.Artifacts.MAX do
            ArtifactTooltip.Bind(artifactRow:WaitForChild("Slot" .. i))
        end
    end
'''),
    ],
    "ExpeditionService": [
        ('''    run.PendingArtifact = nil
    Changed(player)
end
''', '''    run.PendingArtifact = nil
    Changed(player)
end

-- An Elite's drop: taking it fills a free slot, or opens the replace prompt when they're full
local function ResolveLoot(player, choice)
    local run = GetRun(player)
    if not run or not run.LootArtifact then return end
    if choice ~= "Take" and choice ~= "Leave" then return end

    local name = run.LootArtifact
    run.LootArtifact = nil

    if choice == "Take" then
        GiveArtifact(run, name)
    end

    Changed(player)
end
'''),
        ("-- What winning gives: battles raise the allocation (Elites also drop an Artifact for everyone), encounter fights\n",
         "-- What winning gives: battles raise the allocation (Elites also drop an Artifact each player can take or leave), encounter fights\n"),
        ('''    if node.Type == "Elite" then
        for player, summary in pairs(summaries) do
            local run = group.Runs[player]

            summary.Artifact = GiveArtifact(run)
            summary.ArtifactPending = run.PendingArtifact ~= nil
        end
    end
''', '''    -- Nothing is added yet: the result screen shows the drop and the player picks it up or leaves it
    if node.Type == "Elite" then
        for player, summary in pairs(summaries) do
            local run = group.Runs[player]
            local options = GetArtifactOptions(run)

            if #options > 0 then
                run.LootArtifact = options[Random.new():NextInteger(1, #options)]
                summary.Loot = run.LootArtifact
                summary.LootFull = not ExpeditionRules.HasArtifactRoom(run)
            end
        end
    end
'''),
        ('''    local node, isEncounter = GetFight(run, nodeId)
    if not node then return nil end
''', '''    local node, isEncounter = GetFight(run, nodeId)
    if not node then return nil end

    -- A drop never picked up on the last result screen is gone once the next fight starts
    for _, groupRun in pairs(group.Runs) do
        groupRun.LootArtifact = nil
    end
'''),
        ('''        elseif action == "Artifact" then
            ResolveArtifact(player, first, second)
''', '''        elseif action == "Artifact" then
            ResolveArtifact(player, first, second)
        elseif action == "Loot" then
            ResolveLoot(player, first)
'''),
    ],
    "ExpeditionRules": [
        ('''        PendingArtifact = nil,
''', '''        PendingArtifact = nil,
        -- An Elite's dropped Artifact, waiting on the result screen to be taken or left
        LootArtifact = nil,
'''),
    ],
}

results = {}
for stem, edits in EDITS.items():
    path = find(stem)
    raw = path.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    text = raw.replace("\r\n", "\n")
    for old, new in edits:
        count = text.count(old)
        if count != 1:
            sys.exit(f"{path}: edit matched {count} times:\n{old[:120]}")
        text = text.replace(old, new)
    results[path] = text.replace("\n", "\r\n") if crlf else text

duel_result = find("DuelResult")
target = duel_result.with_name("ArtifactTooltip" + duel_result.suffix)
if target.exists():
    sys.exit(f"{target} already exists")

for path, text in results.items():
    path.write_bytes(text.encode("utf-8"))
    print("patched", path.relative_to(root))
shutil.copyfile(module_source, target)
print("added", target.relative_to(root))
