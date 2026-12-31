local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Combat.CombatConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local PieceRigClass = require(script.Parent.Parent.UI.PieceRigClass)
local BoardGridController = require(script.Parent.BoardGridController)
local PieceController = require(script.Parent.PieceController)
local AbilityController = require(script.Parent.AbilityController)
local BoardEffectsController = require(script.Parent.BoardEffectsController)
local HonoredEffectsController = require(script.Parent.HonoredEffectsController)
local DisgracedEffectsController = require(script.Parent.DisgracedEffectsController)
local RoninEffectsController = require(script.Parent.RoninEffectsController)
local RoninRules = require(ReplicatedStorage.Shared.Combat.RoninRules)
local MonarchEffectsController = require(script.Parent.MonarchEffectsController)
local ReaperEffectsController = require(script.Parent.ReaperEffectsController)
local BanditEffectsController = require(script.Parent.BanditEffectsController)
local HunterEffectsController = require(script.Parent.HunterEffectsController)
local GunslingerEffectsController = require(script.Parent.GunslingerEffectsController)
local GraveEffectsController = require(script.Parent.GraveEffectsController)
local BoardSkinController = require(script.Parent.BoardSkinController)
local LegendaryBoardController = require(script.Parent.LegendaryBoardController)
local ShotgunController = require(script.Parent.ShotgunController)
local GunEffects = require(script.Parent.Parent.UI.GunEffects)
local SummonPanelController = require(script.Parent.SummonPanelController)
local CombatHudController = require(script.Parent.CombatHudController)
local SpeedController = require(script.Parent.SpeedController)
local TerrainController = require(script.Parent.TerrainController)
local PromotionController = require(script.Parent.PromotionController)
local SandboxController = require(script.Parent.SandboxController)
local SoundController = require(script.Parent.SoundController)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local ActionCost = CombatConfig.ActionCost
local HuntingStrikeConfig = ClassConfig.Classes.Hunter.HuntingStrike
local QuickdrawConfig = ClassConfig.Classes.Gunslinger.Quickdraw
local HighNoonConfig = ClassConfig.Classes.Gunslinger.HighNoon
local SIDEARMS = {Revolver = QuickdrawConfig, Rifle = HighNoonConfig}
local OutlawConfig = ClassConfig.Classes.Outlaw
local ClassicConfig = ClassConfig.Classes.Classic
local RoninConfig = ClassConfig.Classes.Ronin

-- Seconds between the blasts of a multi-blast shotgun
local BLAST_INTERVAL = 0.18

local SUMMON_COLOR = Color3.fromHex("F1D4AC")
-- Practice Sandbox's Remove tool marks the piece it would clear
local REMOVE_COLOR = Color3.fromHex("C8644F")
local SELECT_COLOR = Color3.fromHex("F1D4AC")
local ATTACK_COLOR = Color3.fromHex("C8644F")
-- Light fill so moves stand out on both tile colors; the King's steps and commanded pieces look the same
local COMMAND_MOVE_COLOR = Color3.fromHex("E9E3D6")
local COMMAND_OUTLINE_COLOR = Color3.fromHex("332A35")
local MOVE_OUTLINE_COLOR = Color3.fromHex("F1D4AC")
-- Move tiles an enemy could attack on its next turn (hidden in Elite Expeditions)
local THREAT_COLOR = Color3.fromRGB(220, 60, 60)

-- In pixels
local MOVE_OUTLINE_THICKNESS = 2
local MOVE_OUTLINE_INSET = 3

-- Thicker border on the highlighted tile under the cursor, with a dark inner line so it shows on any fill
local HOVER_COLOR = Color3.fromHex("F1D4AC")
local HOVER_INNER_COLOR = Color3.fromHex("332A35")
local HOVER_THICKNESS = 3

-- Arrow tint over allies being commanded
local ALLY_ARROW_COLOR = Color3.new(1, 1, 1)

local board = nil
local actionPanel = nil
local kingRig = nil
local kingColumn = nil
local kingRow = nil
local previewTiles = {}

local turnState = nil
local commandPieceId = nil
local hoveredRig = nil
local hoveredTile = nil
local hoverOutline = nil
-- Piece id -> damage about to be dealt, from the shotgun's aim and from the commanded piece
local shotDamage = {}
local commandDamage = {}
local previewedDamage = {}
-- The same for hits a Guard Pawn's shield will take, marked on its blue bar
local shotGuardDamage = {}
local commandGuardDamage = {}
local previewedGuardDamage = {}

local BoardController = {}

local function GetTile(column, row)
    return board:FindFirstChild(BoardRules.GetTileName(column, row))
end

-- Regional Encounter walls block like pieces
local function IsOccupied(column, row)
    if column == kingColumn and row == kingRow then return true end
    if TerrainController.IsWall(column, row) then return true end

    return PieceController.GetAt(column, row) ~= nil
end

-- Lit dynamite keeps the King from walking into a blast area, though he can always walk out of one
local function IsBlastBlocked(column, row)
    return BoardEffectsController.IsBlastTile(column, row) and not BoardEffectsController.IsBlastTile(kingColumn, kingRow)
end

-- Siege: the Light Barriers the King walks through to reach this tile, or nil
local function GetPassedGates(column, row)
    if not BoardRules.IsOnBoard(column, row) then return nil end

    return SiegeConfig.GetPassThrough(kingColumn, kingRow, column, row, function(checkColumn, checkRow)
        local piece = PieceController.GetAt(checkColumn, checkRow)
        return piece and piece.Type
    end)
end

local function IsPassThrough(column, row)
    return GetPassedGates(column, row) ~= nil
end

-- Assimilate's movement carries the King through Light Barriers; he still can't stop on one
local function IsAssimilateBlocked(column, row)
    local blocker = PieceController.GetAt(column, row)
    if blocker and SiegeConfig.IsPassable(blocker.Type) then return false end

    return IsOccupied(column, row)
end

local function CanKingStep(column, row)
    if not BoardRules.IsValidKingMove(kingColumn, kingRow, column, row) and not IsPassThrough(column, row) then return false end
    if IsOccupied(column, row) then return false end
    if IsBlastBlocked(column, row) then return false end
    if DisgracedEffectsController.IsIntimidated("White", kingColumn, kingRow) then return false end

    return TerrainController.CanKingEnter(kingColumn, kingRow, column, row)
end

-- Whether an enemy could attack the King next turn if he stepped onto this tile: piece captures, and enemy Kings'
-- shotguns aimed straight at it. Stunned enemies sit out their next turn
local function IsThreatened(column, row)
    local function IsTarget(checkColumn, checkRow)
        return checkColumn == column and checkRow == row
    end

    -- The King has left his tile and stands on the new one
    local function IsBlocked(checkColumn, checkRow)
        if IsTarget(checkColumn, checkRow) then return true end
        if checkColumn == kingColumn and checkRow == kingRow then return false end
        if TerrainController.IsWall(checkColumn, checkRow) then return true end

        return PieceController.GetAt(checkColumn, checkRow) ~= nil
    end

    local function IsWhiteBlocking(checkColumn, checkRow)
        if IsTarget(checkColumn, checkRow) then return true end
        if checkColumn == kingColumn and checkRow == kingRow then return false end

        local piece = PieceController.GetAt(checkColumn, checkRow)
        return piece ~= nil and piece.Team == "White"
    end

    for _, piece in pairs(PieceController.GetTeamPieces("Black")) do
        if piece.StunKind then continue end

        local pieceColumn, pieceRow = piece.Rig.Column, piece.Rig.Row

        if piece.Type == "King" then
            local weapon = ShotgunRules.GetWeapon(piece.ShotgunName or ShotgunConfig.ENEMY_KING)

            if weapon and BoardRules.GetDistance(pieceColumn, pieceRow, column, row) <= weapon.MaxRange then
                local _, hitTiles = ShotgunRules.GetFireResult(pieceColumn, pieceRow, column - 0.5, row - 0.5, weapon, "Normal", IsWhiteBlocking)

                for _, tile in pairs(hitTiles or {}) do
                    if IsTarget(tile.Column, tile.Row) then return true end
                end
            end
        elseif PieceRules.IsValidAttack(piece.Type, piece.Team, pieceColumn, pieceRow, column, row, IsBlocked, IsTarget) then
            return true
        end
    end

    return false
end

local function IsEnemyTile(column, row)
    local piece = PieceController.GetAt(column, row)
    return piece ~= nil and piece.Team ~= "White"
end

local function IsMyTurn()
    return turnState ~= nil and turnState.Phase == "PlayerTurn"
end

local function CanAct(cost, action)
    if not IsMyTurn() then return false end
    -- Siege with the board clear: moving, repairing and items are free and repeatable, everything else is locked
    if turnState.FreePlay then return SiegeConfig.IsFreePlayAction(action) end
    if turnState.UsedActions[action] then return false end

    return turnState.Energy >= cost
end

-- Text over the top of the board: boss Kings calling out abilities, and red warnings for the player
local BOSS_CALL_TIME = 1.6
local BOSS_CALL_FONT = Font.new("rbxasset://fonts/families/Fondamento.json")
local CALL_COLOR = Color3.fromHex("F1D4AC")
local WARNING_COLOR = Color3.fromRGB(220, 60, 60)

local CALL_TOP = 0.12
local CALL_HEIGHT = 0.09
local CALL_PUSH = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local warningLabel = nil
-- Calls still on screen, newest first
local boardCalls = {}

