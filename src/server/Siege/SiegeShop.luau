local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local ProfileService = require(ServerScriptService.Player.ProfileService)

local ArtifactConfig = ExpeditionConfig.Artifacts
local ArtifactPool = ArtifactConfig.Pool
local Markel = SiegeConfig.Markel
local Minsky = SiegeConfig.Minsky

local VIAL = "RoyalBloodVial"

-- One intermission's stock: Markel's hardware for the whole team, and Minsky's artifacts for each player
local SiegeShop = {}

SiegeShop.__index = SiegeShop

local function GetSortedNames(prices)
    local names = {}

    for name in pairs(prices) do
        table.insert(names, name)
    end

    table.sort(names)

    return names
end

function SiegeShop.new(random, sides)
    local self = setmetatable({}, SiegeShop)

    self.Random = random
    -- Name -> how many Markel still has for the team; nil when he didn't bring any
    self.Left = {}
    -- The slug he brought, if any, and who has bought the things sold once to each player: side -> {name = true}
    self.Slug = nil
    self.HasVial = random:NextNumber() < Markel.Vial.Chance
    self.Bought = {}
    -- Side -> list of {Name, Price, Sold}
    self.Minsky = {}

    for name, info in pairs(Markel.Barriers) do
        if random:NextNumber() < info.Chance then
            self.Left[name] = info.Limit
        end
    end

    for name, info in pairs(Markel.Medical) do
        if random:NextNumber() < info.Chance then
            self.Left[name] = random:NextInteger(Markel.MEDICAL_MIN, Markel.MEDICAL_MAX)
        end
    end

    if random:NextNumber() < Markel.Slugs.Chance then
        self.Slug = SiegeConfig.SLUG_ORDER[random:NextInteger(1, #SiegeConfig.SLUG_ORDER)]
    end

    for _, side in ipairs(sides) do
        self.Bought[side] = {}
        self.Minsky[side] = self:RollMinsky()
    end

    return self
end

-- Artifacts the King already owns can come up too, but can't be bought again
function SiegeShop:RollMinsky()
    local names = GetSortedNames(Minsky.Artifacts)
    local stock = {}

    self.Random:Shuffle(names)

    for i = 1, Minsky.STOCK do
        table.insert(stock, {Name = names[i], Price = Minsky.Artifacts[names[i]], Sold = false})
    end

    if self.Random:NextNumber() < Minsky.DOLL_CHANCE then
        local dolls = GetSortedNames(Minsky.Dolls)
        local doll = dolls[self.Random:NextInteger(1, #dolls)]
        table.insert(stock, {Name = doll, Price = Minsky.Dolls[doll], Sold = false})
    end

    return stock
end

--MARKEL--

-- What Markel shows this player, in order: {Name, Price, Left}
function SiegeShop:GetMarkelStock(side)
    local stock = {}

    for _, name in ipairs(Markel.BARRIER_ORDER) do
        if self.Left[name] then
            table.insert(stock, {Name = name, Price = Markel.Barriers[name].Price, Left = self.Left[name]})
        end
    end

    for _, name in ipairs(SiegeConfig.ITEM_ORDER) do
        if self.Left[name] then
            table.insert(stock, {Name = name, Price = Markel.Medical[name].Price, Left = self.Left[name]})
        end
    end

    if self.HasVial then
        table.insert(stock, {Name = VIAL, Price = Markel.Vial.Price, Left = self.Bought[side][VIAL] and 0 or 1})
    end

    if self.Slug then
        table.insert(stock, {Name = self.Slug, Price = Markel.Slugs.Price, Left = self.Bought[side][self.Slug] and 0 or 1})
    end

    table.insert(stock, {Name = "Shells", Price = Markel.Shells.Price, Left = 1, Stack = Markel.Shells.COUNT})
    table.insert(stock, {Name = "Materials", Price = Markel.Materials.Price, Left = 1, Stack = Markel.Materials.COUNT})

    return stock
end

-- Barriers go to Build Mode's shared stock, slugs to the buyer's Inventory, medical items to Doctor Rook and
-- materials to the plank pile; the Vial works straight away
function SiegeShop:BuyFromMarkel(rules, match, side, name)
    local state = rules:GetKing(side)
    local item = nil

    for _, offer in ipairs(self:GetMarkelStock(side)) do
        if offer.Name == name then
            item = offer
        end
    end

    if not item or item.Left <= 0 or state.Silver < item.Price then return false end

    state.Silver -= item.Price

    if self.Left[name] then
        self.Left[name] -= 1
    elseif not item.Stack then
        self.Bought[side][name] = true
    end

    if name == "Materials" then
        rules.Materials += item.Stack
    elseif name == "Shells" then
        rules.Shells += item.Stack
    elseif SiegeConfig.IsBarrier(name) then
        rules.Barriers[name] = (rules.Barriers[name] or 0) + 1
    elseif SiegeConfig.Items[name] then
        rules.Stock[name] = (rules.Stock[name] or 0) + 1
    elseif SiegeConfig.Slugs[name] then
        state.Slugs[name] = (state.Slugs[name] or 0) + Markel.Slugs.COUNT
    elseif name == VIAL then
        local health = ArtifactPool[VIAL].HEALTH
        side.King.MaxHealth += health
        side.King.Health += health
        side:Send("KingHealed", side.King.Health)
        match:SendOthers(side, "PieceHealed", side.King.Id, side.King.Health, side.King.MaxHealth)
    end

    return true
end

--MINSKY--

-- What Minsky shows this player: {Name, Price, Sold, Owned}
function SiegeShop:GetMinskyStock(side)
    local stock = {}

    for _, item in ipairs(self.Minsky[side] or {}) do
        table.insert(stock, {Name = item.Name, Price = item.Price, Sold = item.Sold, Owned = side.Artifacts[item.Name] == true})
    end

    return stock
end

-- name "ArtifactSlot" is his bag upgrade: room for one more artifact
function SiegeShop:BuyFromMinsky(rules, match, side, name)
    local state = rules:GetKing(side)
    local owned = side.ArtifactList or {}

    if name == "ArtifactSlot" then
        local price = SiegeConfig.GetSlotPrice(state.Upgrades.Slots)
        if not price or state.Silver < price then return false end

        state.Silver -= price
        state.Upgrades.Slots += 1

        return true
    end

    for _, item in ipairs(self.Minsky[side] or {}) do
        if item.Name == name then
            if item.Sold or side.Artifacts[name] or #owned >= SiegeConfig.GetArtifactSlots(state.Upgrades.Slots) or state.Silver < item.Price then return false end

            state.Silver -= item.Price
            item.Sold = true
            SiegeShop.GiveArtifact(match, side, name)

            return true
        end
    end

    return false
end

-- Puts the artifact on the King mid-run. Most are checked where they matter (MatchClass:HasArtifact); the rest change
-- him here
function SiegeShop.GiveArtifact(match, side, name)
    local king = side.King

    side.Artifacts[name] = true
    side.ArtifactList = side.ArtifactList or {}
    table.insert(side.ArtifactList, name)

    if side.Player and ProfileService.RecordItems(side.Player, {name}) then
        ProfileService.Sync(side.Player)
    end

    if name == "HandcraftedScope" or name == "SluggishDoll" then
        local scope = match:HasArtifact("HandcraftedScope", side) and ArtifactPool.HandcraftedScope
        local range = (scope and scope.RANGE or 0) + (match:HasArtifact("SluggishDoll", side) and ArtifactPool.SluggishDoll.RANGE or 0)
        king:SetTuning({Range = range, Width = scope and scope.WIDTH or 0})
    elseif Minsky.Scales[name] then
        SiegeShop.ApplyScales(match, side)
    elseif name == "GuardianToken" then
        side.ArtifactLog.GuardianReady = true
    end
end

-- The Double Edged, Liege and Puppeteer Dolls scale damage by a share; they multiply together. Summons on the
-- board are covered too, since a summon's attack is scaled by its King's SummonScale when it hits
function SiegeShop.ApplyScales(match, side)
    local scales = {Shot = 1, Summon = 1, Taken = 1}

    for name, doll in pairs(Minsky.Scales) do
        if match:HasArtifact(name, side) then
            for kind, scale in pairs(doll) do
                scales[kind] *= scale
            end
        end
    end

    side.ShotScale = scales.Shot ~= 1 and scales.Shot or nil
    side.SummonScale = scales.Summon ~= 1 and scales.Summon or nil
    side.TakenScale = scales.Taken ~= 1 and scales.Taken or nil
end

-- Minsky buys an artifact back for part of his price, freeing its slot
function SiegeShop:SellToMinsky(rules, match, side, name)
    if not side.Artifacts[name] then return false end
    if not Minsky.Artifacts[name] and not Minsky.Dolls[name] then return false end

    SiegeShop.TakeArtifact(match, side, name)
    rules:GetKing(side).Silver += SiegeConfig.GetSellPrice(name)

    return true
end

-- Takes the artifact off the King, undoing what GiveArtifact changed on him
function SiegeShop.TakeArtifact(match, side, name)
    local king = side.King

    SiegeShop.RemoveArtifact(side, name)

    if name == "HandcraftedScope" or name == "SluggishDoll" then
        local scope = match:HasArtifact("HandcraftedScope", side) and ArtifactPool.HandcraftedScope
        local range = (scope and scope.RANGE or 0) + (match:HasArtifact("SluggishDoll", side) and ArtifactPool.SluggishDoll.RANGE or 0)
        king:SetTuning({Range = range, Width = scope and scope.WIDTH or 0})
    elseif Minsky.Scales[name] then
        SiegeShop.ApplyScales(match, side)
    elseif name == "GuardianToken" then
        side.ArtifactLog.GuardianReady = false
    end
end

-- A spent Guardian Totem frees its slot, and Minsky can sell him another
function SiegeShop.RemoveArtifact(side, name)
    side.Artifacts[name] = nil

    local index = side.ArtifactList and table.find(side.ArtifactList, name)
    if index then
        table.remove(side.ArtifactList, index)
    end
end

-- The piece types the King's Infantry Badge and Royal Infantry Pendant let him summon, in the cards' order
function SiegeShop.GetSummonable(match, side)
    local allowed = {}

    for _, pieceType in ipairs(PieceConfig.SUMMONABLE) do
        for _, name in ipairs({"InfantryBadge", "RoyalInfantryPendant"}) do
            if match:HasArtifact(name, side) and table.find(ArtifactPool[name].SUMMONS, pieceType) then
                table.insert(allowed, pieceType)
            end
        end
    end

    return allowed
end

return SiegeShop
