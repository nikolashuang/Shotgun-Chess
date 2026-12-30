local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local AIBoard = require(ServerScriptService.AI.AIBoard)
local BossState = require(script.Parent.BossState)
local MonarchBoss = require(script.Parent.MonarchBoss)

local Config = BossConfig.Gunslinger
local AI = Config.AI
local ClassInfo = ClassConfig.Classes.Gunslinger
local DynamiteConfig = PieceConfig.DynamiterPawn

-- The playable Gunslinger's guns, apart from their damage (Config.GUN_DAMAGE); here the Winchester is no ultimate and reloads like the revolver
local WEAPONS = {
    Revolver = ClassInfo.Quickdraw,
    Rifle = ClassInfo.HighNoon,
}
local WEAPON_ORDER = {"Revolver", "Rifle"}
-- On horseback he moves like the Fallen Knight: a King's step or a Knight's jump
local MOUNT = "FallenKnight"
local SAVED_FIELDS = {"Ammo", "LastWeapon", "LassoReadyTurn", "DynamiteReadyTurn", "HighNoonReadyTurn"}
local SAVED_TETHER_FIELDS = {"EndTurn", "CastTurn", "OtherCripple"}

-- The Gunslinger King rides between firing lines with a revolver and a Winchester. Every enemy turn he
-- moves once and does one thing: fires, reloads both guns, throws a lasso or throws dynamite. Whoever he has lassoed is
-- dragged onto the tile he just left. High Noon marks up to two Kings on top of that. Runs as the match's Rules
local GunslingerBoss = {}
GunslingerBoss.__index = GunslingerBoss

-- Shared with the other bosses
GunslingerBoss.Scale = MonarchBoss.Scale
GunslingerBoss.ScaleDamage = MonarchBoss.ScaleDamage
GunslingerBoss.SendScale = MonarchBoss.SendScale
GunslingerBoss.IsKingAlive = MonarchBoss.IsKingAlive
GunslingerBoss.Announce = MonarchBoss.Announce
-- He picks his own moves, unlike the bosses the enemy AI moves
GunslingerBoss.MovesItself = true

local function GetKey(column, row)
    return column * 100 + row
end

function GunslingerBoss.GetEnemies(scale, playerCount)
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