-- The newest call takes the top spot, and the ones still showing move down a line each
local function PushCalls(label)
    local showing = {label}

    for _, call in ipairs(boardCalls) do
        if call.Parent then
            local position = UDim2.fromScale(0.5, CALL_TOP + #showing * CALL_HEIGHT)
            TweenService:Create(call, CALL_PUSH, {Position = position}):Play()
            table.insert(showing, call)
        end
    end

    boardCalls = showing
end

-- A lasting call (isLasting) stays up until HideCall takes it down
local function FadeCall(label)
    local stroke = label:FindFirstChildOfClass("UIStroke")
    local fade = TweenInfo.new(0.4)

    TweenService:Create(label, fade, {TextTransparency = 1}):Play()
    if stroke then
        TweenService:Create(stroke, fade, {Transparency = 1}):Play()
    end
    task.delay(0.4, function()
        label:Destroy()
    end)
end

local function ShowBoardCall(text, color, isLasting)
    local label = Instance.new("TextLabel")
    label.Name = "BossCall"
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.Position = UDim2.fromScale(0.5, CALL_TOP)
    label.Size = UDim2.fromScale(0.8, CALL_HEIGHT)
    label.BackgroundTransparency = 1
    label.FontFace = BOSS_CALL_FONT
    label.TextScaled = true
    label.TextColor3 = color or CALL_COLOR
    label.Text = text
    label.ZIndex = 50

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromHex("1E1820")
    stroke.Thickness = 3
    stroke.Parent = label
    label.Parent = board
    PushCalls(label)

    if not isLasting then
        task.delay(BOSS_CALL_TIME, function()
            FadeCall(label)
        end)
    end

    return label
end

-- Siege announces its waves and respawns in the same spot
BoardController.ShowCall = ShowBoardCall

function BoardController.HideCall(label)
    if label and label.Parent then
        FadeCall(label)
    end
end

-- Repeated clicks replace the warning instead of stacking copies
local function ShowWarning(text)
    if warningLabel then
        warningLabel:Destroy()
    end

    warningLabel = ShowBoardCall(text, WARNING_COLOR)
end

-- CanAct for an actual attempt: tells the player when energy is what's stopping them
-- Gunslinger: the revolver while Quickdraw is selected, the Winchester while High Noon is, else nil (the shotgun)
local function GetDrawnSidearm()
    if not turnState or turnState.Class ~= "Gunslinger" then return nil end

    local selectedAction = actionPanel.SelectedAction
    return selectedAction == "Special" and QuickdrawConfig or selectedAction == "Ultimate" and HighNoonConfig or nil
end

-- Ronin: his katana is out while the Special or Ultimate is selected
local function IsKatanaOut()
    if not turnState or turnState.Class ~= "Ronin" then return false end

    return actionPanel.SelectedAction == "Special" or actionPanel.SelectedAction == "Ultimate"
end

-- The King's outfit: the equipped class's, but with High Noon's Winchester or the katana in his hands it's no longer on
-- his back
local function GetKingOutfit()
    if turnState.Class == "Ronin" and ShotgunController.IsBladeOut() then
        return "RoninDrawn"
    end

    if turnState.Class == "Gunslinger" and GetDrawnSidearm() == HighNoonConfig then
        return "GunslingerDrawn"
    end

    return turnState.Class
end

-- The sidearm the server was last told is out, so other players see it in his hands
local sentSidearm = nil

local function SendDrawnSidearm(drawn)
    local weaponName = drawn == QuickdrawConfig and "Revolver" or drawn == HighNoonConfig and "Rifle" or drawn == RoninConfig.Katana and "Katana" or nil
    if weaponName == sentSidearm then return end

    sentSidearm = weaponName
    BoardRemote:FireServer("DrawSidearm", weaponName)
end

-- A spent shell, or a hot gun to cool (Flame Doll)
local function NeedsReload()
    return turnState.Ammo < turnState.MaxAmmo or (turnState.Heat or 0) > 0
end

local function TryAct(cost, action)
    if CanAct(cost, action) then return true end

    if IsMyTurn() and turnState.FreePlay then
        ShowWarning("Locked between waves")
    elseif IsMyTurn() and not turnState.UsedActions[action] then
        ShowWarning("Not Enough Energy")
    end

    return false
end

-- Assimilate's bonus move is still open after the king's own move
local function IsAssimilating()
    return turnState ~= nil and turnState.Ability ~= nil and turnState.Ability.Assimilate ~= nil
end

-- Artifacts change these: Worn Cleats and the Shackled Doll the step, the Bellowing Trumpet commands
local function GetMoveCost()
    return turnState and turnState.MoveCost or ActionCost.Move
end

-- The Silver Stock (Siege) makes the turn's first shot free
local function GetFireCost()
    return turnState and turnState.FireCost or ActionCost.Fire
end

local function GetCommandCost(fromColumn, fromRow, toColumn, toRow)
    return BoardRules.GetCommandCost(fromColumn, fromRow, toColumn, toRow, turnState and turnState.CommandTilesPerEnergy)
end

-- The King's step costs energy like any action; Assimilate's bonus moves are free
local function CanMove()
    if not IsMyTurn() then return false end
    if turnState.KingCrippled then return false end
    if IsAssimilating() or turnState.FreePlay then return true end

    return not turnState.HasMoved and turnState.Energy >= GetMoveCost()
end

local function SetOverlay(tile, color, transparency)
    local overlay = tile and tile:FindFirstChild("Overlay")
    if not overlay then return end

    overlay.Visible = color ~= nil

    if color then
        overlay.BackgroundColor3 = color
        overlay.BackgroundTransparency = transparency
    end
end

local function GetMoveOutline(tile)
    local outline = tile:FindFirstChild("MoveOutline")

    if not outline then
        local inset = MOVE_OUTLINE_INSET

        outline = Instance.new("Frame")
        outline.Name = "MoveOutline"
        outline.BackgroundTransparency = 1
        outline.Position = UDim2.fromOffset(inset, inset)
        outline.Size = UDim2.new(1, -inset * 2, 1, -inset * 2)
        outline.ZIndex = 2
        outline.Interactable = false
        outline.Visible = false
        outline.Parent = tile

        local stroke = Instance.new("UIStroke")
        stroke.Color = MOVE_OUTLINE_COLOR
        stroke.Thickness = MOVE_OUTLINE_THICKNESS
        stroke.LineJoinMode = Enum.LineJoinMode.Miter
        stroke.Parent = outline
    end

    return outline
end

local function HighlightTile(column, row, color, transparency, isOutlined, outlineColor)
    local tile = GetTile(column, row)
    if not tile then return end

    local outline = GetMoveOutline(tile)
    outline.Visible = isOutlined == true
    outline.UIStroke.Color = outlineColor or MOVE_OUTLINE_COLOR

    SetOverlay(tile, color, transparency)
    table.insert(previewTiles, tile)
end

-- A King move tile, red when an enemy could attack it next turn
local function HighlightKingStep(column, row)
    if not turnState.HideThreats and IsThreatened(column, row) then
        HighlightTile(column, row, THREAT_COLOR, 0.35, true, COMMAND_OUTLINE_COLOR)
    else
        HighlightTile(column, row, COMMAND_MOVE_COLOR, 0.35, true, COMMAND_OUTLINE_COLOR)
    end
end

local function GetHoverOutline()
    if hoverOutline then return hoverOutline end

    hoverOutline = Instance.new("Frame")
    hoverOutline.Name = "HoverOutline"
    hoverOutline.BackgroundTransparency = 1
    hoverOutline.Position = UDim2.fromOffset(HOVER_THICKNESS, HOVER_THICKNESS)
    hoverOutline.Size = UDim2.new(1, -HOVER_THICKNESS * 2, 1, -HOVER_THICKNESS * 2)
    hoverOutline.ZIndex = 3
    hoverOutline.Interactable = false
    hoverOutline.Visible = false

    local stroke = Instance.new("UIStroke")
    stroke.Color = HOVER_COLOR
    stroke.Thickness = HOVER_THICKNESS
    stroke.LineJoinMode = Enum.LineJoinMode.Miter
    stroke.Parent = hoverOutline

    local inner = Instance.new("Frame")
    inner.Name = "Inner"
    inner.BackgroundTransparency = 1
    inner.Position = UDim2.fromOffset(HOVER_THICKNESS, HOVER_THICKNESS)
    inner.Size = UDim2.new(1, -HOVER_THICKNESS * 2, 1, -HOVER_THICKNESS * 2)
    inner.Interactable = false
    inner.Parent = hoverOutline

    local innerStroke = Instance.new("UIStroke")
    innerStroke.Color = HOVER_INNER_COLOR
    innerStroke.Thickness = 1
    innerStroke.LineJoinMode = Enum.LineJoinMode.Miter
    innerStroke.Parent = inner

    return hoverOutline
end

-- Borders the tile under the cursor when it's one of the highlighted choices, so it's clear where a click lands
-- Aiming the shotgun has its own preview, so it's left out
local function UpdateHoverOutline()
    local outline = GetHoverOutline()
    local isChoice = hoveredTile ~= nil and table.find(previewTiles, hoveredTile) ~= nil

    local isAiming = actionPanel.SelectedAction == "Fire"
        or GetDrawnSidearm() ~= nil
        or AbilityController.IsThrowingBolas()
        or AbilityController.GetHonoredAim() ~= nil
        or AbilityController.GetDisgracedAim() ~= nil
        or AbilityController.GetRoninAim() ~= nil

    outline.Visible = isChoice and not isAiming

    if outline.Visible then
        outline.Parent = hoveredTile
    end
end

local function ClearPreview()
    for _, tile in pairs(previewTiles) do
        SetOverlay(tile, nil)
        GetMoveOutline(tile).Visible = false
    end

    previewTiles = {}
end

local function IsSummonTile(column, row)
    if not BoardRules.IsOnBoard(column, row) then return false end
    if BoardRules.GetDistance(kingColumn, kingRow, column, row) > BoardConfig.SUMMON_RANGE then return false end
    if IsOccupied(column, row) then return false end
    if not TerrainController.CanSummonAt(column, row) then return false end

    return true
end

-- Longer commands cost more, so tiles the player can't pay for are left out
local function FilterAffordable(piece, tiles)
    local energy = turnState and turnState.Energy or 0
    local affordable = {}

    for _, tile in pairs(tiles) do
        if GetCommandCost(piece.Rig.Column, piece.Rig.Row, tile.Column, tile.Row) <= energy then
            table.insert(affordable, tile)
        end
    end

    return affordable
end

local function GetCommandMoves(piece)
    if piece.StatusTurns and piece.StatusTurns.Cripple > 0 then return {} end
    -- Too close to a rival Disgraced One to move
    if DisgracedEffectsController.IsIntimidated(piece.Team, piece.Rig.Column, piece.Rig.Row) then return {} end

    -- Siege: summons walk through Light Barriers like the King
    local function GetTypeAt(typeColumn, typeRow)
        local blocker = PieceController.GetAt(typeColumn, typeRow)
        return blocker and blocker.Type
    end

    return FilterAffordable(piece, SiegeConfig.GetSummonMoves(piece.Type, piece.Team, piece.Rig.Column, piece.Rig.Row, IsOccupied, GetTypeAt))
end

local function GetCommandAttacks(piece)
    return FilterAffordable(piece, PieceRules.GetAttacks(piece.Type, piece.Team, piece.Rig.Column, piece.Rig.Row, IsOccupied, IsEnemyTile))
end

-- 2v2: ids of the teammate's summons, which only the teammate can command while they're still in
local teammatePieces = {}

-- The campaign's Fallen Knight fights on his own and Dangerous Payload's cart rolls on its own, so only summoned
-- pieces take commands
local function IsCommandable(piece)
    if piece.Team ~= "White" then return false end
    if piece.Type == "FallenKnight" or piece.Type == "King" or piece.Type == "Payload" or piece.Type == "Altar" then return false end
    if SiegeConfig.IsBarrier(piece.Type) then return false end

    return not teammatePieces[piece.Id]
end

-- Moves and attacks share the Command action; attacks target enemy tiles
local function GetCommandTargets(piece)
    local targets = GetCommandMoves(piece)

    for _, attack in pairs(GetCommandAttacks(piece)) do
        table.insert(targets, attack)
    end

    return targets
end

-- Marks every previewed hit on its target's health bar
local function ApplyDamagePreview()
    local damageById = table.clone(shotDamage)

    for id, damage in pairs(commandDamage) do
        damageById[id] = (damageById[id] or 0) + damage
    end

    for id in pairs(previewedDamage) do
        local piece = PieceController.Get(id)

        if piece and not damageById[id] then
            piece.Rig:SetDamagePreview(0)
        end
    end

    for id, damage in pairs(damageById) do
        local piece = PieceController.Get(id)

        if piece then
            -- A Morale shield soaks up the first hits before health, like on the server
            piece.Rig:SetDamagePreview(math.max(damage - piece.Rig.Shield, 0))
        end
    end

    previewedDamage = damageById

    local guardById = table.clone(shotGuardDamage)

    for guardId, guardDamage in pairs(commandGuardDamage) do
        guardById[guardId] = (guardById[guardId] or 0) + guardDamage
    end

    for guardId in pairs(previewedGuardDamage) do
        local guardPiece = PieceController.Get(guardId)

        if guardPiece and not guardById[guardId] then
            guardPiece.Rig:SetGuardPreview(0)
        end
    end

    for guardId, guardDamage in pairs(guardById) do
        local guardPiece = PieceController.Get(guardId)

        if guardPiece then
            guardPiece.Rig:SetGuardPreview(guardDamage)
        end
    end

    previewedGuardDamage = guardById
end

-- Opportunist (Outlaw): enemies with no ally next to them take extra damage
local function IsIsolated(piece)
    for _, other in pairs(PieceController.GetTeamPieces(piece.Team)) do
        if other ~= piece and BoardRules.GetDistance(piece.Rig.Column, piece.Rig.Row, other.Rig.Column, other.Rig.Row) <= 1 then
            return false
        end
    end

    return true
end

local ScaleDamage = ShotgunRules.ScaleDamage

-- A rival Classic King's Resolve
local function GetReducedDamage(piece, damage)
    if piece.Type ~= "King" then return damage end

    return ClassConfig.ReduceDamage(piece.ClassName, damage)
end

-- Mirrors RoninClass:GetHitDamage, for his three abilities
local function GetRoninDamage(piece, abilityName)
    local cutDamage = ShotgunRules.BoostDamage(RoninConfig[abilityName].Damage + (turnState.DamageBonus or 0), turnState.KingDamageScale)
    cutDamage = RoninRules.ScaleDamage(cutDamage, turnState.Ability.IsWandering)

    return GetReducedDamage(piece, ShotgunRules.ScaleDamage(cutDamage, turnState.AbilityScale))
end

-- Wind Weaver: every turn of bleed the piece will have, dealt at once
local function GetBleedBurst(piece)
    local share = turnState.Ability.IsWandering and RoninConfig.WanderersPath.BleedShare or nil
    local isBoss = piece.Type == "King" and piece.ShotgunName == "None"
    local bleedDamage = ShotgunRules.GetBleedDamage(piece.Rig.MaxHealth, share, isBoss)
    local status = piece.StatusTurns
    local turns = RoninConfig.WindWeaver.BleedTurns

    if status and status.Bleed > 0 then
        turns += status.Bleed
        bleedDamage = math.max(bleedDamage, status.BleedDamage)
    end

    return GetReducedDamage(piece, math.round(turns * bleedDamage * 10) / 10)
end

-- Mirrors MatchClass:Fire's damage; smoke's hit roll isn't shown
local function GetShotDamage(piece, weapon, shotType)
    if RoninConfig[shotType] then return GetRoninDamage(piece, shotType) end

    local column, row = piece.Rig.Column, piece.Rig.Row
    local damage = ShotgunRules.GetHitDamage(weapon, shotType, BoardRules.GetDistance(kingColumn, kingRow, column, row))

    local shotBonus = turnState.NextShotBonus or 0
    shotBonus += turnState.DamageBonus or 0

    -- Damage upgrades raise Opportunist's bonus too
    if turnState.Class == "Outlaw" and IsIsolated(piece) then
        shotBonus += OutlawConfig.Opportunist.Damage + (turnState.DamageBonus or 0)
    end

    -- Every bonus adds to each blast, so the Double Barrel gets it twice
    damage += shotBonus * (shotType == "Knife" and 1 or weapon.Blasts)

    if weapon.Pierces and shotType ~= "Knife" then
        local originX, originY = ShotgunRules.GetKingOrigin(kingColumn, kingRow)
        damage -= ShotgunRules.CountBlockers(originX, originY, column, row, IsEnemyTile) * weapon.PierceDamageLoss
    end

    damage = math.max(damage, 0)

    -- Heavy Slugs loaded for this shot add a share of their own shell's damage
    if turnState.Siege and turnState.Siege.NextSlugs and not ShotgunRules.IsMelee(shotType) then
        damage += SiegeConfig.GetHeavyDamage(damage, turnState.Siege.NextSlugs.Heavy, ShotgunRules.GetAmmoCost(weapon))
    end

    -- Unyielding (Monarch) boosts the King's own hits too, until he attacks
    damage = ShotgunRules.BoostDamage(damage, turnState.KingDamageScale)

    -- Wanderer's Path (Ronin)
    if turnState.Class == "Ronin" then
        damage = RoninRules.ScaleDamage(damage, turnState.Ability.IsWandering)
    end

    return GetReducedDamage(piece, ScaleDamage(damage, turnState.ShotScale))
end

-- The last aim, so the marks can be worked out again when the King's damage changes
local lastHitTiles, lastShotType = nil, nil

local function OnShotPreviewChanged(hitTiles, shotType)
    lastHitTiles, lastShotType = hitTiles, shotType
    shotDamage = {}
    shotGuardDamage = {}

    if hitTiles and turnState and kingColumn then
        local weapon = ShotgunController.GetWeapon()

        for _, tile in pairs(hitTiles) do
            local piece = IsEnemyTile(tile.Column, tile.Row) and PieceController.GetAt(tile.Column, tile.Row)

            -- A Guard Pawn's shield takes hits from in front of it
            if piece and PieceRules.IsShieldBlocked(piece.Type, piece.Team, piece.Rig.Row, kingRow, piece.GuardShield) then
                shotGuardDamage[piece.Id] = GetShotDamage(piece, weapon, shotType)
            elseif piece then
                shotDamage[piece.Id] = GetShotDamage(piece, weapon, shotType) + (shotType == "WindWeaver" and GetBleedBurst(piece) or 0)
            end
        end
    end

    ApplyDamagePreview()
end

-- The commanded piece's attack on the enemy under the cursor
local function UpdateCommandDamage()
    commandDamage = {}
    commandGuardDamage = {}

    local selectedPiece = commandPieceId and PieceController.Get(commandPieceId)
    local column = hoveredTile and hoveredTile:GetAttribute("Column")
    local row = hoveredTile and hoveredTile:GetAttribute("Row")

    if selectedPiece and column and actionPanel.SelectedAction == "Command" and CanAct(ActionCost.Command, "Command") then
        local target = IsEnemyTile(column, row) and PieceController.GetAt(column, row)

        if target then
            -- A Guard Pawn's shield takes the hit from in front of it
            local isGuarded = PieceRules.IsShieldBlocked(target.Type, target.Team, target.Rig.Row, selectedPiece.Rig.Row, target.GuardShield)
            local previews = isGuarded and commandGuardDamage or commandDamage

            for _, attack in pairs(GetCommandAttacks(selectedPiece)) do
                if attack.Column == column and attack.Row == row then
                    -- Unyielding's extra damage on an empowered piece's next attack, worked out by the server
                    local bonus = selectedPiece.StatusTurns and selectedPiece.StatusTurns.Unyielding or 0
                    -- Expedition summon upgrades
                    bonus += turnState.SummonDamageBonus or 0
                    previews[target.Id] = GetReducedDamage(target, ScaleDamage((PieceConfig.Damage[selectedPiece.Type] or 0) + bonus, turnState.SummonScale))
                end
            end
        end
    end

    -- Stomp (Classic) on the enemy under the cursor
    if column and AbilityController.IsStomping(column, row) then
        local stomped = PieceController.GetAt(column, row)
        local stompDamage = ShotgunRules.BoostDamage(ClassicConfig.Stomp.Damage + (turnState.DamageBonus or 0), turnState.KingDamageScale)
        local isStompGuarded = PieceRules.IsShieldBlocked(stomped.Type, stomped.Team, stomped.Rig.Row, kingRow, stomped.GuardShield)
        local stompPreviews = isStompGuarded and commandGuardDamage or commandDamage

        stompPreviews[stomped.Id] = GetReducedDamage(stomped, ScaleDamage(stompDamage, turnState.AbilityScale))
    end

    ApplyDamagePreview()
end

-- Whites out the energy the hovered or selected action is about to spend
local function UpdateEnergyPreview()
    local action = actionPanel.HoveredAction or actionPanel.SelectedAction
    local cost = 0

    if action == "Summon" then
        local pieceType = SummonPanelController.SelectedPiece
        cost = pieceType and SummonPanelController.GetCost(pieceType) or 0
    elseif action == "Command" then
        cost = ActionCost.Command

        -- Once a piece is picked, the tile under the cursor sets the real cost
        local selectedPiece = commandPieceId and PieceController.Get(commandPieceId)
        local column = hoveredTile and hoveredTile:GetAttribute("Column")
        local row = hoveredTile and hoveredTile:GetAttribute("Row")

        if action == actionPanel.SelectedAction and selectedPiece and column then
            for _, target in pairs(GetCommandTargets(selectedPiece)) do
                if target.Column == column and target.Row == row then
                    cost = GetCommandCost(selectedPiece.Rig.Column, selectedPiece.Rig.Row, column, row)
                end
            end
        end
    elseif action == "Reload" then
        cost = turnState and NeedsReload() and ActionCost.Reload or 0
    elseif action == "Special" then
        cost = AbilityController.GetSpecialCost()
    elseif action == "Move" then
        cost = IsAssimilating() and 0 or GetMoveCost()
    elseif action then
        cost = ActionCost[action] or 0
    end

    if action and not CanAct(cost, action) then
        cost = 0
    end

    -- Siege co-op: hovering a downed teammate during a wave shows the energy reviving him takes
    local hoveredPiece = not action and hoveredTile and PieceController.GetAt(hoveredTile:GetAttribute("Column"), hoveredTile:GetAttribute("Row"))
    if hoveredPiece and hoveredPiece.Rig.isDowned and not turnState.IsOut and CanAct(SiegeConfig.REVIVE_COST, "Revive") and not turnState.FreePlay then
        cost = SiegeConfig.REVIVE_COST
    end

    CombatHudController.SetEnergyPreview(cost)
end

-- Arrows point at the commanded piece and the commandable ally under the cursor
local function UpdateArrows()
    local arrows = {}
    local selectedAction = actionPanel.SelectedAction

    if commandPieceId then
        arrows[commandPieceId] = ALLY_ARROW_COLOR
    end

    local hoveredPiece = hoveredTile and PieceController.GetAt(hoveredTile:GetAttribute("Column"), hoveredTile:GetAttribute("Row"))

    if hoveredPiece then
        if IsCommandable(hoveredPiece) and selectedAction == "Command" and CanAct(ActionCost.Command, "Command") then
            arrows[hoveredPiece.Id] = ALLY_ARROW_COLOR
        end
    end

    PieceController.SetArrows(arrows)
    UpdateCommandDamage()
    UpdateEnergyPreview()
end

local function DrawPreview()
    ClearPreview()

    local selectedAction = actionPanel.SelectedAction

    if selectedAction ~= "Summon" then
        SummonPanelController.ClearSelection()
    end

    SummonPanelController.SetOpen(selectedAction == "Summon")

    if selectedAction ~= "Command" then
        commandPieceId = nil
    end

    UpdateArrows()

    -- Gunslinger: selecting Quickdraw or High Noon pulls out the revolver or Winchester, aimed down its own line;
    -- deselecting puts it away for the shotgun
    local drawn = GetDrawnSidearm()
    local isDrawnReady = drawn == QuickdrawConfig and CanAct(ClassConfig.GetSpecialCost(turnState.Class), "Special")
        or drawn == HighNoonConfig and AbilityController.CanUseUltimate()
    local isThrowing = AbilityController.IsThrowingBolas()
    -- Honored One: Repulsion and Max Singularity preview the tiles they hit (Singularity is his Fire, previewed like a shotgun)
    local honoredAim, honoredCharge = AbilityController.GetHonoredAim()
    -- Disgraced One: Global Slash and Flame Arrow preview the tiles they hit
    local disgracedAim = AbilityController.GetDisgracedAim()
    -- Ronin: Tempered Wind and Steel Thrust preview their line, and Wind Weaver its tornado's tiles
    local roninAim = AbilityController.GetRoninAim()
    local isFiring = selectedAction == "Fire" and CanAct(GetFireCost(), "Fire")

    ShotgunController.SetLineAim(isDrawnReady and drawn.Range or nil)
    ShotgunController.SetTileAim(roninAim or disgracedAim or honoredAim)
    ShotgunController.SetAimWeapon(isThrowing and HuntingStrikeConfig.Weapon or nil)
    ShotgunController.SetActive(isDrawnReady or isThrowing or honoredAim ~= nil or disgracedAim ~= nil or roninAim ~= nil or isFiring)
    -- The Ronin's katana comes out the same way, but his cuts aren't aimed or clicked like a gun
    local heldWeapon = IsKatanaOut() and RoninConfig.Katana or drawn
    ShotgunController.SetSidearm(heldWeapon and heldWeapon.Sprite)
    CombatHudController.SetDrawnSidearm(heldWeapon)
    SendDrawnSidearm(heldWeapon)
    if kingRig and turnState then
        kingRig:SetOutfit(GetKingOutfit())
    end

    -- The Honored One never holds a shotgun: aiming, his hand holds Singularity's blue orb or Repulsion's red one
    local isHonored = turnState ~= nil and turnState.Class == "HonoredOne"
    local handOrb = honoredCharge or (isHonored and isFiring and "SingularityCharge") or nil
    -- The Disgraced One holds nothing: his hand is on the HUD, where the gun was
    ShotgunController.SetGunHidden(isHonored or turnState ~= nil and turnState.Class == "DisgracedOne")
    HonoredEffectsController.SetHandOrb(handOrb and ShotgunController.GetGunPivot() or nil, handOrb)

    if not kingColumn then return end

    -- Practice Sandbox: the hovered tile shows where a tool will land, red when it would remove a piece
    local sandboxTool = SandboxController.Tool
    if sandboxTool then
        local column = hoveredTile and hoveredTile:GetAttribute("Column")
        local row = hoveredTile and hoveredTile:GetAttribute("Row")
        if not column or not IsMyTurn() then return end

        if sandboxTool == "Remove" then
            if PieceController.GetAt(column, row) then
                HighlightTile(column, row, REMOVE_COLOR, 0.25, true, REMOVE_COLOR)
            end
        elseif sandboxTool == "Health" then
            if PieceController.GetAt(column, row) or column == kingColumn and row == kingRow then
                HighlightTile(column, row, COMMAND_OUTLINE_COLOR, 0.5, true, COMMAND_OUTLINE_COLOR)
            end
        elseif not IsOccupied(column, row) then
            HighlightTile(column, row, SUMMON_COLOR, 0.5, true, COMMAND_OUTLINE_COLOR)
        end
        return
    end

    -- Moving is an action like the rest: the King's steps only show once Move is picked
    if selectedAction == "Move" then
        if not CanMove() then return end

        -- Assimilate (Reaper) swaps the king's step for another piece's movement
        local moveType = turnState.Ability and turnState.Ability.Assimilate

        if moveType then
            for _, move in pairs(PieceRules.GetMoves(moveType, "White", kingColumn, kingRow, IsAssimilateBlocked)) do
                local isOpen = not IsOccupied(move.Column, move.Row)

                if isOpen and TerrainController.CanKingEnter(kingColumn, kingRow, move.Column, move.Row) and not IsBlastBlocked(move.Column, move.Row) then
                    HighlightKingStep(move.Column, move.Row)
                end
            end
            return
        end

        -- Further out for walking through Siege's Light Barriers
        local reach = SiegeConfig.PASS_GATES + 1
        for columnOffset = -reach, reach do
            for rowOffset = -reach, reach do
                local column = kingColumn + columnOffset
                local row = kingRow + rowOffset

                if CanKingStep(column, row) then
                    HighlightKingStep(column, row)
                end
            end
        end
    elseif selectedAction == "Summon" then
        if not SummonPanelController.SelectedPiece then return end
        if not CanAct(SummonPanelController.GetCost(SummonPanelController.SelectedPiece), "Summon") then return end
        if SummonPanelController.IsMaxed(SummonPanelController.SelectedPiece) then return end

        local range = BoardConfig.SUMMON_RANGE

        for columnOffset = -range, range do
            for rowOffset = -range, range do
                local column = kingColumn + columnOffset
                local row = kingRow + rowOffset

                if IsSummonTile(column, row) then
                    HighlightTile(column, row, SUMMON_COLOR, 0.5, true, COMMAND_OUTLINE_COLOR)
                end
            end
        end
    elseif selectedAction == "Command" then
        if not CanAct(ActionCost.Command, "Command") then return end

        local selectedPiece = commandPieceId and PieceController.Get(commandPieceId)

        if not selectedPiece then
            for _, piece in pairs(PieceController.GetTeamPieces("White")) do
                if IsCommandable(piece) then
                    HighlightTile(piece.Rig.Column, piece.Rig.Row, SELECT_COLOR, 0.65, true)
                end
            end
            return
        end

        HighlightTile(selectedPiece.Rig.Column, selectedPiece.Rig.Row, SELECT_COLOR, 0.35, true)

        for _, move in pairs(GetCommandMoves(selectedPiece)) do
            HighlightTile(move.Column, move.Row, COMMAND_MOVE_COLOR, 0.35, true, COMMAND_OUTLINE_COLOR)
        end

        for _, attack in pairs(GetCommandAttacks(selectedPiece)) do
            HighlightTile(attack.Column, attack.Row, ATTACK_COLOR, 0.3, true)
        end
    elseif selectedAction == "Special" or selectedAction == "Ultimate" then
        AbilityController.DrawPreview(selectedAction)
    end
end

function BoardController.RefreshPreview()
    DrawPreview()
    UpdateHoverOutline()
end

local function OnTileClicked(column, row)
    if not kingColumn then return end
    if not IsMyTurn() then return end

    -- Practice Sandbox: a picked build tool takes the click
    if SandboxController.HandleClick(column, row) then return end
    -- Siege's Repair picks a barrier with the click
    if BoardController.OnTileClick and BoardController.OnTileClick(column, row) then return end

    local selectedAction = actionPanel.SelectedAction

    if selectedAction == "Fire" then
        if not TryAct(GetFireCost(), "Fire") then return end

        local weapon = ShotgunController.GetWeapon()
        local mode = ShotgunController.GetMode()
        local targetX, targetY = ShotgunController.GetMouseBoardPosition()

        if turnState.Ammo < ShotgunRules.GetAmmoCost(weapon, mode) then
            ShowWarning((weapon.IsSlash or weapon.IsSingularity) and "No energy left" or "No Ammo")
            return
        end

        local _, hitTiles, shotType = ShotgunRules.GetFireResult(kingColumn, kingRow, targetX, targetY, weapon, mode, IsEnemyTile)
        if not hitTiles then return end

        -- Minsky's Flame Doll: a Reload cools the gun down
        if turnState.MaxHeat and turnState.Heat >= turnState.MaxHeat and not ShotgunRules.IsMelee(shotType) then
            ShowWarning("Overheated")
            return
        end

        if ShotgunRules.IsMelee(shotType) then
            local hasEnemy = false

            for _, tile in pairs(hitTiles) do
                if IsEnemyTile(tile.Column, tile.Row) then
                    hasEnemy = true
                end
            end

            if not hasEnemy then return end
        end

        BoardRemote:FireServer("Fire", targetX, targetY, mode)
        actionPanel.ClearSelection()
    elseif GetDrawnSidearm() then
        -- Gunslinger: one revolver (Quickdraw) or Winchester (High Noon) bullet down the line;
        -- the gun stays out until its ability is deselected
        local drawn = GetDrawnSidearm()

        if drawn == QuickdrawConfig then
            if not TryAct(ClassConfig.GetSpecialCost(turnState.Class), "Special") then return end

            if turnState.Ability.RevolverBullets <= 0 then
                ShowWarning("No Ammo")
                return
            end
        elseif not AbilityController.CanUseUltimate() then
            return
        end

        local targetX, targetY = ShotgunController.GetMouseBoardPosition()
        if not ShotgunRules.GetPreciseShot(kingColumn, kingRow, targetX, targetY, drawn.Range) then return end

        BoardRemote:FireServer(selectedAction, {X = targetX, Y = targetY})
    elseif selectedAction == "Special" or selectedAction == "Ultimate" then
        AbilityController.OnTileClicked(selectedAction, column, row)
    elseif selectedAction == "Summon" then
        local pieceType = SummonPanelController.SelectedPiece

        if not pieceType then return end
        if not TryAct(SummonPanelController.GetCost(pieceType), "Summon") then return end
        if SummonPanelController.IsMaxed(pieceType) then return end
        if not IsSummonTile(column, row) then return end

        BoardRemote:FireServer("Summon", pieceType, column, row)
        actionPanel.ClearSelection()
    elseif selectedAction == "Command" then
        if not TryAct(ActionCost.Command, "Command") then return end

        local clickedPiece = PieceController.GetAt(column, row)

        if clickedPiece and IsCommandable(clickedPiece) then
            commandPieceId = clickedPiece.Id
            BoardController.RefreshPreview()
            return
        end

        local selectedPiece = commandPieceId and PieceController.Get(commandPieceId)
        if not selectedPiece then return end

        for _, target in pairs(GetCommandTargets(selectedPiece)) do
            if target.Column == column and target.Row == row then
                BoardRemote:FireServer("Command", selectedPiece.Id, column, row)
                actionPanel.ClearSelection()
                return
            end
        end
    elseif selectedAction == "Move" then
        if IsOccupied(column, row) then return end

        local moveType = turnState.Ability and turnState.Ability.Assimilate

        if moveType then
            if not PieceRules.IsValidMove(moveType, "White", kingColumn, kingRow, column, row, IsAssimilateBlocked) then return end
            if not TerrainController.CanKingEnter(kingColumn, kingRow, column, row) then return end
        elseif not CanKingStep(column, row) then
            return
        elseif turnState.HasMoved or not TryAct(GetMoveCost(), "Move") then
            -- Only a click on a step the King could take warns about energy
            return
        end

        BoardRemote:FireServer("Move", column, row)
        actionPanel.ClearSelection()
    end
end

local function GetRigAt(column, row)
    if column == kingColumn and row == kingRow then return kingRig end

    local piece = PieceController.GetAt(column, row)
    return piece and piece.Rig
end

local function SetHoveredRig(rig)
    if hoveredRig == rig then return end

    if hoveredRig then
        hoveredRig:SetHovered(false)
    end

    hoveredRig = rig

    if rig then
        rig:SetHovered(true)
    end
end

local function HoverTile(tile)
    local column = tile:GetAttribute("Column")
    local row = tile:GetAttribute("Row")

    hoveredTile = tile
    SetHoveredRig(GetRigAt(column, row))
    BoardEffectsController.SetHoveredTile(column, row)
    UpdateArrows()

    if AbilityController.WantsHoverRefresh(actionPanel.SelectedAction) or SandboxController.Tool then
        BoardController.RefreshPreview()
    else
        UpdateHoverOutline()
    end
end

-- Touch has no hover, so a tap hovers the tile first; while aiming, the finger drags the shot instead
local function OnTileTouched(tile)
    HoverTile(tile)

    -- ShotgunController picks the finger up itself to drag the aim
    if ShotgunController.IsActive() then return end

    OnTileClicked(tile:GetAttribute("Column"), tile:GetAttribute("Row"))
end

local function BindTile(tile)
    local column = tile:GetAttribute("Column")
    local row = tile:GetAttribute("Row")
    if not column or not row then return end

    tile.MouseEnter:Connect(function()
        HoverTile(tile)
    end)

    tile.MouseLeave:Connect(function()
        if hoveredTile ~= tile then return end

        hoveredTile = nil
        SetHoveredRig(nil)
        BoardEffectsController.SetHoveredTile(nil)
        UpdateArrows()
        UpdateHoverOutline()

        if SandboxController.Tool then
            BoardController.RefreshPreview()
        end
    end)

    tile.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch then
            OnTileTouched(tile)
            return
        end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end

        OnTileClicked(column, row)
    end)
