local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local BoardController = require(script.Parent.BoardController)
local PieceController = require(script.Parent.PieceController)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local NAMES = {
    FallenKnight = "Fallen Knight",
    FallenPawn = "Fallen Pawn",
    SniperBishop = "Sniper Bishop",
}

local MOVES = {
    Pawn = "Steps forward, strikes diagonally",
    Knight = "Jumps in an L, over pieces",
    Bishop = "Slides diagonally",
    Rook = "Slides in straight lines",
    Queen = "Slides in any direction",
    King = "Steps 1 tile, fires a shotgun",
    FallenKnight = "Moves like a King and a Knight",
    FallenPawn = "Steps forward, strikes diagonally",
    Necromancer = "Slides like a Rook, raises the fallen",
    SniperBishop = "Never moves, shoots marked tiles",
    Ghost = "Up to 2 tiles straight, through walls",
    Zombie = "Steps 1 tile every other turn",
}

local SUMMONS = {"Pawn", "Knight", "Bishop", "Rook", "Queen"}

local card = nil
local title = nil
local swapLabel = nil
local lines = {}
-- "Enemy" shows the hovered enemy; "Yours" shows the King's gun and summons
local view = "Enemy"
local state = nil
local shownKey = nil

-- The HUD's info card under the energy bar
local InfoCardController = {}

local function FormatNumber(value)
    return value % 1 == 0 and string.format("%d", value) or string.format("%.1f", value)
end

-- Damage at each tile of range, close to far, as the server works it out
local function GetGunDamage(shotgunName, className, bonus)
    local weapon = ShotgunRules.GetWeapon(shotgunName, className)
    if not weapon then return "" end

    local damages = {}

    for distance = ShotgunConfig.MIN_RANGE, weapon.MaxRange do
        table.insert(damages, FormatNumber(ShotgunRules.GetDamage(distance, weapon) * weapon.Blasts + bonus))
    end

    local text = string.format("%s: %s", weapon.DisplayName, table.concat(damages, " / "))

    if weapon.Knife then
        text ..= string.format("  Knife %s", FormatNumber(weapon.Knife.Damage + bonus))
    end

    return text
end

local function SetLines(newTitle, newLines)
    title.Text = newTitle

    for i, line in ipairs(lines) do
        line.Text = newLines[i] or ""
    end
end

local function ShowYours()
    if not state or not state.Shotgun then
        SetLines("Your Gun and Summons", {})
        return
    end

    local damageBonus = state.DamageBonus or 0
    local summonDamage = state.SummonDamageBonus or 0
    local summonHealth = state.SummonHealthBonus or 0
    local damages = {}

    for _, pieceType in ipairs(SUMMONS) do
        table.insert(damages, string.format("%s %d", pieceType, PieceConfig.Damage[pieceType] + summonDamage))
    end

    SetLines("Your Gun and Summons", {
        GetGunDamage(state.Shotgun, state.Class, damageBonus) .. " dmg",
        string.format("Summons: %+d damage, %+d health", summonDamage, summonHealth),
        table.concat(damages, "  ", 1, 3),
        table.concat(damages, "  ", 4, 5),
    })
end

local function GetHoveredEnemy()
    local tile = BoardController.GetHoveredTile()
    local piece = tile and PieceController.GetAt(tile.Column, tile.Row)

    if piece and piece.Team == "Black" then return piece end

    return nil
end

local function ShowEnemy(piece)
    if not piece then
        SetLines("Enemy", {"Hover an enemy to see it"})
        return
    end

    local rig = piece.Rig
    local health = string.format("Health %s/%d", FormatNumber(rig.Health or 0), rig.MaxHealth or 0)

    if (rig.Shield or 0) > 0 then
        health ..= string.format("  +%d shield", rig.Shield)
    end

    local damage

    if piece.Type == "King" then
        damage = GetGunDamage(piece.ShotgunName or ShotgunConfig.ENEMY_KING, piece.ClassName, 0) .. " dmg"
    elseif piece.Type == "SniperBishop" then
        damage = string.format("Damage %d per marked tile", ExpeditionConfig.Exclusives.DeadmanWalking.SNIPER_DAMAGE)
    else
        damage = string.format("Damage %d", piece.Damage or PieceConfig.Damage[piece.Type] or 0)
    end

    local name = NAMES[piece.Type] or piece.Type

    if piece.Type == "King" and piece.ClassName then
        name = string.format("%s King", piece.ClassName == "Outlaw" and "Bandit" or piece.ClassName)
    end

    SetLines(name, {health, damage, MOVES[piece.Type] or ""})
end

-- Redraws only when what the card shows has changed
local function Refresh()
    if not card.Visible then return end

    local key

    if view == "Yours" then
        key = "Yours"
    else
        local piece = GetHoveredEnemy()
        key = piece and string.format("%s:%s:%s:%s", piece.Id, piece.Type, tostring(piece.Rig.Health), tostring(piece.Rig.Shield)) or "None"
    end

    if key == shownKey then return end
    shownKey = key

    if view == "Yours" then
        ShowYours()
    else
        ShowEnemy(GetHoveredEnemy())
    end
end

local function Swap()
    view = view == "Enemy" and "Yours" or "Enemy"
    swapLabel.Text = view == "Enemy" and "Yours" or "Enemy"
    shownKey = nil
    Refresh()
end

local init = false
function InfoCardController.Init()
    if init then return end
    init = true

    local root = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD"):WaitForChild("Root")

    -- Missing from HUDs that haven't been updated yet (the Duels place)
    card = root:FindFirstChild("InfoCard")
    if not card then return end

    title = card:WaitForChild("Title")
    local swapButton = card:WaitForChild("SwapButton")
    swapLabel = swapButton:WaitForChild("Label")

    for i = 1, 4 do
        lines[i] = card:WaitForChild("Line" .. i)
    end

    swapButton.Activated:Connect(Swap)
    swapLabel.Text = "Yours"

    BoardRemote.OnClientEvent:Connect(function(action, ...)
        if action == "TurnState" then
            state = ...
            -- Gun or bonuses can change mid-fight (the Altar, upgrades), so the Yours view redraws
            if view == "Yours" then
                shownKey = nil
            end
        end
    end)

    RunService.Heartbeat:Connect(Refresh)
end

return InfoCardController
