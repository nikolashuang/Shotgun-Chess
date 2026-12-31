local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local PieceRigClass = require(script.Parent.Parent.UI.PieceRigClass)
local SoundController = require(script.Parent.SoundController)
local SpeedController = require(script.Parent.SpeedController)

-- Seconds a sweep waits, so deaths and shots still playing get to finish
local SWEEP_DELAY = 2

local board = nil
local pieces = {}
-- Rigs of killed pieces still playing their death, so a new battle can sweep them up
local dyingRigs = {}

local PieceController = {}

-- Siege co-op: Kings who fall stay where they are until revived, rather than dying off the board
PieceController.KeepFallenKings = false

function PieceController.Add(id, pieceType, team, column, row, health, maxHealth, shotgunName, _isTeammates, className, damage)
    -- Sniper Bishops on the right edge aim left, across the path
    local spriteType = pieceType == "SniperBishop" and column > 1 and "SniperBishopAimLeft" or pieceType
    local rig = PieceRigClass.new(board, spriteType, team, className)
    rig:SetTile(column, row)
    rig:SetHealth(health, maxHealth)
    rig.Sprite:Play("Hop")

    pieces[id] = {
        Id = id,
        Type = pieceType,
        Team = team,
        Rig = rig,
        -- What its attacks deal, bonuses included; Kings fight with ShotgunName instead
        Damage = damage,
        ShotgunName = shotgunName,
        ClassName = className,
        GuardShield = rig.GuardShield,
    }
end

function PieceController.Move(id, column, row)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:HopTo(column, row)
end

-- Only the players' own Kings (always White in co-op); a boss King dies like any piece
local function StaysDowned(piece)
    return PieceController.KeepFallenKings and piece.Type == "King" and piece.Team == "White"
end

-- death (optional) is how a kill goes: {Style, To} from the dev classes (see PieceDeaths)
function PieceController.ApplyDamage(id, health, death)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetHealth(health)

    if health > 0 then
        piece.Rig:BreakGuardShield()
        piece.Rig.Sprite:Play("Hit")
        SoundController.Play("PieceHurt")
        piece.Rig:ShowHealth()
        piece.Rig:HideHealth()
        return
    end

    -- The hit can land after he's already down, since shots and lunges take a moment to arrive
    if StaysDowned(piece) then
        piece.Rig:SetDowned(true)
        return
    end

    if typeof(death) == "table" then
        piece.Rig.Death = death
    end
    PieceController.Remove(id)
end

function PieceController.Remove(id)
    local piece = pieces[id]
    if not piece then return end

    pieces[id] = nil
    dyingRigs[piece.Rig] = true
    piece.Rig:Die()
end

-- Healing raises the bar without the hit flash and plays the green burst
function PieceController.Heal(id, health, maxHealth, isSilent)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetHealth(health, maxHealth)
    piece.Rig:ShowHealth()
    piece.Rig:HideHealth()
    piece.Rig:PlayHeal(isSilent)
end

-- The attacker lunges at the target and returns to its tile
-- Survivors flash like any hit, killed pieces are knocked over and crumble
-- isCapture: the attacker takes the killed piece's square instead of returning (summoned pieces)
function PieceController.Attack(attackerId, targetId, health, isCapture)
    local attacker = pieces[attackerId]

    if not attacker then
        PieceController.ApplyDamage(targetId, health)
        return
    end

    PieceController.Strike(attacker.Rig, targetId, health, isCapture)
end