end

local function PlaceKing(column, row)
    -- Siege: Light Barriers' gates swing open as the King passes through them
    for _, tile in ipairs(kingColumn and GetPassedGates(column, row) or {}) do
        local gate = PieceController.GetAt(tile[1], tile[2])

        if gate then
            gate.Rig.Sprite:Play("Swing")
        end
    end

    kingColumn = column
    kingRow = row
    TerrainController.SetKingTile(column, row)

    if not kingRig then
        kingRig = PieceRigClass.new(board, "King", "White", turnState and turnState.Class)
        kingRig:SetHealth(PieceConfig.Health.King, PieceConfig.Health.King)
        ShotgunController.AttachGun(kingRig.Rig)
    end

    kingRig:HopTo(column, row)
    BoardController.RefreshPreview()
end

local function SetKingHidden(isHidden)
    if not kingRig then return end

    kingRig:SetHidden(isHidden)
end

-- The king rig carries over between matches, so nothing from the last one (stun, shield, Stealth Cloth) stays on it
local function ResetKingEffects()
    if not kingRig then return end

    kingRig:SetStunned(false)
    kingRig:SetStatus({}, true)
    TerrainController.SetKingAfflicted(false)
    if kingRig.Shield > 0 then
        kingRig:SetShield(0)
    end
    SetKingHidden(false)
