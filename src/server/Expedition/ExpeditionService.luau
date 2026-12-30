local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionRules = require(ReplicatedStorage.Shared.Expedition.ExpeditionRules)
local ArtifactRarity = require(ReplicatedStorage.Shared.Expedition.ArtifactRarity)
local EncounterRules = require(script.Parent.EncounterRules)
local ExpeditionBoss = require(script.Parent.ExpeditionBoss)
local ExpeditionParty = require(script.Parent.ExpeditionParty)

-- Regional Encounters with their own board rules, each run by its own module
local Encounters = {
    DeadmanWalking = require(script.Parent.Encounters.DeadmanWalking),
    DangerousPayload = require(script.Parent.Encounters.DangerousPayload),
    HauntedMansion = require(script.Parent.Encounters.HauntedMansion),
}

-- Encounters whose fight starts as soon as they're entered, after showing their rules
local FORCED_FIGHTS = {DeadmanWalking = true}
local MatchClass = require(ServerScriptService.Match.MatchClass)
local ProfileService = require(ServerScriptService.Player.ProfileService)
local LoadoutService = require(ServerScriptService.Player.LoadoutService)

local ExpeditionRemote = ReplicatedStorage.Remotes.ExpeditionRemote

local MysteryConfig = ExpeditionConfig.Mystery
local TreasureConfig = MysteryConfig.Treasure
local ArtifactConfig = ExpeditionConfig.Artifacts
local CoopConfig = ExpeditionConfig.Coop

local REST_CHOICES = {"Rest", "GunMaintenance"}

-- Run fields a co-op party shares, kept on the lead's run and handed to everyone else's: the map, progress, the
-- encounter open and the Fallen Knight. Everything else (health, Silver, pouch, upgrades, Artifacts, Shop stock,
-- Treasure Hunts) is each player's own
local SHARED = {
    "Mode", "Act", "Regions", "Seeds", "Path", "Points", "PartySize", "UsedExclusives", "LastMystery", "Encounter",
    "Companion", "DevBattle", "DevEncounter", "DevMinsky",
}

-- Expedition runs: starting and abandoning them, what each node does, checkpoints, and paying out the pouch
-- Co-op parties (ExpeditionParty) play one run together: they vote on the map and on fights, and make every other
-- choice each for themselves
-- Combat itself is handled by MatchClass, which reports back through OnEnd
local ExpeditionService = {}

-- Set by main to register each player's match
local onMatchCreated = nil

local function GetData(player)
    local profile = ProfileService.Get(player)

    return profile and profile.Data
end

-- The run the player is playing: their share of their party's while one is under way, otherwise their own
local function GetRun(player)
    local profile = ProfileService.Get(player)
    if not profile then return nil end

    return profile.PartyRun or profile.Data.Expedition
end

-- Puts a run in place for the player: their saved one, or their share of the party's; nil clears it
local function StoreRun(player, party, run)
    local profile = ProfileService.Get(player)

    if party then
        party.Runs[player] = run

        if profile then
            profile.PartyRun = run
        end
    elseif profile then
        profile.Data.Expedition = run
    end
end

-- The shotgun and class equipped in the Armory when the run starts stay with the King for the whole run;
-- a run saved before loadouts were locked takes whatever is equipped at its next fight
local function LockLoadout(player, run)
    if not run.Shotgun or not run.Class then
        run.Shotgun, run.Class = LoadoutService.GetLoadout(player)
    end

    return run.Shotgun, run.Class
end

-- Every step of a run is written to the DataStore soon after, so leaving (or a crash) never loses it
-- Saves wait SAVE_DELAY so a burst of steps becomes one write
local SAVE_DELAY = 3
local pendingSaves = {}

local function SaveSoon(player)
    if pendingSaves[player] then return end
    pendingSaves[player] = true

    task.delay(SAVE_DELAY, function()
        pendingSaves[player] = nil

        if player.Parent then
            ProfileService.Save(player)
        end
    end)
end

local function Changed(player)
    local run = GetRun(player)

    if run and run.Artifacts then
        ProfileService.RecordItems(player, run.Artifacts)
    end

    ProfileService.Sync(player)
    SaveSoon(player)
end

--GROUPS--

-- Who a step of a run is for: one player on their own, or every member of a co-op party
-- Lead is the first player's run, which holds the shared fields
local function GetGroup(player)
    local party = ExpeditionParty.GetStarted(player)

    if not party then
        local run = GetRun(player)

        return run and {Players = {player}, Runs = {[player] = run}, Lead = run} or nil
    end

    local group = {Players = {}, Runs = {}, Party = party}

    for _, member in ipairs(party.Members) do
        local run = party.Runs and party.Runs[member]

        if run then
            table.insert(group.Players, member)
            group.Runs[member] = run
        end
    end

    group.Lead = group.Runs[group.Players[1]]

    return group.Lead and group or nil
end

-- Hands the lead's shared fields to the rest of the party
local function Share(group)
    if not group.Party then return end

    local lead = group.Lead

    for _, run in pairs(group.Runs) do
        if run ~= lead then
            for _, key in ipairs(SHARED) do
                run[key] = lead[key]
            end
        end
    end
end

local function ChangedGroup(group)
    Share(group)

    for _, player in ipairs(group.Players) do
        Changed(player)
    end
end

-- The party's run is over; it goes back to its lobby
local function EndGroup(group)
    if not group.Party then return end

    group.Party.Runs = {}
    ExpeditionParty.EndRun(group.Party)
end

--POUCH AND ARTIFACTS--

local function AddReward(run, kind, summary)
    local gold, exp, silver = ExpeditionRules.GetReward(run, kind)
    gold = ExpeditionRules.GetEarned(run, "Gold", gold)
    silver = ExpeditionRules.GetEarned(run, "Silver", silver)

    run.Gold += gold
    run.Exp += exp
    run.Silver += silver

    summary.Gold = (summary.Gold or 0) + gold
    summary.Exp = (summary.Exp or 0) + exp
    summary.Silver = (summary.Silver or 0) + silver
end

-- Artifacts not held yet, so none is found twice; cursed lists Minsky's Cursed Dolls instead of the normal pool
local function GetArtifactOptions(run, cursed)
    local options = {}

    for name, artifact in pairs(ArtifactConfig.Pool) do
        if not artifact.SiegeOnly and not table.find(run.Artifacts, name) and (artifact.Cursed == true) == (cursed == true) then
            table.insert(options, name)
        end
    end

    table.sort(options)

    return options
end

