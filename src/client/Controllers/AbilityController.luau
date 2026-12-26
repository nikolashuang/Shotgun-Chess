local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local DisgracedRules = require(ReplicatedStorage.Shared.Combat.DisgracedRules)
local HonoredRules = require(ReplicatedStorage.Shared.Combat.HonoredRules)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Combat.CombatConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local PieceController = require(script.Parent.PieceController)
local BoardEffectsController = require(script.Parent.BoardEffectsController)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local ActionCost = CombatConfig.ActionCost
local Classes = ClassConfig.Classes

local CHOICE_COLOR = Color3.fromHex("F1D4AC")
local PICKED_COLOR = Color3.fromHex("E6C47C")
local AREA_COLOR = Color3.fromHex("E9E3D6")
local OUTLINE_COLOR = Color3.fromHex("332A35")

local board = nil

-- Class -> the Special mode in use, for classes whose Special swaps with Right Click (the dev classes)
local specialModes = {}
for name, class in pairs(Classes) do
    specialModes[name] = class.SPECIAL_MODES and class.SPECIAL_MODES[1]
end

-- Tiles or piece ids picked so far for multi-pick abilities (traps, bounty marks)
local picks = {}

-- Targeting, previews and requests for each class's Special and Ultimate
-- The server checks everything again; this only decides what the player can click
local AbilityController = {}

local function TileKey(column, row)
    return column * 100 + row
end

local function GetEnemies()
    return PieceController.GetTeamPieces("Black")
end

local function GetSpecialMode()
    local state = board and board.GetTurnState()
    return state and state.Class and specialModes[state.Class]
end

local function GetSpecialCost()
    local state = board.GetTurnState()
    return ClassConfig.GetSpecialCost(state and state.Class, GetSpecialMode())
end

AbilityController.GetSpecialCost = GetSpecialCost

local function CanSpecial()
    return board.CanAct(GetSpecialCost(), "Special")
end

local function CanUltimate()
    local state = board.GetTurnState()
    if not board.CanAct(ActionCost.Ultimate, "Ultimate") then return false end

    -- High Noon (Gunslinger): bullets left in the Winchester fire with no charge
    if state.Class == "Gunslinger" and state.Ability and state.Ability.RifleBullets > 0 then return true end

    return state.UltimateCharge >= state.MaxUltimateCharge
end

local function Send(action, payload)
    picks = {}
    BoardRemote:FireServer(action, payload)
    board.ClearSelection()
end

--TARGET RULES--

local function IsStompTile(column, row)
    local kingColumn, kingRow = board.GetKingTile()
    if BoardRules.GetDistance(kingColumn, kingRow, column, row) > Classes.Classic.Stomp.Range then return false end

    return board.IsEnemyTile(column, row)
end

-- Any ally the King can trade places with; structures and Dangerous Payload's cart stay put
local function IsCastleTile(column, row)
    local ally = PieceController.GetAt(column, row)
    if not ally or ally.Team ~= "White" or ally.Rig.isDowned then return false end
    if ally.Type == "Altar" or ally.Type == "Payload" or SiegeConfig.IsBarrier(ally.Type) then return false end

    return board.CanStandAt(column, row)
end

local function IsTrapTile(column, row)
    local kingColumn, kingRow = board.GetKingTile()
    if not BoardRules.IsOnBoard(column, row) then return false end
    if BoardRules.GetDistance(kingColumn, kingRow, column, row) > Classes.Hunter.Traps.Range then return false end
    if board.IsOccupied(column, row) then return false end

    return BoardEffectsController.GetTrapAt(column, row) == nil
end

local function IsSmokeTile(column, row)
    local kingColumn, kingRow = board.GetKingTile()

    return BoardRules.IsOnBoard(column, row) and BoardRules.GetDistance(kingColumn, kingRow, column, row) <= Classes.Outlaw.Conceal.Range
end

local function IsAmbushTile(column, row)
    if not BoardRules.IsOnBoard(column, row) then return false end
    if board.IsOccupied(column, row) then return false end

    for _, enemy in pairs(GetEnemies()) do
        if BoardRules.GetDistance(column, row, enemy.Rig.Column, enemy.Rig.Row) <= Classes.Outlaw.Ambush.MaxEnemyDistance then return true end
    end

    return false
end

local function ForEachTile(callback)
    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            callback(column, row)
        end
    end
end