end

-- The server's turn state is the truth for the King's effects; a dead or knocked out King leaves the board (in Siege
-- co-op he stays downed on his tile until revived)
local function SyncKing(state)
    if not kingRig then return end

    if state.IsDowned then
        kingRig:SetDowned(true)
        return
    elseif kingRig.isDowned then
        kingRig:SetDowned(false)
    end

    if state.IsOut or (state.KingHealth or 1) <= 0 then
        kingRig:Die()
        kingRig = nil
        return
    end

    -- Nothing carries past the end of a match
    if state.Phase == "Over" then
        ResetKingEffects()
        return
    end

    local shield = state.KingShield or 0
    if kingRig.Shield ~= shield then
        kingRig:SetShield(shield)
    end
    SetKingHidden(state.KingHidden)
end

-- The Disgraced One's Slash cuts what it kills into a grid
local SLASH_DEATH = {Style = "Grid"}

-- Multi-blast shotguns replay the shot once per blast, each blast dealing an equal share of the damage
local function OnShotFired(pellets, hitTiles, damaged, shotType)
    local weapon = ShotgunController.GetWeapon()
    local blasts = 1

    if shotType == "Spread" or shotType == "PointBlank" then
        blasts = weapon.Blasts
    end

    local damageByTile = {}
    local struckTiles = {}

    for _, result in pairs(damaged) do
        local piece = PieceController.Get(result.Id)

        if piece then
            table.insert(struckTiles, {Column = piece.Rig.Column, Row = piece.Rig.Row})
            damageByTile[BoardRules.GetTileName(piece.Rig.Column, piece.Rig.Row)] = {
                Id = result.Id,
                StartHealth = piece.Rig.Health,
                Health = result.Health,
                KnockColumn = result.KnockColumn,
                KnockRow = result.KnockRow,
                -- How a kill goes: the dev classes' (the Disgraced One's Slash cuts it into a grid)
                Death = result.Death or (shotType == "Slash" and SLASH_DEATH or nil),
                -- Seconds until the hit lands, for abilities that travel (the Honored One's Repulsion)
                Delay = result.Delay,
            }
        end
    end

    for blast = 1, blasts do
        task.delay(SpeedController.Scale((blast - 1) * BLAST_INTERVAL), function()
            if not kingRig then return end

            kingRig.Sprite:Play("Recoil")
            if not ShotgunRules.IsMelee(shotType) and shotType ~= "Slash" then
                SoundController.PlayShot(ShotgunController.GetFireSound())
            end

            if shotType == "Slash" then
                DisgracedEffectsController.PlaySlash(kingColumn, kingRow, pellets, struckTiles)
                pellets = {}
            end

            ShotgunController.PlayShot(pellets, hitTiles, function(column, row)
                local result = damageByTile[BoardRules.GetTileName(column, row)]
                if not result then return end

                local function Land()
                    local health = result.StartHealth - (result.StartHealth - result.Health) * blast / blasts
                    PieceController.ApplyDamage(result.Id, blast == blasts and result.Health or health, result.Death)

                    -- Knocked back pieces hop away once the last blast lands
                    if blast == blasts and result.KnockColumn then
                        PieceController.Move(result.Id, result.KnockColumn, result.KnockRow)
                        BoardController.RefreshPreview()
                    end
                end

                if result.Delay then
                    task.delay(result.Delay, Land)
                else
                    Land()
                end
            end, nil, nil, nil, ShotgunRules.IsMelee(shotType) or shotType == "Slash")
        end)
    end