function GunslingerBoss.new(scale)
    local self = setmetatable({}, GunslingerBoss)

    self.Match = nil
    self.King = nil
    self.PlayerScale = scale
    -- His damage's growth on top of the party's (Expedition's Acts)
    self.ActScale = 1

    -- Bullets left in each gun
    self.Ammo = {}
    for name, weapon in pairs(WEAPONS) do
        self.Ammo[name] = weapon.Bullets
    end

    -- He'd rather not fire the same gun twice in a row
    self.LastWeapon = nil

    -- The King on his rope: {Unit, EndTurn, CastTurn, OtherCripple}, or nil
    self.Tether = nil

    self.LassoReadyTurn = 1
    self.DynamiteReadyTurn = 1
    self.HighNoonReadyTurn = 1

    return self
end

function GunslingerBoss:Setup(match)
    self.Match = match

    -- He plays by these rules, not the class abilities of an enemy King with a shotgun
    match.Boss = nil

    for _, piece in pairs(match.Pieces) do
        if piece.Team == "Black" and piece.Type == "King" then
            self.King = piece
        end
    end

    self:SendScale()
    self:SendAmmo()
end

-- Only solo fights are saved, so the King on the rope is always the player's
function GunslingerBoss:SaveState()
    return BossState.Copy(self, {
        Tether = self.Tether and BossState.Copy(self.Tether, {}, SAVED_TETHER_FIELDS) or nil,
    }, SAVED_FIELDS)
end

function GunslingerBoss:RestoreState(saved)
    BossState.Copy(saved, self, SAVED_FIELDS)
    self:SendAmmo()

    if saved.Tether then
        local unit = self.Match.King
        self.Tether = BossState.Copy(saved.Tether, {Unit = unit}, SAVED_TETHER_FIELDS)
        self:SendEffect("Lasso", {TargetId = unit.Id, Column = unit.Column, Row = unit.Row, isCaught = true})
    end
end

-- He never marks a tile before he shoots
function GunslingerBoss:IsWindingUp()
    return false
end

function GunslingerBoss:StepTo(column, row)
    self:MoveTo({Column = column, Row = row})
end

function GunslingerBoss:SendEffect(kind, fields)
    fields.Kind = kind
    fields.Id = self.King.Id
    self.Match:SendAll("GunslingerFx", fields)
end

function GunslingerBoss:SendAmmo()
    self.Match:SendAll("BossAmmo", self.King.Id, self.Ammo)
end

--TARGETS--

-- White units he can go after, by where they stand. The King on his rope is looked at where a move would drag him
function GunslingerBoss:GetTargets(draggedTo)
    local match = self.Match
    local targets, byTile = {}, {}

    local function Add(unit, isKing)
        local column, row = unit.Column, unit.Row

        if draggedTo and self.Tether and self.Tether.Unit == unit then
            column, row = draggedTo.Column, draggedTo.Row
        end

        local chance = match:GetHitChance(column, row)
        if chance <= 0 then return end

        local target = {Unit = unit, isKing = isKing, Column = column, Row = row, Chance = chance}
        table.insert(targets, target)
        byTile[GetKey(column, row)] = target
    end

    for _, side in ipairs(match:GetStandingSides()) do
        if not match:IsKingHidden(side.King) then
            Add(side.King, true)
        end
    end

    for _, piece in pairs(match.Pieces) do
        if piece.Team == "White" and piece.Type ~= "King" and not piece.isStructure then
            Add(piece, false)
        end
    end

    return targets, byTile
end

local function GetNearestKingDistance(targets, column, row)
    local nearest = nil

    for _, target in ipairs(targets) do
        if target.isKing then
            local distance = BoardRules.GetDistance(column, row, target.Column, target.Row)
            nearest = math.min(nearest or distance, distance)
        end
    end

    return nearest
end

--WEAPONS--

-- High Noon's share is added before rounding, and only to his own two guns
function GunslingerBoss:GetShotDamage(unit, amount)
    local bonus = (unit.HighNoonTurns or 0) > 0 and Config.HighNoon.BONUS or 0

    return math.round(amount * (1 + bonus))
end

-- What a bullet from the tile at an aim hits: it goes through everyone on its line, like the class's
function GunslingerBoss:GetShot(weaponName, column, row, aim, byTile)
    local weapon = WEAPONS[weaponName]

    local function IsTarget(tileColumn, tileRow)
        return byTile[GetKey(tileColumn, tileRow)] ~= nil
    end

    local hits, tiles = ShotgunRules.GetLineHits(column, row, aim.Column - 0.5, aim.Row - 0.5, weapon.Range, self:ScaleDamage(Config.GUN_DAMAGE[weaponName]),
        ClassInfo.DeadlyRounds.DamageLossPerEnemy, IsTarget)
    if not hits then return nil end

    return self.Match:GetReachableTiles(column, row, hits), tiles
end

-- The best line for a gun from a tile, or nil
function GunslingerBoss:GetBestShot(weaponName, column, row, targets, byTile)
    if self.Ammo[weaponName] <= 0 then return nil end

    local range = WEAPONS[weaponName].Range
    local best = nil

    for _, aim in ipairs(targets) do
        local distance = BoardRules.GetDistance(column, row, aim.Column, aim.Row)
        if distance == 0 or distance > range then continue end

        local score = 0

        for _, hit in ipairs(self:GetShot(weaponName, column, row, aim, byTile) or {}) do
            local target = byTile[GetKey(hit.Column, hit.Row)]
            local unit = target.Unit
            local damage = self:GetShotDamage(unit, hit.Damage)
            local value = math.min(damage, unit.Health) * AI.DAMAGE_VALUE

            if target.isKing then
                value += AI.KING_VALUE + (damage >= unit.Health and AI.KILL_VALUE or 0) + ((unit.HighNoonTurns or 0) > 0 and AI.MARK_VALUE or 0)
            else
                value = value * AI.SUMMON_SHARE + (damage >= unit.Health and AI.SUMMON_KILL_VALUE or 0)
            end

            score += value * target.Chance
        end

        if score <= 0 then continue end

        if weaponName == self.LastWeapon then
            score -= AI.REPEAT_COST
        end

        -- The revolver up close, the rifle from further off
        if (weaponName == "Revolver") == (distance <= AI.CLOSE_RANGE) then
            score += AI.RANGE_VALUE
        end

        if not best or score > best.Score then
            best = {Aim = {Column = aim.Column, Row = aim.Row}, Score = score}
        end
    end

    return best
end

function GunslingerBoss:Fire(weaponName, aim)
    local match = self.Match
    local king = self.King
    local _, byTile = self:GetTargets()
    local lineHits, lineTiles = self:GetShot(weaponName, king.Column, king.Row, aim, byTile)
    if not lineHits then return end

    self.Ammo[weaponName] -= 1
    self.LastWeapon = weaponName

    local hits = {}

    for _, hit in ipairs(lineHits) do
        if match:RollHit(hit.Column, hit.Row) then
            local unit = byTile[GetKey(hit.Column, hit.Row)].Unit
            local health, targetId = match:DamageWhiteTile(hit.Column, hit.Row, self:GetShotDamage(unit, hit.Damage))

            table.insert(hits, {Column = hit.Column, Row = hit.Row, Id = targetId, Health = health})
        end
    end

    local lastTile = lineTiles[#lineTiles]
    self:SendEffect("Shot", {Weapon = weaponName, End = {Column = lastTile.Column, Row = lastTile.Row}, Hits = hits})
    self:SendAmmo()
end

-- One reload fills both guns
function GunslingerBoss:Reload()
    for name, weapon in pairs(WEAPONS) do
        self.Ammo[name] = weapon.Bullets
    end

    self.LastWeapon = nil
    self:SendEffect("Reload", {})
    self:SendAmmo()
    self:Announce("Reload")
end

-- Worth more the emptier the guns, the rifle most of all; a decent shot from either one still comes first
function GunslingerBoss:GetReloadScore()
    local missing = 0

    for name, weapon in pairs(WEAPONS) do
        missing += (1 - self.Ammo[name] / weapon.Bullets) * AI.RELOAD_SHARE[name]
    end

    if missing >= 1 then return AI.EMPTY_VALUE end

    return missing * AI.RELOAD_VALUE
end

--LASSO--

function GunslingerBoss:GetBestLasso(column, row, targets)
    if self.Tether or self.Match.Turn < self.LassoReadyTurn then return nil end

    local best = nil

    for _, target in ipairs(targets) do
        local distance = BoardRules.GetDistance(column, row, target.Column, target.Row)
        if not target.isKing or target.Unit.isImmune or distance > Config.Lasso.RANGE then continue end
        if not self.Match:CanEnemyReach(column, row, target.Column, target.Row) then continue end

        local score = AI.LASSO_VALUE

        -- Pulls him away from whoever stands by him, and holds back a King who has come close
        for _, other in ipairs(targets) do
            if other ~= target and BoardRules.GetDistance(target.Column, target.Row, other.Column, other.Row) <= AI.FRIEND_RADIUS then
                score += AI.SEPARATE_VALUE
            end
        end

        if distance <= AI.CLOSE_RANGE then
            score += AI.HOLD_VALUE
        end

        score *= target.Chance

        if not best or score > best.Score then
            best = {Unit = target.Unit, Score = score}
        end
    end

    return best
end

function GunslingerBoss:CastLasso(unit)
    local match = self.Match
    local isCaught = match:RollHit(unit.Column, unit.Row)

    self.LassoReadyTurn = match.Turn + Config.Lasso.COOLDOWN + 1
    self:SendEffect("Lasso", {TargetId = unit.Id, Column = unit.Column, Row = unit.Row, isCaught = isCaught})
    self:Announce("Lasso")

    if not isCaught then return end

    self.Tether = {
        Unit = unit,
        CastTurn = match.Turn,
        EndTurn = match.Turn + Config.Lasso.TURNS,
        OtherCripple = unit.CrippleTurns,
    }

    unit:Cripple(Config.Lasso.TURNS, match.Turn)
end

-- The rope comes off, and so does its Crippled; one from anywhere else keeps what it had left
function GunslingerBoss:RemoveTether()
    local tether = self.Tether
    if not tether then return end

    self.Tether = nil
    tether.Unit.CrippleTurns = math.max(tether.OtherCripple - (self.Match.Turn - tether.CastTurn), 0)
    self:SendEffect("LassoEnd", {})
end

-- The tethered King can fall or leave in between
function GunslingerBoss:IsTetherBroken()
    for _, side in ipairs(self.Match:GetStandingSides()) do
        if side.King == self.Tether.Unit then return false end
    end

    return true
end

function GunslingerBoss:UpdateTether()
    if not self.Tether then return end

    if self.Match.Turn >= self.Tether.EndTurn or self:IsTetherBroken() then
        self:RemoveTether()
    end
end

function GunslingerBoss:OnSync()
    if self.Tether and self:IsTetherBroken() then
        self:RemoveTether()
    end
end

-- Hauls the tethered King onto the tile he rode off, unless something is in the way
function GunslingerBoss:Drag(column, row)
    local match = self.Match
    if not self.Tether or self:IsTetherBroken() then return end
    if not BoardRules.IsOnBoard(column, row) or match:IsOccupied(column, row) then return end

    local unit = self.Tether.Unit
    unit:SetTile(column, row)

    local health = match:DamageWhiteTile(column, row, Config.Lasso.DRAG_DAMAGE)

    self:SendEffect("Drag", {TargetId = unit.Id, Column = column, Row = row, Health = health})
    match:OnUnitMoved(unit)
end

--DYNAMITE--

-- The best tile anywhere on the board for a stick. Like the Pawns', it only lands right on a King now and then
function GunslingerBoss:GetBestDynamite(targets, byTile)
    local match = self.Match
    if match.Turn < self.DynamiteReadyTurn then return nil end

    local best = nil

    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            local target = byTile[GetKey(column, row)]
            local isKingTile = target ~= nil and target.isKing and self.canHitKingTile
            if match:IsBlastTile(column, row) or not isKingTile and match:IsOccupied(column, row) then continue end

            local score = 0

            for _, other in ipairs(targets) do
                local distance = BoardRules.GetDistance(column, row, other.Column, other.Row)

                if distance <= DynamiteConfig.BLAST then
                    if other.isKing then
                        local isHeld = other.Unit:IsCrippled()
                        score += AI.DYNAMITE_KING_VALUE * (isHeld and AI.DYNAMITE_HELD_SCALE or 1) * other.Chance
                    else
                        score += AI.DYNAMITE_SUMMON_VALUE * other.Chance
                    end
                elseif other.isKing and distance <= DynamiteConfig.BLAST + 1 then
                    -- He can't step into the blast, so it still closes that side off
                    score += AI.DYNAMITE_BLOCK_VALUE
                end
            end

            score += match.Random:NextNumber() * AI.JITTER

            if score >= AI.MIN_DYNAMITE and (not best or score > best.Score) then
                best = {Column = column, Row = row, Score = score}
            end
        end
    end

    return best
end

-- Lit and blown up by the match, exactly like a Dynamiter Pawn's
function GunslingerBoss:ThrowDynamite(tile)
    local match = self.Match

    table.insert(match.Dynamite, {Id = match.NextDynamiteId, Column = tile.Column, Row = tile.Row, Turn = match.Turn})
    match.NextDynamiteId += 1

    self.DynamiteReadyTurn = match.Turn + Config.Dynamite.COOLDOWN + 1
    self:SendEffect("Dynamite", {Column = tile.Column, Row = tile.Row})
    match:SendDynamite()
    self:Announce("Dynamite")
end

--HIGH NOON--

-- Cast once he's done for the turn, so the marked Kings get a turn to answer before his guns hit harder
function GunslingerBoss:CastHighNoon()
    local match = self.Match
    if match.Turn < self.HighNoonReadyTurn or self.Ammo.Revolver + self.Ammo.Rifle < AI.MIN_MARK_AMMO then return end

    local king = self.King
    local near = {}

    for _, target in ipairs((self:GetTargets())) do
        local distance = BoardRules.GetDistance(king.Column, king.Row, target.Column, target.Row)

        if target.isKing and not target.Unit.isImmune and distance <= AI.MARK_RANGE then
            table.insert(near, target.Unit)
        end
    end

    if #near == 0 then return end

    -- The weakest first
    table.sort(near, function(a, b)
        return a.Health < b.Health
    end)

    for index = 1, math.min(#near, Config.HighNoon.TARGETS) do
        near[index].HighNoonTurns = Config.HighNoon.TURNS
    end

    self.HighNoonReadyTurn = match.Turn + Config.HighNoon.COOLDOWN + 1
    self:SendEffect("High Noon", {})
    self:Announce("High Noon")
end

function GunslingerBoss:TickHighNoon()
    for _, side in ipairs(self.Match:GetTeamSides("White")) do
        side.King.HighNoonTurns = math.max(side.King.HighNoonTurns - 1, 0)
    end
end

--TURN--

-- The best thing to do from a tile: a shot, a reload, the lasso or dynamite
function GunslingerBoss:GetBestAction(column, row, targets, byTile)
    local match = self.Match
    local best = nil

    local function Consider(score, cast)
        score *= match.Random:NextNumber(1 - AI.JITTER, 1 + AI.JITTER)

        if score > 0 and (not best or score > best.Score) then
            best = {Score = score, Cast = cast}
        end
    end

    for _, name in ipairs(WEAPON_ORDER) do
        local shot = self:GetBestShot(name, column, row, targets, byTile)

        if shot then
            Consider(shot.Score, function()
                self:Fire(name, shot.Aim)
            end)
        end
    end

    Consider(self:GetReloadScore(), function()
        self:Reload()
    end)

    local lasso = self:GetBestLasso(column, row, targets)

    if lasso then
        Consider(lasso.Score, function()
            self:CastLasso(lasso.Unit)
        end)
    end

    local dynamite = self:GetBestDynamite(targets, byTile)

    if dynamite then
        Consider(dynamite.Score, function()
            self:ThrowDynamite(dynamite)
        end)
    end

    return best
end

-- How good a tile is to end up on, whatever he does there
function GunslingerBoss:ScoreTile(context, column, row, targets)
    local match = self.Match
    local king = self.King
    local isStaying = column == king.Column and row == king.Row
    local distance = GetNearestKingDistance(targets, column, row)
    local score = -AIBoard.GetDanger(context, column, row, king) * AI.CAUTION

    if distance then
        score -= math.abs(distance - AI.DISTANCE) * AI.DISTANCE_COST

        if distance <= 1 then
            score -= AI.CLOSE_COST
        end
    end

    if isStaying then
        score -= AI.STAY_COST
    end

    return score + match.Random:NextNumber() * AI.JITTER
end

-- What hauling the tethered King to the tile he's leaving is worth
function GunslingerBoss:GetDragScore()
    local unit = self.Tether and self.Tether.Unit
    if not unit then return 0 end

    local match = self.Match
    local score = AI.DRAG_VALUE + (unit.Health <= Config.Lasso.DRAG_DAMAGE and AI.KILL_VALUE or 0)

    -- Not out of a blast about to go off
    if match:IsBlastTile(unit.Column, unit.Row) and not match:IsBlastTile(self.King.Column, self.King.Row) then
        score -= AI.RESCUE_COST
    end

    return score
end

-- Picks the tile that sets up the best turn. Lassoing before he rides off drags the King along straight away
function GunslingerBoss:ChoosePlan()
    local match = self.Match
    local king = self.King
    local context = AIBoard.BuildContext(match)
    local from = {Column = king.Column, Row = king.Row}
    local options = {from}

    if not match:IsMoveBlocked(king) then
        local function IsBlocked(column, row)
            return match:IsOccupied(column, row)
        end

        for _, move in ipairs(PieceRules.GetMoves(MOUNT, king.Team, king.Column, king.Row, IsBlocked)) do
            if match:CanEnemyStand(king.Column, king.Row, move.Column, move.Row) then
                table.insert(options, move)
            end
        end
    end

    local lasso = self:GetBestLasso(king.Column, king.Row, (self:GetTargets()))
    local best = nil

    for index, tile in ipairs(options) do
        local isMoving = index > 1
        local targets, byTile = self:GetTargets(isMoving and from or nil)
        local score = self:ScoreTile(context, tile.Column, tile.Row, targets)

        if isMoving then
            score += self:GetDragScore()
        end

        local action = self:GetBestAction(tile.Column, tile.Row, targets, byTile)
        local total = score + (action and action.Score or 0)

        if not best or total > best.Score then
            best = {Tile = tile, Score = total}
        end

        if lasso and isMoving and score + lasso.Score + AI.DRAG_VALUE > best.Score then
            best = {Tile = tile, Score = score + lasso.Score + AI.DRAG_VALUE, Lasso = lasso}
        end
    end

    return best
end

function GunslingerBoss:MoveTo(tile)
    local match = self.Match
    local king = self.King
    local fromColumn, fromRow = king.Column, king.Row
    if tile.Column == fromColumn and tile.Row == fromRow then return end

    if not match:InterceptWhite(king, tile.Column, tile.Row) then
        king.Column, king.Row = tile.Column, tile.Row
        match:SendAll("PieceMoved", king.Id, king.Column, king.Row)
        match:OnUnitMoved(king)
    end

    -- A trap can finish him on the way
    if not self:IsKingAlive() or king.Column == fromColumn and king.Row == fromRow then return end

    self:Drag(fromColumn, fromRow)
end

function GunslingerBoss:TakeTurn()
    local match = self.Match
    local king = self.King

    self.canHitKingTile = match.Random:NextNumber() < DynamiteConfig.ON_KING_CHANCE

    local plan = self:ChoosePlan()

    if plan.Lasso then
        self:CastLasso(plan.Lasso.Unit)
        self:MoveTo(plan.Tile)
        return
    end

    self:MoveTo(plan.Tile)
    if not self:IsKingAlive() or king:IsStunned() or not match:HasStandingKing() then return end

    -- Looked at again from where he ended up, since dragging a King changes the lines
    local targets, byTile = self:GetTargets()
    local action = self:GetBestAction(king.Column, king.Row, targets, byTile)

    if action then
        action.Cast()
    end
end

-- Before the other enemies plan
function GunslingerBoss:OnEnemyTurn(match)
    if not self:IsKingAlive() then return end

    -- The enemy AI never moves him
    self.King.isResting = true
    self:UpdateTether()

    local canAct = not self.King:IsStunned() and match:HasStandingKing()

    if canAct then
        self:TakeTurn()
    end

    self:TickHighNoon()

    if canAct and self:IsKingAlive() and not self.King:IsStunned() and match:HasStandingKing() then
        self:CastHighNoon()
    end
end

-- Nothing of his outlives him
function GunslingerBoss:OnPieceKilled(match, piece)
    if piece ~= self.King then return end

    self:RemoveTether()

    for _, side in ipairs(match:GetTeamSides("White")) do
        side.King.HighNoonTurns = 0
    end

    match.Dynamite = {}
    match:SendDynamite()
end

return GunslingerBoss