-- How many picks finish a multi-pick ability: the full count, or fewer when there aren't enough choices
local function GetPickGoal(full, choices)
    return math.min(full, choices)
end

--PREVIEWS--

local function DrawSpecial(className)
    if className == "Classic" then
        ForEachTile(function(column, row)
            if IsStompTile(column, row) then
                board.HighlightTile(column, row, CHOICE_COLOR, 0.45, true, OUTLINE_COLOR)
            end
        end)
    elseif className == "Hunter" then
        ForEachTile(function(column, row)
            if picks[TileKey(column, row)] then
                board.HighlightTile(column, row, PICKED_COLOR, 0.2, true, OUTLINE_COLOR)
            elseif IsTrapTile(column, row) then
                board.HighlightTile(column, row, CHOICE_COLOR, 0.55, true, OUTLINE_COLOR)
            end
        end)
    elseif className == "Outlaw" then
        local hovered = board.GetHoveredTile()
        local radius = Classes.Outlaw.Conceal.Radius

        ForEachTile(function(column, row)
            if hovered and IsSmokeTile(hovered.Column, hovered.Row) and BoardRules.GetDistance(hovered.Column, hovered.Row, column, row) <= radius then
                board.HighlightTile(column, row, AREA_COLOR, 0.35, true, OUTLINE_COLOR)
            elseif IsSmokeTile(column, row) then
                board.HighlightTile(column, row, CHOICE_COLOR, 0.7, true, OUTLINE_COLOR)
            end
        end)
    elseif className == "Reaper" then
        for _, soul in pairs(BoardEffectsController.GetSouls()) do
            if soul.IsOwn then
                board.HighlightTile(soul.Column, soul.Row, CHOICE_COLOR, 0.45, true)
            end
        end
    end
end

local function DrawUltimate(className)
    if className == "Classic" then
        ForEachTile(function(column, row)
            if IsCastleTile(column, row) then
                board.HighlightTile(column, row, CHOICE_COLOR, 0.45, true, OUTLINE_COLOR)
            end
        end)
    elseif className == "Outlaw" then
        ForEachTile(function(column, row)
            if IsAmbushTile(column, row) then
                board.HighlightTile(column, row, CHOICE_COLOR, 0.55, true, OUTLINE_COLOR)
            end
        end)
    end
end

-- Picking the Ultimate before it can be used would leave it selected, and the next press would toggle it off
function AbilityController.CanUseUltimate()
    return board ~= nil and board.GetTurnState() ~= nil and CanUltimate()
end

-- Draws the clickable choices for the selected Special or Ultimate
function AbilityController.DrawPreview(action)
    local state = board.GetTurnState()
    if not state or not state.Class then return end

    if action == "Special" then
        if not CanSpecial() then return end

        DrawSpecial(state.Class)
    elseif action == "Ultimate" then
        if not CanUltimate() then return end

        DrawUltimate(state.Class)
    end
end

-- Whether a click on the tile would Stomp the enemy there, so the board can mark the damage
function AbilityController.IsStomping(column, row)
    local state = board and board.GetTurnState()
    if not state or state.Class ~= "Classic" then return false end
    if not board.IsSelected("Special") or not CanSpecial() then return false end

    return IsStompTile(column, row)
end

-- Hunting Strike aims like a shotgun, so the board shows the Double Barrel cone instead of tile choices
function AbilityController.IsThrowingBolas()
    if not board then return false end

    local state = board.GetTurnState()
    if not state or state.Class ~= "Hunter" then return false end

    return board.IsSelected("Ultimate") and CanUltimate()
end

--SPECIAL MODES--

-- The Special button shows the mode in use and what it costs
function AbilityController.ShowSpecialMode()
    local mode = GetSpecialMode()
    if not mode then return end

    local className = board.GetTurnState().Class
    local name, description = string.match(Classes[className][mode].Text, "^(.-):%s*(.*)$")
    board.SetAbilityLabel("Special", name, description)
    board.SetSpecialCost(GetSpecialCost())
end