end

-- Gunslinger: one bullet from the revolver or Winchester flies to the end of its line, through everything it hit
local function OnSidearmFired(weaponName, endTile, hits)
    if not kingRig then return end

    kingRig.Sprite:Play("Recoil")
    SoundController.Play(weaponName == "Rifle" and "RifleShot" or "RevolverShot")

    local hitTiles = {}
    for _, hit in ipairs(hits) do
        table.insert(hitTiles, {Column = hit.Column, Row = hit.Row})
    end

    -- Each piece is hurt as the bullet reaches its tile
    ShotgunController.PlayShot({{X = endTile.Column - 0.5, Y = endTile.Row - 0.5}}, hitTiles, function(column, row)
        for _, hit in ipairs(hits) do
            if hit.Column == column and hit.Row == row then
                PieceController.ApplyDamage(hit.Id, hit.Health)
            end
        end
    end)
end

local function DamageKing(health)
    if not kingRig then return end

    kingRig:SetHealth(health)
    CombatHudController.SetKingHealth(health)
    kingRig.Sprite:Play("Hit")
    if health > 0 then
        SoundController.Play("PieceHurt")
    end
    kingRig:ShowHealth()
    kingRig:HideHealth()
end

local function OnKingAttacked(attackerId, health)
    local attacker = PieceController.Get(attackerId)

    if not attacker then
        DamageKing(health)
        return
    end

    attacker.Rig:Lunge(kingColumn, kingRow, function()
        DamageKing(health)
    end)