-- The same attack from a rig, since the player's own King isn't one of the pieces (Classic's Stomp)
function PieceController.Strike(attackerRig, targetId, health, isCapture)
    local target = pieces[targetId]
    if not target then return end

    if health > 0 or StaysDowned(target) then
        attackerRig:Lunge(target.Rig.Column, target.Rig.Row, function()
            PieceController.ApplyDamage(targetId, health)
        end)
        return
    end

    pieces[targetId] = nil
    dyingRigs[target.Rig] = true

    local direction = target.Rig.Column < attackerRig.Column and -1 or 1

    local targetColumn, targetRow = target.Rig.Column, target.Rig.Row

    attackerRig:Lunge(targetColumn, targetRow, function()
        target.Rig:SetHealth(health)
        target.Rig:KnockOver(direction)

        -- Lunge hops back to the rig's tile, so changing it lands the attacker on the captured square
        if isCapture then
            attackerRig.Column = targetColumn
            attackerRig.Row = targetRow
        end
    end)
end

-- Swaps the piece's rig for its new type once it lands on the back row
function PieceController.Promote(id, pieceType, health, maxHealth, damage)
    local piece = pieces[id]
    if not piece then return end

    piece.Type = pieceType
    piece.Damage = damage
    local oldRig = piece.Rig

    oldRig:WhenSettled(function()
        if piece.Rig ~= oldRig or pieces[id] ~= piece then return end

        local rig = PieceRigClass.new(board, pieceType, piece.Team)
        rig:SetTile(oldRig.Column, oldRig.Row)
        rig:SetHealth(health, maxHealth)
        rig.Sprite:Play("Hop")
        rig:ShowHealth()
        rig:HideHealth()

        rig:SetMarked(piece.isMarked == true)

        if piece.StunKind then
            rig:SetStunned(true, piece.StunKind)
        end

        if piece.isUndead then
            rig:SetUndead()
        end

        if piece.StatusTurns then
            rig:SetStatus(piece.StatusTurns, true)
        end

        piece.Rig = rig
        oldRig:Destroy()
    end)
end

function PieceController.SetStunned(id, isStunned, kind)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetStunned(isStunned, kind)
    piece.StunKind = isStunned and (kind or "Stars") or nil
end

-- turns has the turns left of each status
function PieceController.SetStatus(id, turns)
    local piece = pieces[id]
    if not piece then return end

    piece.StatusTurns = turns
    piece.Rig:SetStatus(turns)
end

-- Keeps the Bandit boss's clones showing his health, with nothing to see happen; also the Practice Sandbox's Set Health
function PieceController.SetHealth(id, health, maxHealth)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetHealth(health, maxHealth)
end

function PieceController.SetShield(id, amount)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetShield(amount)
end

function PieceController.SetGuardShield(id, amount, isSilent)
    local piece = pieces[id]
    if not piece then return end

    piece.GuardShield = amount
    piece.Rig:SetGuardShield(amount, isSilent)
end

function PieceController.SetHidden(id, isHidden)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetHidden(isHidden)
end

-- Siege co-op: a King downed where he fell; health is what he gets back up with when revived
function PieceController.SetDowned(id, isDowned, health)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetDowned(isDowned)
    if not isDowned and health then
        piece.Rig:SetHealth(health)
        piece.Rig:PlayHeal()
    end
end

function PieceController.SetStealthed(id, isStealthed)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetStealthed(isStealthed)
end

-- Raised by the Reaper boss
function PieceController.SetUndead(id)
    local piece = pieces[id]
    if not piece then return end

    piece.isUndead = true
    piece.Rig:SetUndead()
end

-- The Reaper boss's Soul Bar, over his health bar
function PieceController.SetSoulBar(id, points, maxPoints)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetSoulBar(points, maxPoints)
end

-- Bullets left in the Gunslinger boss's guns ({Revolver, Rifle}), for his info card
function PieceController.SetAmmo(id, ammo)
    local piece = pieces[id]
    if not piece then return end

    piece.Ammo = ammo
end

-- How much a boss's attacks have grown with the party, for his info card
function PieceController.SetBossScale(id, scale)
    local piece = pieces[id]
    if not piece then return end

    piece.BossScale = scale
end

function PieceController.SetMarked(id, isMarked)
    local piece = pieces[id]
    if not piece then return end

    piece.Rig:SetMarked(isMarked)
    piece.isMarked = isMarked
end

-- Piece id -> arrow tint for every piece showing an arrow
local arrows = {}

-- Shows arrows on exactly the pieces in newArrows ({[id] = color}) and hides the rest
function PieceController.SetArrows(newArrows)
    for id in pairs(arrows) do
        local piece = pieces[id]

        if piece and not newArrows[id] then
            piece.Rig:SetArrow(false)
        end
    end

    for id, color in pairs(newArrows) do
        local piece = pieces[id]

        if piece and arrows[id] ~= color then
            piece.Rig:SetArrow(true, color)
        end
    end

    arrows = table.clone(newArrows)
end

function PieceController.Get(id)
    return pieces[id]
end

-- A Prowler Rook in Stealth isn't seen on his tile: the player aims, steps and hovers as if it were empty, and the
-- server decides what a shot or command there actually hits
function PieceController.GetAt(column, row)
    for _, piece in pairs(pieces) do
        if not piece.Rig.isStealthed and PieceRules.CoversTile(piece.Type, piece.Rig.Column, piece.Rig.Row, column, row) then return piece end
    end

    return nil
end

function PieceController.GetTeamPieces(team)
    local teamPieces = {}

    for _, piece in pairs(pieces) do
        if piece.Team == team then
            table.insert(teamPieces, piece)
        end
    end

    return teamPieces
end

-- Takes every leftover rig off the board: any that isn't the player's own King or a piece the server still has
-- (aliveIds). Co-op Kings are left alone, since a downed one isn't among the server's pieces
function PieceController.Sweep(aliveIds, kingRig)
    local leftovers = PieceRigClass.GetRigs()
    local gone = {}

    if kingRig then
        leftovers[kingRig] = nil
    end

    for id, piece in pairs(pieces) do
        if table.find(aliveIds, id) or (piece.Type == "King" and piece.Team == "White") then
            leftovers[piece.Rig] = nil
        else
            gone[id] = piece
        end
    end

    task.delay(SpeedController.Scale(SWEEP_DELAY), function()
        for id, piece in pairs(gone) do
            if pieces[id] == piece then
                pieces[id] = nil
            end
        end

        for rig in pairs(leftovers) do
            dyingRigs[rig] = nil
            rig:Destroy()
        end
    end)
end

function PieceController.Clear()
    for _, piece in pairs(pieces) do
        piece.Rig:Destroy()
    end

    -- A kill cut short by the battle ending (the attacker's lunge never landed) would leave its victim behind
    for rig in pairs(dyingRigs) do
        rig:Destroy()
    end

    pieces = {}
    dyingRigs = {}
    arrows = {}
end

local init = false
function PieceController.Init(boardFrame)
    if init then return end
    init = true

    board = boardFrame
end

return PieceController
