local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local DisgracedRules = require(ReplicatedStorage.Shared.Combat.DisgracedRules)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local SupplyRoomFloor = require(ReplicatedStorage.Shared.UI.SupplyRoomFloor)
local EncounterRules = require(ServerScriptService.Expedition.EncounterRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local SiegeBoss = require(script.Parent.SiegeBoss)
local SiegeShop = require(script.Parent.SiegeShop)
local SiegeWalk = require(script.Parent.SiegeWalk)

local Points = ExpeditionConfig.Enemies.Points
local ArtifactPool = ExpeditionConfig.Artifacts.Pool

-- The match rules for a Siege run (MatchClass.Rules): the base and its barriers, waves on a timer, the turn timer,
-- respawns, the shared shells and the supply room
local SiegeRules = {}
SiegeRules.__index = SiegeRules

-- Enemies march on the base row rather than the King
SiegeRules.AdvanceRow = SiegeConfig.BASE_ROW
-- The Guardian Token's shield is bigger here than in Expeditions
SiegeRules.GuardianShield = SiegeConfig.Minsky.GUARDIAN_SHIELD
-- Worn Cleats free the first move of every turn here
SiegeRules.FreeMoveEveryTurn = true

-- isBuilder makes Practice's Base Builder: the template's walls (SiegeConfig.Templates) and the rest of the standard
-- walls' barriers in Build Mode's stock, held in the opening intermission for good (no Ready, no waves, no rewards)
function SiegeRules.new(isBuilder, template)
    local self = setmetatable({}, SiegeRules)

    self.isBuilder = isBuilder == true
    -- The layout the walls were set up from (SiegeConfig.Templates); solo runs can swap it in the opening intermission
    self.Template = template or "Classic"
    -- Opening intermission layout votes by side; a template goes up once more than READY_SHARE of the Kings back it
    self.TemplateVotes = {}

    self.Random = Random.new()
    -- 0 until the opening intermission's Ready brings wave 1
    self.Wave = 0
    self.Bosses = 0
    -- The boss on the board (SiegeBoss), and the one RollWave made for the wave being sent
    self.Boss = nil
    self.IncomingBoss = nil
    -- What waves are rolled from; beaten bosses' regions add their pieces
    self.Pool = table.clone(SiegeConfig.POOL)
    -- After a boss or Elite wave no new waves come until every enemy is dead, then the intermission waits for Ready
    self.isHolding = false
    self.isIntermission = false
    -- The run's opening intermission, before wave 1: no camp, merchants or restock
    self.isOpening = false
    self.Ready = {}
    self.BaseHealth = SiegeConfig.BASE_HEALTH
    self.Shells = SiegeConfig.TEAM_SHELLS
    -- Repair materials at the plank pile, shared by the team and spent straight from it
    self.Materials = SiegeConfig.TEAM_MATERIALS
    -- Doctor Rook's healing items, shared by the team; filled for the team's size in Setup
    self.Stock = {}
    -- Build Mode's barriers (name -> count), shared by the team: Markel's and any taken down. Hurt ones taken down
    -- keep their health (name -> list) for when they go up again
    self.Barriers = {}
    self.HurtBarriers = {}
    self.NextWaveAt = 0
    self.TurnEndsAt = 0
    -- Co-op: Kings lying where they fell, by side, and their tiles, which nothing can stand on until they're revived
    self.Downed = {}
    self.Walls = {}
    -- The intermission's camp tiles ({column, row}) while the wagon tavern is on the board, and its stock (SiegeShop)
    self.Camp = nil
    self.Shop = nil
    -- By side: shells in the King's bag, Silver earned, respawns left, repair materials and his own healing items
    self.Kings = {}

    return self
end

function SiegeRules:GetKing(side)
    local king = self.Kings[side]

    if not king then
        -- Each King starts with a full bag on top of the team's shells
        king = {Bag = SiegeConfig.BAG_SIZE, Silver = 0, EarlyGold = 0, Respawns = SiegeConfig.RESPAWNS, Inventory = {},
            Upgrades = {Damage = 0, Ammo = 0, Bag = 0, Slots = 0}, BagSize = SiegeConfig.BAG_SIZE, isInRoom = false, hasSatOut = false, RoomSpot = nil, LastRoomWalk = 0,
            -- Bought slugs he carries (name -> count), the slug Reload loads (nil for the bag's shells), and the special
            -- slugs in the gun: shell number (1 is at the bottom, the last one fires first) -> slug name
            Slugs = {}, LoadSlug = nil, Chamber = {},
            -- Turns left on each Vigor Potion and Stim Shot he's on, and the part of a Silver the Horseshoe still owes
            Active = {VigorPotion = {}, StimShot = {}}, SilverOwed = 0,
            -- The walk he's on through the camp, if any
            Walk = nil}

        for _, name in ipairs(SiegeConfig.ITEM_ORDER) do
            king.Inventory[name] = 0
        end

        self.Kings[side] = king
    end

    return king
end

--WAVES--

local function GetTaken(match)
    local taken = {}

    if not match then return taken end

    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            if match:IsOccupied(column, row) then
                table.insert(taken, {column, row})
            end
        end
    end

    return taken
end

-- Free tiles on the far rows, nearest the back edge first, for the wave's Queens and boss King
local function TakeBackTile(taken)
    local isTaken = {}

    for _, tile in ipairs(taken) do
        isTaken[tile[1] * 100 + tile[2]] = true
    end

    -- Columns from the middle out (5, 6, 4, 7... on the 10x10 board)
    local columns = {}
    local middle = BoardConfig.SIZE // 2

    for offset = 0, middle - 1 do
        table.insert(columns, middle - offset)
        table.insert(columns, middle + offset + 1)
    end

    local _, firstRow = BoardConfig.Shift(1, ExpeditionConfig.Enemies.FIRST_ROW)

    for row = BoardConfig.SIZE, firstRow, -1 do
        for _, column in ipairs(columns) do
            if not isTaken[column * 100 + row] then
                table.insert(taken, {column, row})
                return column, row
            end
        end
    end

    return nil
end

-- The next boss's class: the first three follow Expedition's Acts, the rest are any of the five
function SiegeRules:RollBossClass()
    local classes = SiegeConfig.BOSS_ORDER[self.Bosses + 1] or SiegeConfig.BOSS_CLASSES

    return classes[self.Random:NextInteger(1, #classes)]
end

-- Players still in the run (co-op waves are sized for them)
function SiegeRules:CountPlayers(match)
    local count = 0

    for _, side in ipairs(match:GetTeamSides("White")) do
        if not side.isDisconnected then
            count += 1
        end
    end

    return math.max(count, 1)
end

-- The boss King and his own army, on their Boss Event tiles or the nearest free ones at the back
function SiegeRules:RollBoss(wave, players, taken)
    local boss, army = SiegeBoss.Create(self:RollBossClass(), wave, players)
    local placed = {}

    for index, enemy in ipairs(army) do
        local column, row = BoardConfig.Shift(enemy.Column, enemy.Row)

        for _, tile in ipairs(taken) do
            if tile[1] == column and tile[2] == row then
                column = nil
                break
            end
        end

        if column then
            table.insert(taken, {column, row})
        else
            column, row = TakeBackTile(taken)
        end

        if column then
            enemy.Column, enemy.Row = column, row
            enemy.isBig = index == 1
            enemy.isBossArmy = true
            table.insert(placed, enemy)
        elseif index == 1 then
            -- No room for him at all
            return {}
        end
    end

    self.IncomingBoss = boss
    self.Bosses += 1

    return placed
end

-- {Type, Column, Row, Class, MaxHealth, DamageBonus, NoGun, isBig, isBossArmy} for every piece of the wave; match is nil
-- for the first wave, sized for players. isBig marks the boss and the big waves' Queens
function SiegeRules:RollWave(wave, match, players)
    local taken = GetTaken(match)
    local extras = {}

    players = players or (match and self:CountPlayers(match)) or 1

    if SiegeConfig.IsBossWave(wave) then
        extras = self:RollBoss(wave, players, taken)
    end

    for _ = 1, SiegeConfig.GetWaveQueens(wave) do
        local column, row = TakeBackTile(taken)
        if column then
            table.insert(extras, {Type = "Queen", Column = column, Row = row, isBig = true})
        end
    end

    local enemies = EncounterRules.Generate(SiegeConfig.GetWavePoints(wave, players), "Battle", self.Random, {
        Pool = self.Pool,
        Taken = taken,
        -- Siege waves only field Regents when they're rolled, not a pair in every wave
        NoMinimums = true,
        ExtraPoints = SiegeConfig.GetExtraPoints(wave),
    })

    table.move(extras, 1, #extras, #enemies + 1, enemies)

    -- Late waves hit harder: everything gains health, and everything but the boss gains damage
    local steps = SiegeConfig.GetScaleSteps(wave)

    if steps > 0 then
        for _, enemy in ipairs(enemies) do
            local health = enemy.MaxHealth or PieceConfig.Health[enemy.Type] or 1
            enemy.MaxHealth = SiegeConfig.Grow(health, steps, SiegeConfig.SCALE_HEALTH, SiegeConfig.SCALE_HEALTH_CAP)

            if enemy.Type ~= "King" then
                enemy.DamageBonus = (enemy.DamageBonus or 0) + SiegeConfig.SCALE_DAMAGE * steps
            end
        end
    end

    return enemies
end

-- Tells the clients which pieces are really on the board, so they clear away any sprite left over from the last wave
function SiegeRules:SweepBoard(match)
    local aliveIds = {}

    for id in pairs(match.Pieces) do
        table.insert(aliveIds, id)
    end

    match:SendAll("BoardSwept", aliveIds)
end

function SiegeRules:SendWave(match)
    self.Wave += 1
    self.NextWaveAt = time() + SiegeConfig.GetWaveTime(self.Wave)

    if self.Wave % SiegeConfig.MATERIALS_RESTOCK_EVERY == 0 then
        self.Materials += SiegeConfig.MATERIALS_RESTOCK
    end

    -- Enemies play better as the run goes on. A new rating starts its own count of mistakes (2500 only gets a few)
    local aiRating = SiegeConfig.GetAIRating(self.Wave)
    if match.AIRating ~= aiRating then
        match.AIRating = aiRating
        match.AIMistakes = 0
    end

    -- A new scaling step makes the summons already on the board stronger along with the enemies
    if SiegeConfig.GetScaleSteps(self.Wave) > SiegeConfig.GetScaleSteps(self.Wave - 1) then
        for _, piece in pairs(match.Pieces) do
            if piece.Owner and piece.Team == "White" and piece.Type ~= "King" and not piece.isStructure then
                local grown = SiegeConfig.Grow(piece.MaxHealth, 1, SiegeConfig.SCALE_HEALTH, SiegeConfig.SCALE_HEALTH_CAP)
                piece.Health += grown - piece.MaxHealth
                piece.MaxHealth = grown
                piece.DamageBonus += SiegeConfig.SCALE_DAMAGE
                match:SendAll("PieceHealed", piece.Id, piece.Health, piece.MaxHealth)
            end
        end
    end
    self.Ready = {}

    for _, enemy in ipairs(self:RollWave(self.Wave, match)) do
        local stats = (enemy.MaxHealth or enemy.DamageBonus) and {MaxHealth = enemy.MaxHealth, DamageBonus = enemy.DamageBonus, NoGun = enemy.NoGun} or nil
        local piece = match:AddPiece(enemy.Type, "Black", enemy.Column, enemy.Row, nil, nil, enemy.Class, stats)
        -- Arriving in the enemies' turn, they only start acting on the next; arriving in the player's, on the coming one
        piece.isResting = match.Phase ~= "PlayerTurn"
        piece.isWavePiece = not enemy.isBossArmy

        if enemy.isBig then
            self.isHolding = true
        end
    end

    self:SweepBoard(match)

    if self.IncomingBoss then
        SiegeBoss.Begin(self, match, self.IncomingBoss)
        self.IncomingBoss = nil
    end

    local call = SiegeConfig.IsBossWave(self.Wave) and "Boss Wave %d" or SiegeConfig.IsEliteWave(self.Wave) and "Elite Wave %d" or "Wave %d"
    match:SendAll("SiegeCall", string.format(call, self.Wave))

    -- Enemies are back: turns and energy count again
    self:SetFreePlay(match, false)
end

--TURNS--

-- A turn the player sits on for TURN_TIME ends by itself, supply room included; with the board clear it doesn't
function SiegeRules:StartTurnTimer(match)
    local turn = match.Turn
    local endsAt = time() + SiegeConfig.TURN_TIME
    self.TurnEndsAt = endsAt

    task.delay(SiegeConfig.TURN_TIME, function()
        if not match.isActive or match.Turn ~= turn or match.Phase ~= "PlayerTurn" then return end
        -- Restarted since (a wave came in mid-turn), or paused while the board is clear
        if self.TurnEndsAt ~= endsAt or match.isFreePlay then return end

        match:UseBoard()

        for _, side in ipairs(match:GetTeamSides("White")) do
            match:EndTurn(side)
        end
    end)
end

-- Barriers stand where they're built; nobody commands them. health is for one taken down hurt and put back up
function SiegeRules:AddBarrier(match, name, column, row, health)
    local barrier = match:AddPiece(name, "White", column, row, health)
    barrier.isEscorted = true
    barrier.isStructure = true

    return barrier
end

-- Summons come in as strong as the wave's scaling has made the enemies
function SiegeRules:ScaleSummon(piece)
    local steps = SiegeConfig.GetScaleSteps(self.Wave)
    if steps <= 0 or piece.Type == "King" or piece.isStructure then return end

    local grown = SiegeConfig.Grow(piece.MaxHealth, steps, SiegeConfig.SCALE_HEALTH, SiegeConfig.SCALE_HEALTH_CAP)
    piece.Health += grown - piece.MaxHealth
    piece.MaxHealth = grown
    piece.DamageBonus += SiegeConfig.SCALE_DAMAGE * steps
end

function SiegeRules:Setup(match)
    local sides = match:GetTeamSides("White")

    for _, side in ipairs(sides) do
        self:GetKing(side)
    end

    -- Build Mode holds enough for any template; the run's own template goes up from it (Classic, or the Base
    -- Builder's pick)
    self.Barriers = SiegeConfig.GetTemplateStock()
    self:PlaceTemplate(match, self.Template)

    for name, count in pairs(SiegeConfig.START_STOCK_PER_PLAYER) do
        self.Stock[name] = count * #sides
    end

    self.NextWaveAt = time() + SiegeConfig.WAVE_TIME
    self:StartTurnTimer(match)

    -- Waves come the moment their timer runs out, whoever's turn it is
    task.spawn(function()
        while match.isActive do
            task.wait(0.25)

            if match.isActive and not (self.isHolding or self.isIntermission) and time() >= self.NextWaveAt then
                match:UseBoard()
                self:SendWave(match)
                match:SendTurnState()
            end
        end
    end)
end

-- A new wave arrives once WAVE_TIME has passed; clearing the board early only buys breathing room. After a boss or
-- Elite wave nothing new comes until every enemy is dead, and then the intermission starts
function SiegeRules:OnPlayerTurn(match)
    self:StartTurnTimer(match)

    -- Ending a turn on a clear board gains nothing: energy stays frozen
    if match.isFreePlay then
        for _, side in ipairs(match:GetTeamSides("White")) do
            side.Energy = side.FrozenEnergy or side.Energy
        end
    else
        self:TickItems(match)
    end

    self:CheckClear(match)

    -- Kings in the supply room sit the turn out: their turns end straight away
    for _, side in ipairs(match:GetTeamSides("White")) do
        if self:GetKing(side).isInRoom then
            task.defer(function()
                self:SitOutTurn(match, side)
            end)
        end
    end
end

--FREE PLAY--

-- With no enemies on the board, Kings act freely until the next wave: nothing costs energy or is once a turn, the
-- turn timer stops, and each King's energy is held where it was
-- isQuiet skips the "Board clear" call (the run's opening intermission)
function SiegeRules:SetFreePlay(match, isOn, isQuiet)
    if match.isFreePlay == isOn then return end

    match.isFreePlay = isOn

    for _, side in ipairs(match:GetTeamSides("White")) do
        if isOn then
            side.FrozenEnergy = side.Energy
            side.UsedActions = {}
            side.HasMoved = false
            side.MovesMade = 0
            side.ShotsFired = 0
        else
            side.FrozenEnergy = nil
        end
    end

    if isOn and not isQuiet then
        match:SendAll("SiegeCall", "Board clear - move freely")
    elseif match.Phase == "PlayerTurn" then
        -- A wave arriving mid-turn gives the turn a fresh clock
        self:StartTurnTimer(match)
    end
end

function SiegeRules:CheckClear(match)
    if match:CountTeam("Black") == 0 then
        self:SetFreePlay(match, true)
    end
end

--INTERMISSION--

-- The Altar of Carnage needs a free 3x3, so it goes to the nearest one, or comes down if there's none
function SiegeRules:MoveAltar(match, altar)
    local column, row = DisgracedRules.GetNearestAltarTile(altar.Column, altar.Row, function(tileColumn, tileRow)
        if not self:CanSummonAt(match, tileColumn, tileRow) or match:IsWall(tileColumn, tileRow) then return false end

        return match:GetPieceAt(tileColumn, tileRow) == altar or not match:IsOccupied(tileColumn, tileRow)
    end)

    if not column then
        match.Pieces[altar.Id] = nil
        match:SendAll("PieceDamaged", altar.Id, 0)
        return
    end

    altar.Column, altar.Row = column, row
    match:SendAll("PieceMoved", altar.Id, column, row)
end

-- The wagon tavern and the merchants take their tiles; anyone standing (or lying) there is moved out of the way
function SiegeRules:PlaceCamp(match)
    self.Camp = SiegeConfig.GetCampTiles()

    for _, tile in ipairs(self.Camp) do
        self.Walls[tile[1] * 100 + tile[2]] = true
    end

    for _, tile in ipairs(self.Camp) do
        for _, side in ipairs(match:GetTeamSides("White")) do
            local king = side.King

            if king.Column == tile[1] and king.Row == tile[2] and (king:IsAlive() or self.Downed[side]) then
                king:SetTile(match:GetNearestFreeTile(tile[1], tile[2]))
                match:SendKingMoved(side, "KingMoved")

                if self.Downed[side] then
                    self.Walls[king.Column * 100 + king.Row] = true
                end
            end
        end

        local piece = match:GetPieceAt(tile[1], tile[2])

        if piece and PieceRules.IsWide(piece.Type) then
            self:MoveAltar(match, piece)
        elseif piece then
            piece.Column, piece.Row = match:GetNearestFreeTile(tile[1], tile[2])
            match:SendAll("PieceMoved", piece.Id, piece.Column, piece.Row)
        end
    end

    match:SendTerrain()
end

function SiegeRules:ClearCamp(match)
    if not self.Camp then return end

    for _, tile in ipairs(self.Camp) do
        self.Walls[tile[1] * 100 + tile[2]] = nil
    end

    self.Camp = nil
    match:SendTerrain()
end

-- The run opens in an intermission so the Kings can set up before wave 1; energy is already in, so it freezes there
function SiegeRules:OnBegin(match)
    self:SetFreePlay(match, true, true)
    self:StartIntermission(match, true)
end

-- The break after a boss or Elite wave: Minsky and Markel's camp sets up, Markel restocks the team for free, and it
-- waits for everyone's Ready. The run's opening one (isOpening) is only for setting up: no camp and no restock
function SiegeRules:StartIntermission(match, isOpening)
    self.isHolding = false
    self.isIntermission = true
    self.isOpening = isOpening == true
    self.Ready = {}

    local sides = match:GetTeamSides("White")
    local count = self:CountPlayers(match)

    if not isOpening then
        self.Shop = SiegeShop.new(self.Random, sides)
        self.Shells += SiegeConfig.Markel.SHELLS + SiegeConfig.Markel.SHELLS_PER_EXTRA_PLAYER * (count - 1)
        self.Stock.Bandage += SiegeConfig.Markel.BANDAGES_PER_PLAYER * count
    end

    for _, side in ipairs(sides) do
        if match:HasArtifact("GuardianToken", side) then
            side.ArtifactLog.GuardianReady = true
        end
    end

    -- The intermission gets every downed King back up; after an early clear they still need a teammate
    for downed in pairs(self.Downed) do
        self:RaiseKing(match, downed)
    end

    -- The opening intermission's own message stays on screen on the client instead (isOpening in the state)
    if not isOpening then
        match:SendAll("SiegeCall", "Intermission")
        self:SweepBoard(match)
    end
    match:SendTurnState()

    if isOpening then return end

    -- Once the killing blow has played out, so nobody is moved halfway through it
    task.defer(function()
        if not match.isActive or not self.isIntermission then return end

        match:UseBoard()
        self:PlaceCamp(match)
    end)
end

-- Dev only (checked by the caller): clears the board and starts the intermission straight away, for testing
function SiegeRules:DevIntermission(match)
    if self.isIntermission then return end

    for _, piece in pairs(match.Pieces) do
        if piece.Team == "Black" then
            match.Pieces[piece.Id] = nil
            match:SendAll("PieceDamaged", piece.Id, 0)
        end
    end

    SiegeBoss.End(self, match)
    self.isHolding = true
    self:CheckCleared(match)
    match:SendTurnState()
end

-- Ready ends the intermission, and on a clear board it brings the next wave in early
function SiegeRules:CanReady(match)
    if self.isBuilder then return false end

    return self.isIntermission or (match.isFreePlay and not self.isHolding)
end

-- Once more than half the Kings still in the run are Ready (every one, solo), the next wave comes in; after an
-- intermission the standing Kings are put back on their starting tiles first
function SiegeRules:SetReady(match, side)
    if not self:CanReady(match) then return end

    self.Ready[side] = true
    self:CheckReady(match)
end

function SiegeRules:CheckReady(match)
    if not self:CanReady(match) then return end

    local ready, total = 0, 0

    for _, other in ipairs(match:GetTeamSides("White")) do
        if not other.isDisconnected then
            total += 1
            if self.Ready[other] then
                ready += 1
            end
        end
    end

    if total == 0 or ready <= total * SiegeConfig.READY_SHARE then
        match:SendTurnState()
        return
    end

    if not self.isIntermission then
        self:StartEarly(match)
        return
    end

    self.isIntermission = false
    self.isOpening = false
    self.Shop = nil
    self:ClearCamp(match)

    local sides = match:GetTeamSides("White")
    local tiles = match.isCoop and SiegeConfig.GetKingTiles(#sides) or {{SiegeConfig.GetKingTile()}}

    -- Off the board first, so no King's old tile keeps another from his start
    for _, other in ipairs(sides) do
        if not other.isOut and other.King:IsAlive() then
            other.King:SetTile(0, 0)
        end
    end

    for i, other in ipairs(sides) do
        if not other.isOut and other.King:IsAlive() then
            local tile = tiles[i] or tiles[1]
            local column, row = match:GetNearestFreeTile(tile[1], tile[2])
            other.King:SetTile(column, row)
            match:SendKingMoved(other, "KingMoved")
        end
    end

    self:SendWave(match)
    match:SendTurnState()
end

-- Skipping the rest of the wait pays every King still in the run; the Gold is added to the run's rewards
function SiegeRules:StartEarly(match)
    local gold, silver = SiegeConfig.GetEarlyBonus(self.Wave, self.NextWaveAt - time())

    for _, side in ipairs(match:GetTeamSides("White")) do
        if not side.isDisconnected then
            local king = self:GetKing(side)
            king.EarlyGold += gold
            king.Silver += silver
        end
    end

    match:SendAll("SiegeCall", string.format("Early start: +%d Gold, +%d Silver", gold, silver))
    self:SendWave(match)
    match:SendTurnState()
end

-- During the intermission a click on a tile walks the King there, with no turns or energy
function SiegeRules:CampWalk(match, side, column, row)
    if not self:CanWalk(side) or match:IsOccupied(column, row) then return end

    SiegeWalk.Start(self, match, side, function(checkColumn, checkRow)
        return checkColumn == column and checkRow == row
    end)
end

-- Walks the King up to Minsky or Markel and opens their shop
function SiegeRules:Visit(match, side, merchant)
    if not self:CanWalk(side) or not SiegeConfig.MERCHANT_TILES[merchant] then return end

    local column, row = SiegeConfig.GetMerchantTile(merchant)

    SiegeWalk.Start(self, match, side, function(checkColumn, checkRow)
        return BoardRules.GetDistance(column, row, checkColumn, checkRow) == 1
    end, function()
        side:Send("ShopOpened", merchant)
    end)
end

-- A step of his own stops the walk he was on
function SiegeRules:OnKingMoved(_, side)
    self:GetKing(side).Walk = nil
end

function SiegeRules:CanWalk(side)
    return self.isIntermission and (self.Camp ~= nil or self.isOpening) and not side.isOut and side.King:IsAlive() and not self:GetKing(side).isInRoom
end

-- Buying needs the King standing beside the merchant
function SiegeRules:Buy(match, side, merchant, name)
    if not self:CanWalk(side) or not self.Shop or not SiegeConfig.MERCHANT_TILES[merchant] then return end

    local column, row = SiegeConfig.GetMerchantTile(merchant)
    if BoardRules.GetDistance(side.King.Column, side.King.Row, column, row) > 1 then return end

    local isBought = nil

    if merchant == "Markel" then
        isBought = self.Shop:BuyFromMarkel(self, match, side, name)
    else
        isBought = self.Shop:BuyFromMinsky(self, match, side, name)
    end

    if isBought then
        match:SendTurnState()
    end
end

-- Sells one of the King's artifacts back to Minsky, standing beside him
function SiegeRules:Sell(match, side, name)
    if not self:CanWalk(side) or not self.Shop then return end

    local column, row = SiegeConfig.GetMerchantTile("Minsky")
    if BoardRules.GetDistance(side.King.Column, side.King.Row, column, row) > 1 then return end

    if self.Shop:SellToMinsky(self, match, side, name) then
        match:SendTurnState()
    end
end

-- Bought barriers go up on any free tile of the players' half, only while the board is clear (the intermission
-- included). The doors stay clear
function SiegeRules:PlaceBarrier(match, side, name, column, row)
    if not (self.isIntermission or match.isFreePlay) or side.isOut then return end

    if not SiegeConfig.IsBarrier(name) or (self.Barriers[name] or 0) <= 0 then return end
    if not BoardRules.IsOnBoard(column, row) or match:IsOccupied(column, row) or SiegeConfig.IsDoor(column, row) then return end
    if not SiegeConfig.IsBuildRow(row) then return end

    self.Barriers[name] -= 1
    local hurt = self.HurtBarriers[name]
    local health = hurt and table.remove(hurt) or nil
    local barrier = self:AddBarrier(match, name, column, row, health)
    match:SendAll("PieceSummoned")
    match:SendAll("BarrierDropped", barrier.Id)
    match:SendTurnState()
end

-- Puts up a template's walls from Build Mode's stock; what it doesn't use stays in the stock. Kings standing where a
-- wall goes are moved to the nearest free tile once the rest are up, so they don't land on another wall's tile
function SiegeRules:PlaceTemplate(match, template)
    local blocked = {}

    for _, layer in ipairs(SiegeConfig.GetTemplateLayout(template)) do
        for _, column in ipairs(layer.Columns) do
            if (self.Barriers[layer.Type] or 0) <= 0 then continue end

            if not match:IsOccupied(column, layer.Row) then
                self.Barriers[layer.Type] -= 1
                self:AddBarrier(match, layer.Type, column, layer.Row)
            else
                table.insert(blocked, {layer.Type, column, layer.Row})
            end
        end
    end

    for _, tile in ipairs(blocked) do
        local name, column, row = tile[1], tile[2], tile[3]

        for _, side in ipairs(match:GetTeamSides("White")) do
            local king = side.King

            if king.Column == column and king.Row == row and not self.Downed[side] then
                king:SetTile(match:GetNearestFreeTile(column, row))
                match:SendKingMoved(side, "KingMoved")
            end
        end

        if (self.Barriers[name] or 0) > 0 and not match:IsOccupied(column, row) then
            self.Barriers[name] -= 1
            self:AddBarrier(match, name, column, row)
        end
    end
end

-- A King's layout vote in the opening intermission. Solo it goes up at once; in co-op once more than READY_SHARE of the
-- Kings still in the run (like Ready) have voted for the same one
function SiegeRules:VoteTemplate(match, side, template)
    if not self.isOpening or side.isOut then return end
    if typeof(template) ~= "string" or not table.find(SiegeConfig.TEMPLATE_ORDER, template) then return end

    self.TemplateVotes[side] = template
    self:CheckTemplateVotes(match)
end

function SiegeRules:CheckTemplateVotes(match)
    if not self.isOpening then return end

    local votes, total = {}, 0

    for _, other in ipairs(match:GetTeamSides("White")) do
        if not other.isDisconnected then
            total += 1

            local vote = self.TemplateVotes[other]
            if vote then
                votes[vote] = (votes[vote] or 0) + 1
            end
        end
    end

    for template, count in pairs(votes) do
        if count > total * SiegeConfig.READY_SHARE then
            self.TemplateVotes = {}
            self:ApplyTemplate(match, template)
            return
        end
    end

    match:SendTurnState()
end

-- Every barrier on the board goes back into the stock and the template's go up (Custom leaves the board bare).
-- Co-op's bigger boards get the template fitted to them
function SiegeRules:ApplyTemplate(match, template)
    for id, piece in pairs(match.Pieces) do
        if piece.Team == "White" and SiegeConfig.IsBarrier(piece.Type) then
            self.Barriers[piece.Type] = (self.Barriers[piece.Type] or 0) + 1
            match.Pieces[id] = nil
            match:SendAll("PieceDamaged", id, 0)
        end
    end

    self.Template = template
    self:PlaceTemplate(match, template)
    match:SendAll("PieceSummoned")
    match:SendTurnState()
end

-- A barrier on the board, any wall included, that can be moved or taken down right now
function SiegeRules:GetMovableBarrier(match, side, pieceId)
    if not (self.isIntermission or match.isFreePlay) or side.isOut then return nil end

    local piece = match.Pieces[pieceId]
    if not piece or piece.Team ~= "White" or not SiegeConfig.IsBarrier(piece.Type) then return nil end

    return piece
end

-- Takes a barrier back down into Build Mode's shared stock, keeping its damage for when it goes up again
function SiegeRules:RemoveBarrier(match, side, pieceId)
    local piece = self:GetMovableBarrier(match, side, pieceId)
    if not piece then return end

    self.Barriers[piece.Type] = (self.Barriers[piece.Type] or 0) + 1

    if piece.Health < piece.MaxHealth then
        self.HurtBarriers[piece.Type] = self.HurtBarriers[piece.Type] or {}
        table.insert(self.HurtBarriers[piece.Type], piece.Health)
    end

    match.Pieces[piece.Id] = nil
    match:SendAll("PieceDamaged", piece.Id, 0)
    match:SendTurnState()
end

-- Moves a barrier to any free tile the King could put one on
function SiegeRules:MoveBarrier(match, side, pieceId, column, row)
    local piece = self:GetMovableBarrier(match, side, pieceId)
    if not piece then return end
    if not BoardRules.IsOnBoard(column, row) or match:IsOccupied(column, row) or SiegeConfig.IsDoor(column, row) then return end
    if not SiegeConfig.IsBuildRow(row) then return end

    piece.Column, piece.Row = column, row
    match:SendAll("PieceMoved", piece.Id, column, row)
    match:SendAll("BarrierDropped", piece.Id)
    match:SendTurnState()
end

--CO-OP KINGS--

-- A co-op King who falls lies on his tile: out of the fight, safe from the enemies (who ignore him) and in everyone's
-- way, until a teammate revives him. Called by the match in place of knocking him out
function SiegeRules:DownKing(match, side)
    local king = side.King

    side.isOut = true
    side.isDowned = true
    side.DownedTurn = match.Turn
    king.Health = 0
    match.Pieces[king.Id] = nil
    self.Downed[side] = true
    self.Walls[king.Column * 100 + king.Row] = true

    match:SendAll("KingDowned", king.Id)
end

-- A King next to a downed teammate gets him back up for REVIVE_COST energy, on his own turn
function SiegeRules:Revive(match, side, kingId)
    if not match:IsSideTurn(side) then return end

    local target = nil

    for downed in pairs(self.Downed) do
        if downed.King.Id == kingId then
            target = downed
        end
    end

    if not target or target == side then return end

    local king, reviver = target.King, side.King
    if BoardRules.GetDistance(reviver.Column, reviver.Row, king.Column, king.Row) > SiegeConfig.REVIVE_RANGE then return end
    if not match:CanAct(side, SiegeConfig.REVIVE_COST, "Revive") then return end

    match:SpendEnergy(side, SiegeConfig.REVIVE_COST, "Revive")
    self:RaiseKing(match, target)
    match:SendTurnState()
end

-- A King getting back up isn't held by anything from before he fell, so he can use his turn
function SiegeRules:ShakeOffStun(match, king)
    self:CutLasso(king)
    king.StunTurns = 0
    king.CrippleTurns = 0
    king.VulnerableTurns = 0
    king.HighNoonTurns = 0
    match:ClearEndedStuns()
end

-- The Gunslinger boss can't haul a King out of the supply room or back from where he fell
function SiegeRules:CutLasso(king)
    local tether = self.Boss and self.Boss.Tether

    if tether and tether.Unit == king then
        self.Boss:RemoveTether()
    end
end

-- Gets a downed King back up with REVIVE_HEALTH of his health, ready to take his turn
function SiegeRules:RaiseKing(match, target)
    local downedKing = target.King

    self.Downed[target] = nil
    self.Walls[downedKing.Column * 100 + downedKing.Row] = nil
    target.isOut = false
    target.isDowned = false
    downedKing.Health = math.ceil(downedKing.MaxHealth * SiegeConfig.REVIVE_HEALTH)
    match.Pieces[downedKing.Id] = downedKing
    self:ShakeOffStun(match, downedKing)

    -- He was down when the team's turn started, so his starts now. One who fell earlier in this same turn only carries
    -- on with what's left of it, or dying would hand out a second turn
    if match.Phase == "PlayerTurn" and target.DownedTurn ~= match.Turn then
        match:StartSideTurn(target)

        -- Nobody gains energy while the board is clear
        if match.isFreePlay then
            target.Energy = target.FrozenEnergy or target.Energy
        end
    end

    match:SendAll("KingRevived", downedKing.Id, downedKing.Health)
    target:Send("KingHealed", downedKing.Health)
    match:SendAll("SiegeCall", string.format("%s is back up!", target.Player and target.Player.DisplayName or "A King"))
end

-- A co-op player left the run: his King is cleared away (downed or not), he leaves the supply room, and the Ready
-- vote and wave sizes go by who's left
function SiegeRules:OnSideLeft(match, side)
    if self.Downed[side] then
        local king = side.King
        self.Downed[side] = nil
        self.Walls[king.Column * 100 + king.Row] = nil
    end

    match:SendAll("KingLeft", side.King.Id)

    self:LeaveSupply(match, side)
    self.Ready[side] = nil
    self.TemplateVotes[side] = nil
    self:CheckReady(match)
    self:CheckTemplateVotes(match)
end

--BASE--

-- A King down in the supply room is off the board: nothing up there can target, move or hurt him
function SiegeRules:IsSheltered(side)
    return self:GetKing(side).isInRoom
end

-- Enemies never stand on the doors
function SiegeRules:IsDoor(column, row)
    return SiegeConfig.IsDoor(column, row)
end

-- An enemy strikes a door like a piece: it lunges, the base takes its damage (or damage, for a boss), and it goes back
-- to its tile
function SiegeRules:AttackBase(match, piece, column, row, damage)
    if not self:IsDoor(column, row) then return end

    self.BaseHealth = math.max(self.BaseHealth - (damage or piece:GetDamage()), 0)

    match:SendAll("BaseAttacked", piece.Id, column, row, self.BaseHealth)
end

function SiegeRules:CheckResult()
    if self.BaseHealth <= 0 then return "BaseFallen" end

    return nil
end

-- A fallen King gets back up beside the base while he has respawns left
function SiegeRules:Respawn(match, side)
    local king = self:GetKing(side)
    if king.Respawns <= 0 then return false end

    king.Respawns -= 1

    -- Off the board while the free tile is found, so his own body doesn't block his start tile
    side.King:SetTile(0, 0)
    local column, row = match:GetNearestFreeTile(SiegeConfig.GetKingTile())
    side.King.Health = math.ceil(side.King.MaxHealth * SiegeConfig.RESPAWN_HEALTH)
    side.King:SetTile(column, row)
    self:ShakeOffStun(match, side.King)

    match:SendKingMoved(side, "KingMoved")
    side:Send("KingHealed", side.King.Health)
    match:SendOthers(side, "PieceHealed", side.King.Id, side.King.Health)
    side:Send("SiegeCall", king.Respawns == 1 and "Respawned! 1 respawn left" or string.format("Respawned! %d respawns left", king.Respawns))
    match:SendTurnState()

    return true
end

function SiegeRules:IsZoneMove(fromRow, toRow)
    return SiegeConfig.IsInBaseZone(fromRow) or SiegeConfig.IsInBaseZone(toRow)
end

-- The base zone: an enemy move or attack that starts or lands in it only reaches 1 tile
function SiegeRules:AllowsEnemyMove(fromColumn, fromRow, toColumn, toRow)
    if not self:IsZoneMove(fromRow, toRow) then return true end

    return BoardRules.GetDistance(fromColumn, fromRow, toColumn, toRow) <= 1
end

-- The boss acts before the wave plans
function SiegeRules:OnEnemyTurn(match)
    if self.Boss then
        SiegeBoss.TakeTurn(self, match)
    end
end

--KILLS--

-- The Hunter's Souvenir counts every kill by the King or his summons except pieces a Necromancer raised
function SiegeRules:CountSouvenirKill(match, piece, side)
    if piece.isRaised or not match:HasArtifact("HuntersSouvenir", side) then return end

    local log = side.ArtifactLog
    local oldStacks = SiegeConfig.GetSouvenirStacks(log.SouvenirKills)
    log.SouvenirKills += 1

    if SiegeConfig.GetSouvenirStacks(log.SouvenirKills) > oldStacks then
        SiegeShop.ApplyScales(match, side)
        match:ShowArtifact("HuntersSouvenir", side)
    end
end

function SiegeRules:OnPieceKilled(match, piece, attacker)
    -- A Detonate Barrier only goes off when the enemies break it, never when the players do
    if piece.Type == "DetonateBarrier" then
        if match.Phase == "EnemyTurn" then
            self:Detonate(match, piece)
        end

        return
    end

    if piece.Team ~= "Black" then return end

    -- Kills by the barriers' spikes and blasts pay no Silver
    if attacker then
        local king = self:GetKing(attacker)
        local silver = piece.Type == "King" and SiegeConfig.BOSS_SILVER
            or ((Points[piece.Type] or 1) + SiegeConfig.GetExtraPoints(self.Wave)) * SiegeConfig.SILVER_PER_POINT

        -- Most kills pay too little for 25% to be a whole Silver, so the rest is kept until it is
        if match:HasArtifact("SilverHorseshoe", attacker) then
            king.SilverOwed += silver * ArtifactPool.SilverHorseshoe.SILVER
            silver += math.floor(king.SilverOwed)
            king.SilverOwed %= 1
        end

        king.Silver += silver
        self:CountSouvenirKill(match, piece, attacker)
    end

    if self.Boss and self.Boss.King == piece then
        SiegeBoss.End(self, match)
        self:AddBossRegion(piece.ClassName)
    end

    self:CheckCleared(match)
end

-- A boss Reaper's souls dissolve with him, except the ones a player's Reaper can still take
function SiegeRules:ClearBossSouls(match)
    if not self.Souls then return end

    local dissolved = {}

    for soulId in pairs(self.Souls) do
        local isClaimed = false

        for _, side in ipairs(match:GetTeamSides("White")) do
            local souls = side.ClassName == "Reaper" and not side.isOut and side.Ability and side.Ability.Souls
            if souls and souls[soulId] then
                isClaimed = true
                break
            end
        end

        if not isClaimed then
            table.insert(dissolved, soulId)
        end
    end

    self.Souls = nil
    if #dissolved == 0 then return end

    match:TakeSouls(dissolved)
    match:SendAll("SoulsRemoved", dissolved)
end

-- A beaten boss brings all of his region's pieces into the waves for the rest of the run
function SiegeRules:AddBossRegion(className)
    for _, region in pairs(ExpeditionConfig.Regions) do
        if region.BossClass == className then
            for _, pieceType in ipairs(region.EnemyPool) do
                if not table.find(self.Pool, pieceType) then
                    table.insert(self.Pool, pieceType)
                end
            end
        end
    end
end

-- The last enemy going down frees the board; after a boss or Elite wave it also starts the intermission
function SiegeRules:CheckCleared(match)
    if match:CountTeam("Black") > 0 then return end

    if self.isHolding then
        self:StartIntermission(match)
    end

    self:SetFreePlay(match, true)
end

--BARRIERS--

-- A flat part plus a share of the enemy's max health, from a barrier or a slug (extra is added to it); bosses (the only
-- enemy Kings) shrug most of it off
local function GetSiegeDamage(target, flat, share, extra)
    local damage = SiegeConfig.GetPercentDamage(target, flat, share) + (extra or 0)
    if target.Type ~= "King" then return damage end

    return math.round(damage * (1 - SiegeConfig.BOSS_RESISTANCE))
end

-- Detonate Barrier: every enemy in the blast takes its damage; nobody gets Silver for these kills
function SiegeRules:Detonate(match, barrier)
    local config = SiegeConfig.Barriers.DetonateBarrier
    match:SendAll("DynamiteExploded", {{Column = barrier.Column, Row = barrier.Row}}, config.BLAST)

    for column = barrier.Column - config.BLAST, barrier.Column + config.BLAST do
        for row = barrier.Row - config.BLAST, barrier.Row + config.BLAST do
            local target = match:GetPieceAt(column, row)

            if target and target.Team == "Black" then
                match:DamagePiece(target, GetSiegeDamage(target, config.BLAST_DAMAGE, config.BLAST_SHARE))
                match:SendAll("PieceDamaged", target.Id, target.Health)
            end
        end
    end
end

-- Spiked Barrier: the enemy that hit it takes the spikes' damage; nobody gets Silver for these kills
-- Returns true when the attacker dies on them
function SiegeRules:OnBarrierAttacked(match, barrier, attacker)
    local thorns = SiegeConfig.Barriers[barrier.Type] and SiegeConfig.Barriers[barrier.Type].THORNS
    if not thorns or not match.Pieces[attacker.Id] then return false end

    match:DamagePiece(attacker, SiegeConfig.GetPercentDamage(attacker, 0, thorns))
    match:SendAll("PieceDamaged", attacker.Id, attacker.Health)

    return not attacker:IsAlive()
end

-- The Ballista stops the players' own shots
function SiegeRules:BlocksShot(match, column, row)
    local piece = match:GetPieceAt(column, row)
    local barrier = piece and piece.Team == "White" and SiegeConfig.Barriers[piece.Type]

    return barrier ~= nil and barrier.BlocksShots == true
end

-- Every tile the Ballista's bolt crosses, straight up the board
function SiegeRules:GetBallistaLine(ballista)
    local config = SiegeConfig.Barriers.BallistaBarrier
    local tiles = {}

    for step = 1, config.RANGE do
        local row = ballista.Row + step
        if not BoardRules.IsOnBoard(ballista.Column, row) then break end

        table.insert(tiles, {ballista.Column, row})
    end

    return tiles
end

-- A King next to the Ballista fires it: its own action, not his Shoot. The bolt passes through the players' barriers
-- and summons and hits every enemy on the way. Its damage pays Silver but builds no ultimate charge
function SiegeRules:FireBallista(match, side, pieceId)
    local config = SiegeConfig.Barriers.BallistaBarrier
    local ballista = match.Pieces[pieceId]

    if not ballista or ballista.Type ~= "BallistaBarrier" or ballista.Team ~= "White" then return end
    if BoardRules.GetDistance(side.King.Column, side.King.Row, ballista.Column, ballista.Row) > 1 then return end
    if (ballista.ReadyTurn or 0) > match.Turn then return end
    if not match:CanAct(side, config.COST, "Ballista") then return end

    match:SpendEnergy(side, config.COST, "Ballista")
    ballista.ReadyTurn = match.Turn + config.COOLDOWN

    local tiles = self:GetBallistaLine(ballista)
    match:SendAll("BallistaFired", ballista.Id, tiles)

    for _, tile in ipairs(tiles) do
        local target = match:GetPieceAt(tile[1], tile[2])

        if target and target.Team == "Black" then
            match:DamagePiece(target, GetSiegeDamage(target, config.DAMAGE, config.SHARE), side, false)
            match:SendAll("PieceDamaged", target.Id, target.Health)
        end
    end

    match:FinishEvent()
end

--KING--

-- Walking through Light Barriers: a line of up to SiegeConfig.PASS_GATES of them, landing right behind
function SiegeRules:CanPassThrough(match, king, column, row)
    if not BoardRules.IsOnBoard(column, row) or match:IsOccupied(column, row) then return false end

    local middle = SiegeConfig.GetPassThrough(king.Column, king.Row, column, row, function(checkColumn, checkRow)
        local piece = match:GetPieceAt(checkColumn, checkRow)
        return piece and piece.Type
    end)

    return middle ~= nil
end

-- A King standing on a door goes down into the supply room with its button, on his own turn
function SiegeRules:EnterSupply(match, side)
    if not match:IsSideTurn(side) then return end
    if not SiegeConfig.IsRoomTile(side.King.Column, side.King.Row) then return end

    -- He walks in through the door; teammates already down there are listed so he sees them
    local king = self:GetKing(side)
    local x, y = table.unpack(SupplyRoomFloor.ARRIVE)
    king.isInRoom, king.RoomSpot, king.Walk = true, {x, y}, nil
    self:CutLasso(side.King)
    -- See-through on his teammates' boards until he's back up
    match:SendHidden(side, true)

    local others = {}
    for _, other in ipairs(match:GetTeamSides("White")) do
        local state = self:GetKing(other)
        if other ~= side and state.isInRoom and other.Player then
            table.insert(others, {other.Player.UserId, other.ClassName, state.RoomSpot[1], state.RoomSpot[2]})
        end
    end

    side:Send("SupplyRoom", true, others)
    self:SendRoomKing(match, side, "Enter", side.ClassName, x, y)
    self:SitOutTurn(match, side)
end

-- In co-op a King in the supply room ends his turn every turn until he leaves, so teammates on the board don't wait on
-- him; it can't be taken back while he's inside. Solo, or with every King down there, turns run on the timer as before
function SiegeRules:SitOutTurn(match, side)
    if not match.isCoop or not match.isActive or match.Phase ~= "PlayerTurn" or self.isIntermission then return end
    if not self:GetKing(side).isInRoom or not match:IsSideTurn(side) then return end

    local isAnyoneOutside = false
    for _, other in ipairs(match:GetTeamSides("White")) do
        if other ~= side and not other.isOut and not self.Downed[other] and not self:GetKing(other).isInRoom then
            isAnyoneOutside = true
        end
    end
    if not isAnyoneOutside then return end

    match:EndTurn(side)
    side.canResume = false
    self:GetKing(side).hasSatOut = true
end

-- A King inside can use the room's stations whether or not his turn has been ended for him
function SiegeRules:CanUseRoom(match, side)
    if side.isOut then return false end
    if self:GetKing(side).isInRoom then return true end

    return match:IsSideTurn(side)
end

-- Tells side's teammates what his King is doing in the supply room: "Enter" (class, x, y), "Walk" (x, y) or "Leave"
function SiegeRules:SendRoomKing(match, side, event, ...)
    if not side.Player then return end

    for _, other in ipairs(match:GetTeamSides("White")) do
        if other ~= side then
            other:Send("RoomKing", event, side.Player.UserId, ...)
        end
    end
end

-- Where the King is walking to in the supply room; only for showing teammates, so it's kept on the floor and throttled
function SiegeRules:RoomWalk(match, side, x, y)
    local king = self:GetKing(side)
    if not king.isInRoom or os.clock() - king.LastRoomWalk < SiegeConfig.ROOM_WALK_COOLDOWN then return end

    local floor = SupplyRoomFloor
    x = math.clamp(x, floor.LEFT, floor.LEFT + floor.COLUMNS * floor.GRID)
    y = math.clamp(y, 0, floor.ROWS * floor.GRID)
    king.LastRoomWalk = os.clock()
    king.RoomSpot = {x, y}
    self:SendRoomKing(match, side, "Walk", x, y)
end

function SiegeRules:LeaveSupply(match, side)
    local king = self:GetKing(side)
    if not king.isInRoom then return end

    king.isInRoom = false
    match:SendHidden(side, match:IsKingHidden(side.King))
    self:SendRoomKing(match, side, "Leave")

    local hasSatOut = king.hasSatOut
    king.hasSatOut = false

    if hasSatOut and side.hasEndedTurn and not side.isOut and match.isActive and match.Phase == "PlayerTurn"
        and match.ActiveTeam == side.Team then
        side.hasEndedTurn = false
        match:SendTurnState()
    end
end

-- The gun loads the picked slugs first, then shells from the King's bag; returns how many it gets. With the Resource
-- Doll an empty bag loads his health instead, down to 1
function SiegeRules:TakeShells(side, missing)
    local state = self:GetKing(side)
    local king = side.King
    local slug = state.LoadSlug
    local loaded = 0

    if slug then
        loaded = math.min(missing, state.Slugs[slug] or 0)
        state.Slugs[slug] -= loaded

        for i = 1, loaded do
            state.Chamber[king.Ammo + i] = slug
        end

        if state.Slugs[slug] <= 0 then
            state.LoadSlug = nil
        end
    end

    if loaded < missing and state.Bag <= 0 and side.Match:HasArtifact("ResourceDoll", side) then
        local health = math.clamp(math.floor(king.Health) - 1, 0, missing - loaded)

        if health > 0 then
            king.Health -= health
            side.Match:ShowDamage(king)
        end

        return loaded + health
    end

    local shells = math.min(missing - loaded, state.Bag)
    state.Bag -= shells

    return loaded + shells
end

--SLUGS--

-- Picks the slug Reload loads; picking it again goes back to the bag's shells
function SiegeRules:LoadSlug(match, side, name)
    if not SiegeConfig.Slugs[name] then return end

    local state = self:GetKing(side)
    if (state.Slugs[name] or 0) <= 0 then return end

    state.LoadSlug = state.LoadSlug ~= name and name or nil
    match:SendTurnState()
end

-- The special slugs the next shot of this many shells fires, as {name = count}, or nil; the last shell in goes first
function SiegeRules:GetNextSlugs(side, shells)
    local state = self:GetKing(side)
    local slugs = nil

    for i = side.King.Ammo, math.max(side.King.Ammo - shells + 1, 1), -1 do
        local name = state.Chamber[i]

        if name then
            slugs = slugs or {}
            slugs[name] = (slugs[name] or 0) + 1
        end
    end

    return slugs
end

function SiegeRules:SpendSlugs(side, shells)
    local slugs = self:GetNextSlugs(side, shells)
    local chamber = self:GetKing(side).Chamber

    for i = side.King.Ammo, math.max(side.King.Ammo - shells + 1, 1), -1 do
        chamber[i] = nil
    end

    return slugs
end

-- What the Heavy Slugs add to a hit of damage
function SiegeRules:GetSlugDamage(slugs, damage, shells)
    return SiegeConfig.GetHeavyDamage(damage, slugs.Heavy, shells)
end

function SiegeRules:OnSlugHit(piece, slugs)
    if slugs.Venomous then
        local venom = SiegeConfig.Slugs.Venomous
        piece:ApplyBurn(GetSiegeDamage(piece, 0, venom.POISON), venom.TURNS)
    end
end

-- Explosive Slugs: every piece the shot hit blows up, hurting itself again and the enemies around it (by a share of
-- their max health, plus what the shot did to the piece that blew). hits carry the shot's Damage on each piece.
-- They're the King's kills, so they pay Silver
function SiegeRules:OnSlugsFired(match, side, slugs, hits)
    if not slugs.Explosive or #hits == 0 then return end

    local config = SiegeConfig.Slugs.Explosive
    local centers = {}

    for _, hit in ipairs(hits) do
        table.insert(centers, {Column = hit.Column, Row = hit.Row})
    end

    match:SendAll("DynamiteExploded", centers, config.BLAST)

    for i, center in ipairs(centers) do
        local shotDamage = hits[i].Damage or 0

        for column = center.Column - config.BLAST, center.Column + config.BLAST do
            for row = center.Row - config.BLAST, center.Row + config.BLAST do
                local target = match:GetPieceAt(column, row)

                if target and target.Team == "Black" then
                    local isCenter = column == center.Column and row == center.Row
                    local blast = isCenter and GetSiegeDamage(target, config.HIT_DAMAGE, config.HIT_SHARE)
                        or GetSiegeDamage(target, config.BLAST_DAMAGE, config.BLAST_SHARE, shotDamage)
                    match:DamagePiece(target, blast, side, true)
                    match:SendAll("PieceDamaged", target.Id, target.Health)
                end
            end
        end
    end
end

--ARTIFACTS--

function SiegeRules:CanSummon(side, pieceType)
    return table.find(SiegeShop.GetSummonable(side.Match, side), pieceType) ~= nil
end

-- Summons keep off the doors, so a King can always get in
function SiegeRules:CanSummonAt(_, column, row)
    return not SiegeConfig.IsDoor(column, row)
end

function SiegeRules:OnTotemShattered(_, side)
    side.ArtifactLog.TotemUsed = false
    SiegeShop.RemoveArtifact(side, "GuardianTotem")
end

-- The materials a repair by this King takes and how much it restores, with his Hard Hat
function SiegeRules:GetRepair(side)
    local hat = ArtifactPool.HardHat
    local hasHat = side.Match:HasArtifact("HardHat", side)

    return {
        Materials = hasHat and hat.MATERIALS or SiegeConfig.REPAIR_MATERIALS,
        Share = hasHat and hat.SHARE or SiegeConfig.REPAIR_SHARE,
    }
end

--ACTIONS--

-- Build Mode's Repair, only during the intermission: any barrier on the board, paid from the team's plank pile. Like
-- placing barriers it takes no turn or energy
function SiegeRules:Repair(match, side, pieceId)
    if not self.isIntermission or side.isOut then return end

    local repair = self:GetRepair(side)
    if self.Materials < repair.Materials then return end

    local piece = match.Pieces[pieceId]
    if not piece or piece.Team ~= "White" or not SiegeConfig.IsBarrier(piece.Type) then return end
    if piece.Health >= piece.MaxHealth then return end

    piece.Health = math.min(piece.Health + math.ceil(piece.MaxHealth * repair.Share), piece.MaxHealth)
    self.Materials -= repair.Materials
    match:SendAll("PieceRepaired", piece.Id, piece.Health)
    match:SendTurnState()
end

-- The Gunsmith in the supply room: kind is "Damage" (+1 shotgun damage), "Ammo" (room for one more shot, which the
-- next reload fills) or "Bag" (more room in his bag). Each doubles only its own price
function SiegeRules:UpgradeShotgun(match, side, kind)
    if kind ~= "Damage" and kind ~= "Ammo" and kind ~= "Bag" then return end
    if not self:CanUseRoom(match, side) then return end
    if not SiegeConfig.IsRoomTile(side.King.Column, side.King.Row) then return end

    local state = self:GetKing(side)
    local price = SiegeConfig.GetUpgradePrice(state.Upgrades[kind], kind)
    if not price or state.Silver < price then return end

    state.Silver -= price
    state.Upgrades[kind] += 1

    if kind == "Bag" then
        state.BagSize = SiegeConfig.GetBagSize(state.Upgrades.Bag)
    elseif kind == "Damage" then
        side.King.DamageBonus += SiegeConfig.Gunsmith.DAMAGE
    else
        -- The Double Barrel fires two shells at once, so it gets two
        side.King.AmmoBonus += SiegeConfig.Gunsmith.AMMO * ShotgunRules.GetAmmoCost(side.King.Shotgun)
    end

    match:SendTurnState()
end

-- kind is "Ammo" (the Ammo Cabinet) or an item name (Doctor Rook hands one over); only from the supply room
function SiegeRules:Supply(match, side, kind)
    if not self:CanUseRoom(match, side) then return end
    if not SiegeConfig.IsRoomTile(side.King.Column, side.King.Row) then return end

    local state = self:GetKing(side)

    if kind == "Ammo" then
        -- The gun is loaded straight from the cabinet too, before the bag fills
        local king = side.King
        local missing = math.max(king:GetMaxAmmo() - king.Ammo, 0)
        local loaded = (side.Heat or 0) > 0 and 0 or math.min(missing, self.Shells)
        local shells = math.min(state.BagSize - state.Bag, self.Shells - loaded)
        if shells + loaded <= 0 then return end

        king.Ammo += loaded
        state.Bag += shells
        self.Shells -= shells + loaded

        if loaded > 0 then
            side:Send("Reloaded")
            match:SendOthers(side, "KingReloaded", king.Id, loaded)
        end
    else
        local item = SiegeConfig.Items[kind]
        if not item or (self.Stock[kind] or 0) <= 0 or state.Inventory[kind] >= item.MAX_CARRIED then return end

        self.Stock[kind] -= 1
        state.Inventory[kind] += 1
    end

    match:SendTurnState()
end

-- Uses a healing item from the King's inventory, on the battlefield or in the supply room
function SiegeRules:UseItem(match, side, name)
    local item = SiegeConfig.Items[name]
    if not item then return end

    local state = self:GetKing(side)
    if state.Inventory[name] <= 0 then return end
    if not match:CanAct(side, item.Cost, name) then return end

    local king = side.King

    if item.TURNS then
        -- Works over the next turns instead of now
        table.insert(state.Active[name], item.TURNS)
    else
        local cap = item.CAP and math.floor(king.MaxHealth * item.CAP) or king.MaxHealth
        if king.Health >= cap then return end

        local heal = item.HEAL and math.ceil(king.MaxHealth * item.HEAL) or king.MaxHealth
        king.Health = math.min(king.Health + heal, cap)
        side:Send("KingHealed", king.Health)
        match:SendOthers(side, "PieceHealed", king.Id, king.Health)
    end

    state.Inventory[name] -= 1

    -- Items can be used more than once a turn while they last
    match:SpendEnergy(side, item.Cost, name)
    side.UsedActions[name] = nil

    match:FinishEvent()
end

-- Vigor Potions and Stim Shots at the start of the Kings' turn; every one he's on counts
function SiegeRules:TickItems(match)
    for _, side in ipairs(match:GetStandingSides()) do
        local king = side.King
        local active = self:GetKing(side).Active
        local vigor, stim = SiegeConfig.Items.VigorPotion, SiegeConfig.Items.StimShot

        if #active.VigorPotion > 0 and king.Health < king.MaxHealth then
            king.Health = math.min(king.Health + math.ceil(king.MaxHealth * vigor.REGEN) * #active.VigorPotion, king.MaxHealth)
            side:Send("KingHealed", king.Health)
            match:SendOthers(side, "PieceHealed", king.Id, king.Health)
        end

        side:AddEnergy(stim.ENERGY * #active.StimShot)

        for _, turns in pairs(active) do
            for i = #turns, 1, -1 do
                turns[i] -= 1
                if turns[i] <= 0 then
                    table.remove(turns, i)
                end
            end
        end
    end
end

-- A hit on a King on Vigor Potions, to a tenth of a point
function SiegeRules:ReduceDamage(side, amount)
    local potions = #self:GetKing(side).Active.VigorPotion
    if potions == 0 then return amount end

    return math.round(amount * math.max(1 - SiegeConfig.Items.VigorPotion.GUARD * potions, 0) * 10) / 10
end

--STATE--

function SiegeRules:GetSellPrices(side)
    local prices = {}

    for _, name in ipairs(side.ArtifactList or {}) do
        if SiegeConfig.Minsky.Artifacts[name] or SiegeConfig.Minsky.Dolls[name] then
            prices[name] = SiegeConfig.GetSellPrice(name)
        end
    end

    return prices
end

-- The Hunter's Souvenir's progress for the Relics tab, nil without one
function SiegeRules:GetSouvenir(match, side)
    if not match:HasArtifact("HuntersSouvenir", side) then return nil end

    local stacks, kills, needed = SiegeConfig.GetSouvenirStacks(side.ArtifactLog.SouvenirKills)

    return {Stacks = stacks, Kills = kills, Needed = needed}
end

function SiegeRules:GetBallistaTurns(match)
    local turns = {}

    for _, piece in pairs(match.Pieces) do
        if piece.Type == "BallistaBarrier" then
            turns[tostring(piece.Id)] = piece.ReadyTurn or 0
        end
    end

    return turns
end

-- Who voted for each template, as UserIds, for the voters' avatars on the layout cards
function SiegeRules:GetTemplateVoters()
    local voters = {}

    for side, template in pairs(self.TemplateVotes) do
        if side.Player then
            voters[template] = voters[template] or {}
            table.insert(voters[template], side.Player.UserId)
        end
    end

    for _, list in pairs(voters) do
        table.sort(list)
    end

    return voters
end

-- Who has pressed Ready (or Start Early, the same vote), as UserIds, for their avatars over the button
function SiegeRules:GetReadyVoters()
    local voters = {}

    for side in pairs(self.Ready) do
        if side.Player then
            table.insert(voters, side.Player.UserId)
        end
    end

    table.sort(voters)
    return voters
end

-- The fewest votes that are more than READY_SHARE of the Kings still in the run
function SiegeRules:GetVotesNeeded(match)
    local total = 0

    for _, other in ipairs(match:GetTeamSides("White")) do
        if not other.isDisconnected then
            total += 1
        end
    end

    return math.floor(total * SiegeConfig.READY_SHARE) + 1
end

function SiegeRules:GetState(match, side)
    local king = self:GetKing(side)
    local nextSlugs = self:GetNextSlugs(side, ShotgunRules.GetAmmoCost(side.King.Shotgun))

    return {
        Wave = self.Wave,
        BaseHealth = self.BaseHealth,
        BaseMaxHealth = SiegeConfig.BASE_HEALTH,
        -- No countdown while a boss or Elite wave holds the waves back, or during the intermission
        WaveIn = not (self.isHolding or self.isIntermission) and math.max(math.ceil(self.NextWaveAt - time()), 0) or nil,
        isHolding = self.isHolding,
        isIntermission = self.isIntermission,
        -- Minsky and Markel's camp is up in every intermission but the run's opening one
        hasCamp = self.isIntermission and not self.isOpening,
        isOpening = self.isOpening,
        isBuilder = self.isBuilder,
        Template = self.Template,
        -- Layout votes: who backs each template (UserIds), this King's own vote, and how many a template needs
        TemplateVoters = self:GetTemplateVoters(),
        TemplateVote = self.TemplateVotes[side],
        TemplateVotesNeeded = self:GetVotesNeeded(match),
        canPlace = self.isIntermission or match.isFreePlay,
        isReady = self.Ready[side] == true,
        ReadyVoters = self:GetReadyVoters(),
        TurnLeft = match.Phase == "PlayerTurn" and not match.isFreePlay and math.max(math.ceil(self.TurnEndsAt - time()), 0) or nil,
        Bag = king.Bag,
        BagSize = king.BagSize,
        ArtifactSlots = SiegeConfig.GetArtifactSlots(king.Upgrades.Slots),
        SlotPrice = SiegeConfig.GetSlotPrice(king.Upgrades.Slots),
        -- What Minsky pays for each artifact the King holds that he sells
        SellPrices = self:GetSellPrices(side),
        Souvenir = self:GetSouvenir(match, side),
        TeamMaterials = self.Materials,
        -- Turn each Ballista is ready again, by piece id
        Ballistas = self:GetBallistaTurns(match),
        Shells = self.Shells,
        Inventory = king.Inventory,
        Stock = self.Stock,
        Silver = king.Silver,
        UpgradePrices = {
            Damage = SiegeConfig.GetUpgradePrice(king.Upgrades.Damage, "Damage"),
            Ammo = SiegeConfig.GetUpgradePrice(king.Upgrades.Ammo, "Ammo"),
            Bag = SiegeConfig.GetUpgradePrice(king.Upgrades.Bag, "Bag"),
        },
        -- What each Gunsmith upgrade has added so far
        GunDamage = side.King.DamageBonus * side.King.Shotgun.Blasts,
        DamageUpgrade = SiegeConfig.Gunsmith.DAMAGE * side.King.Shotgun.Blasts,
        MaxAmmo = side.King:GetMaxAmmo(),
        AmmoUpgrade = SiegeConfig.Gunsmith.AMMO * ShotgunRules.GetAmmoCost(side.King.Shotgun),
        -- Build Mode's stock, the team's
        Barriers = self.Barriers,
        Slugs = king.Slugs,
        LoadSlug = king.LoadSlug,
        -- The special slugs in the next shot
        NextSlugs = nextSlugs,
        Active = king.Active,
        Repair = self:GetRepair(side),
        Markel = self.Shop and self.Shop:GetMarkelStock(side) or nil,
        Minsky = self.Shop and self.Shop:GetMinskyStock(side) or nil,
        -- Summon and Command stay hidden until the Infantry Badge or Royal Infantry Pendant
        Summonable = SiegeShop.GetSummonable(match, side),
        Respawns = king.Respawns,
        OnDoor = SiegeConfig.IsRoomTile(side.King.Column, side.King.Row),
    }
end

-- The base zone with the doors down to the supply room, the intermission's camp, and the boss's marked attacks
function SiegeRules:GetTerrain()
    local tiles = {}

    -- The base zone, where enemies only move 1 tile, and the doors in it
    for row = 1, SiegeConfig.BASE_ZONE_TOP do
        for column = 1, BoardConfig.SIZE do
            table.insert(tiles, {column, row, SiegeConfig.IsDoor(column, row) and "BaseDoor" or "BaseZone"})
        end
    end

    for _, tile in ipairs(self.Camp or {}) do
        table.insert(tiles, {tile[1], tile[2], "Camp"})
    end

    local marks = self.Boss and self.Boss.GetTerrain and self.Boss:GetTerrain() or {}

    return {Tiles = tiles, BossMarks = marks.BossMarks, BossWarning = marks.BossWarning}
end

return SiegeRules