end

-- Reaper's High: the heal lands once the last soul reaches the King
local function OnKingHealed(health, maxHealth)
    task.delay(BoardEffectsController.GetAbsorbWait(), function()
        if not kingRig then return end

        kingRig:SetHealth(health, maxHealth)
        CombatHudController.SetKingHealth(health)
        kingRig:ShowHealth()
        kingRig:HideHealth()
        kingRig:PlayHeal()
    end)
end

-- Ambush: the king vanishes and reappears on its new tile without hopping
local function OnKingAmbushed(column, row)
    kingColumn = column
    kingRow = row

    if kingRig then
        kingRig:SetTile(column, row)
        kingRig.Sprite:Play("Hop")
    end

    BoardController.RefreshPreview()
end

-- Stomp: the player's King lunges at an enemy beside him; Column and Row are where he ends up, the enemy's tile on a kill
local function OnKingStomped(stomp)
    local isCapture = stomp.Column ~= kingColumn or stomp.Row ~= kingRow

    kingColumn = stomp.Column
    kingRow = stomp.Row
    TerrainController.SetKingTile(kingColumn, kingRow)

    if kingRig and PieceController.Get(stomp.TargetId) then
        PieceController.Strike(kingRig, stomp.TargetId, stomp.Health, isCapture)
    elseif kingRig and isCapture then
        kingRig:HopTo(kingColumn, kingRow)
    end

    BoardController.RefreshPreview()
end

-- Death's Grasp: a Grave Knight or the Reaper boss drags the player's King, or a teammate's, to a new tile
local function OnKingGrasped(grasp)
    local knight = PieceController.Get(grasp.KnightId)
    local graspedKing = PieceController.Get(grasp.KingId)
    local graspedRig = graspedKing and graspedKing.Rig or kingRig

    if not graspedKing then
        kingColumn = grasp.Column
        kingRow = grasp.Row
        TerrainController.SetKingTile(kingColumn, kingRow)
    end

    if knight and graspedRig then
        GraveEffectsController.Play(knight.Rig, graspedRig, grasp.Column, grasp.Row, knight.Type == "King")
    elseif graspedRig then
        graspedRig:HopTo(grasp.Column, grasp.Row)
    end

    TerrainController.UpdateLight()
    BoardController.RefreshPreview()
end

-- Chain Reposition: the Bandit King swings the player's King, or a teammate's, around himself
local function OnKingSwung(swing)
    local swungKing = PieceController.Get(swing.KingId)
    local swungRig = swungKing and swungKing.Rig or kingRig

    if not swungKing then
        kingColumn = swing.Column
        kingRow = swing.Row
        TerrainController.SetKingTile(kingColumn, kingRow)
    end

    if swungRig then
        BanditEffectsController.PlaySwing(swungRig, swing)
    end

    BoardController.RefreshPreview()
end

-- The Gunslinger boss's rope hauls the player's King, or a teammate's, to a new tile; the pull is drawn with the rest
-- of his turn
local function OnKingDragged(drag)
    local draggedKing = PieceController.Get(drag.TargetId or 0)
    local draggedRig = draggedKing and draggedKing.Rig or kingRig

    if not draggedKing then
        kingColumn = drag.Column
        kingRow = drag.Row
        TerrainController.SetKingTile(kingColumn, kingRow)
    end

    if draggedRig then
        draggedRig.Column, draggedRig.Row = drag.Column, drag.Row
    end
end

local function OnBossAbility(_, abilityName)
    ShowBoardCall(abilityName .. "!")
end

