local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local AIBoard = require(ServerScriptService.AI.AIBoard)
local BossState = require(script.Parent.BossState)
local MonarchBoss = require(script.Parent.MonarchBoss)
local ReaperBoss = require(script.Parent.ReaperBoss)

local Config = BossConfig.Hunter
local AI = Config.AI

local DIRECTIONS = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, 1}, {1, -1}, {-1, 1}, {-1, -1}}
local SIDES = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
-- Numbered apart from the players' traps and the Scouts'
local TRAP_ID_START = 300000
local SAVED_FIELDS = {"Traps", "NextTrapId", "Attack", "ProwlTile", "FangsReadyTurn", "TrapReadyTurn", "StrikeReadyTurn"}

-- The Hunter King stalks the players through bushes that hide whoever stands in them, his own side and
-- theirs alike. Every enemy turn his marked claws land, he uses one ability at most (Bare Fangs, Hunting Strike or Trap
-- Layout), takes a step and marks his next slash. Runs as the match's Rules
local HunterBoss = {}
HunterBoss.__index = HunterBoss

-- Shared with the other bosses; his claws cover BossConfig.Swing's tiles, like the Reaper's scythe
HunterBoss.Scale = MonarchBoss.Scale
HunterBoss.ScaleDamage = MonarchBoss.ScaleDamage
HunterBoss.SendScale = MonarchBoss.SendScale
HunterBoss.StepTo = MonarchBoss.StepTo
HunterBoss.IsKingAlive = MonarchBoss.IsKingAlive
HunterBoss.Announce = MonarchBoss.Announce
HunterBoss.StrikeTile = MonarchBoss.StrikeTile
HunterBoss.GetSlashTiles = ReaperBoss.GetSlashTiles
HunterBoss.IsWindingUp = ReaperBoss.IsWindingUp
-- He picks his own steps, unlike the bosses the enemy AI moves
HunterBoss.MovesItself = true

local function GetKey(column, row)
    return column * 100 + row
end

function HunterBoss.GetEnemies(scale, playerCount)
    local enemies = {
        {
            Type = "King",
            Column = Config.TILE[1],
            Row = Config.TILE[2],
            Class = Config.Class,
            MaxHealth = BossConfig.GetBossHealth(Config.HEALTH, playerCount),
            DamageBonus = 0,
            NoGun = true,
        },
    }

    for _, entry in ipairs(Config.StartingArmy) do
        local enemy = BossConfig.GetPieceStats(entry[1], scale)
        enemy.Type, enemy.Column, enemy.Row = entry[1], entry[2], entry[3]
        table.insert(enemies, enemy)
    end

    return enemies
end

