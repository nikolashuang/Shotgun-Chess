local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local SiegeSpriteConfig = require(ReplicatedStorage.Shared.Sprites.SiegeSpriteConfig)
local ArmoryArt = require(ReplicatedStorage.Shared.UI.ArmoryArt)
local BoardController = require(script.Parent.BoardController)
local PieceController = require(script.Parent.PieceController)
local SupplyRoomController = require(script.Parent.SupplyRoomController)
local SiegeHudController = require(script.Parent.SiegeHudController)
local SiegeCampController = require(script.Parent.SiegeCampController)
local SiegeShopController = require(script.Parent.SiegeShopController)
local SiegeLayoutController = require(script.Parent.SiegeLayoutController)
local SupplyPanelController = require(script.Parent.SupplyPanelController)
local ActionPanelController = require(script.Parent.ActionPanelController)
local SummonPanelController = require(script.Parent.SummonPanelController)
local TerrainController = require(script.Parent.TerrainController)
local ArtifactTooltip = require(script.Parent.Parent.UI.ArtifactTooltip)
local ExpeditionUI = require(script.Parent.Expedition.ExpeditionUI)
local ScreenPages = require(script.Parent.Parent.UI.ScreenPages)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local REPAIR_COLOR = Color3.fromHex("8EE04A")
local LOW_TIME_COLOR = Color3.fromHex("C8644F")
local TEXT_COLOR = Color3.fromHex("E9E3D6")
local PANEL_COLOR = Color3.fromHex("271F29")
local TITLE_COLOR = Color3.fromHex("F1D4AC")
local FONT = Font.new("rbxasset://fonts/families/Fondamento.json")
local DOOR_COLOR = Color3.fromHex("D4A85A")
local BALLISTA_COLOR = Color3.fromHex("FF9A3C")
local MOVE_COLOR = Color3.fromHex("6FB7E8")
-- Build Mode tints the players' half dark blue and outlines each tile in the tool's color: green while repairing, red
-- while destroying, blue for placing and moving. The outlines surge in waves up the board
local BUILD_TINT = Color3.fromHex("0D2266")
local BUILD_TINT_TRANSPARENCY = 0.45
local BUILD_LINE = Color3.fromHex("4F8BE0")
local TOOL_LINES = {
    Repair = Color3.fromHex("5BE06B"),
    Destroy = Color3.fromHex("E04848"),
}
-- Radians a second the surge moves at, radians between one row and the next, and the outline's thickness range
local SURGE_SPEED = 3
local SURGE_ROW_STEP = 0.7
local SURGE_MIN_THICKNESS = 1
local SURGE_MAX_THICKNESS = 3
-- The opening intermission keeps its message up, and Ready's outline pulses gold so it's easy to find
local SETUP_TEXT = "Set up your defenses - press Ready to start wave 1"
local BUILDER_TEXT = "Build your base - no waves come here"
local READY_GLOW = Color3.fromHex("F7D66E")
local READY_GLOW_THICKNESS = 4
local READY_GLOW_TIME = 0.6
local BOLT_FLIGHT_TIME = 0.25
-- Turn timers turn red with this many seconds left
local LOW_TIME = 10
-- The Silver card's middle in the turn bar: above the respawns in solo, level with the timers in co-op
local SILVER_Y = 0.34
local COOP_SILVER_Y = 0.56
-- Ready's left edge and width in the turn bar, beside End Turn; wider on a clear board, where it also shows the early
-- start's bonus
local READY_X, READY_WIDTH = 0.5, 0.2
local EARLY_X, EARLY_WIDTH = 0.24, 0.47

-- Siege's HUD on the game board: the wave and its timers above the board, the base's health on the right, and the
-- King's Silver and respawns on the left (SiegeHudController lays out the actions and the Inventory). Also starts
-- runs from the Singleplayer screen and wires up the supply room
local SiegeController = {}

local hud = nil
local board = nil
local infoLabel = nil
local silverCard = nil
local respawnLabel = nil
local baseCard = nil
-- Over the supply room's doors while the King stands on one during his turn
local doorButton = nil
-- Ends the intermission, or starts the next wave early on a clear board, once enough players have pressed it
local readyButton = nil
local readyStroke = nil
local readyStrokeColor = nil
local readyStrokeThickness = nil
local readyPulse = nil
local isReadyGlowing = false
local setupCall = nil
-- The Ready voters whose avatars are up, as a key
local shownReadyVoters = ""
-- A Ballista picked for firing, and the marks along its line
local aimedBallista = nil
local ballistaMarks = {}
-- The bought barrier being placed, and the marks on the tiles it can go on
local placingName = nil
local placeMarks = {}
-- Dragging the mouse while placing puts one on every free tile it crosses: the tiles done this drag and how many the
-- King had when it started
local isDragging = false
local dragTiles = {}
local dragCount = 0
-- A barrier on the board picked up to move on a clear board, and the outline on its tile
local movingId = nil
local movingMark = nil
-- Build Mode's tool ("Place", "Move", "Repair", "Destroy"; nil when it's off) and the tint over every tile
local buildTool = nil
local buildTints = {}
-- The outlines and their rows, for the surge, and the connection that animates them while Build Mode is on
local buildLines = {}
local surgeConnection = nil
local resultOverlay = nil