local function SwapSpecialMode()
    local className = board.GetTurnState().Class
    local modes = Classes[className].SPECIAL_MODES
    specialModes[className] = modes[table.find(modes, specialModes[className]) % #modes + 1]

    AbilityController.ShowSpecialMode()
    board.RefreshPreview()
end

--HONORED ONE--

local function IsHonoredOne()
    local state = board and board.GetTurnState()
    return state ~= nil and state.Class == "HonoredOne"
end

-- Tile aim for the shotgun preview: Repulsion's band, and the way the King's hand points
local function AimRepulsion(column, row, targetX, targetY)
    local tiles, stepColumn, stepRow = HonoredRules.GetRepulsion(column, row, targetX, targetY)
    return tiles, math.atan2(stepRow, stepColumn)
end

local function AimMaxSingularity(column, row, targetX, targetY)
    local tiles, _, angle = HonoredRules.GetMaxSingularity(column, row, targetX, targetY)
    return tiles, angle
end

-- The Special's tile aim and the orb his hand holds for it (red Repulsion, blue Max Singularity); nil when the
-- Special isn't being aimed (Singularity is his Fire)
function AbilityController.GetHonoredAim()
    if not IsHonoredOne() or not board.IsSelected("Special") or not CanSpecial() then return nil end

    if GetSpecialMode() == "MaxSingularity" then
        return AimMaxSingularity, "SingularityCharge"
    end

    return AimRepulsion, "RepulsionCharge"
end

--DISGRACED ONE--

-- Tile aims for the shotgun preview: the tiles each mode would hit, and the way the King's hand points
local function AimGlobalSlash(column, row, targetX, targetY)
    local tiles, stepColumn, stepRow = DisgracedRules.GetGlobalSlash(column, row, targetX, targetY)
    return tiles, math.atan2(stepRow, stepColumn)
end

local function AimFlameArrow(column, row, targetX, targetY)
    local line, target, blast = DisgracedRules.GetFlameArrow(column, row, targetX, targetY, board.IsEnemyTile)
    if not line[1] then return line end

    local tiles = line

    if target then
        tiles = table.clone(blast)

        -- The way there too, up to where the blast begins
        for _, tile in ipairs(line) do
            if BoardRules.GetDistance(tile.Column, tile.Row, target.Column, target.Row) > Classes.DisgracedOne.FlameArrow.Radius then
                table.insert(tiles, tile)
            end
        end
    end

    return tiles, math.atan2(line[1].Row - row, line[1].Column - column)
end

-- The Altar needs a free 3x3 somewhere; it can take the old one's
local function HasAltarRoom()
    local kingColumn, kingRow = board.GetKingTile()

    return DisgracedRules.GetAltarTile(kingColumn, kingRow, 1, function(column, row)
        local piece = PieceController.GetAt(column, row)
        if piece and piece.Type == "Altar" and piece.Team == "White" then return true end

        return board.CanBuildAt(column, row)
    end) ~= nil
end

-- The tiles to preview; nil when the Special isn't being aimed
function AbilityController.GetDisgracedAim()
    local state = board and board.GetTurnState()
    if not state or state.Class ~= "DisgracedOne" then return nil end
    if not board.IsSelected("Special") or not CanSpecial() then return nil end

    return GetSpecialMode() == "FlameArrow" and AimFlameArrow or AimGlobalSlash
end

-- Area previews (smoke) follow the cursor
function AbilityController.WantsHoverRefresh(action)
    local state = board.GetTurnState()

    return action == "Special" and state ~= nil and state.Class == "Outlaw"
end

--CLICKS--

local function ClickSpecial(className, column, row)
    if className == "Classic" then
        if not IsStompTile(column, row) then return end

        Send("Special", {Column = column, Row = row})
    elseif className == "Hunter" then
        local key = TileKey(column, row)

        if picks[key] then
            picks[key] = nil
            board.RefreshPreview()
            return
        end

        if not IsTrapTile(column, row) then return end

        picks[key] = {Column = column, Row = row}

        -- Choices left plus picks made so far decide when the set is complete
        local tiles = {}
        local choices = 0

        for _, tile in pairs(picks) do
            table.insert(tiles, tile)
        end

        ForEachTile(function(choiceColumn, choiceRow)
            if IsTrapTile(choiceColumn, choiceRow) and not picks[TileKey(choiceColumn, choiceRow)] then
                choices += 1
            end
        end)

        if #tiles >= GetPickGoal(Classes.Hunter.Traps.Count, #tiles + choices) then
            Send("Special", {Tiles = tiles})
            return
        end

        board.RefreshPreview()
    elseif className == "Outlaw" then
        if not IsSmokeTile(column, row) then return end

        Send("Special", {Column = column, Row = row})
    elseif className == "Reaper" then
        local soul = BoardEffectsController.GetSoulAt(column, row)
        if not soul then return end

        Send("Special", {SoulId = soul.Id})
    elseif className == "HonoredOne" then
        local targetX, targetY = board.GetAimPosition()
        local kingColumn, kingRow = board.GetKingTile()

        local mode = GetSpecialMode()
        local tiles = mode == "MaxSingularity" and HonoredRules.GetMaxSingularity(kingColumn, kingRow, targetX, targetY) or HonoredRules.GetRepulsion(kingColumn, kingRow, targetX, targetY)
        if #tiles == 0 then return end

        Send("Special", {X = targetX, Y = targetY, Mode = mode})
    elseif className == "DisgracedOne" then
        local targetX, targetY = board.GetAimPosition()
        local kingColumn, kingRow = board.GetKingTile()
        local mode = GetSpecialMode()

        if mode == "FlameArrow" then
            local _, target = DisgracedRules.GetFlameArrow(kingColumn, kingRow, targetX, targetY, board.IsEnemyTile)

            if not target then
                board.ShowWarning("No Target")
                return
            end
        elseif #DisgracedRules.GetGlobalSlash(kingColumn, kingRow, targetX, targetY) == 0 then
            return
        end

        Send("Special", {X = targetX, Y = targetY, Mode = mode})
    end
end

-- Bolas only go out when the Hunting Strike spread would catch an enemy, Kings included
local function ClickHuntingStrike()
    local kingColumn, kingRow = board.GetKingTile()
    local targetX, targetY = board.GetAimPosition()
    local weapon = ShotgunRules.GetWeapon(Classes.Hunter.HuntingStrike.Weapon)
    local _, hitTiles = ShotgunRules.GetFireResult(kingColumn, kingRow, targetX, targetY, weapon, "Normal", board.IsEnemyTile)

    for _, tile in pairs(hitTiles or {}) do
        local enemy = PieceController.GetAt(tile.Column, tile.Row)

        if enemy and enemy.Team == "Black" then
            Send("Ultimate", {X = targetX, Y = targetY})
            return
        end
    end
end

local function ClickUltimate(className, column, row)
    if className == "Classic" then
        if not IsCastleTile(column, row) then return end

        Send("Ultimate", {Column = column, Row = row})
    elseif className == "Hunter" then
        ClickHuntingStrike()
    elseif className == "Outlaw" then
        if not IsAmbushTile(column, row) then return end

        Send("Ultimate", {Column = column, Row = row})
    end
end

-- Returns true when the click was used by an ability
function AbilityController.OnTileClicked(action, column, row)
    local state = board.GetTurnState()
    if not state or not state.Class then return false end

    if action == "Special" then
        if not board.TryAct(GetSpecialCost(), "Special") then return true end

        ClickSpecial(state.Class, column, row)
        return true
    elseif action == "Ultimate" then
        if not CanUltimate() then return true end

        ClickUltimate(state.Class, column, row)
        return true
    end

    return false
end

-- Abilities with no target fire as soon as they're selected, like Reload:
-- Reaper's High, and Monarch's Morale and Unyielding
function AbilityController.OnSelected(action)
    picks = {}

    local state = board.GetTurnState()
    if not state then return false end

    if action == "Special" then
        if state.Class ~= "Monarch" or not board.TryAct(GetSpecialCost(), "Special") then return false end

        Send("Special", {})
        return true
    end

    if action ~= "Ultimate" or not CanUltimate() then return false end

    if state.Class == "Reaper" then
        Send("Ultimate", {})
        return true
    end

    -- Cognitive Overload (Honored One) stuns everything at once; the Altar of Carnage (Disgraced One) rises behind the King
    if state.Class == "Monarch" or state.Class == "HonoredOne" or state.Class == "DisgracedOne" then
        if state.Class == "DisgracedOne" and not HasAltarRoom() then
            board.ShowWarning("No Room")
            board.ClearSelection()
            return true
        end

        Send("Ultimate", {})
        return true
    end

    return false
end

local init = false
function AbilityController.Init(boardApi)
    if init then return end
    init = true

    board = boardApi

    -- Right Click swaps a Special with two modes, except while aiming the shotgun (its alt mode)
    -- Board tiles sink mouse input, so processed isn't checked here
    UserInputService.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton2 then return end
        if not GetSpecialMode() or board.IsSelected("Fire") then return end

        SwapSpecialMode()
    end)
end

return AbilityController