function HunterBoss.new(scale)
    local self = setmetatable({}, HunterBoss)

    self.Match = nil
    self.King = nil
    self.PlayerScale = scale
    -- His damage's growth on top of the party's (Expedition's Acts)
    self.ActScale = 1

    -- Off in Siege, where he hunts in the open
    self.hasBushes = true
    -- Tile key -> which bush drawing stands there
    self.Bushes = {}
    -- Units that attacked from a bush: seen until their own next turn
    self.Revealed = {}
    -- Where he sees each white unit, and where the rest of his army, who don't share his nose, last saw it
    self.HunterKnown = {}
    self.ArmyKnown = {}
    -- The bush he's wandering to while everyone is hidden
    self.ProwlTile = nil

    -- Oldest first: {Id, Column, Row}
    self.Traps = {}
    self.NextTrapId = TRAP_ID_START

    -- The slash he's winding up: {Tiles, Aim = {Column, Row}}
    self.Attack = nil

    self.FangsReadyTurn = 1
    self.TrapReadyTurn = 1
    self.StrikeReadyTurn = 1

    return self
end

function HunterBoss:Setup(match)
    self.Match = match

    -- He plays by these rules, not the class abilities of an enemy King with a shotgun
    match.Boss = nil

    for _, piece in pairs(match.Pieces) do
        if piece.Team == "Black" and piece.Type == "King" then
            self.King = piece
        end
    end

    self:SendScale()

    if self.hasBushes then
        self:GrowBushes()
    end
end

function HunterBoss:SaveState()
    local bushes, revealed, known = {}, {}, {}

    for key, look in pairs(self.Bushes) do
        table.insert(bushes, {key, look})
    end

    for unit in pairs(self.Revealed) do
        table.insert(revealed, BossState.GetUnitId(unit))
    end

    for unit, tile in pairs(self.ArmyKnown) do
        table.insert(known, {Id = BossState.GetUnitId(unit), Column = tile.Column, Row = tile.Row})
    end

    return BossState.Copy(self, {Bushes = bushes, Revealed = revealed, ArmyKnown = known}, SAVED_FIELDS)
end

function HunterBoss:RestoreState(saved, newIds)
    BossState.Copy(saved, self, SAVED_FIELDS)
    self.Bushes, self.Revealed, self.ArmyKnown = {}, {}, {}

    for _, bush in ipairs(saved.Bushes) do
        self.Bushes[bush[1]] = bush[2]
    end

    for _, id in ipairs(saved.Revealed) do
        local unit = BossState.FindUnit(self.Match, id, newIds)

        if unit then
            self.Revealed[unit] = true
        end
    end

    for _, tile in ipairs(saved.ArmyKnown) do
        local unit = BossState.FindUnit(self.Match, tile.Id, newIds)

        if unit then
            self.ArmyKnown[unit] = {Column = tile.Column, Row = tile.Row}
        end
    end
end

function HunterBoss:SendEffect(kind, fields)
    fields.Kind = kind
    fields.Id = self.King.Id
    self.Match:SendAll("HunterFx", fields)
end

--HUNTING GROUNDS--

-- A new layout every fight: in each half of the board, connected clusters and bushes standing alone, never touching
-- each other and never on a tile someone starts on
function HunterBoss:GrowBushes()
    local match = self.Match
    local bushConfig = Config.Bushes
    local half = BoardConfig.SIZE // 2

    -- Free, and touching no bush but those in its own cluster
    local function CanGrow(column, row, cluster)
        if not BoardRules.IsOnBoard(column, row) or match:IsOccupied(column, row) then return false end

        for nearColumn = column - 1, column + 1 do
            for nearRow = row - 1, row + 1 do
                local key = GetKey(nearColumn, nearRow)
                if self.Bushes[key] and not cluster[key] then return false end
            end
        end

        return self.Bushes[GetKey(column, row)] == nil
    end

    local function Plant(column, row, cluster)
        local key = GetKey(column, row)
        self.Bushes[key] = match.Random:NextInteger(1, bushConfig.LOOKS)
        cluster[key] = {Column = column, Row = row}
    end

    local function Grow(size, firstRow)
        local seeds = {}

        for column = 1, BoardConfig.SIZE do
            for row = firstRow, firstRow + half - 1 do
                if CanGrow(column, row, {}) then
                    table.insert(seeds, {Column = column, Row = row})
                end
            end
        end

        if #seeds == 0 then return end

        local seed = seeds[match.Random:NextInteger(1, #seeds)]
        local cluster = {}
        Plant(seed.Column, seed.Row, cluster)

        for _ = 2, size do
            local edges = {}

            for _, tile in pairs(cluster) do
                for _, side in ipairs(SIDES) do
                    if CanGrow(tile.Column + side[1], tile.Row + side[2], cluster) then
                        table.insert(edges, {Column = tile.Column + side[1], Row = tile.Row + side[2]})
                    end
                end
            end

            if #edges == 0 then break end

            local edge = edges[match.Random:NextInteger(1, #edges)]
            Plant(edge.Column, edge.Row, cluster)
        end
    end

    for _, firstRow in ipairs({1, half + 1}) do
        for _ = 1, bushConfig.CLUSTERS do
            Grow(match.Random:NextInteger(bushConfig.CLUSTER_SIZE[1], bushConfig.CLUSTER_SIZE[2]), firstRow)
        end

        for _ = 1, bushConfig.SINGLES do
            Grow(1, firstRow)
        end
    end
end

function HunterBoss:IsBush(column, row)
    return self.Bushes[GetKey(column, row)] ~= nil
end

local function IsNextTo(unit, other)
    return BoardRules.GetDistance(unit.Column, unit.Row, other.Column, other.Row) <= 1
end

function HunterBoss:GetWhites()
    local whites = {}

    for _, side in ipairs(self.Match:GetStandingSides()) do
        table.insert(whites, side.King)
    end

    for _, piece in pairs(self.Match.Pieces) do
        if piece.Team == "White" and piece.Type ~= "King" and not piece.isStructure then
            table.insert(whites, piece)
        end
    end

    return whites
end

function HunterBoss:GetBlacks()
    local blacks = {}

    for _, piece in pairs(self.Match.Pieces) do
        if piece.Team == "Black" then
            table.insert(blacks, piece)
        end
    end

    return blacks
end

-- Standing in a bush without having given itself away
function HunterBoss:IsInCover(unit)
    return self:IsBush(unit.Column, unit.Row) and not self.Revealed[unit]
end

-- Whether one of his side sees a white unit. His army sees into bushes right next to it; he can't, but Blood Scent, his
-- alone, finds anyone Vulnerable
function HunterBoss:CanSee(piece, unit)
    if not self:IsInCover(unit) then return true end
    if piece == self.King then return unit:IsVulnerable() end

    return IsNextTo(piece, unit)
end

-- In cover with nobody from the other side next to it
function HunterBoss:IsConcealed(unit, opponents)
    if not self:IsInCover(unit) then return false end

    for _, opponent in ipairs(opponents) do
        if IsNextTo(unit, opponent) then return false end
    end

    return true
end

-- The army sees a white unit when it's in the open or one of them is next to it
function HunterBoss:IsSpotted(unit)
    if not self:IsInCover(unit) then return true end

    for _, piece in ipairs(self:GetBlacks()) do
        if piece ~= self.King and IsNextTo(piece, unit) then return true end
    end

    return false
end

-- He forgets whoever he can't see; the army only remembers where it last saw them
function HunterBoss:UpdateKnowledge(whites)
    for _, unit in ipairs(whites) do
        local tile = {Column = unit.Column, Row = unit.Row}

        self.HunterKnown[unit] = self:CanSee(self.King, unit) and tile or nil
        self.ArmyKnown[unit] = self:IsSpotted(unit) and tile or self.ArmyKnown[unit] or tile
    end
end

-- What the army's AI plans around (MatchClass:GetKnownTile)
function HunterBoss:GetKnownTile(unit)
    return self.ArmyKnown[unit] or unit
end

-- Everyone who slipped into or out of sight since last time. Enemies vanish from the players' board; the players' own
-- units fade while nobody can find them
function HunterBoss:OnSync()
    if not self.hasBushes or not self:IsKingAlive() then return end

    local match = self.Match
    local whites, blacks = self:GetWhites(), self:GetBlacks()

    self:UpdateKnowledge(whites)

    for _, piece in ipairs(blacks) do
        local isHidden = self:IsConcealed(piece, whites)

        if isHidden ~= (piece.isStealthed == true) then
            piece.isStealthed = isHidden or nil
            match:SendAll("PieceStealthed", piece.Id, isHidden)
        end
    end

    for _, unit in ipairs(whites) do
        local isHidden = not unit:IsVulnerable() and not self:IsSpotted(unit)

        if isHidden ~= (unit.isInCover == true) then
            unit.isInCover = isHidden or nil

            local side = match:GetKingSide(unit)

            if side then
                match:SendHidden(side, isHidden)
            else
                match:SendAll("PieceHidden", unit.Id, isHidden)
            end
        end
    end
end

-- Attacking from a bush shows the attacker until its next turn
function HunterBoss:OnUnitAttacked(unit)
    self.Revealed[unit] = true

    if unit.Team == "Black" and unit.isStealthed then
        unit.isStealthed = nil
        self.Match:SendAll("PieceStealthed", unit.Id, false)
    end
end

function HunterBoss:ClearRevealed(team)
    for unit in pairs(self.Revealed) do
        if unit.Team == team then
            self.Revealed[unit] = nil
        end
    end
end

function HunterBoss:OnPlayerTurn()
    self:ClearRevealed("White")
end

--TARGETS--

-- Players' Kings he can go after right now
function HunterBoss:GetVisibleKings()
    local match = self.Match
    local kings = {}

    for _, side in ipairs(match:GetStandingSides()) do
        local king = side.King

        if self:CanSee(self.King, king) and not match:IsKingHidden(king) and match:GetHitChance(king.Column, king.Row) > 0 then
            table.insert(kings, king)
        end
    end

    return kings
end

-- Tiles of the Kings he can see; none while they're all hidden
function HunterBoss:GetKnownKings()
    local tiles = {}

    for _, side in ipairs(self.Match:GetStandingSides()) do
        table.insert(tiles, self.HunterKnown[side.King])
    end

    return tiles
end

-- With nobody in sight he wanders from bush to bush, picked at random so it gives nobody away
function HunterBoss:GetProwlTile()
    local king = self.King
    local tile = self.ProwlTile

    if tile and BoardRules.GetDistance(king.Column, king.Row, tile.Column, tile.Row) > 1 then return tile end

    local keys = {}

    for key in pairs(self.Bushes) do
        if BoardRules.GetDistance(king.Column, king.Row, key // 100, key % 100) > 1 then
            table.insert(keys, key)
        end
    end

    if #keys == 0 then return king end

    local key = keys[self.Match.Random:NextInteger(1, #keys)]
    self.ProwlTile = {Column = key // 100, Row = key % 100}

    return self.ProwlTile
end

local function GetNearestDistance(tiles, column, row)
    local nearest = math.huge

    for _, tile in ipairs(tiles) do
        nearest = math.min(nearest, BoardRules.GetDistance(column, row, tile.Column, tile.Row))
    end

    return nearest
end

-- Vulnerable adds up with what's left of it, and Crippled only holds the unit in place
function HunterBoss:Afflict(unit, vulnerableTurns, crippleTurns)
    local match = self.Match
    if not unit:IsAlive() or unit.isImmune then return end

    unit:AddVulnerable(vulnerableTurns, match.Phase == "EnemyTurn")

    if crippleTurns then
        unit:Cripple(crippleTurns, match.Turn)
    end
end

--TRAP LAYOUT--

-- Returns the trap on the tile and its place in the list
function HunterBoss:GetTrapAt(column, row)
    for index, trap in ipairs(self.Traps) do
        if trap.Column == column and trap.Row == row then return trap, index end
    end

    return nil
end

-- The best free tiles in reach: near a King, on the tiles he could step away to, and in bushes he might hide in
function HunterBoss:GetTrapTiles()
    local match = self.Match
    local king = self.King
    local radius = Config.Traps.RADIUS
    local kings = self:GetKnownKings()
    local options = {}

    for column = king.Column - radius, king.Column + radius do
        for row = king.Row - radius, king.Row + radius do
            local isFree = BoardRules.IsOnBoard(column, row) and not match:IsOccupied(column, row) and match:CanEnemyStand(king.Column, king.Row, column, row)

            if isFree and not self:GetTrapAt(column, row) and not match:GetScoutTrapAt(column, row) then
                local distance = GetNearestDistance(kings, column, row)
                local value = AI.TRAP_NEAR / (1 + distance)
                    + (distance == 1 and AI.TRAP_ESCAPE or 0)
                    + (self:IsBush(column, row) and AI.TRAP_BUSH or 0)

                table.insert(options, {Column = column, Row = row, Value = value + match.Random:NextNumber() * AI.TRAP_JITTER})
            end
        end
    end

    table.sort(options, function(a, b)
        return a.Value > b.Value
    end)

    return {table.unpack(options, 1, Config.Traps.COUNT)}
end

function HunterBoss:LayTraps(tiles)
    for _, tile in ipairs(tiles) do
        if #self.Traps >= Config.Traps.MAX_ACTIVE then
            table.remove(self.Traps, 1)
        end

        -- Hidden: the player only finds out when one snaps shut
        table.insert(self.Traps, {Id = self.NextTrapId, Column = tile.Column, Row = tile.Row})
        self.NextTrapId += 1
    end

    self.TrapReadyTurn = self.Match.Turn + Config.Traps.COOLDOWN + 1
    self.Match:SendAll("AbilitySound", "TrapSet")
    self:Announce("Trap Layout")
end

-- Any of the players' units springs the trap it ends up on
function HunterBoss:OnUnitMoved(unit)
    if unit.Team ~= "White" or unit.isStructure then return end

    local trap, index = self:GetTrapAt(unit.Column, unit.Row)
    if not trap then return end

    local match = self.Match
    local damage = unit.MaxHealth * Config.Traps.HEALTH_SHARE

    -- Vulnerable raises the share before it's rounded, so it isn't rounded twice
    if not unit:IsVulnerable() then
        damage = math.round(damage)
    end

    table.remove(self.Traps, index)

    local health, targetId = match:DamageWhiteTile(unit.Column, unit.Row, math.max(damage, 1))

    match:SendAll("TrapsPlaced", {trap})
    match:SendAll("TrapSprung", trap.Id, targetId, health)

    if not targetId then
        match:SendAll("KingAttacked", nil, health)
    end

    self:Afflict(unit, Config.Traps.VULNERABLE_TURNS, Config.Traps.CRIPPLE_TURNS)
end

-- A commanded piece whose line crosses a trap stops there and springs it; knights jump over them
function HunterBoss:InterceptPath(piece, column, row)
    if PieceRules.IsJumper(piece.Type) then return false end

    local across, up = column - piece.Column, row - piece.Row
    local isLine = across == 0 or up == 0 or math.abs(across) == math.abs(up)
    if not isLine then return false end

    for step = 1, math.max(math.abs(across), math.abs(up)) - 1 do
        local trap = self:GetTrapAt(piece.Column + math.sign(across) * step, piece.Row + math.sign(up) * step)

        if trap then
            piece.Column, piece.Row = trap.Column, trap.Row
            self.Match:SendAll("PieceMoved", piece.Id, trap.Column, trap.Row)
            self:OnUnitMoved(piece)

            return true
        end
    end

    return false
end

--BARE FANGS--

-- The tile he'd land on behind a King from a tile, or nil when he can't reach him: a clear straight line within range,
-- and somewhere to land
function HunterBoss:GetLanding(column, row, target)
    local match = self.Match
    local across, up = target.Column - column, target.Row - row
    local distance = math.max(math.abs(across), math.abs(up))
    local isLine = across == 0 or up == 0 or math.abs(across) == math.abs(up)

    if not isLine or distance == 0 or distance > Config.Fangs.RANGE then return nil end

    local stepColumn, stepRow = math.sign(across), math.sign(up)

    for step = 1, distance - 1 do
        local blockColumn, blockRow = column + stepColumn * step, row + stepRow * step
        local isOwnTile = blockColumn == self.King.Column and blockRow == self.King.Row

        if not isOwnTile and match:IsOccupied(blockColumn, blockRow) then return nil end
    end

    local landing = {Column = target.Column + stepColumn, Row = target.Row + stepRow}

    if not BoardRules.IsOnBoard(landing.Column, landing.Row) or match:IsOccupied(landing.Column, landing.Row) then return nil end
    if not match:CanEnemyStand(column, row, landing.Column, landing.Row) then return nil end

    return landing
end

function HunterBoss:GetBestFangs(context)
    local king = self.King
    local best = nil

    for _, target in ipairs(self:GetVisibleKings()) do
        local landing = self:GetLanding(king.Column, king.Row, target)

        if landing then
            local damage = self:ScaleDamage(Config.Fangs.DAMAGE) * (target:IsVulnerable() and 1 + Config.Vulnerable.DAMAGE or 1)
            local score = damage + AI.VULNERABLE_VALUE
                + (damage >= target.Health and AI.KILL_VALUE or 0)
                - AIBoard.GetDanger(context, landing.Column, landing.Row, king) * self:GetCaution()

            if not best or score > best.Score then
                best = {Target = target, Landing = landing, Score = score}
            end
        end
    end

    return best
end

function HunterBoss:CastFangs(fangs)
    local match = self.Match
    local king = self.King
    local target, landing = fangs.Target, fangs.Landing
    local isHit = match:RollHit(target.Column, target.Row)

    self:OnUnitAttacked(king)
    self:SendEffect("Bare Fangs", {
        Column = landing.Column,
        Row = landing.Row,
        Target = {Column = target.Column, Row = target.Row},
    })

    king.Column, king.Row = landing.Column, landing.Row

    if isHit then
        local health, targetId = match:DamageWhiteTile(target.Column, target.Row, self:ScaleDamage(Config.Fangs.DAMAGE))

        -- Co-op Kings are shown by DamageWhiteTile itself
        if not targetId then
            match:SendAll("KingAttacked", nil, health)
        end

        self:Afflict(target, Config.Fangs.VULNERABLE_TURNS)
    end

    self.FangsReadyTurn = match.Turn + Config.Fangs.COOLDOWN + 1
    self:Announce("Bare Fangs")
    match:OnUnitMoved(king)
end

--HUNTING STRIKE--

-- The Pump's spread, reaching further
local function GetStrikeWeapon()
    local pattern = Config.Strike.PATTERN
    return ShotgunRules.GetWeapon(pattern, nil, {Range = Config.Strike.RANGE - ShotgunConfig.Shotguns[pattern].MaxRange, Width = 0})
end

-- Every white unit the bolas would wrap when thrown at a tile
function HunterBoss:GetStrikeTargets(aim, whites)
    local king = self.King

    local function FindWhite(column, row)
        for _, unit in ipairs(whites) do
            if unit.Column == column and unit.Row == row then return unit end
        end

        return nil
    end

    local function IsBlocking(column, row)
        return FindWhite(column, row) ~= nil
    end

    local _, tiles = ShotgunRules.GetFireResult(king.Column, king.Row, aim.Column - 0.5, aim.Row - 0.5, GetStrikeWeapon(), "Normal", IsBlocking)
    local targets = {}

    for _, tile in ipairs(self.Match:GetReachableTiles(king.Column, king.Row, tiles or {})) do
        local unit = FindWhite(tile.Column, tile.Row)

        if unit then
            table.insert(targets, unit)
        end
    end

    return targets
end

-- Worth most with several Kings in it, or one he still has to close in on
function HunterBoss:GetBestStrike()
    local match = self.Match
    local king = self.King
    local whites = self:GetWhites()
    local best = nil

    for _, aim in ipairs(self:GetVisibleKings()) do
        local distance = BoardRules.GetDistance(king.Column, king.Row, aim.Column, aim.Row)
        if distance > Config.Strike.RANGE then continue end

        local score = distance > 2 and AI.CLOSE_IN_VALUE or 0

        for _, unit in ipairs(self:GetStrikeTargets(aim, whites)) do
            if self:CanSee(king, unit) and not unit:IsStunned() then
                score += match:GetKingSide(unit) and AI.STUN_KING_VALUE or AI.STUN_SUMMON_VALUE
            end
        end

        if not best or score > best.Score then
            best = {Aim = {Column = aim.Column, Row = aim.Row}, Score = score}
        end
    end

    return best
end

function HunterBoss:CastStrike(strike)
    local match = self.Match
    local king = self.King
    local caught = {}

    self:OnUnitAttacked(king)

    for _, unit in ipairs(self:GetStrikeTargets(strike.Aim, self:GetWhites())) do
        if match:RollHit(unit.Column, unit.Row) and not unit.isImmune and not match:IsKingSheltered(unit) then
            match:StunPiece(unit, Config.Strike.STUN_TURNS, "Bolas")
            table.insert(caught, {Column = unit.Column, Row = unit.Row})
        end
    end

    self:SendEffect("Hunting Strike", {Column = king.Column, Row = king.Row, Tiles = caught})
    self.StrikeReadyTurn = match.Turn + Config.Strike.COOLDOWN + 1
    self:Announce("Hunting Strike")
end

--CLAW SLASH--

-- What a slash from his tile would catch: Kings count for more than summons
function HunterBoss:GetClawValue(tiles)
    local match = self.Match
    local value = 0

    for _, tile in ipairs(tiles) do
        local side = match:GetWhiteKingAt(tile.Column, tile.Row)
        local unit = side and side.King or match:GetPieceAt(tile.Column, tile.Row)

        if unit and unit.Team == "White" and not unit.isStructure and self:CanSee(self.King, unit) then
            value += side and (match:IsKingHidden(unit) and 0 or Config.KING_VALUE) or 1
        end
    end

    return value
end

-- Next turn he could lunge at a King from here, or wrap several in bolas. A slash landing first would take its place
function HunterBoss:IsHoldingBack()
    local king = self.King
    local nextTurn = self.Match.Turn + 1

    if nextTurn >= self.FangsReadyTurn then
        for _, target in ipairs(self:GetVisibleKings()) do
            if self:GetLanding(king.Column, king.Row, target) then return true end
        end
    end

    local strike = nextTurn >= self.StrikeReadyTurn and self:GetBestStrike()

    return strike and strike.Score >= AI.STUN_KING_VALUE * 2
end

function HunterBoss:AimClaw()
    if self:IsHoldingBack() then return end

    local king = self.King
    local best = nil

    for _, unit in ipairs(self:GetWhites()) do
        local distance = BoardRules.GetDistance(king.Column, king.Row, unit.Column, unit.Row)

        if distance <= Config.Claw.REACH and self:CanSee(king, unit) then
            local tiles = self:GetSlashTiles(unit.Column, unit.Row)
            local value = self:GetClawValue(tiles)

            if value > 0 and (not best or value > best.Value) then
                -- From stays put with the marked tiles if Wind Weaver moves him
                best = {Tiles = tiles, Aim = {Column = unit.Column, Row = unit.Row}, From = {Column = king.Column, Row = king.Row}, Value = value}
            end
        end
    end

    self.Attack = best
end

-- Returns whether last turn's slash landed. Stunned, he drops it
function HunterBoss:ResolveClaw()
    local attack = self.Attack
    self.Attack = nil

    if not attack or self.King:IsStunned() then return false end

    local king = self.King
    local from = attack.From or king
    local struck = {}

    self:OnUnitAttacked(king)
    self:SendEffect("Claw Slash", {Column = from.Column, Row = from.Row, Target = attack.Aim})

    for _, tile in ipairs(attack.Tiles) do
        self:StrikeTile(tile.Column, tile.Row, self:ScaleDamage(Config.Claw.DAMAGE), struck)
    end

    self:Announce("Claw Slash")

    return true
end

--TURN--

-- How much possible damage puts him off a tile
function HunterBoss:GetCaution()
    return self.King.Health < self.King.MaxHealth * AI.HURT_HEALTH and AI.HURT_CAUTION or AI.CAUTION
end

-- The ability worth the most this turn, or nil. Only traps follow a slash, so one turn never brings two attacks
function HunterBoss:ChooseAbility(hasSlashed)
    local match = self.Match
    local context = AIBoard.BuildContext(match)
    local best = nil

    local function Consider(score, cast)
        score *= match.Random:NextNumber(1 - AI.JITTER, 1 + AI.JITTER)

        if score >= AI.MIN_ABILITY and (not best or score > best.Score) then
            best = {Score = score, Cast = cast}
        end
    end

    if not hasSlashed and match.Turn >= self.FangsReadyTurn and not match:IsMoveBlocked(self.King) then
        local fangs = self:GetBestFangs(context)

        if fangs then
            Consider(fangs.Score, function()
                self:CastFangs(fangs)
                return true
            end)
        end
    end

    if not hasSlashed and match.Turn >= self.StrikeReadyTurn then
        local strike = self:GetBestStrike()

        if strike then
            Consider(strike.Score, function()
                self:CastStrike(strike)
            end)
        end
    end

    if match.Turn >= self.TrapReadyTurn then
        local tiles = self:GetTrapTiles()

        if #tiles > 0 then
            Consider(AI.TRAP_VALUE + tiles[1].Value, function()
                self:LayTraps(tiles)
            end)
        end
    end

    return best
end

-- Closes in on the nearest King he sees (or the bush he's wandering to), lines up his next lunge, and keeps to the bushes on the way
function HunterBoss:ScoreTile(context, column, row, kings, visible)
    local match = self.Match
    local distance = GetNearestDistance(kings, column, row)
    local score = -math.max(distance - 1, 0) * AI.APPROACH
    local willHaveFangs = match.Turn + 1 >= self.FangsReadyTurn

    if distance <= Config.Claw.REACH then
        score += AI.REACH_VALUE
    end

    for _, target in ipairs(visible) do
        if willHaveFangs and self:GetLanding(column, row, target) then
            score += AI.LINE_VALUE
            break
        end
    end

    local isCovered = self:IsBush(column, row)

    if isCovered then
        score += AI.COVER_VALUE
    end

    score -= AIBoard.GetDanger(context, column, row, self.King) * self:GetCaution() * (isCovered and AI.COVER_DANGER or 1)

    return score + match.Random:NextNumber() * AI.JITTER
end

function HunterBoss:Move()
    local match = self.Match
    local king = self.King
    if match:IsMoveBlocked(king) then return end

    local context = AIBoard.BuildContext(match)
    local kings, visible = self:GetKnownKings(), self:GetVisibleKings()

    if #kings == 0 then
        kings = {self:GetProwlTile()}
    end

    local best = {Column = king.Column, Row = king.Row, Score = self:ScoreTile(context, king.Column, king.Row, kings, visible)}

    for _, direction in ipairs(DIRECTIONS) do
        local column, row = king.Column + direction[1], king.Row + direction[2]

        if BoardRules.IsOnBoard(column, row) and not match:IsOccupied(column, row) and match:CanEnemyStand(king.Column, king.Row, column, row) then
            local score = self:ScoreTile(context, column, row, kings, visible)

            if score > best.Score then
                best = {Column = column, Row = row, Score = score}
            end
        end
    end

    if best.Column == king.Column and best.Row == king.Row then return end
    if match:InterceptWhite(king, best.Column, best.Row) then return end

    king.Column, king.Row = best.Column, best.Row
    match:SendAll("PieceMoved", king.Id, king.Column, king.Row)
    match:OnUnitMoved(king)
end

-- Before the other enemies plan: last turn's slash lands, then an ability, a step, and the next slash is marked
function HunterBoss:OnEnemyTurn(match)
    if not self:IsKingAlive() then return end

    self:ClearRevealed("Black")
    -- The enemy AI never moves him
    self.King.isResting = true

    local hasSlashed = self:ResolveClaw()

    -- A Detonate Barrier (Siege) can finish him as his slash lands
    if not self:IsKingAlive() or not match:HasStandingKing() or self.King:IsStunned() then
        match:SendTerrain()
        return
    end

    self:UpdateKnowledge(self:GetWhites())

    local ability = self:ChooseAbility(hasSlashed)
    local hasLunged = ability and ability.Cast()

    if match:HasStandingKing() and self:IsKingAlive() and not hasLunged then
        self:Move()
    end

    -- A trap can finish or stun him on the way
    if match:HasStandingKing() and self:IsKingAlive() and not self.King:IsStunned() then
        self:AimClaw()
    end

    match:SendTerrain()
end

-- Nothing of his outlives him
function HunterBoss:OnPieceKilled(match, piece)
    if piece ~= self.King then return end

    self.Traps = {}
    self.Attack = nil
    match:SendTerrain()
end

-- The bushes, and the tiles about to be slashed
function HunterBoss:GetTerrain()
    local bushes, marks = {}, {}

    for key, look in pairs(self.Bushes) do
        table.insert(bushes, {key // 100, key % 100, look})
    end

    for _, tile in ipairs(self.Attack and self.Attack.Tiles or {}) do
        table.insert(marks, {tile.Column, tile.Row, 1})
    end

    return {Bushes = bushes, BossMarks = marks}
end

return HunterBoss