-- The last Siege turn state and when it arrived, for counting the timers down between updates
local state = nil
local receivedAt = 0
local repairMarks = {}

local function FormatTime(seconds)
    seconds = math.max(math.ceil(seconds), 0)

    return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function SetShown(isShown)
    -- The Base Builder has no waves, so no Silver, respawns or base to watch
    local isRun = isShown and not (state and state.Siege and state.Siege.isBuilder)
    infoLabel.Visible = isShown
    silverCard.Visible = isRun
    respawnLabel.Visible = isRun and not state.Coop
    baseCard.Frame.Visible = isRun
    SiegeHudController.Apply(isShown)

    if not isShown then
        doorButton.Visible = false
        readyButton.Visible = false
        SiegeCampController.Clear()
        SupplyPanelController.Close()
        SiegeShopController.Update(nil)
    end

    ArtifactTooltip.Descriptions = isShown and SiegeConfig.Minsky.Descriptions or {}
end

--REPAIR--

local function ClearRepairMarks()
    for _, mark in ipairs(repairMarks) do
        mark:Destroy()
    end

    repairMarks = {}
end

-- Every damaged barrier on the board; Build Mode's Repair reaches them all
local function GetRepairable()
    local barriers = {}

    for _, piece in ipairs(PieceController.GetTeamPieces("White")) do
        local rig = piece.Rig

        if SiegeConfig.IsBarrier(piece.Type) and rig.Health and rig.Health < rig.MaxHealth then
            table.insert(barriers, piece)
        end
    end

    return barriers
end

-- Outlines the damaged barriers while Build Mode's Repair is picked
local function DrawRepairMarks()
    ClearRepairMarks()
    if buildTool ~= "Repair" then return end

    for _, piece in ipairs(GetRepairable()) do
        local tile = board:FindFirstChild(BoardRules.GetTileName(piece.Rig.Column, piece.Rig.Row))

        if tile then
            local mark = Instance.new("UIStroke")
            mark.Name = "RepairMark"
            mark.Color = REPAIR_COLOR
            mark.Thickness = 3
            mark.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            mark.Parent = tile
            table.insert(repairMarks, mark)
        end
    end
end

-- Build Mode's Repair: a click on a damaged barrier patches it up from the team's plank pile. Returns true when the
-- click was for this
local function OnRepairClick(column, row)
    if buildTool ~= "Repair" or not state then return false end

    local piece = PieceController.GetAt(column, row)
    local isDamaged = piece ~= nil and piece.Team == "White" and SiegeConfig.IsBarrier(piece.Type) and piece.Rig.Health < piece.Rig.MaxHealth
    if not isDamaged then return true end

    local repair = state.Siege.Repair

    if state.Siege.TeamMaterials < repair.Materials then
        BoardController.ShowCall(repair.Materials == 1 and "The plank pile is empty" or string.format("A repair takes %d materials", repair.Materials), LOW_TIME_COLOR)
        return true
    end

    BoardRemote:FireServer("Repair", piece.Id)

    return true
end

--BALLISTA--

local function ClearBallistaMarks()
    for _, mark in ipairs(ballistaMarks) do
        mark:Destroy()
    end

    ballistaMarks = {}
    aimedBallista = nil
end

-- The 6 tiles its bolt will cross, straight up the board
local function GetBallistaLine(piece)
    local tiles = {}

    for step = 1, SiegeConfig.Barriers.BallistaBarrier.RANGE do
        local row = piece.Rig.Row + step
        if not BoardRules.IsOnBoard(piece.Rig.Column, row) then break end

        table.insert(tiles, {piece.Rig.Column, row})
    end

    return tiles
end

local function MarkTiles(tiles, color, thickness)
    local marks = {}

    for _, tile in ipairs(tiles) do
        local frame = board:FindFirstChild(BoardRules.GetTileName(tile[1], tile[2]))

        if frame then
            local mark = Instance.new("UIStroke")
            mark.Name = "BallistaMark"
            mark.Color = color
            mark.Thickness = thickness
            mark.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            mark.Parent = frame
            table.insert(marks, mark)
        end
    end

    return marks
end