-- fromColumn, fromRow: the King who threw the bolas (a teammate's Hunter in co-op). Without them they're just shown wrapped
local function OnPieceStunned(id, isStunned, kind, fromColumn, fromRow)
    -- Bolas fly from the king first, then wrap the piece
    if isStunned and kind == "Bolas" and fromColumn then
        BoardEffectsController.ThrowBolas(id, fromColumn, fromRow)
        return
    end

    PieceController.SetStunned(id, isStunned, kind)
end

local function GetHoveredTile()
    if not hoveredTile then return nil end

    return {Column = hoveredTile:GetAttribute("Column"), Row = hoveredTile:GetAttribute("Row")}
end

BoardController.GetHoveredTile = GetHoveredTile

-- The player's King isn't one of PieceController's pieces, so the info card asks for it here
function BoardController.GetKing()
    return kingRig, kingColumn, kingRow
end

-- Other Kings fight with a shotgun like the player's king, so they hold one
-- shotgunName is the real shotgun in duels (rivals and the 2v2 teammate); campaign Kings leave it out
local function OnPieceAdded(id, pieceType, team, column, row, _health, _maxHealth, shotgunName, isTeammates, className, _damage, gunSkin)
    if isTeammates then
        teammatePieces[id] = true
    end

    if pieceType ~= "King" then return end
    if team ~= "Black" and not shotgunName then return end

    -- Boss Events Kings carry their own weapon (the Monarch's scepter) in place of a shotgun
    if shotgunName == "None" then
        if className == "Gunslinger" then
            local bossRig = PieceController.Get(id).Rig

            ShotgunController.AttachEnemyGun(bossRig.Rig, column, row, "Revolver")
            GunslingerEffectsController.Mount(bossRig)
            return
        end

        -- The Reaper's scythe is part of his outfit
        if className ~= "Monarch" then return end

        MonarchEffectsController.AttachScepter(PieceController.Get(id).Rig.Rig)
        return
    end

    -- The dev classes fight empty-handed
    if className == "DisgracedOne" or className == "HonoredOne" then return end

    ShotgunController.AttachEnemyGun(PieceController.Get(id).Rig.Rig, column, row, shotgunName, gunSkin)
end

-- shotType and blasts are only sent for other players' Kings: a rival's Knife swing doesn't rack the slide, and his
-- Double Barrel is seen firing twice, each blast dealing an equal share of the damage
local function OnEnemyShotFired(shooterId, pellets, hitTiles, damaged, shotType, blasts)
    local shooter = PieceController.Get(shooterId)
    if not shooter then return end

    local blastCount = blasts or 1
    local shooterColumn, shooterRow = shooter.Rig.Column, shooter.Rig.Row
    local damageByTile = {}
    local startHealths = {}

    for _, result in pairs(damaged) do
        local target = result.Id and PieceController.Get(result.Id)
        local targetRig = target and target.Rig or (not result.Id and kingRig) or nil

        damageByTile[BoardRules.GetTileName(result.Column, result.Row)] = result
        startHealths[result] = targetRig and targetRig.Health or result.Health
    end

    if shotType == "Slash" then
        DisgracedEffectsController.PlaySlash(shooterColumn, shooterRow, pellets, damaged)
        pellets = {}
    end

    local function PlayBlast(blast)
        if shotType ~= "Slash" then
            SoundController.PlayShot(shotType ~= "Knife" and ShotgunController.GetFireSound(shooter.Rig.Rig) or nil)
        end

        ShotgunController.PlayShot(pellets, hitTiles, function(column, row)
            local result = damageByTile[BoardRules.GetTileName(column, row)]
            if not result then return end

            local function Land()
                local health = result.Health

                if blast < blastCount then
                    health = startHealths[result] - (startHealths[result] - result.Health) * blast / blastCount
                end

                if result.Id then
                    PieceController.ApplyDamage(result.Id, health, result.Death or (shotType == "Slash" and SLASH_DEATH or nil))
                else
                    DamageKing(health)
                end
            end

            if result.Delay then
                task.delay(result.Delay, Land)
            else
                Land()
            end
        end, shooterColumn, shooterRow, shooter.Rig.Rig, shotType == "Knife")
    end

    PlayBlast(1)

    for blast = 2, blastCount do
        task.delay(SpeedController.Scale((blast - 1) * BLAST_INTERVAL), PlayBlast, blast)
    end
end

-- Another Gunslinger pulling out his revolver or Winchester, or putting it away
local function OnKingSidearm(id, weaponName)
    local king = PieceController.Get(id)
    if not king then return end

    -- Another Ronin's katana; a cut still playing keeps it out until it's done
    if king.ClassName == "Ronin" then
        ShotgunController.SetEnemySidearm(king.Rig.Rig, weaponName)
        king.Rig:SetOutfit(ShotgunController.IsBladeOut(king.Rig.Rig) and "RoninDrawn" or "Ronin")
        return
    end

    local sidearm = SIDEARMS[weaponName]
    ShotgunController.SetEnemySidearm(king.Rig.Rig, sidearm and sidearm.Sprite)
    -- With the Winchester in his hands it's no longer on his back
    king.Rig:SetOutfit(sidearm == HighNoonConfig and "GunslingerDrawn" or "Gunslinger")
end

-- Another Gunslinger's bullet flying to the end of its line; the hits came through PieceDamaged and KingAttacked
local function OnEnemySidearmFired(id, weaponName, endTile)
    local shooter = PieceController.Get(id)
    if not shooter or not SIDEARMS[weaponName] then return end

    OnKingSidearm(id, weaponName)
    SoundController.Play(weaponName == "Rifle" and "RifleShot" or "RevolverShot")
    ShotgunController.PlayShot({{X = endTile.Column - 0.5, Y = endTile.Row - 0.5}}, {}, nil, shooter.Rig.Column, shooter.Rig.Row, shooter.Rig.Rig, true)
end

-- The Gunslinger boss's bullet, hurting everyone it goes through as it reaches them
local function FireBossShot(shot)
    local shooter = PieceController.Get(shot.Id)
    if not shooter then return end

    OnKingSidearm(shot.Id, shot.Weapon)
    SoundController.Play(shot.Weapon == "Rifle" and "RifleShot" or "RevolverShot")

    -- Fired from the saddle
    ShotgunController.PlayShot({{X = shot.End.Column - 0.5, Y = shot.End.Row - 0.5}}, shot.Hits, function(column, row)
        for _, hit in ipairs(shot.Hits) do
            if hit.Column ~= column or hit.Row ~= row then continue end

            if not hit.Id then
                DamageKing(hit.Health)
            elseif PieceController.Get(hit.Id) and PieceController.Get(hit.Id).Type ~= "King" then
                PieceController.ApplyDamage(hit.Id, hit.Health)
            end
        end
    end, shooter.Rig.Column, shooter.Rig.Row + shooter.Rig.SeatLift, shooter.Rig.Rig, true)
end

-- Another player's King's ammo, for skins that show it on the gun
local function OnKingAmmo(id, ammo, maxAmmo)
    local king = PieceController.Get(id)
    if not king then return end

    ShotgunController.SetEnemyAmmo(king.Rig.Rig, ammo, maxAmmo)
end

-- Another player's King reloading, so everyone sees the gun being loaded
local function OnKingReloaded(id, shells)
    local king = PieceController.Get(id)
    if not king then return end

    ShotgunController.PlayEnemyReload(king.Rig.Rig, shells)
end

local init = false
function BoardController.Init(actionPanelController)
    if init then return end
    init = true

    actionPanel = actionPanelController
    -- The action picked before this one (Reload with Quickdraw out loads the revolver)
    local lastAction = nil

    actionPanel.OnSelectionChanged = function()
        local previousAction = lastAction
        lastAction = actionPanel.SelectedAction

        SandboxController.OnActionSelected()

        -- Reload happens on select instead of waiting for a tile click
        -- Gunslinger: with Quickdraw out it loads the revolver, and the revolver stays out to show the bullets going in
        if actionPanel.SelectedAction == "Reload" and previousAction == "Special" and turnState and turnState.Class == "Gunslinger" then
            if turnState.Ability.RevolverBullets < QuickdrawConfig.Bullets and TryAct(ActionCost.Reload, "Reload") then
                BoardRemote:FireServer("Reload", "Revolver")
            end

            actionPanel.SelectAction("Special")
            return
        end

        -- The Winchester can't be reloaded
        if actionPanel.SelectedAction == "Reload" and previousAction == "Ultimate" and turnState and turnState.Class == "Gunslinger" then
            ShowWarning("Can't reload the Winchester")
            actionPanel.SelectAction("Ultimate")
            return
        end

        if actionPanel.SelectedAction == "Reload" then
            if NeedsReload() and TryAct(ActionCost.Reload, "Reload") then
                BoardRemote:FireServer("Reload")
            end

            actionPanel.ClearSelection()
            return
        end

        if actionPanel.SelectedAction == "Ultimate" and not AbilityController.CanUseUltimate() then
            actionPanel.ClearSelection()
            return
        end

        -- Untargeted ultimates fire as soon as they're selected
        if AbilityController.OnSelected(actionPanel.SelectedAction) then return end

        if actionPanel.SelectedAction == "Move" and IsMyTurn() and turnState.KingCrippled then
            ShowWarning("Crippled: can't move")
            actionPanel.ClearSelection()
            return
        end

        BoardController.RefreshPreview()
    end

    actionPanel.OnHoverChanged = UpdateEnergyPreview

    -- Touch players swap modes on the buttons, having no right click
    actionPanel.OnSwap = function(action)
        if not turnState then return end

        if action ~= "Fire" then
            AbilityController.SwapMode(action)
            return
        end

        -- The shotgun's alt mode only lasts while it's being aimed
        actionPanel.SelectAction("Fire")
        if ShotgunController.IsActive() then
            ShotgunController.ToggleMode()
        end
    end

    SummonPanelController.OnCardSelected = function()
        actionPanel.SelectAction("Summon")
        BoardController.RefreshPreview()
    end

    local hud = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD")
    board = hud:WaitForChild("Root"):WaitForChild("BoardFrame"):WaitForChild("Board")

    local function GetKingTile()
        return kingColumn, kingRow
    end

    PieceController.Init(board)
    ShotgunController.Init(board, GetKingTile, IsEnemyTile)
    ShotgunController.OnPreviewChanged = OnShotPreviewChanged
    ShotgunController.OnTouchMoved = function(column, row)
        local tile = GetTile(column, row)
        if tile and tile ~= hoveredTile then
            HoverTile(tile)
        end
    end
    ShotgunController.OnTouchReleased = OnTileClicked
    ShotgunController.OnTouchCancelled = function()
        actionPanel.ClearSelection()
    end
    BoardEffectsController.Init(board, GetKingTile)
    HonoredEffectsController.Init(board)
    DisgracedEffectsController.Init(board, function()
        return kingRig and kingColumn, kingRow, turnState and turnState.Class
    end, function()
        return turnState ~= nil and turnState.Phase == "Over"
    end)
    RoninEffectsController.Init(board, {
        GetKing = BoardController.GetKing,
        SetKingTile = function(column, row)
            kingColumn, kingRow = column, row
            TerrainController.SetKingTile(column, row)
            BoardController.RefreshPreview()
        end,
        OnKingHit = DamageKing,
        Refresh = BoardController.RefreshPreview,
    })
    MonarchEffectsController.Init(board)
    ReaperEffectsController.Init(board)
    BanditEffectsController.Init(board, BoardController.GetKing)
    HunterEffectsController.Init(board)
    GunslingerEffectsController.Init(board, {
        GetKing = BoardController.GetKing,
        OnKingHit = DamageKing,
        FireShot = FireBossShot,
    })
    GraveEffectsController.Init(board)
    BoardGridController.Init(board, BindTile)
    BoardSkinController.Init(board)
    SandboxController.Init(actionPanel)
    SandboxController.OnToolChanged = BoardController.RefreshPreview

    AbilityController.Init({
        GetTurnState = function()
            return turnState
        end,
        GetKingTile = GetKingTile,
        GetHoveredTile = GetHoveredTile,
        IsSelected = function(action)
            return actionPanel.SelectedAction == action
        end,
        CanAct = CanAct,
        TryAct = TryAct,
        IsOccupied = IsOccupied,
        CanBuildAt = function(column, row)
            return not IsOccupied(column, row) and TerrainController.CanSummonAt(column, row)
        end,
        CanStandAt = function(column, row)
            return TerrainController.CanSummonAt(column, row)
        end,
        -- Whether a dash can end on the tile (Tempered Wind)
        CanLandAt = function(column, row)
            if not BoardRules.IsOnBoard(column, row) or IsOccupied(column, row) or IsBlastBlocked(column, row) then return false end

            return TerrainController.CanKingEnter(kingColumn, kingRow, column, row)
        end,
        HighlightTile = HighlightTile,
        IsEnemyTile = IsEnemyTile,
        GetAimPosition = function()
            return ShotgunController.GetMouseBoardPosition()
        end,
        RefreshPreview = function()
            BoardController.RefreshPreview()
        end,
        ClearSelection = function()
            actionPanel.ClearSelection()
        end,
        SetAbilityLabel = function(...)
            actionPanel.SetAbilityLabel(...)
        end,
        SetSpecialCost = function(cost)
            actionPanel.SetSpecialCost(cost)
        end,
        SetSpecialCount = function(count)
            actionPanel.SetSpecialCount(count)
        end,
        ShowWarning = ShowWarning,
    })

    for _, tile in pairs(board:GetChildren()) do
        BindTile(tile)
    end

    TerrainController.Init(board)

    -- Co-op Expeditions light the haunted dark around every King on the team, not just the player's own
    TerrainController.SetLightSources(function()
        local sources = {}

        for _, piece in ipairs(PieceController.GetTeamPieces("White")) do
            if piece.Type == "King" then
                table.insert(sources, {piece.Rig.Column, piece.Rig.Row})
            end
        end

        return sources
    end)

    BoardRemote.OnClientEvent:Connect(function(action, ...)
        if action == "MatchStarted" then
            teammatePieces = {}
            sentSidearm = nil
            PieceController.Clear()
            BoardEffectsController.Clear()
            GunEffects.Clear()
            HonoredEffectsController.Clear()
            DisgracedEffectsController.Clear()
            RoninEffectsController.Clear()
            MonarchEffectsController.Clear()
            ReaperEffectsController.Clear()
            BanditEffectsController.Clear()
            HunterEffectsController.Clear()
            GunslingerEffectsController.Clear()
            GraveEffectsController.Clear()
            TerrainController.Clear()
            SummonPanelController.SetAllowed(nil)

            -- Co-op Expeditions play on a bigger board; the King is rebuilt for the new tile size
            if BoardGridController.SetSize((...) or BoardConfig.DEFAULT_SIZE) then
                -- The hover outline sat in one of the old tiles and was destroyed with it
                hoverOutline = nil
                hoveredTile = nil
                previewTiles = {}

                BoardSkinController.Paint(board, Players.LocalPlayer:GetAttribute("BoardSkin"))
                TerrainController.Resize()

                if kingRig then
                    kingRig:Destroy()
                    kingRig = nil
                end
            end

            ResetKingEffects()
        elseif action == "KingMoved" then
            PlaceKing(...)
        elseif action == "Terrain" then
            local terrain = ...
            TerrainController.Set(terrain)
            SummonPanelController.SetAllowed(terrain.Summonable)
            BoardController.RefreshPreview()
        elseif action == "PieceAdded" then
            PieceController.Add(...)
            TerrainController.RaiseBushes()
            OnPieceAdded(...)
            BoardController.RefreshPreview()
        elseif action == "PieceMoved" then
            -- Siege: gates a summon walks through swing open like the King's
            local movedId, movedColumn, movedRow = ...
            local movedPiece = PieceController.Get(movedId)

            if movedPiece and movedPiece.Team == "White" then
                local columnStep, rowStep = movedColumn - movedPiece.Rig.Column, movedRow - movedPiece.Rig.Row
                local reach = math.max(math.abs(columnStep), math.abs(rowStep))
                local isLine = (columnStep == 0 or math.abs(columnStep) == reach) and (rowStep == 0 or math.abs(rowStep) == reach)

                for step = 1, isLine and reach - 1 or 0 do
                    local gatePiece = PieceController.GetAt(movedPiece.Rig.Column + math.sign(columnStep) * step, movedPiece.Rig.Row + math.sign(rowStep) * step)

                    if gatePiece and SiegeConfig.IsPassable(gatePiece.Type) then
                        gatePiece.Rig.Sprite:Play("Swing")
                    end
                end
            end

            PieceController.Move(...)
            TerrainController.UpdateLight()
            BoardController.RefreshPreview()
        elseif action == "PiecePromoted" then
            PieceController.Promote(...)

            if PromotionController.GetPieceId() == (...) then
                PromotionController.Hide()
            end
        elseif action == "PromotionOffered" then
            local pieceId, options = ...
            local piece = PieceController.Get(pieceId)

            if piece then
                PromotionController.Show(board, pieceId, piece.Rig.Column, piece.Rig.Row, options)
            end
        elseif action == "ArtifactTriggered" then
            ShowBoardCall((...))
        elseif action == "KingHidden" then
            -- The Stealth Cloth fades the King while nothing can target him
            SetKingHidden((...))
        elseif action == "PieceHidden" then
            -- A teammate's or rival's King under the Stealth Cloth
            PieceController.SetHidden(...)
        elseif action == "PieceSummoned" then
            SoundController.Play("PieceMove")
        elseif action == "ShotFired" then
            OnShotFired(...)
        elseif action == "SidearmFired" then
            OnSidearmFired(...)
        elseif action == "PieceStunned" then
            OnPieceStunned(...)
        elseif action == "PieceShielded" then
            PieceController.SetShield(...)
        elseif action == "GuardShielded" then
            PieceController.SetGuardShield(...)
            BoardController.RefreshPreview()
        elseif action == "KingShielded" then
            if kingRig then
                kingRig:SetShield(...)
            end
        elseif action == "KingStomped" then
            OnKingStomped(...)
        elseif action == "KingGrasped" then
            OnKingGrasped(...)
        elseif action == "KingSwung" then
            OnKingSwung(...)
        elseif action == "BossAbility" then
            OnBossAbility(...)
        elseif action == "AbilitySound" then
            -- A class ability's cast, heard by everyone in the match
            SoundController.Play(...)
        elseif action == "KingStunned" then
            -- Duels only: the player's own King is stunned (stars, or wrapped in bolas)
            if kingRig then
                kingRig:SetStunned(...)
            end
        elseif action == "KingStatus" then
            if kingRig then
                kingRig:SetStatus(...)
                TerrainController.SetKingAfflicted(kingRig.Status:IsActive())
            end
        elseif action == "PieceStatus" then
            PieceController.SetStatus(...)
            BoardController.RefreshPreview()
        elseif action == "PieceHealth" then
            PieceController.SetHealth(...)
        elseif action == "TeammatePiecesFreed" then
            teammatePieces = {}
        elseif action == "PieceMarked" then
            PieceController.SetMarked(...)
        elseif action == "SoulAdded" then
            BoardEffectsController.AddSoul(...)
            BoardController.RefreshPreview()
        elseif action == "SoulsRemoved" then
            BoardEffectsController.RemoveSouls(...)
        elseif action == "PieceStealthed" then
            -- A Prowler Rook vanishing into Stealth, or coming back out of it
            PieceController.SetStealthed(...)
            BoardController.RefreshPreview()
        elseif action == "DynamiteChanged" then
            BoardEffectsController.SetDynamite(...)
            BoardController.RefreshPreview()
        elseif action == "DynamiteExploded" then
            BoardEffectsController.ExplodeDynamite(...)
            SoundController.Play("DynamiteBlast")
        elseif action == "TrapsPlaced" then
            BoardEffectsController.AddTraps(...)
        elseif action == "TrapSprung" then
            BoardEffectsController.SpringTrap(...)
        elseif action == "SmokeChanged" then
            BoardEffectsController.SetSmoke(...)

            -- No tile when the cloud clears
            if (...) then
                SoundController.Play("SmokeBomb")
            end
        elseif action == "HonoredFx" then
            HonoredEffectsController.Play(...)
        elseif action == "DisgracedFx" then
            DisgracedEffectsController.Play(...)
        elseif action == "RoninFx" then
            RoninEffectsController.Play(...)
        elseif action == "MonarchFx" then
            MonarchEffectsController.Play(...)
        elseif action == "ReaperFx" then
            ReaperEffectsController.Play(...)
        elseif action == "BanditFx" then
            BanditEffectsController.Play(...)
            BoardController.RefreshPreview()
        elseif action == "HunterFx" then
            HunterEffectsController.Play(...)
            BoardController.RefreshPreview()
        elseif action == "GunslingerFx" then
            local fx = ...

            if fx.Kind == "Drag" then
                OnKingDragged(fx)
            end

            GunslingerEffectsController.Play(fx)
            BoardController.RefreshPreview()
        elseif action == "BossAmmo" then
            PieceController.SetAmmo(...)
        elseif action == "BossScale" then
            PieceController.SetBossScale(...)
        elseif action == "SoulBarChanged" then
            PieceController.SetSoulBar(...)
        elseif action == "PiecesUndead" then
            for _, undeadId in ipairs((...)) do
                PieceController.SetUndead(undeadId)
            end
        elseif action == "EnergyDropped" then
            BoardEffectsController.ShowEnergy(...)
        elseif action == "KingHealed" then
            OnKingHealed(...)
        elseif action == "KingDowned" or action == "KingRevived" then
            -- The player's own King isn't one of PieceController's pieces
            local id, health = ...
            local isDowned = action == "KingDowned"
            if PieceController.Get(id) then
                PieceController.SetDowned(id, isDowned, health)
            elseif kingRig then
                kingRig:SetDowned(isDowned)
            end
        elseif action == "KingLeft" then
            -- Siege co-op: a teammate quit the run, so his King doesn't stay behind
            PieceController.Remove(...)
        elseif action == "PieceHealed" then
            -- A rival or boss Reaper healing, once his souls have reached him
            task.delay(BoardEffectsController.GetAbsorbWait(), PieceController.Heal, ...)
        elseif action == "KingAmbushed" then
            OnKingAmbushed(...)
        elseif action == "PieceDamaged" then
            PieceController.ApplyDamage(...)
        elseif action == "BoardSwept" then
            PieceController.Sweep((...), kingRig)
        elseif action == "PieceAttacked" then
            PieceController.Attack(...)
            BoardController.RefreshPreview()
        elseif action == "KingAttacked" then
            OnKingAttacked(...)
        elseif action == "EnemyShotFired" then
            OnEnemyShotFired(...)
        elseif action == "KingAmmo" then
            OnKingAmmo(...)
        elseif action == "KingReloaded" then
            OnKingReloaded(...)
        elseif action == "KingSidearm" then
            OnKingSidearm(...)
        elseif action == "EnemySidearmFired" then
            OnEnemySidearmFired(...)
        elseif action == "TurnState" then
            local wasAssimilating = turnState ~= nil and IsAssimilating()
            turnState = ...
            ShotgunController.SetWeapon(turnState.Shotgun, turnState.Class, turnState.ShotgunTuning)
            ShotgunController.SetGunSkin(turnState.GunSkin)
            -- Assimilate's bonus move is free
            actionPanel.SetCosts(IsAssimilating() and 0 or turnState.MoveCost, turnState.CommandTilesPerEnergy, turnState.FireCost)

            -- The Pawn waiting to promote may have been killed
            local promotingId = PromotionController.GetPieceId()
            if promotingId and not PieceController.Get(promotingId) then
                PromotionController.Hide()
            end
            -- Loyalty (Monarch) makes Queens cheaper
            local queenCost = turnState.Ability and turnState.Ability.QueenCost
            SummonPanelController.SetCostOverrides(turnState.SummonCosts or queenCost and {Queen = queenCost} or {})
            SummonPanelController.SetBonuses(turnState.SummonHealthBonus, turnState.SummonDamageBonus)

            if kingRig then
                kingRig:SetHealth(turnState.KingHealth, turnState.KingMaxHealth)
                -- The King wears the equipped class's outfit
                kingRig:SetOutfit(GetKingOutfit())
            end
            SyncKing(turnState)
            actionPanel.SetClassActionsVisible(turnState.Class ~= nil)
            SandboxController.SetActive(turnState.Sandbox == true and turnState.Phase ~= "Over")
            actionPanel.SetClass(turnState.Class)
            AbilityController.ShowSpecialMode()
            AbilityController.ShowUltimateMode()
            actionPanel.SetSwaps({
                Special = AbilityController.HasModes("Special"),
                Ultimate = AbilityController.HasModes("Ultimate"),
                Fire = ShotgunController.GetWeapon().AltMode ~= nil,
            })
            actionPanel.SetSpecialCost(AbilityController.GetSpecialCost())
            actionPanel.SetActionLabel("Reload", (turnState.Class == "DisgracedOne" or turnState.Class == "HonoredOne") and "Channel" or "Reload")
            actionPanel.SetUsedActions(turnState.UsedActions)

            if not IsMyTurn() then
                actionPanel.ClearSelection()
            elseif IsAssimilating() and not wasAssimilating then
                -- Picking a soul goes straight to choosing where the King moves with that piece's movement
                actionPanel.SelectAction("Move")
            end
            LegendaryBoardController.SetTurn(IsMyTurn())

            -- The rope doesn't stay on past the end of a fight
            if turnState.Phase == "Over" then
                GunslingerEffectsController.ClearTether()
            end

            -- Upgrades, slugs and buffs change the damage, so the health bar marks are worked out again
            OnShotPreviewChanged(lastHitTiles, lastShotType)
            UpdateCommandDamage()
            BoardController.RefreshPreview()
        end
    end)
end

-- The ally picked to command, if any (the tutorial moves its highlight on once one is)
function BoardController.GetCommandPieceId()
    return commandPieceId
end

-- Clears the board for the next match
function BoardController.ClearMatch()
    turnState = nil
    commandPieceId = nil
    LegendaryBoardController.SetTurn(false)
    ResetKingEffects()
    PromotionController.Hide()
    actionPanel.ClearSelection()
    SandboxController.SetActive(false)
    PieceController.Clear()
    BoardEffectsController.Clear()
    GunEffects.Clear()
    HonoredEffectsController.Clear()
    DisgracedEffectsController.Clear()
    RoninEffectsController.Clear()
    MonarchEffectsController.Clear()
    ReaperEffectsController.Clear()
    BanditEffectsController.Clear()
    HunterEffectsController.Clear()
    GunslingerEffectsController.Clear()
    GraveEffectsController.Clear()
    TerrainController.Clear()
    SummonPanelController.SetAllowed(nil)
    BoardController.RefreshPreview()
end

-- Ends the match on the server and clears the board
function BoardController.LeaveMatch()
    BoardRemote:FireServer("LeaveMatch")
    BoardController.ClearMatch()
end

-- mode is "Expedition" (with the node id); duels are started by the server
function BoardController.StartMatch(mode, nodeId)
    BoardRemote:FireServer("StartMatch", mode, nodeId)
end

return BoardController