-- Up to count different Artifacts the run doesn't hold: each rolls a rarity, then a random one in it. Cursed Dolls have
-- no rarity, so any of them can come up
local function RollArtifacts(run, count, cursed)
    local options = GetArtifactOptions(run, cursed)
    local random = Random.new()
    local rolled = {}

    if cursed then
        random:Shuffle(options)

        return table.move(options, 1, math.min(count, #options), 1, rolled)
    end

    local pools = {}
    for _, rarity in ipairs(ArtifactConfig.RARITY_ORDER) do
        pools[rarity] = {}
    end

    for _, option in ipairs(options) do
        table.insert(pools[ExpeditionRules.GetArtifactRarity(option)], option)
    end

    for _ = 1, math.min(count, #options) do
        table.insert(rolled, ArtifactRarity.Take(pools, ArtifactConfig, random))
    end

    return rolled
end

-- Artifacts that do something the moment they're picked up
local function AddArtifact(run, name, slot)
    if slot then
        run.Artifacts[slot] = name
    else
        table.insert(run.Artifacts, name)
    end

    if name == "RoyalBloodVial" then
        local health = ArtifactConfig.Pool.RoyalBloodVial.HEALTH
        run.MaxHealth += health
        run.Health += health
    end
end

-- With a free slot it goes straight in; holding the max, the player picks one to replace or declines it
-- Returns the Artifact's name, or nil when there are none left to find
local function GiveArtifact(run, name)
    if not name then
        name = RollArtifacts(run, 1)[1]
        if not name then return nil end
    end

    if ExpeditionRules.HasArtifactRoom(run) then
        AddArtifact(run, name)
    else
        run.PendingArtifact = name
    end

    return name
end

local function ResolveArtifact(player, choice, slot)
    local run = GetRun(player)
    if not run or not run.PendingArtifact then return end

    if choice == "Replace" then
        if typeof(slot) ~= "number" or not run.Artifacts[slot] then return end

        -- Discarded Artifacts are gone for good
        AddArtifact(run, run.PendingArtifact, slot)
    elseif choice ~= "Decline" then
        return
    end

    run.PendingArtifact = nil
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

--RUN FLOW--

local function NewSummary(run, nodeId, nodeType)
    return {
        Victory = true,
        Node = nodeId,
        Type = nodeType,
        Act = run.Act,
        Gold = 0,
        Exp = 0,
        Silver = 0,
    }
end

-- One summary per player, each counting their own rewards
local function NewSummaries(group, nodeId, nodeType)
    local summaries = {}

    for _, player in ipairs(group.Players) do
        summaries[player] = NewSummary(group.Runs[player], nodeId, nodeType)
    end

    return summaries
end

-- The run is over: Act III beaten pays out the pouch, everything else is lost with the run
local function EndRun(player, group, summary)
    local run = group.Runs[player]

    if summary.ExpeditionComplete then
        local gold, exp = ProfileService.AddEarned(player, run.Gold, run.Exp)
        summary.PaidGold = gold
        summary.PaidExp = exp
    end

    StoreRun(player, group.Party, nil)
end

-- Beating a Boss opens the next Act's map, or completes the Expedition after Act III
local function FinishAct(group, summaries)
    local lead = group.Lead

    for _, summary in pairs(summaries) do
        summary.ActComplete = true
    end

    if lead.Act >= #ExpeditionConfig.Acts then
        for player, summary in pairs(summaries) do
            summary.ExpeditionComplete = true
            EndRun(player, group, summary)
        end

        EndGroup(group)
        return
    end

    lead.Act += 1
    lead.Path = {}
    lead.Points = ExpeditionRules.GetStartPoints(lead.Mode, lead.Act)
    Share(group)

    -- The checkpoint stays: dying in the new Act still goes back to the last Rest Site
    for _, summary in pairs(summaries) do
        summary.NextRegion = lead.Regions[lead.Act]
    end
end

-- Moves the run onto the node and closes whatever was open there
local function CompleteNode(group, nodeId, summaries)
    local lead = group.Lead

    table.insert(lead.Path, nodeId)
    lead.Encounter = nil
    Share(group)

    for player, summary in pairs(summaries) do
        local run = group.Runs[player]

        summary.Silver = summary.Silver or 0
        summary.PouchGold = run.Gold
        summary.PouchExp = run.Exp
        summary.PouchSilver = run.Silver
    end

    local node = ExpeditionRules.GetNode(lead, nodeId)

    if node and node.Type == "Boss" then
        FinishAct(group, summaries)
    end

    ChangedGroup(group)

    return summaries
end

local function SendResults(summaries)
    for player, summary in pairs(summaries) do
        ExpeditionRemote:FireClient(player, "Result", summary)
    end
end

-- Losing a fight, or an encounter's penalty killing the King
-- Normal goes back to the last Rest Site; Elite (or no checkpoint yet) ends the run. A party goes back together,
-- only once everyone has a checkpoint to go back to
local function FailRun(group, nodeId)
    local canRewind = group.Lead.Mode == "Normal"

    for _, run in pairs(group.Runs) do
        if not run.Checkpoint then
            canRewind = false
        end
    end

    local summaries = {}

    for _, player in ipairs(group.Players) do
        local run = group.Runs[player]
        local summary = {Victory = false, Node = nodeId, Mode = run.Mode}

        if canRewind then
            local rewound = ExpeditionRules.Rewind(run)
            -- A checkpoint from before the loadout was locked keeps the run's loadout
            rewound.Shotgun = rewound.Shotgun or run.Shotgun
            rewound.Class = rewound.Class or run.Class
            StoreRun(player, group.Party, rewound)
            group.Runs[player] = rewound
            summary.Checkpoint = true
        else
            StoreRun(player, group.Party, nil)
            summary.RunLost = true
        end

        summaries[player] = summary
    end

    if canRewind then
        group.Lead = group.Runs[group.Players[1]]
        Share(group)
    else
        EndGroup(group)
    end

    for _, player in ipairs(group.Players) do
        Changed(player)
    end

    return summaries
end

--BATTLES--

-- Enemies get the Act's health and damage; extra is added on top (the Fallen Knight's army)
local function ScaleEnemies(enemies, act, extra)
    for _, enemy in ipairs(enemies) do
        enemy.MaxHealth = ExpeditionRules.GetEnemyHealth(enemy.Type, act)
        enemy.DamageBonus = ExpeditionRules.GetEnemyDamageBonus(enemy.Type, act)

        -- Fallen pieces already carry the bonus in their own stats
        if extra and string.sub(enemy.Type, 1, 6) ~= "Fallen" then
            enemy.MaxHealth += extra.Health
            enemy.DamageBonus += extra.Damage
        end
    end

    return enemies
end

-- taken lists tiles kept free for the Kings
local function GetBattleEnemies(run, node, taken)
    local region = ExpeditionRules.GetRegion(run)
    local points = ExpeditionRules.GetPoints(run, node.Type)
    local enemies = EncounterRules.Generate(points, node.Type, nil, {Pool = region.EnemyPool, Taken = taken})

    return ScaleEnemies(enemies, run.Act)
end

local function GetEncounterEnemies(run, taken)
    local encounter = run.Encounter
    local region = ExpeditionRules.GetRegion(run)

    if encounter.Name == "Ambush" then
        local enemies = EncounterRules.Generate(ExpeditionRules.GetAllocation(run), "Battle", nil, {Pool = region.EnemyPool, Ambush = MysteryConfig.Ambush, Taken = taken})

        return ScaleEnemies(enemies, run.Act)
    elseif encounter.Name == "FallenKnight" then
        local knight = ExpeditionConfig.Exclusives.FallenKnight
        local knightColumn, knightRow = BoardConfig.Shift(knight.TILE[1], knight.TILE[2])
        local points = math.max(ExpeditionRules.GetAllocation(run) - knight.POINTS, 0)

        local kept = table.clone(taken or {})
        table.insert(kept, {knightColumn, knightRow})

        local enemies = EncounterRules.Generate(points, "Battle", nil, {Pool = knight.POOL, Taken = kept})

        ScaleEnemies(enemies, run.Act, knight.ArmyBonus)

        table.insert(enemies, 1, {
            Type = "FallenKnight",
            Column = knightColumn,
            Row = knightRow,
            MaxHealth = PieceConfig.Health.FallenKnight,
            DamageBonus = 0,
        })

        return enemies
    elseif Encounters[encounter.Name] then
        return ScaleEnemies(Encounters[encounter.Name].GetEnemies(run), run.Act)
    end

    return nil
end

-- Pays out what the Kings picked up during a Regional Encounter (the Haunted Mansion's chests); in co-op every
-- player gets each chest
local function PayCollected(run, rules, summary)
    for _, chest in ipairs(rules and rules.Collected or {}) do
        if chest == "Gold" then
            local gold = ExpeditionRules.GetEarned(run, "Gold", ExpeditionConfig.Exclusives.HauntedMansion.CHEST_GOLD)
            run.Gold += gold
            summary.Gold += gold
        elseif chest == "Artifact" then
            local artifact = GiveArtifact(run)

            -- No Artifacts left to find (or none made yet): Silver instead
            if artifact then
                summary.Artifact = artifact
                summary.ArtifactPending = run.PendingArtifact ~= nil
            else
                local silver = ExpeditionRules.GetEarned(run, "Silver", ExpeditionConfig.Exclusives.HauntedMansion.ARTIFACT_SILVER)
                run.Silver += silver
                summary.Silver += silver
            end
        end
    end
end

-- A Regional Encounter lost without the Kings dying (the payload destroyed): no reward, the run goes on
local function FailEncounter(group, nodeId, node)
    local summaries = NewSummaries(group, nodeId, node.Type)

    for _, summary in pairs(summaries) do
        summary.Encounter = group.Lead.Encounter.Name
        summary.Failed = true
    end

    return CompleteNode(group, nodeId, summaries)
end

-- What winning gives: battles raise the allocation (Elites also drop an Artifact each player can take or leave), encounter fights
-- pay out and never raise it, and the Fallen Knight joins the run
local function CompleteFight(group, nodeId, node, isEncounter, rules)
    local lead = group.Lead
    local summaries = NewSummaries(group, nodeId, node.Type)

    if isEncounter then
        local name = lead.Encounter.Name

        for player, summary in pairs(summaries) do
            local run = group.Runs[player]

            summary.Encounter = name
            AddReward(run, "EncounterFight", summary)
            PayCollected(run, rules, summary)
        end

        if name == "FallenKnight" then
            local health = PieceConfig.Health.FallenKnight
            lead.Companion = {Health = health, MaxHealth = health}

            for _, summary in pairs(summaries) do
                summary.Companion = true
            end
        end

        return CompleteNode(group, nodeId, summaries)
    end

    for player, summary in pairs(summaries) do
        AddReward(group.Runs[player], node.Type, summary)
    end

    if node.Type == "Battle" or node.Type == "Elite" then
        lead.Points += ExpeditionConfig.Enemies.POINTS_PER_BATTLE
    end

    -- Nothing is added yet: the result screen shows the drop and the player picks it up or leaves it
    if node.Type == "Elite" then
        for player, summary in pairs(summaries) do
            local run = group.Runs[player]
            local loot = RollArtifacts(run, 1)[1]

            if loot then
                run.LootArtifact = loot
                summary.Loot = run.LootArtifact
                summary.LootFull = not ExpeditionRules.HasArtifactRoom(run)
            end
        end
    end

    return CompleteNode(group, nodeId, summaries)
end

-- Kings start side by side on one row around the column given (one King stands on it)
local function GetKingTiles(count, column, row)
    local tiles = {}
    local first = column - (count - 1) // 2

    for i = 1, count do
        table.insert(tiles, {first + i - 1, row})
    end

    return tiles
end

-- A battle node the run can move to, or the node whose encounter has a fight waiting
local function GetFight(run, nodeId)
    local node = ExpeditionRules.GetNode(run, nodeId)
    if not node then return nil end

    local isEncounter = run.Encounter ~= nil and run.Encounter.Node == nodeId and run.Encounter.Fight == true
    if isEncounter then return node, true end

    if ExpeditionRules.GetNodeState(run, nodeId) ~= "Available" then return nil end

    -- The dev panel can start any kind of battle on whatever node comes next
    if run.DevBattle then return {Type = run.DevBattle}, false end
    if not ExpeditionRules.IsBattle(node.Type) then return nil end

    return node, false
end

-- Builds the fight for everyone in the group: one King per player on a board that grows with the party
-- A solo fight left midway is saved on the run (SavedBattle) and picks up from there next time
local function BuildMatch(group, nodeId)
    local run = group.Lead
    if not group.Party and run.PendingArtifact then return nil end

    local saved = not group.Party and run.SavedBattle or nil
    -- A saved fight has to be finished before going anywhere else
    if saved and saved.Node ~= nodeId then return nil end

    -- A dev battle left midway sits on whatever node came next, so it comes back as the same kind of battle
    if saved and saved.DevBattle then
        run.DevBattle = saved.DevBattle
    end

    local devBattle = run.DevBattle
    local node, isEncounter = GetFight(run, nodeId)
    if not node then
        -- The node can't be fought any more (the dev panel moved the run on), so the save is dropped
        if saved then
            run.SavedBattle = nil
            ChangedGroup(group)
        end

        return nil
    end

    -- A drop never picked up on the last result screen is gone once the next fight starts
    for _, groupRun in pairs(group.Runs) do
        groupRun.LootArtifact = nil
    end

    if not isEncounter and run.DevBattle then
        run.DevBattle = nil
        Share(group)
    end

    local isBoss = not isEncounter and node.Type == "Boss"

    -- Boss fights saved before 0.10.0 were against the old boss, so they start over against the new one
    if isBoss and saved and not saved.Rules then
        saved = nil
        run.SavedBattle = nil
    end

    local count = #group.Players
    -- Bosses are fought on the usual board whatever the party's size, and grow instead
    local size = BoardConfig.DEFAULT_SIZE + (isBoss and 0 or CoopConfig.BOARD_GROWTH * (count - 1))

    -- Enemy and King tiles are laid out for this board
    BoardConfig.SIZE = size

    local encounterModule = isEncounter and Encounters[run.Encounter.Name]
    local boss = isBoss and ExpeditionBoss.new(run, count) or nil
    local rules = boss and boss.Rules or encounterModule and encounterModule.new(run, count) or nil

    -- Ambushed mid-road: the Kings start in the middle of the board with the army all around them
    local kingColumn, kingRow = BoardConfig.Shift(BoardConfig.KING_START_COLUMN, BoardConfig.KING_START_ROW)

    if isEncounter and run.Encounter.Name == "Ambush" then
        kingColumn, kingRow = EncounterRules.GetAmbushTile()
    end

    -- Regional Encounters start the Kings where their board needs them
    local tiles = boss and boss.KingTiles or rules and rules.KingTiles or GetKingTiles(count, kingColumn, kingRow)

    local enemies = nil
    local allies = nil

    -- The army a solo fight first rolled is kept, so starting it again can't reroll it
    local rolled = not group.Party and run.FightEnemies or nil
    if rolled and rolled.Node ~= nodeId then
        rolled = nil
    end

    -- A boss's army is always the same, and is laid out again every time
    if boss then
        rolled = nil
    end

    if saved then
        tiles = {{saved.King.Column, saved.King.Row}}
        enemies = {}
        allies = {}

        for _, piece in ipairs(saved.Pieces) do
            table.insert(piece.Team == "White" and allies or enemies, piece)
        end
    elseif boss then
        enemies = boss.Enemies
    elseif rolled then
        enemies = rolled.Enemies
    elseif isEncounter then
        enemies = GetEncounterEnemies(run, tiles)
    elseif ExpeditionRules.IsBattle(node.Type) then
        enemies = GetBattleEnemies(run, node, tiles)
    end

    if enemies and not group.Party and not saved and not rolled and not boss then
        run.FightEnemies = {Node = nodeId, Enemies = enemies}
        Changed(group.Players[1])
    end

    if not enemies then return nil end

    local act = run.Act
    local members = {}

    for _, player in ipairs(group.Players) do
        local shotgun, class = LockLoadout(player, group.Runs[player])
        table.insert(members, {Player = player, Shotgun = shotgun, Class = class})
    end

    local match = nil
    local rating = boss and boss.Rating or run.Mode == "Elite" and ExpeditionConfig.ELITE_AI_RATING or ExpeditionConfig.AI_RATING

    if group.Party then
        match = MatchClass.newCoop(members, enemies, rating, size)
    else
        match = MatchClass.new(members[1].Player, members[1].Shotgun, members[1].Class, enemies, rating)
    end

    match.Rules = rules
    match.RestoredAllies = allies
    match.HideThreats = run.Mode == "Elite"
    -- Battles and Elite Battles have their own background music
    match.Music = (not isEncounter and (node.Type == "Battle" or node.Type == "Elite")) and "Battle" or nil
    match.RegionAI = ExpeditionRules.GetRegion(run)
    match.ScaleEnemy = function(pieceType)
        if boss then
            local stats = boss.StatsFor(pieceType)
            return stats.MaxHealth, stats.DamageBonus
        end

        return ExpeditionRules.GetEnemyHealth(pieceType, act), ExpeditionRules.GetEnemyDamageBonus(pieceType, act)
    end

    -- Each King carries his own health, upgrades and Artifacts from battle to battle
    local sides = {}

    for i, member in ipairs(members) do
        local memberRun = group.Runs[member.Player]
        local upgrades = memberRun.Upgrades
        local side = match:GetSide(member.Player)
        local king = side.King

        side.SummonBonus = {Health = upgrades.SummonHealth, Damage = upgrades.SummonDamage}
        match:SetArtifacts(memberRun.Artifacts, {
            GuardianReady = (memberRun.GuardianCooldown or 0) <= 0,
            GluttonKills = memberRun.GluttonKills or 0,
        }, side)

        king.MaxHealth = memberRun.MaxHealth
        king.Health = memberRun.Health
        king.DamageBonus = upgrades.Damage
        king:SetAmmoBonus(ExpeditionRules.GetAmmoBonus(memberRun, member.Shotgun))
        match:ApplyKingArtifacts(side)

        side.UltimateCharge = upgrades.StartCharge
        side.MaxEnergy = math.max(side.MaxEnergy + upgrades.Energy, 1)

        king.Column, king.Row = tiles[i][1], tiles[i][2]
        sides[member.Player] = side
    end

    if saved then
        local side = sides[members[1].Player]
        local king = side.King

        king.Health = math.min(saved.King.Health, king.MaxHealth)
        king.Ammo = math.min(saved.King.Ammo, king:GetMaxAmmo())
        MatchClass.ApplySavedStatus(king, saved.King)
        king.StunnedOnTurn = saved.King.StunnedOnTurn
        side.UltimateCharge = saved.UltimateCharge
        match.Turn = saved.Turn
        match.RestoredTurn = saved.TurnState
        match.RestoredRules = saved.Rules
        match.RulesTurn = saved.RulesTurn
        match.ScoutTraps = saved.ScoutTraps or {}
        match.NextScoutTrapId = saved.NextScoutTrapId or match.NextScoutTrapId
        match.Dynamite = saved.Dynamite or {}

        for _, stick in ipairs(match.Dynamite) do
            match.NextDynamiteId = math.max(match.NextDynamiteId, stick.Id + 1)
        end
    end

    -- Leaving a solo fight midway saves the board. Regional Encounters run their own board rules, so they start over
    -- against the same army, but the King keeps the damage he took
    if not group.Party then
        local player = members[1].Player

        match.OnLeave = function()
            local memberRun = group.Runs[player]
            if GetRun(player) ~= memberRun then return end

            if rules and not boss then
                local king = sides[player].King
                memberRun.Health = math.max(math.min(king.Health, memberRun.Health), 1)

                local companion = match.Companion
                if memberRun.Companion and companion then
                    memberRun.Companion.Health = math.max(math.min(companion.Health, memberRun.Companion.Health), 1)
                end
            else
                local state = match:SaveState()
                state.Node = nodeId
                state.DevBattle = not isEncounter and devBattle or nil
                memberRun.SavedBattle = state
            end

            Changed(player)
        end
    end

    -- The Fallen Knight starts beside the first King (a saved board already has him where he was)
    if run.Companion and not saved then
        local firstKing = sides[members[1].Player].King

        match.CompanionStart = {
            Type = "FallenKnight",
            Column = firstKing.Column + ExpeditionConfig.COMPANION_OFFSET + (count - 1) // 2 + (count - 1) % 2,
            Row = firstKing.Row,
            Health = run.Companion.Health,
        }
    end

    match.OnEnd = function(result)
        if group.Party then
            ExpeditionParty.SetFighting(group.Party, false)
        end

        for _, groupRun in pairs(group.Runs) do
            groupRun.SavedBattle = nil
            groupRun.FightEnemies = nil
        end

        -- Players who left (or whose run was abandoned or replaced) while the fight went on are left out
        local live = nil

        for _, player in ipairs(group.Players) do
            if GetRun(player) == group.Runs[player] then
                live = GetGroup(player)
                break
            end
        end

        if not live then return end

        for _, player in ipairs(table.clone(live.Players)) do
            if not sides[player] or live.Runs[player] ~= group.Runs[player] then
                table.remove(live.Players, table.find(live.Players, player))
                live.Runs[player] = nil
            end
        end

        if #live.Players == 0 then return end
        live.Lead = live.Runs[live.Players[1]]

        local summaries = nil

        if result == "Victory" or result == "Failed" then
            for _, player in ipairs(live.Players) do
                local memberRun = live.Runs[player]
                local side = sides[player]
                local king = side.King
                local log = side.ArtifactLog

                -- A failed encounter still ends with the Kings alive, but without the after-battle heal
                local heal = result == "Victory" and ExpeditionRules.GetHealing(memberRun, memberRun.Upgrades.HealAfterBattle) or 0
                -- The Gluttonous Doll raises max health mid-fight
                memberRun.MaxHealth = king.MaxHealth

                if king.Health <= 0 then
                    -- Fell in the fight, but the party fought on: back on his feet
                    memberRun.Health = math.max(math.ceil(memberRun.MaxHealth * CoopConfig.REVIVE_HEALTH), 1)
                else
                    memberRun.Health = math.min(king.Health + heal, memberRun.MaxHealth)
                end

                memberRun.GluttonKills = log.GluttonKills

                -- The Guardian Token recharges over Battles and Elites won
                if result == "Victory" and not isEncounter and (node.Type == "Battle" or node.Type == "Elite") then
                    memberRun.GuardianCooldown = math.max((memberRun.GuardianCooldown or 0) - 1, 0)
                end

                if log.GuardianUsed then
                    memberRun.GuardianCooldown = ArtifactConfig.Pool.GuardianToken.COOLDOWN
                end

                -- The Guardian Totem shatters once it has saved the King
                local totem = table.find(memberRun.Artifacts, "GuardianTotem")
                if log.TotemUsed and totem then
                    table.remove(memberRun.Artifacts, totem)
                end
            end

            local lead = live.Lead

            if lead.Companion then
                local companion = match.Companion
                lead.Companion.Health = companion and companion:IsAlive() and companion.Health or 0

                if lead.Companion.Health <= 0 then
                    lead.Companion = nil
                end
            end

            if result == "Victory" then
                summaries = CompleteFight(live, nodeId, node, isEncounter, match.Rules)
            else
                summaries = FailEncounter(live, nodeId, node)
            end
        else
            summaries = FailRun(live, nodeId)
        end

        SendResults(summaries)
    end

    return match
end

-- Solo: the player's fight starts from their own client. A party votes on it instead (see StartPartyFight)
function ExpeditionService.CreateMatch(player, nodeId)
    local group = GetGroup(player)
    if not group then return nil end

    if group.Party then
        if GetFight(group.Lead, nodeId) then
            ExpeditionParty.Vote(player, "Fight|" .. tostring(nodeId), "Fight", nodeId)
        end

        return nil
    end

    return BuildMatch(group, nodeId)
end

-- Every member is put on the board together; the party can't vote again until the fight ends
local function StartPartyFight(group, nodeId)
    if group.Party.isFighting then return end

    local match = BuildMatch(group, nodeId)
    if not match then return end

    ExpeditionParty.SetFighting(group.Party, true)

    for _, player in ipairs(group.Players) do
        ExpeditionRemote:FireClient(player, "PartyFight", {Node = nodeId})
        onMatchCreated(player, match)
    end

    match:Start()
end

--ENCOUNTERS--

-- A party votes on where to go and on Mysteries that can end in a fight (fight or walk away); everything else
-- (Rest Sites, Shops, Treasure Hunts, the other Mysteries) each player settles for themselves
local function IsVotedEncounter(name)
    return CoopConfig.VOTED_ENCOUNTERS[name] == true
end

local function SendEncounter(player, run)
    local encounter = run.Encounter

    local data = {
        Node = encounter.Node,
        Kind = encounter.Kind,
        Name = encounter.Name,
        Fight = encounter.Fight,
    }

    -- Each player digs their own Treasure Hunt
    if encounter.Name == "Treasure" and run.Treasure then
        data.Digs = run.Treasure.Digs
    end

    -- and shops their own Shop
    if encounter.Kind == "Shop" then
        local key = run.Act .. "." .. encounter.Node
        data.Stock = run.Shops[key]
        data.Minsky = run.MinskyShops ~= nil and run.MinskyShops[key] == true
    end

    ExpeditionRemote:FireClient(player, "Encounter", data)
end

local function SendEncounterAll(group)
    for _, player in ipairs(group.Players) do
        SendEncounter(player, group.Runs[player])
    end
end

local function NewShopStock(run, isMinsky)
    local stock = {}

    for _, name in ipairs(RollArtifacts(run, ExpeditionConfig.Shop.INVENTORY_SIZE, isMinsky)) do
        table.insert(stock, {Name = name, Price = ArtifactConfig.Pool[name].Price, Sold = false})
    end

    return stock
end

-- Rolls what waits on the node; kept in the run so leaving and coming back can't reroll it
-- Shops and Treasure Hunts are rolled for each player on their own run
local function OpenEncounter(group, nodeId, node)
    local run = group.Lead
    local random = Random.new()
    local encounter = {Node = nodeId, Kind = node.Type}

    if node.Type == "Rest" then
        encounter.Name = "Rest"
    elseif node.Type == "Shop" then
        encounter.Name = "Shop"

        local key = run.Act .. "." .. nodeId
        local isDevMinsky = run.DevMinsky == true
        run.DevMinsky = nil

        -- The shopkeeper is the same for the whole party (sometimes Minsky, selling only his Cursed Dolls),
        -- but each player still gets their own stock
        local isMinsky = isDevMinsky or random:NextNumber() < ExpeditionConfig.Shop.MINSKY_CHANCE
        for _, memberRun in pairs(group.Runs) do
            if memberRun.Shops[key] then
                isMinsky = memberRun.MinskyShops ~= nil and memberRun.MinskyShops[key] == true
                break
            end
        end

        for _, memberRun in pairs(group.Runs) do
            if not memberRun.Shops[key] then
                memberRun.MinskyShops = memberRun.MinskyShops or {}
                memberRun.MinskyShops[key] = isMinsky or nil
                memberRun.Shops[key] = NewShopStock(memberRun, isMinsky)
            end
        end
    else
        local memberRuns = {}
        for _, memberRun in pairs(group.Runs) do
            table.insert(memberRuns, memberRun)
        end

        local name, isExclusive = ExpeditionRules.RollMystery(run, random, memberRuns)

        -- Dev testing can pin the next encounter
        if run.DevEncounter then
            name = run.DevEncounter
            isExclusive = ExpeditionConfig.Exclusives[name] ~= nil
            run.DevEncounter = nil
        end

        run.LastMystery = name

        -- Regional Encounters happen once per run
        if isExclusive then
            table.insert(run.UsedExclusives, name)
        end

        encounter.Name = name

        if name == "Treasure" then
            for _, memberRun in pairs(group.Runs) do
                memberRun.Treasure = {
                    Node = nodeId,
                    Column = random:NextInteger(1, TreasureConfig.SIZE),
                    Row = random:NextInteger(1, TreasureConfig.SIZE),
                    Digs = {},
                }
            end
        end
    end

    run.Encounter = encounter

    -- Some encounters go straight to their fight once their rules are shown
    if FORCED_FIGHTS[encounter.Name] then
        encounter.Fight = true
    end

    ChangedGroup(group)
    SendEncounterAll(group)
end

-- Entering a non-battle node, or coming back to the one left open
local function Enter(player, nodeId)
    local group = GetGroup(player)
    if not group then return end

    local run = group.Lead
    if not group.Party and run.PendingArtifact then return end

    local node = ExpeditionRules.GetNode(run, nodeId)
    if not node or ExpeditionRules.IsBattle(node.Type) then return end

    local state = ExpeditionRules.GetNodeState(run, nodeId)

    if state == "Current" then
        local own = GetRun(player)

        -- Done here already: waiting for the rest of the party. A Shop can be walked back into while they're still
        -- choosing; anything else stays done
        if own.NodeDone == nodeId then
            local encounter = run.Encounter
            if not group.Party or not encounter or encounter.Kind ~= "Shop" then return end

            own.NodeDone = nil
            ExpeditionParty.SetNotDone(group.Party, player)
        end

        ProfileService.Sync(player)
        SendEncounter(player, own)
        return
    end

    if state ~= "Available" then return end

    if group.Party then
        ExpeditionParty.Vote(player, "Enter|" .. tostring(nodeId), "Enter", nodeId)
        return
    end

    OpenEncounter(group, nodeId, node)
end

local function GetOpenEncounter(group, nodeId)
    local run = group.Lead
    local encounter = run.Encounter
    if not encounter or encounter.Node ~= nodeId then return nil end

    return run, encounter
end

-- The node closes once every party member has made their own choice there
local function CheckNodeDone(group, nodeId)
    for _, run in pairs(group.Runs) do
        if run.NodeDone ~= nodeId then return end
    end

    for _, run in pairs(group.Runs) do
        run.NodeDone = nil
    end

    ExpeditionParty.ClearDone(group.Party)
    CompleteNode(group, nodeId, {})
end

-- A player finished their own choice on the node: solo moves on at once, a party member waits for the others
local function FinishOwn(group, player, nodeId, summary)
    if not group.Party then
        SendResults(CompleteNode(group, nodeId, {[player] = summary}))
        return
    end

    local run = group.Runs[player]
    run.NodeDone = nodeId

    summary.Silver = summary.Silver or 0
    summary.PouchGold = run.Gold
    summary.PouchExp = run.Exp
    summary.PouchSilver = run.Silver
    summary.Waiting = true

    Changed(player)
    ExpeditionRemote:FireClient(player, "Result", summary)

    ExpeditionParty.SetDone(group.Party, player)
    CheckNodeDone(group, nodeId)
end

-- Returns the player's run and the encounter open on the node, if they haven't finished there yet
local function GetOwnEncounter(group, player, nodeId)
    local _, encounter = GetOpenEncounter(group, nodeId)
    if not encounter then return nil end

    local run = group.Runs[player]
    if not run or run.NodeDone == nodeId then return nil end

    return run, encounter
end

-- The checkpoint is taken before the choice, so dying brings the player back here to choose again
local function Rest(group, player, encounter, choice)
    if not table.find(REST_CHOICES, choice) then return end

    local run = group.Runs[player]

    if run.Mode == "Normal" then
        run.Checkpoint = ExpeditionRules.CopyRun(run)
    end

    local summary = NewSummary(run, encounter.Node, "Rest")
    summary.Choice = choice
    summary.Checkpoint = run.Mode == "Normal"

    if choice == "Rest" then
        local heal = ExpeditionRules.GetRestHeal(run)
        run.Health += heal
        summary.Healed = heal

        -- The party's Fallen Knight rests once, with whoever rests first
        local companion = run.Companion
        local restKey = run.Act .. "." .. encounter.Node

        if companion and companion.RestedAt ~= restKey then
            companion.Health += math.ceil((companion.MaxHealth - companion.Health) * ExpeditionConfig.Rest.HEAL_MISSING)
            companion.RestedAt = group.Party and restKey or nil
        end
    else
        run.Upgrades.Ammo += 1
    end

    AddReward(run, "Rest", summary)
    FinishOwn(group, player, encounter.Node, summary)
end

-- Applies a Mystery choice to one player's run; returns false when the choice isn't allowed for them
-- roll is the Gambler's coin flip
local function ApplyChoice(run, encounter, choice, extra, summary, roll)
    local name = encounter.Name
    local upgrades = run.Upgrades

    if not ExpeditionRules.CanChoose(run, name, choice, extra) then return false end

    if name == "Gunsmith" and choice == "Upgrade" then
        run.Silver -= MysteryConfig.Gunsmith.COST
        upgrades.Damage += MysteryConfig.Gunsmith.DAMAGE
    elseif name == "Altar" then
        local altar = MysteryConfig.Altar

        if choice == "Blood" then
            run.Health -= altar.BLOOD_COST
            run.MaxHealth += altar.BLOOD_HEALTH
        elseif choice == "Royal" then
            run.Health -= altar.ROYAL_COST
            upgrades.Damage += altar.ROYAL_DAMAGE
        end
    elseif name == "Barracks" then
        if choice == "Armor" then
            upgrades.SummonHealth += MysteryConfig.Barracks.HEALTH
        else
            upgrades.SummonDamage += MysteryConfig.Barracks.DAMAGE
        end
    elseif name == "Doctor" then
        if choice == "Treatment" then
            run.Health += ExpeditionRules.GetHealing(run, run.MaxHealth - run.Health)
        else
            run.MaxHealth += MysteryConfig.Doctor.VITALITY
            run.Health += MysteryConfig.Doctor.VITALITY
        end
    elseif name == "HolyRook" then
        local holyRook = MysteryConfig.HolyRook

        if choice == "Power" then
            upgrades.StartCharge = math.min(upgrades.StartCharge + holyRook.POWER_CHARGE, 100)
            run.MaxHealth -= holyRook.POWER_HEALTH
            run.Health = math.min(run.Health, run.MaxHealth)
        else
            upgrades.HealAfterBattle += holyRook.VITALITY_HEAL
            upgrades.Energy -= holyRook.VITALITY_ENERGY
        end
    elseif name == "DangerousPayload" and choice == "Leave" then
        local lost = math.min(run.Gold, ExpeditionConfig.Exclusives.DangerousPayload.LEAVE_GOLD)
        run.Gold -= lost
        summary.LostGold = lost
    elseif name == "Ambush" and choice == "Endure" then
        run.Health -= MysteryConfig.Ambush.DAMAGE
    elseif name == "Gambler" and choice == "Wager" then
        local wager = MysteryConfig.Gambler.WAGER
        local isWin = roll < MysteryConfig.Gambler.WIN_CHANCE

        -- CanChoose has already checked extra is "Gold" or "Silver" and the run can cover it
        run[extra] += isWin and wager or -wager
        summary.Wager = wager
        summary.Currency = extra
        summary.Won = isWin
    end

    return true
end

-- A Mystery choice the party may vote for: allowed for the voter, and Break Through only when it kills no one
local function CanVoteChoice(group, player, nodeId, choice, extra)
    if typeof(choice) ~= "string" then return false end

    local run, encounter = GetOpenEncounter(group, nodeId)
    if not run then return false end
    if encounter.Kind ~= "Mystery" or encounter.Fight then return false end

    if encounter.Name == "Ambush" and choice == "Endure" then
        for _, memberRun in pairs(group.Runs) do
            if not ExpeditionRules.CanChoose(memberRun, encounter.Name, choice, extra) then return false end
        end

        return true
    end

    return ExpeditionRules.CanChoose(group.Runs[player], encounter.Name, choice, extra)
end

-- A party's decided vote on a Mystery that can end in a fight: the fight starts for everyone, or the choice (walk
-- away, Break Through) applies to every member
local function ChooseTogether(group, nodeId, choice, extra)
    local run, encounter = GetOpenEncounter(group, nodeId)
    if not run or encounter.Kind ~= "Mystery" or encounter.Fight then return end

    if choice == "Challenge" then
        if not ExpeditionRules.CanChoose(run, encounter.Name, choice) then return end

        encounter.Fight = true
        ChangedGroup(group)
        StartPartyFight(group, nodeId)
        return
    end

    local summaries = {}
    local isApplied = false

    for _, player in ipairs(group.Players) do
        local memberRun = group.Runs[player]
        local summary = NewSummary(memberRun, nodeId, encounter.Kind)
        summary.Encounter = encounter.Name
        summary.Choice = choice

        if ApplyChoice(memberRun, encounter, choice, extra, summary, 0) then
            isApplied = true
        end

        summaries[player] = summary
    end

    if not isApplied then return end

    for player, summary in pairs(summaries) do
        AddReward(group.Runs[player], "Encounter", summary)
    end

    SendResults(CompleteNode(group, nodeId, summaries))
end

-- One player's own choice at a Rest Site or a Mystery without a fight (and a solo player's every choice)
local function ChooseOwn(group, player, nodeId, choice, extra)
    if typeof(choice) ~= "string" then return end

    local run, encounter = GetOwnEncounter(group, player, nodeId)
    if not run then return end

    if encounter.Kind == "Rest" then
        Rest(group, player, encounter, choice)
        return
    end

    if encounter.Kind ~= "Mystery" then return end
    if encounter.Fight or encounter.Name == "Treasure" then return end

    -- Solo fights start a match on this node; the result arrives when it ends
    if choice == "Challenge" then
        if group.Party or not ExpeditionRules.CanChoose(run, encounter.Name, choice) then return end

        encounter.Fight = true
        Changed(player)
        ExpeditionRemote:FireClient(player, "EncounterFight", {Node = nodeId})
        return
    end

    local summary = NewSummary(run, nodeId, encounter.Kind)
    summary.Encounter = encounter.Name
    summary.Choice = choice

    if not ApplyChoice(run, encounter, choice, extra, summary, Random.new():NextNumber()) then return end

    AddReward(run, "Encounter", summary)
    FinishOwn(group, player, nodeId, summary)
end

local function IsTile(value)
    return typeof(value) == "number" and value % 1 == 0 and value >= 1 and value <= TreasureConfig.SIZE
end

-- Every player digs their own Treasure Hunt
local function Dig(group, player, nodeId, column, row)
    if not IsTile(column) or not IsTile(row) then return end

    local run, encounter = GetOwnEncounter(group, player, nodeId)
    if not run or encounter.Name ~= "Treasure" then return end

    local treasure = run.Treasure
    if not treasure or treasure.Node ~= nodeId then return end

    for _, dug in ipairs(treasure.Digs) do
        if dug[1] == column and dug[2] == row then return end
    end

    table.insert(treasure.Digs, {column, row})

    local isFound = ExpeditionRules.IsDigHit(column, row, treasure.Column, treasure.Row)
    local digsLeft = TreasureConfig.DIGS - #treasure.Digs

    local result = {
        Node = nodeId,
        Column = column,
        Row = row,
        Found = isFound,
        DigsLeft = digsLeft,
    }

    if not isFound and digsLeft > 0 then
        Changed(player)
        ExpeditionRemote:FireClient(player, "Dig", result)
        return
    end

    -- The hunt is over: show where it was and pay out
    result.Done = true
    result.TreasureColumn = treasure.Column
    result.TreasureRow = treasure.Row

    ExpeditionRemote:FireClient(player, "Dig", result)

    local summary = NewSummary(run, nodeId, encounter.Kind)
    summary.Encounter = "Treasure"
    summary.Found = isFound

    local silver = ExpeditionRules.GetEarned(run, "Silver", ExpeditionRules.GetTreasureSilver(isFound and #treasure.Digs or nil))
    run.Silver += silver
    summary.Silver = silver
    AddReward(run, "Encounter", summary)

    run.Treasure = nil
    FinishOwn(group, player, nodeId, summary)
end

-- Every player has their own Shop stock and buys with their own Silver
local function Buy(group, player, nodeId, index)
    if typeof(index) ~= "number" then return end

    local run, encounter = GetOwnEncounter(group, player, nodeId)
    if not run or encounter.Kind ~= "Shop" or run.PendingArtifact then return end

    local stock = run.Shops[run.Act .. "." .. nodeId]
    local item = stock and stock[index]
    if not item or item.Sold then return end
    if run.Silver < item.Price then return end
    if table.find(run.Artifacts, item.Name) then return end

    run.Silver -= item.Price
    item.Sold = true
    GiveArtifact(run, item.Name)

    Changed(player)
    SendEncounter(player, run)
end

local function LeaveShop(group, player, nodeId)
    local run, encounter = GetOwnEncounter(group, player, nodeId)
    if not run or encounter.Kind ~= "Shop" or run.PendingArtifact then return end

    FinishOwn(group, player, nodeId, NewSummary(run, nodeId, "Shop"))
end

-- Whether a party vote is still possible on the run as it is now (votes are checked again when they're counted,
-- so one that arrives just after its choice was decided is dropped)
local function CanVote(party, action, first, second, third)
    local group = GetGroup(party.Members[1])
    if not group then return false end

    local run = group.Lead

    if action == "Enter" then
        local node = ExpeditionRules.GetNode(run, first)
        return node ~= nil and not ExpeditionRules.IsBattle(node.Type) and ExpeditionRules.GetNodeState(run, first) == "Available"
    elseif action == "Fight" then
        return GetFight(run, first) ~= nil
    elseif action == "Choose" then
        local _, encounter = GetOpenEncounter(group, first)
        if not encounter or encounter.Kind ~= "Mystery" or encounter.Fight or not IsVotedEncounter(encounter.Name) then return false end

        if encounter.Name == "Ambush" and second == "Endure" then
            for _, memberRun in pairs(group.Runs) do
                if not ExpeditionRules.CanChoose(memberRun, encounter.Name, second, third) then return false end
            end

            return true
        end

        return ExpeditionRules.CanChoose(run, encounter.Name, second, third)
    end

    return false
end

-- A party's map vote or fight-or-walk-away vote is decided: do what won, if it's still possible
local function OnVoteWon(party, action, first, second, third)
    local group = GetGroup(party.Members[1])
    if not group then return end

    if action == "Enter" then
        local node = ExpeditionRules.GetNode(group.Lead, first)

        if node and not ExpeditionRules.IsBattle(node.Type) and ExpeditionRules.GetNodeState(group.Lead, first) == "Available" then
            OpenEncounter(group, first, node)
        end
    elseif action == "Fight" then
        StartPartyFight(group, first)
    elseif action == "Choose" then
        ChooseTogether(group, first, second, third)
    end
end

--STARTING AND ABANDONING--

local function Start(player, mode)
    if not table.find(ExpeditionConfig.MODES, mode) then return end
    if ExpeditionParty.GetStarted(player) then return end

    local data = GetData(player)
    if not data or data.Expedition then return end

    data.Expedition = ExpeditionRules.NewRun(mode, Random.new())
    LockLoadout(player, data.Expedition)

    Changed(player)
    ExpeditionRemote:FireClient(player, "Started")
end

-- The party's host started: everyone gets their own run on the same maps (a co-op run is never saved)
local function StartParty(party)
    local random = Random.new()
    local lead = ExpeditionRules.NewRun(party.Mode, random)
    lead.PartySize = #party.Members

    party.Runs = {}

    for i, member in ipairs(party.Members) do
        local run = i == 1 and lead or ExpeditionRules.NewRun(party.Mode, random)
        LockLoadout(member, run)
        StoreRun(member, party, run)
    end

    local group = GetGroup(party.Members[1])
    if not group then return end

    ChangedGroup(group)

    for _, member in ipairs(group.Players) do
        ExpeditionRemote:FireClient(member, "Started")
    end
end

-- A player left a party mid-run: their share is dropped, and the enemies are sized for whoever is left
local function OnPartyLeft(party, player)
    local profile = ProfileService.Get(player)
    if profile then
        profile.PartyRun = nil
    end

    if party.Runs then
        party.Runs[player] = nil
    end

    if player.Parent then
        Changed(player)
    end

    local group = #party.Members > 0 and GetGroup(party.Members[1])
    if not group then return end

    group.Lead.PartySize = #group.Players
    ChangedGroup(group)

    -- The others may only have been waiting on them
    local encounter = group.Lead.Encounter
    if encounter then
        CheckNodeDone(group, encounter.Node)
    end
end

-- Abandoning forfeits everything in the pouch; in a party it means leaving it
local function Abandon(player)
    if ExpeditionParty.GetStarted(player) then
        ExpeditionParty.Leave(player)
        ExpeditionRemote:FireClient(player, "Abandoned")
        return
    end

    local data = GetData(player)
    if not data or not data.Expedition then return end

    data.Expedition = nil

    Changed(player)
    ExpeditionRemote:FireClient(player, "Abandoned")
end

-- Node types the dev panel can open besides the Mysteries and Regional Encounters
local DEV_NODE_TYPES = {Battle = true, Elite = true, Boss = true, Rest = true, Shop = true, MinskyMarket = true}

local function IsMysteryName(name)
    return table.find(MysteryConfig.ENCOUNTERS, name) ~= nil or ExpeditionConfig.Exclusives[name] ~= nil
end

-- Dev shortcut: puts the run at the start of an Act's map, dropping whatever was open
local function JumpToAct(run, act)
    run.Act = act
    run.Path = {}
    run.Encounter = nil
    run.SavedBattle = nil
    run.FightEnemies = nil
    run.Points = ExpeditionRules.GetStartPoints(run.Mode, act)
end

-- Dev panel: opens any encounter right away on the next node, dropping whatever was left open (for the whole party)
-- A region's name moves the run to that region and opens its Boss, with every King at full health
local function DevOpen(group, value)
    local run = group.Lead
    local bossRegion = ExpeditionConfig.Regions[value]

    if bossRegion then
        run.Regions[bossRegion.Act] = value
        JumpToAct(run, bossRegion.Act)

        for _, groupRun in pairs(group.Runs) do
            groupRun.Health = groupRun.MaxHealth
        end

        value = "Boss"
    end

    local isMystery = IsMysteryName(value)
    if not isMystery and not DEV_NODE_TYPES[value] then return end

    run.Encounter = nil
    run.DevBattle = nil
    -- A saved or already-rolled fight would otherwise block the dev fight or replace its army
    run.SavedBattle = nil
    run.FightEnemies = nil

    local nodeId = nil

    for id in pairs(ExpeditionRules.GetMap(run).Nodes) do
        if ExpeditionRules.GetNodeState(run, id) == "Available" then
            nodeId = id
            break
        end
    end

    if not nodeId then return end

    if ExpeditionRules.IsBattle(value) then
        run.DevBattle = value
        ChangedGroup(group)

        if group.Party then
            StartPartyFight(group, nodeId)
        else
            ExpeditionRemote:FireClient(group.Players[1], "EncounterFight", {Node = nodeId})
        end
    elseif isMystery then
        run.DevEncounter = value
        OpenEncounter(group, nodeId, {Type = "Mystery"})
    else
        -- Minsky's Market is a Shop that always rolls as his
        run.DevMinsky = value == "MinskyMarket" or nil
        OpenEncounter(group, nodeId, {Type = value == "MinskyMarket" and "Shop" or value})
    end
end

-- Developer shortcuts for testing: pin the next encounter, open one right away on the next node, jump to an Act's
-- map, or hand out an Artifact
local function DevAction(player, action, value)
    if not DevConfig.IsDev(player) then return end

    local group = GetGroup(player)
    if not group then return end

    local run = group.Lead

    if action == "DevOpen" then
        DevOpen(group, value)
        return
    elseif action == "DevEncounter" then
        if not IsMysteryName(value) then return end

        run.DevEncounter = value
    elseif action == "DevArtifact" then
        -- Grants an Artifact to the dev's own run, or empties its slots with "Clear"
        local own = GetRun(player)

        if value == "Clear" then
            own.Artifacts = {}
        elseif ArtifactConfig.Pool[value] and not ExpeditionRules.HasArtifact(own, value) then
            GiveArtifact(own, value)
        end
    elseif action == "DevAct" then
        if not ExpeditionConfig.Acts[value] then return end

        JumpToAct(run, value)
    end

    ChangedGroup(group)
end

local init = false
function ExpeditionService.Init(startMatch)
    if init then return end
    init = true

    onMatchCreated = startMatch
    ExpeditionParty.Init(StartParty, OnVoteWon, OnPartyLeft, CanVote)

    ExpeditionRemote.OnServerEvent:Connect(function(player, action, first, second, third)
        if action == "Start" then
            Start(player, first)
        elseif action == "Abandon" then
            Abandon(player)
        elseif action == "Enter" then
            Enter(player, first)
        elseif action == "Choose" then
            local group = GetGroup(player)
            if not group then return end

            local _, encounter = GetOpenEncounter(group, first)
            if not encounter then return end

            -- A party votes on whether to fight; every other choice is the player's own
            if group.Party and encounter.Kind == "Mystery" and IsVotedEncounter(encounter.Name) then
                if not CanVoteChoice(group, player, first, second, third) then return end

                ExpeditionParty.Vote(player, "Choose|" .. tostring(second) .. "|" .. tostring(third), "Choose", first, second, third)
            else
                ChooseOwn(group, player, first, second, third)
            end
        elseif action == "Dig" or action == "Buy" or action == "LeaveShop" then
            local group = GetGroup(player)
            if not group then return end

            if action == "Dig" then
                Dig(group, player, first, second, third)
            elseif action == "Buy" then
                Buy(group, player, first, second)
            else
                LeaveShop(group, player, first)
            end
        elseif action == "Artifact" then
            ResolveArtifact(player, first, second)
        elseif action == "Loot" then
            ResolveLoot(player, first)
        elseif action == "DevEncounter" or action == "DevOpen" or action == "DevAct" or action == "DevArtifact" then
            DevAction(player, action, first)
        end
    end)
end

return ExpeditionService