-- First click on a Ballista next to the King shows its line, a second click anywhere on it fires
-- Returns true when the click was for a Ballista
local function OnBallistaClick(column, row)
    if aimedBallista then
        local piece = aimedBallista
        local isOnLine = piece.Rig.Column == column and piece.Rig.Row == row

        for _, tile in ipairs(GetBallistaLine(piece)) do
            if tile[1] == column and tile[2] == row then
                isOnLine = true
            end
        end

        ClearBallistaMarks()

        if isOnLine then
            BoardRemote:FireServer("Ballista", piece.Id)
        end

        return true
    end

    local piece = PieceController.GetAt(column, row)
    if not piece or piece.Type ~= "BallistaBarrier" or not state or state.Phase ~= "PlayerTurn" then return false end

    local _, kingColumn, kingRow = BoardController.GetKing()
    if not kingColumn or BoardRules.GetDistance(kingColumn, kingRow, column, row) > 1 then
        BoardController.ShowCall("Stand next to the Ballista to fire it", LOW_TIME_COLOR)
        return true
    end

    local readyTurn = state.Siege.Ballistas[tostring(piece.Id)] or 0
    if readyTurn > state.Turn then
        local turns = readyTurn - state.Turn
        BoardController.ShowCall(turns == 1 and "Reloading: 1 turn" or string.format("Reloading: %d turns", turns), LOW_TIME_COLOR)
        return true
    end

    if state.FreePlay then
        BoardController.ShowCall("Locked between waves", LOW_TIME_COLOR)
        return true
    end

    if state.Energy < SiegeConfig.Barriers.BallistaBarrier.COST then
        BoardController.ShowCall("Not Enough Energy", LOW_TIME_COLOR)
        return true
    end

    aimedBallista = piece
    ballistaMarks = MarkTiles(GetBallistaLine(piece), BALLISTA_COLOR, 3)

    return true
end

local function ToBoardPosition(column, row)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5) / BoardConfig.SIZE)
end

-- The Ballista kicks and its bolt flies up the board to the end of its line
local function OnBallistaFired(ballistaId, tiles)
    local ballista = PieceController.Get(ballistaId)
    if not ballista then return end

    ballista.Rig.Sprite:Play("Fire")

    local last = tiles[#tiles]
    if not last then return end

    local rect = SiegeSpriteConfig.Rects.BallistaBolt
    local bolt = Instance.new("ImageLabel")
    bolt.Name = "BallistaBolt"
    bolt.BackgroundTransparency = 1
    bolt.Image = SiegeSpriteConfig.ASSET_ID
    bolt.ImageRectOffset = Vector2.new(rect[1], rect[2])
    bolt.ImageRectSize = Vector2.new(rect[3], rect[4])
    bolt.ResampleMode = Enum.ResamplerMode.Pixelated
    bolt.AnchorPoint = Vector2.new(0.5, 0.5)
    bolt.Size = UDim2.fromScale(SpriteConfig.CELL_TILES / BoardConfig.SIZE, SpriteConfig.CELL_TILES / BoardConfig.SIZE)
    bolt.Position = ToBoardPosition(ballista.Rig.Column, ballista.Rig.Row)
    bolt.ZIndex = BoardConfig.SIZE + 2
    bolt.Interactable = false
    bolt.Parent = board:FindFirstChild("Pieces") or board

    local flight = TweenService:Create(bolt, TweenInfo.new(BOLT_FLIGHT_TIME, Enum.EasingStyle.Linear), {Position = ToBoardPosition(last[1], last[2])})
    flight.Completed:Connect(function()
        bolt:Destroy()
    end)
    flight:Play()
end

-- Co-op: clicking a downed teammate next to the King gets him back up (REVIVE_COST energy, checked on the server)
local function OnReviveClick(column, row)
    local piece = PieceController.GetAt(column, row)
    if not piece or not piece.Rig.isDowned then return false end

    local _, kingColumn, kingRow = BoardController.GetKing()
    if not kingColumn or BoardRules.GetDistance(kingColumn, kingRow, column, row) > SiegeConfig.REVIVE_RANGE then
        BoardController.ShowCall("Stand next to him to revive him")
        return true
    end

    if state and not state.FreePlay and state.Energy < SiegeConfig.REVIVE_COST then
        BoardController.ShowCall("Not Enough Energy", LOW_TIME_COLOR)
        return true
    end

    BoardRemote:FireServer("Revive", piece.Id)
    return true
end

--CAMP--

local function ClearPlaceMarks()
    for _, mark in ipairs(placeMarks) do
        mark:Destroy()
    end

    placeMarks = {}
end

local function CanPlaceAt(column, row)
    local _, kingColumn, kingRow = BoardController.GetKing()
    if column == kingColumn and row == kingRow then return false end
    if SiegeConfig.IsDoor(column, row) or TerrainController.IsWall(column, row) then return false end

    return PieceController.GetAt(column, row) == nil
end

-- Barriers only go on the players' half of the board; walking isn't limited
local function CanBuildAt(column, row)
    return SiegeConfig.IsBuildRow(row) and CanPlaceAt(column, row)
end

local function SetMoving(pieceId)
    movingId = pieceId

    if movingMark then
        movingMark:Destroy()
        movingMark = nil
    end

    local piece = pieceId and PieceController.Get(pieceId)
    local tile = piece and board:FindFirstChild(BoardRules.GetTileName(piece.Rig.Column, piece.Rig.Row))

    if tile then
        movingMark = Instance.new("UIStroke")
        movingMark.Name = "MovingMark"
        movingMark.Color = MOVE_COLOR
        movingMark.Thickness = 4
        movingMark.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        movingMark.Parent = tile
    elseif pieceId then
        movingId = nil
    end
end

-- Outlines every tile the picked barrier can go on, or be moved to, in blue (green is only for repairs)
local function DrawPlaceMarks()
    ClearPlaceMarks()
    if not placingName and not movingId then return end

    local tiles = {}

    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            if CanBuildAt(column, row) then
                table.insert(tiles, {column, row})
            end
        end
    end

    placeMarks = MarkTiles(tiles, MOVE_COLOR, 2)
end

local function OnPlace(name)
    placingName = name
    SetMoving(nil)
    DrawPlaceMarks()

    if name then
        SiegeShopController.Close()
        BoardController.ShowCall("Click or drag across tiles to place")
    end
end

--BUILD MODE--

local function ClearBuildTints()
    for _, tint in ipairs(buildTints) do
        tint:Destroy()
    end

    buildTints = {}
    buildLines = {}

    if surgeConnection then
        surgeConnection:Disconnect()
        surgeConnection = nil
    end
end

-- Each row's outlines brighten and thicken a moment after the row below, so the surge rolls up the board
local function Surge()
    local now = time()

    for _, entry in ipairs(buildLines) do
        local pulse = (math.sin(now * SURGE_SPEED - entry.Row * SURGE_ROW_STEP) + 1) / 2
        entry.Line.Thickness = SURGE_MIN_THICKNESS + (SURGE_MAX_THICKNESS - SURGE_MIN_THICKNESS) * pulse
        entry.Line.Transparency = 0.6 * (1 - pulse)
    end
end

-- Only the players' half, where barriers can go, so the build area reads at a glance
local function DrawBuildTints()
    ClearBuildTints()

    local lineColor = TOOL_LINES[buildTool] or BUILD_LINE

    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            local tile = SiegeConfig.IsBuildRow(row) and board:FindFirstChild(BoardRules.GetTileName(column, row))

            if tile then
                local tint = Instance.new("Frame")
                tint.Name = "BuildTint"
                tint.BackgroundColor3 = BUILD_TINT
                tint.BackgroundTransparency = BUILD_TINT_TRANSPARENCY
                tint.BorderSizePixel = 0
                tint.Size = UDim2.fromScale(1, 1)
                tint.Interactable = false
                tint.Parent = tile

                local line = Instance.new("UIStroke")
                line.Color = lineColor
                line.Thickness = SURGE_MIN_THICKNESS
                line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                line.Parent = tint

                table.insert(buildTints, tint)
                table.insert(buildLines, {Line = line, Row = row})
            end
        end
    end

    Surge()
    surgeConnection = RunService.RenderStepped:Connect(Surge)
end

local function OnBuildTool(tool)
    local wasOn = buildTool ~= nil
    buildTool = tool

    SetMoving(nil)
    if tool and not wasOn then
        SiegeShopController.Close()
    end

    -- Each tool has its own tint color
    if tool then
        DrawBuildTints()
    else
        ClearBuildTints()
    end
    DrawPlaceMarks()
    DrawRepairMarks()
end

-- The tile under the mouse, or nil off the board
local function GetMouseTile()
    -- The mouse is measured from the top of the window, the board from below the top bar
    local mouse = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
    local relative = (mouse - board.AbsolutePosition) / board.AbsoluteSize
    if relative.X < 0 or relative.X >= 1 or relative.Y < 0 or relative.Y >= 1 then return nil end

    local size = BoardConfig.SIZE
    return math.floor(relative.X * size) + 1, size - math.floor(relative.Y * size)
end

-- Build Mode's Destroy: takes the barrier under the mouse down into Build Mode's stock, once per tile a drag crosses
local function DestroyUnderMouse()
    local column, row = GetMouseTile()
    if not column or not state or not state.Siege.canPlace then return end

    local key = column * 100 + row
    local piece = PieceController.GetAt(column, row)
    if dragTiles[key] or not piece or piece.Team ~= "White" or not SiegeConfig.IsBarrier(piece.Type) then return end

    dragTiles[key] = true
    BoardRemote:FireServer("RemoveBarrier", piece.Id)
end

-- Places the picked barrier on the tile under the mouse, once per tile a drag crosses
local function PlaceUnderMouse()
    if buildTool == "Destroy" then
        DestroyUnderMouse()
        return
    end

    local column, row = GetMouseTile()
    if not column or not placingName or not state or not state.Siege.canPlace then return end

    local key = column * 100 + row
    if dragTiles[key] or not CanBuildAt(column, row) then return end

    local placed = 0
    for _ in pairs(dragTiles) do
        placed += 1
    end
    if placed >= dragCount then return end

    dragTiles[key] = true
    BoardRemote:FireServer("PlaceBarrier", placingName, column, row)
end

local function StartDrag()
    if not state or not state.Siege.canPlace then return end
    if not placingName and buildTool ~= "Destroy" then return end

    isDragging = true
    dragTiles = {}
    dragCount = state.Siege.Barriers[placingName] or 0
    PlaceUnderMouse()
end

-- Build Mode's Move: clicking a barrier picks it up and clicking a free tile puts it down there. Returns true when the
-- click was for this
local function OnMoveClick(column, row)
    if buildTool ~= "Move" or not state or not state.Siege.canPlace then
        if movingId then
            SetMoving(nil)
            DrawPlaceMarks()
        end
        return false
    end

    local piece = PieceController.GetAt(column, row)
    local isBarrier = piece ~= nil and piece.Team == "White" and SiegeConfig.IsBarrier(piece.Type)

    if movingId then
        local moving = movingId
        SetMoving(nil)

        if isBarrier and piece.Id ~= moving then
            SetMoving(piece.Id)
        elseif not piece and CanBuildAt(column, row) then
            BoardRemote:FireServer("MoveBarrier", moving, column, row)
        end

        DrawPlaceMarks()
        return true
    end

    if not isBarrier then return false end

    SiegeShopController.Close()
    SetMoving(piece.Id)
    DrawPlaceMarks()
    BoardController.ShowCall("Click a tile to move it")

    return true
end

-- In Build Mode, right-clicking a barrier takes it down whatever the tool
local function OnRightClick()
    if not buildTool or not state or not state.Siege.canPlace then return end

    local column, row = GetMouseTile()
    local piece = column and PieceController.GetAt(column, row)
    if not piece or piece.Team ~= "White" or not SiegeConfig.IsBarrier(piece.Type) then return end

    if movingId == piece.Id then
        SetMoving(nil)
        DrawPlaceMarks()
    end

    BoardRemote:FireServer("RemoveBarrier", piece.Id)
end

-- Placing a barrier on a clear board, then the intermission's clicks: visiting a merchant, or walking to a tile
-- (while no action is picked)
local function OnCampClick(column, row)
    if not state then return false end

    -- Placing is done on mouse down and while dragging (StartDrag), so the click itself has nothing left to do
    if placingName and state.Siege.canPlace then
        return true
    end

    -- Build Mode's clicks are its tools' alone: no walking or shopping until it's off
    if buildTool then
        return true
    end

    if not state.Siege.isIntermission then return false end

    local merchant = SiegeCampController.GetMerchantAt(column, row)
    if merchant then
        ActionPanelController.ClearSelection()
        BoardRemote:FireServer("Visit", merchant)
        return true
    end

    if ActionPanelController.SelectedAction then return false end

    if CanPlaceAt(column, row) or SiegeConfig.IsDoor(column, row) then
        SiegeShopController.Close()
        BoardRemote:FireServer("CampWalk", column, row)
    end

    return true
end

-- Every board click comes here first: Build Mode's Repair, reviving, the Ballista, then the intermission's camp
local function OnTileClick(column, row)
    if OnRepairClick(column, row) then return true end
    if OnReviveClick(column, row) then return true end
    if OnMoveClick(column, row) then return true end
    if OnBallistaClick(column, row) then return true end

    return OnCampClick(column, row)
end

--DOORS--

-- Across the bottom of both door tiles, which move to the middle of a bigger co-op board
local function PlaceDoorButton()
    local doors = SiegeConfig.GetDoorTiles()
    local first = doors[1]
    local size = BoardConfig.SIZE

    doorButton.Position = UDim2.fromScale((first[1] - 1) / size, (size - first[2] + 1) / size)
    doorButton.Size = UDim2.fromScale(#doors / size, 0.4 / size)
end

local function UpdateDoorButton()
    doorButton.Visible = state ~= nil and state.Phase == "PlayerTurn" and state.Siege.OnDoor and not SupplyRoomController.IsOpen()
    if doorButton.Visible then
        PlaceDoorButton()
    end
end

-- A gold button across the bottom of both door tiles, under the King's feet
local function BuildDoorButton()
    doorButton = Instance.new("TextButton")
    doorButton.Name = "SupplyDoorButton"
    doorButton.AnchorPoint = Vector2.new(0, 1)
    doorButton.BackgroundColor3 = DOOR_COLOR
    doorButton.BorderSizePixel = 0
    doorButton.AutoButtonColor = true
    doorButton.FontFace = FONT
    doorButton.TextScaled = true
    doorButton.TextColor3 = PANEL_COLOR
    doorButton.Text = "Enter"
    doorButton.ZIndex = 7
    doorButton.Visible = false
    doorButton.Parent = board

    local stroke = Instance.new("UIStroke")
    stroke.Color = TITLE_COLOR
    stroke.Thickness = 2
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = doorButton

    doorButton.Activated:Connect(function()
        doorButton.Visible = false
        BoardRemote:FireServer("EnterSupply")
    end)
end

--HUD--

-- The early start's bonus shrinks with the wave timer, so it's written again every second
local function SetReadyGlow(isOn)
    if isOn == isReadyGlowing or not readyStroke then return end
    isReadyGlowing = isOn

    if isOn then
        readyStroke.Color = READY_GLOW
        readyPulse:Play()
    else
        readyPulse:Cancel()
        readyStroke.Color = readyStrokeColor
        readyStroke.Thickness = readyStrokeThickness
    end
end

-- The opening intermission's message, up until wave 1 comes
local function SetSetupCall(isOn, isBuilder)
    if isOn and not setupCall then
        setupCall = BoardController.ShowCall(isBuilder and BUILDER_TEXT or SETUP_TEXT, nil, true)
    elseif not isOn and setupCall then
        BoardController.HideCall(setupCall)
        setupCall = nil
    end
end

local function UpdateReady(elapsed)
    local siege = state.Siege
    local isEarly = state.FreePlay and siege.WaveIn ~= nil

    readyButton.Visible = (siege.isIntermission or isEarly) and state.Phase ~= "Over" and not siege.isBuilder
    readyButton.Position = UDim2.new(isEarly and EARLY_X or READY_X, 0, readyButton.Position.Y.Scale, readyButton.Position.Y.Offset)
    readyButton.Size = UDim2.new(isEarly and EARLY_WIDTH or READY_WIDTH, 0, readyButton.Size.Y.Scale, readyButton.Size.Y.Offset)

    SetReadyGlow(readyButton.Visible and siege.isOpening == true and not siege.isReady)
    -- Co-op: who has pressed Ready or Start Early (one vote), over the button; redrawn only when it changes
    local voters = readyButton.Visible and state.Coop and siege.ReadyVoters or {}
    local key = table.concat(voters, ",")
    if key ~= shownReadyVoters then
        shownReadyVoters = key
        ExpeditionUI.SetVoteIcons(readyButton, voters, false)

        -- Half on the button's bottom edge like End Turn's ended-turn row, since the board sits right above it
        local row = readyButton:FindFirstChild("VoteIcons")
        if row then
            row.AnchorPoint = Vector2.new(0.5, 0.5)
            row.Position = UDim2.fromScale(0.5, 1)
            row.Size = UDim2.fromScale(1, 0.6)
        end
    end

    if siege.isReady then
        readyButton.Label.Text = "Waiting..."
    elseif isEarly then
        readyButton.Label.Text = string.format("Start Early  +%d Gold  +%d Silver", SiegeConfig.GetEarlyBonus(siege.Wave, siege.WaveIn - elapsed))
    else
        readyButton.Label.Text = "Ready"
    end
end

local function UpdateText()
    if not state then return end

    local siege = state.Siege
    local elapsed = time() - receivedAt
    -- Wave 0 is the run's opening intermission, before wave 1
    local parts = {siege.isBuilder and "Base Builder" or siege.Wave > 0 and string.format("Wave %d", siege.Wave) or "Setting up"}

    if siege.WaveIn then
        table.insert(parts, string.format("Next wave %s", FormatTime(siege.WaveIn - elapsed)))

        if state.FreePlay then
            table.insert(parts, "Board clear")
        end
    elseif siege.isIntermission and not siege.isBuilder then
        table.insert(parts, "Intermission")
    elseif siege.isHolding then
        table.insert(parts, "Clear the wave")
    end
    local turnLeft = siege.TurnLeft and siege.TurnLeft - elapsed

    if turnLeft then
        table.insert(parts, string.format("Turn %s", FormatTime(turnLeft)))
    end

    UpdateReady(elapsed)
    infoLabel.Text = table.concat(parts, "   ")
    infoLabel.TextColor3 = turnLeft and turnLeft <= LOW_TIME and LOW_TIME_COLOR or TEXT_COLOR

    silverCard.Amount.Text = string.format("%d Silver", siege.Silver)
    silverCard.Position = UDim2.fromScale(silverCard.Position.X.Scale, state.Coop and COOP_SILVER_Y or SILVER_Y)
    -- Hidden in co-op, where teammates revive a fallen King instead
    respawnLabel.Text = string.format("Respawns %d", siege.Respawns)

    SupplyRoomController.SetStatus({
        Bag = siege.Bag, BagSize = siege.BagSize, Silver = siege.Silver,
        Pile = siege.TeamMaterials,
        TeamShells = siege.Shells,
        TurnLeft = turnLeft and FormatTime(turnLeft) or nil,
    })
end

local function SetBaseHealth(health, maxHealth)
    baseCard.Fill.Size = UDim2.fromScale(math.clamp(health / maxHealth, 0, 1), 1)
    baseCard.Text.Text = string.format("%d/%d", health, maxHealth)
end

-- An enemy lunges at a door; the base's card drops as the blow lands
local function OnBaseAttacked(pieceId, column, row, baseHealth)
    local piece = PieceController.Get(pieceId)
    local maxHealth = SiegeConfig.BASE_HEALTH

    if not piece then
        SetBaseHealth(baseHealth, maxHealth)
        return
    end

    piece.Rig:Lunge(column, row, function()
        SetBaseHealth(baseHealth, maxHealth)
        piece.Rig.Sprite:Play("Hit")
    end)
end

local function OnTurnState(turnState)
    -- Co-op Kings who fall lie on their tiles until revived
    PieceController.KeepFallenKings = turnState.Siege ~= nil and turnState.Coop == true
    SiegeLayoutController.Update(turnState)

    if not turnState.Siege then
        state = nil
        SetShown(false)
        SetSetupCall(false)
        SetReadyGlow(false)
        return
    end

    state = turnState
    receivedAt = time()
    SetShown(true)
    SupplyRoomController.SetClass(turnState.Class)

    local siege = turnState.Siege
    SetBaseHealth(siege.BaseHealth, siege.BaseMaxHealth)
    SiegeCampController.SetShown(siege.hasCamp)
    SetSetupCall(siege.isOpening == true and turnState.Phase ~= "Over", siege.isBuilder)

    SiegeHudController.Update(turnState)
    UpdateDoorButton()

    SupplyPanelController.Update(siege)
    SiegeShopController.Update(turnState)
    SummonPanelController.SetAllowed(siege.Summonable)

    if placingName and (not siege.canPlace or (siege.Barriers[placingName] or 0) <= 0) and not isDragging then
        SiegeHudController.StopPlacing()
    end
    if movingId and (not siege.canPlace or not PieceController.Get(movingId)) then
        SetMoving(nil)
    elseif movingId then
        -- Redrawn in case it was moved
        SetMoving(movingId)
    end
    DrawPlaceMarks()

    if aimedBallista and turnState.Phase ~= "PlayerTurn" then
        ClearBallistaMarks()
    end

    -- Repaired barriers drop off the outlines
    DrawRepairMarks()

    UpdateText()
end

local function ShowResult(summary)
    local panel = resultOverlay.ResultPanel
    local waves = summary.Held == 1 and "1 wave" or string.format("%d waves", summary.Held)

    panel.Title.Text = "Siege Over"
    panel.Rewards.Text = table.concat({
        summary.Reason,
        string.format("Held for %s", waves),
        string.format("+%d Gold", summary.Gold),
        string.format("+%d XP", summary.Exp),
    }, "\n")
    panel.ContinueButton.Visible = true
    resultOverlay.Visible = true
    SupplyRoomController.Reset()
end

-- A copy of a Studio HUD element, so Siege's own pieces of HUD match the rest
local function CloneLabel(template, name, position, size)
    local label = template:Clone()
    label.Name = name
    label.Position = position
    label.Size = size
    label.Visible = false
    label.Parent = template.Parent

    return label
end

--START--

function SiegeController.Start()
    ScreenPages.Show(nil)
    hud.Enabled = true
    BoardRemote:FireServer("StartMatch", "Siege")
end

-- Practice's Base Builder: a Siege board to build on from a template (SiegeConfig.Templates), with no waves
function SiegeController.StartBuilder(template)
    ScreenPages.Show(nil)
    hud.Enabled = true
    BoardRemote:FireServer("StartMatch", "SiegeBuilder", template)
end

-- A co-op party's run has started on the server: every member goes to the board
local function OnCoopStarted()
    ScreenPages.Show(nil)
    hud.Enabled = true
end

local init = false
function SiegeController.Init()
    if init then return end
    init = true

    hud = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD")
    resultOverlay = hud:WaitForChild("ResultOverlay")

    local root = hud:WaitForChild("Root")
    local turnBar = root:WaitForChild("TurnBar")
    board = root:WaitForChild("BoardFrame"):WaitForChild("Board")

    -- The duel clock's spot above the board
    local clock = turnBar:WaitForChild("DuelClock")
    infoLabel = CloneLabel(clock, "SiegeInfo", clock.Position, clock.Size)
    infoLabel.Size = UDim2.fromScale(0.44, clock.Size.Y.Scale)
    infoLabel.TextScaled = true

    -- Expedition's Silver card and the respawns, just left of the board so pieces in the top corner don't cover them
    local expedition = Players.LocalPlayer.PlayerGui:WaitForChild("ExpeditionScreen")
    local silver = expedition:WaitForChild("Root"):WaitForChild("MapView"):WaitForChild("RunPanel"):WaitForChild("Silver")
    silverCard = CloneLabel(silver, "SiegeSilver", UDim2.fromScale(-0.02, SILVER_Y), UDim2.fromScale(0.22, 0.54))
    silverCard.AnchorPoint = Vector2.new(1, 0.5)
    silverCard.Parent = turnBar

    respawnLabel = CloneLabel(clock, "SiegeRespawns", UDim2.fromScale(-0.02, 0.86), UDim2.fromScale(0.22, 0.42))
    respawnLabel.AnchorPoint = Vector2.new(1, 0.5)
    respawnLabel.TextXAlignment = Enum.TextXAlignment.Right

    -- The rival's health card on the right, as the base's
    local baseFrame = turnBar:WaitForChild("RivalHealth"):Clone()
    baseFrame.Name = "BaseHealth"
    baseFrame.Caption.Text = "Base"
    baseFrame.Visible = false
    baseFrame.Parent = turnBar
    ArmoryArt.SetIcon(baseFrame.PortraitFrame.Portrait, "Siege")

    -- One tick per point would be 200 ticks, so the base's bar is a plain fill
    local bar = baseFrame:WaitForChild("HealthBar")
    for _, child in ipairs(bar:GetChildren()) do
        if child.Name ~= "Fill" and child:IsA("GuiObject") then
            child:Destroy()
        end
    end

    baseCard = {Frame = baseFrame, Text = baseFrame:WaitForChild("HealthText"), Fill = bar:WaitForChild("Fill")}

    SiegeHudController.Init()
    SiegeCampController.Init()

    -- Between the turn count and End Turn while the intermission waits for everyone
    local endTurn = turnBar:WaitForChild("EndTurnButton")
    readyButton = endTurn:Clone()
    readyButton.Name = "ReadyButton"
    readyButton.Position = UDim2.new(READY_X, 0, endTurn.Position.Y.Scale, endTurn.Position.Y.Offset)
    readyButton.Size = UDim2.new(READY_WIDTH, 0, endTurn.Size.Y.Scale, endTurn.Size.Y.Offset)
    readyButton.Label.Text = "Ready"
    readyButton.Visible = false
    readyButton.Parent = turnBar
    readyButton.Activated:Connect(function()
        BoardRemote:FireServer("SiegeReady")
    end)

    readyStroke = readyButton:FindFirstChildOfClass("UIStroke")
    if readyStroke then
        readyStrokeColor = readyStroke.Color
        readyStrokeThickness = readyStroke.Thickness
        readyPulse = TweenService:Create(readyStroke, TweenInfo.new(READY_GLOW_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
            Thickness = READY_GLOW_THICKNESS,
        })
    end

    BuildDoorButton()
    SupplyPanelController.Init()
    SiegeShopController.Init()
    SiegeLayoutController.Init()
    SiegeHudController.OnPlace = OnPlace
    SiegeHudController.OnBuildTool = OnBuildTool

    BoardController.OnTileClick = OnTileClick

    SupplyRoomController.OnAmmoCabinet = function()
        BoardRemote:FireServer("Supply", "Ammo")
    end
    -- Back out on the door: teammates stop seeing his King down there, and the button comes back for another trip in
    SupplyRoomController.OnLeft = function()
        BoardRemote:FireServer("LeaveSupply")
        UpdateDoorButton()
    end
    SupplyRoomController.OnWalk = function(x, y)
        BoardRemote:FireServer("RoomWalk", x, y)
    end

    BoardRemote.OnClientEvent:Connect(function(action, ...)
        if action == "TurnState" then
            OnTurnState(...)
        elseif action == "MatchStarted" then
            state = nil
            ClearRepairMarks()
            SetShown(false)
            SetSetupCall(false)
            SetReadyGlow(false)
            SupplyRoomController.Reset()
        elseif action == "BaseAttacked" then
            OnBaseAttacked(...)
        elseif action == "ShopOpened" then
            SiegeShopController.Open(...)
        elseif action == "Terrain" and state then
            -- New terrain puts every summon card back; which ones he has goes by his Badge and Pendant
            task.defer(function()
                if state then
                    SummonPanelController.SetAllowed(state.Siege.Summonable)
                end
            end)
        elseif action == "SiegeCall" then
            BoardController.ShowCall((...))
        elseif action == "PieceRepaired" then
            local repairedId, repairedHealth = ...
            PieceController.Heal(repairedId, repairedHealth, nil, true)
        elseif action == "BallistaFired" then
            OnBallistaFired(...)
        elseif action == "BarrierDropped" then
            local piece = PieceController.Get((...))
            if piece then
                piece.Rig:Drop()
            end
        elseif action == "SiegeCoopStarted" then
            OnCoopStarted()
        elseif action == "SupplyRoom" then
            local _, others = ...
            SupplyRoomController.Open(others)
        elseif action == "RoomKing" then
            local event, userId, first, second, third = ...
            if event == "Enter" then
                SupplyRoomController.ShowTeammate(userId, first, second, third)
            elseif event == "Walk" then
                SupplyRoomController.WalkTeammate(userId, first, second)
            elseif event == "Leave" then
                SupplyRoomController.RemoveTeammate(userId)
            end
        elseif action == "SiegeResult" then
            ShowResult(...)
        end
    end)

    UserInputService.InputBegan:Connect(function(input)
        if not state or not hud.Enabled or SupplyRoomController.IsOpen() then return end

        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            StartDrag()
        elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
            OnRightClick()
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if isDragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            PlaceUnderMouse()
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 or not isDragging then return end

        isDragging = false
        if placingName and state and (state.Siege.Barriers[placingName] or 0) <= 0 then
            SiegeHudController.StopPlacing()
        end
    end)

    local lastSecond = 0
    RunService.Heartbeat:Connect(function()
        if not state then return end

        local second = math.floor(time())
        if second == lastSecond then return end

        lastSecond = second
        UpdateText()
    end)
end

return SiegeController
