local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local HunterSprites = require(script.Parent.Parent.UI.HunterSprites)

-- How each kind of tile looks, laid over the board skin under the move highlights
local TILE_LOOKS = {
    -- Deadman Walking's drop on either side of the path
    Cliff = {Color = Color3.fromHex("120E14"), Transparency = 0.2},
    -- Haunted Mansion's walls
    Wall = {Color = Color3.fromHex("2A2230"), Transparency = 0, Stroke = Color3.fromHex("4A3E52")},
    -- Where the King (or the payload) has to get to
    Goal = {Color = Color3.fromHex("D4A85A"), Transparency = 0.5},
    -- Dangerous Payload's route
    Track = {Color = Color3.fromHex("9C574B"), Transparency = 0.65},
    Gold = {Color = Color3.fromHex("D4A85A"), Chest = true},
    Artifact = {Color = Color3.fromHex("8E6FD1"), Chest = true},
    -- Siege: the doors down to the supply room
    BaseDoor = {Color = Color3.fromHex("D4A85A"), Transparency = 0.35, Stroke = Color3.fromHex("F1D4AC")},
    -- Where enemies only move 1 tile
    BaseZone = {Color = Color3.fromHex("9C574B"), Transparency = 0.8},
}

local CHEST_SIZE = 0.38
local CHEST_OUTLINE = Color3.fromHex("332A35")

-- Sniper marks pulse over the tiles about to be shelled, each in the color of the sniper shooting it, which wears a
-- ring of the same color
-- One per sniper in a 4-player party (8), so no two snipers share a color
local SNIPER_COLORS = {
    Color3.fromHex("FF6A2E"), Color3.fromHex("B87CFF"), Color3.fromHex("2EC4B6"), Color3.fromHex("FFD23F"),
    Color3.fromHex("FF5DA2"), Color3.fromHex("3D7BFF"), Color3.fromHex("8EE04A"), Color3.fromHex("F4F4F4"),
}
local STUNNED_COLOR = Color3.fromHex("8A8290")

-- Boss attack indicators: tiles a boss attack will land on pulse red with the enemy turns left before it does, and a
-- mark hangs over the player's King while he stands on one, or over the boss himself if he warns of his attacks that
-- way (terrain.BossWarning, the Reaper)
local BOSS_COLOR = Color3.fromHex("E23B3B")
local BOSS_TEXT_COLOR = Color3.fromHex("F4F4F4")
local BOSS_TEXT_STROKE = Color3.fromHex("332A35")
local BOSS_FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)
-- The danger mark: bright on a dark outline so it reads over any piece behind it, this many tiles above the King's
-- tile center
local DANGER_COLOR = Color3.fromHex("FFD23F")
local DANGER_RISE = 0.95
-- Clear of the Bleed and Crippled symbols while the King has any
local AFFLICTED_DANGER_RISE = 1.6
local DANGER_SIZE = 0.75
-- Clear of the boss's health and soul bars
local BOSS_DANGER_RISE = 1.6
local DANGER_BOB = TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local MARK_TRANSPARENCY = {0.15, 0.55}
local MARK_PULSE = TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local MARK_STROKE = 3

-- The Haunted Mansion is dark past the King's light: the edge of it is dim, beyond is near black
local DARK_COLOR = Color3.fromHex("08060A")
local EDGE_TRANSPARENCY = 0.55
local DARK_TRANSPARENCY = 0
-- Above pieces (which stack up to the board's size by row) and their health bars, so whatever is out in the dark
-- stays hidden
local DARK_Z = 20
-- Under the pieces' layer, so a piece stands on top of its mark
local MARK_Z = 2
-- Over the pieces, so the danger mark is seen above the King
local DANGER_Z = 19

local board = nil
local terrain = {}
-- Tile key -> kind
local tileKinds = {}
local tileFrames = {}
local markLayer = nil
-- The Hunter boss's bushes: each one's low leaves, drawn over the feet of whoever stands in it
local bushFronts = {}
local darkLayer = nil
local dangerLayer = nil
-- Tile key -> true for every tile a boss attack will land on
local bossTiles = {}
local darkFrames = {}
local kingColumn, kingRow = nil, nil
local isKingAfflicted = false
-- Returns {column, row} for every other King that lights the dark (co-op teammates)
local getLightSources = nil

-- Regional Encounter boards: cliffs, walls, goals, chests, sniper marks and darkness
local TerrainController = {}

local function GetKey(column, row)
    return column * 100 + row
end

local function ToBoardPosition(column, row)
    return UDim2.fromScale((column - 0.5) / BoardConfig.SIZE, 1 - (row - 0.5) / BoardConfig.SIZE)
end

local function NewLayer(name, zIndex)
    local layer = Instance.new("Frame")
    layer.Name = name
    layer.BackgroundTransparency = 1
    layer.Size = UDim2.fromScale(1, 1)
    layer.ZIndex = zIndex
    layer.Interactable = false
    layer.Parent = board

    return layer
end

local function NewTileFrame(parent, column, row, zIndex)
    local frame = Instance.new("Frame")
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    frame.Position = ToBoardPosition(column, row)
    frame.Size = UDim2.fromScale(1 / BoardConfig.SIZE, 1 / BoardConfig.SIZE)
    frame.BorderSizePixel = 0
    frame.ZIndex = zIndex
    frame.Interactable = false
    frame.Parent = parent

    return frame
end

-- Tile looks sit inside the tile itself, under its highlight overlay
local function DrawTile(column, row, kind)
    local look = TILE_LOOKS[kind]
    local tile = board:FindFirstChild(BoardRules.GetTileName(column, row))
    if not look or not tile then return end

    local frame = Instance.new("Frame")
    frame.Name = "Terrain"
    frame.Size = UDim2.fromScale(1, 1)
    frame.BorderSizePixel = 0
    frame.ZIndex = 1
    frame.Interactable = false
    frame.BackgroundTransparency = 1
    frame.Parent = tile

    if look.Chest then
        local chest = Instance.new("Frame")
        chest.AnchorPoint = Vector2.new(0.5, 0.5)
        chest.Position = UDim2.fromScale(0.5, 0.55)
        chest.Size = UDim2.fromScale(CHEST_SIZE, CHEST_SIZE * 0.8)
        chest.BackgroundColor3 = look.Color
        chest.BorderSizePixel = 0
        chest.ZIndex = 1
        chest.Parent = frame

        local stroke = Instance.new("UIStroke")
        stroke.Color = CHEST_OUTLINE
        stroke.Thickness = 2
        stroke.Parent = chest

        local lid = Instance.new("Frame")
        lid.Position = UDim2.fromScale(0, 0.35)
        lid.Size = UDim2.new(1, 0, 0, 2)
        lid.BackgroundColor3 = CHEST_OUTLINE
        lid.BorderSizePixel = 0
        lid.ZIndex = 1
        lid.Parent = chest
    else
        frame.BackgroundColor3 = look.Color
        frame.BackgroundTransparency = look.Transparency

        if look.Stroke then
            local stroke = Instance.new("UIStroke")
            stroke.Color = look.Stroke
            stroke.Thickness = 2
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Parent = frame
        end
    end

    table.insert(tileFrames, frame)
end

-- The whole bush lies on its tile, and its front sits among the pieces, sorted by row like them
local function DrawBush(column, row, look)
    local tile = board:FindFirstChild(BoardRules.GetTileName(column, row))
    if not tile then return end

    local bush = HunterSprites.New("Bush", tile, UDim2.fromScale(0.5, 0.5), 1, 1)
    HunterSprites.SetFrame(bush, "Bush", look)
    table.insert(tileFrames, bush)

    local front = HunterSprites.New("BushFront", board:FindFirstChild("Pieces") or board, ToBoardPosition(column, row), 1 / BoardConfig.SIZE, BoardConfig.SIZE - row + 1)
    HunterSprites.SetFrame(front, "BushFront", look)
    table.insert(tileFrames, front)
    table.insert(bushFronts, front)
end

local function AddStroke(frame, color)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Thickness = MARK_STROKE
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = frame
end

local function GetSniperColor(index)
    return SNIPER_COLORS[((index or 1) - 1) % #SNIPER_COLORS + 1]
end

local function DrawMarks()
    markLayer:ClearAllChildren()

    local snipers = terrain.Snipers or {}

    -- A ring on each sniper in its color, gray while it's stunned
    for index, sniper in ipairs(snipers) do
        local ring = NewTileFrame(markLayer, sniper[1], sniper[2], MARK_Z)
        ring.BackgroundTransparency = 1
        AddStroke(ring, sniper[3] and STUNNED_COLOR or GetSniperColor(index))
    end

    for _, mark in ipairs(terrain.Marks or {}) do
        local column, row = mark[1], mark[2]
        local color = GetSniperColor(mark[3])
        local fill = NewTileFrame(markLayer, column, row, MARK_Z)
        fill.BackgroundColor3 = color
        fill.BackgroundTransparency = MARK_TRANSPARENCY[1]
        AddStroke(fill, color)
        TweenService:Create(fill, MARK_PULSE, {BackgroundTransparency = MARK_TRANSPARENCY[2]}):Play()

        for _, size in ipairs({UDim2.new(0.7, 0, 0, 3), UDim2.new(0, 3, 0.7, 0)}) do
            local line = Instance.new("Frame")
            line.AnchorPoint = Vector2.new(0.5, 0.5)
            line.Position = UDim2.fromScale(0.5, 0.5)
            line.Size = size
            line.BackgroundColor3 = color
            line.BorderSizePixel = 0
            line.ZIndex = MARK_Z
            line.Parent = fill
        end
    end
end

-- Number of enemy turns left before the boss attack lands, in the tile's corner
local function AddTurnsLabel(fill, turnsLeft)
    local label = Instance.new("TextLabel")
    label.AnchorPoint = Vector2.new(1, 0)
    label.Position = UDim2.fromScale(0.95, 0.02)
    label.Size = UDim2.fromScale(0.45, 0.45)
    label.BackgroundTransparency = 1
    label.FontFace = BOSS_FONT
    label.Text = tostring(turnsLeft)
    label.TextScaled = true
    label.TextColor3 = BOSS_TEXT_COLOR
    label.TextStrokeColor3 = BOSS_TEXT_STROKE
    label.TextStrokeTransparency = 0
    label.ZIndex = MARK_Z
    label.Parent = fill
end

local function DrawBossMarks()
    bossTiles = {}

    for _, mark in ipairs(terrain.BossMarks or {}) do
        local column, row, turnsLeft = mark[1], mark[2], mark[3]
        local fill = NewTileFrame(markLayer, column, row, MARK_Z)
        fill.BackgroundColor3 = BOSS_COLOR
        fill.BackgroundTransparency = MARK_TRANSPARENCY[1]
        AddStroke(fill, BOSS_COLOR)
        TweenService:Create(fill, MARK_PULSE, {BackgroundTransparency = MARK_TRANSPARENCY[2]}):Play()
        AddTurnsLabel(fill, turnsLeft)

        bossTiles[GetKey(column, row)] = true
    end
end

local function DrawDanger(column, row, rise)
    local cell = 1 / BoardConfig.SIZE
    local position = ToBoardPosition(column, row) - UDim2.fromScale(0, rise * cell)

    local label = Instance.new("TextLabel")
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.Position = position
    label.Size = UDim2.fromScale(DANGER_SIZE * cell, DANGER_SIZE * cell)
    label.BackgroundTransparency = 1
    label.FontFace = BOSS_FONT
    label.Text = "!!"
    label.TextScaled = true
    label.TextColor3 = DANGER_COLOR
    label.ZIndex = DANGER_Z
    label.Interactable = false
    label.Parent = dangerLayer

    local outline = Instance.new("UIStroke")
    outline.Color = BOSS_TEXT_STROKE
    outline.Thickness = 3
    outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    outline.Parent = label

    local bob = position - UDim2.fromScale(0, 0.15 * cell)
    TweenService:Create(label, DANGER_BOB, {Position = bob}):Play()
end

-- The Spider-Sense mark: shown over the King only while his tile is about to be hit
local function UpdateDanger()
    dangerLayer:ClearAllChildren()

    local warning = terrain.BossWarning

    if warning then
        DrawDanger(warning[1], warning[2], BOSS_DANGER_RISE)
    elseif kingColumn and bossTiles[GetKey(kingColumn, kingRow)] then
        DrawDanger(kingColumn, kingRow, isKingAfflicted and AFFLICTED_DANGER_RISE or DANGER_RISE)
    end
end

local function UpdateDarkness()
    local range = terrain.LightRange
    local sources = {}

    if kingColumn then
        table.insert(sources, {kingColumn, kingRow})
    end

    if range and getLightSources then
        for _, source in ipairs(getLightSources()) do
            table.insert(sources, source)
        end
    end

    for key, frame in pairs(darkFrames) do
        local column, row = key // 100, key % 100
        local distance = math.huge

        for _, source in ipairs(sources) do
            distance = math.min(distance, BoardRules.GetDistance(source[1], source[2], column, row))
        end

        -- The way out always glows, so the player knows where to head
        if not range or distance < range or tileKinds[key] == "Goal" then
            frame.Visible = false
        else
            frame.Visible = true
            frame.BackgroundTransparency = distance == range and EDGE_TRANSPARENCY or DARK_TRANSPARENCY
        end
    end
end

function TerrainController.Clear()
    TerrainController.Set({})
end

function TerrainController.Set(newTerrain)
    terrain = newTerrain or {}
    tileKinds = {}

    for _, frame in ipairs(tileFrames) do
        frame:Destroy()
    end

    tileFrames = {}
    bushFronts = {}

    for _, bush in ipairs(terrain.Bushes or {}) do
        DrawBush(bush[1], bush[2], bush[3])
    end

    for _, tile in ipairs(terrain.Tiles or {}) do
        tileKinds[GetKey(tile[1], tile[2])] = tile[3]
        DrawTile(tile[1], tile[2], tile[3])
    end

    DrawMarks()
    DrawBossMarks()
    UpdateDanger()
    UpdateDarkness()
end

-- A piece added later would be drawn over the bush in its row; putting the leaves back in moves them on top again
function TerrainController.RaiseBushes()
    for _, front in ipairs(bushFronts) do
        local pieceLayer = front.Parent
        front.Parent = nil
        front.Parent = pieceLayer
    end
end

function TerrainController.SetKingTile(column, row)
    kingColumn, kingRow = column, row
    UpdateDanger()
    UpdateDarkness()
end

function TerrainController.SetKingAfflicted(isAfflicted)
    if isKingAfflicted == isAfflicted then return end

    isKingAfflicted = isAfflicted
    UpdateDanger()
end

function TerrainController.IsWall(column, row)
    local kind = tileKinds[GetKey(column, row)]

    -- The Siege camp's tiles draw nothing of their own, but nobody walks through the wagon or the merchants
    return kind == "Wall" or kind == "Camp"
end

-- Cliffs and walls keep the King out; in the Haunted Mansion he can't squeeze diagonally between two walls
function TerrainController.CanKingEnter(fromColumn, fromRow, column, row)
    local kind = tileKinds[GetKey(column, row)]
    if kind == "Cliff" or TerrainController.IsWall(column, row) then return false end

    if terrain.NoCornerCutting and column ~= fromColumn and row ~= fromRow then
        if TerrainController.IsWall(column, fromRow) and TerrainController.IsWall(fromColumn, row) then return false end
    end

    return true
end

-- Deadman Walking keeps summons on the path, off the cliff
function TerrainController.CanSummonAt(column, row)
    local kind = tileKinds[GetKey(column, row)]
    -- Siege's doors stay clear
    if kind == "BaseDoor" then return false end

    return not (terrain.SummonOnPath and kind == "Cliff")
end

-- Piece types this fight allows summoning, or nil for all
function TerrainController.GetSummonable()
    return terrain.Summonable
end

function TerrainController.SetLightSources(getter)
    getLightSources = getter
end

-- Another King moved: the dark follows him too
function TerrainController.UpdateLight()
    if terrain.LightRange then
        UpdateDarkness()
    end
end

-- The board changed size: the dark is laid out again over the new tiles
function TerrainController.Resize()
    for _, frame in pairs(darkFrames) do
        frame:Destroy()
    end

    darkFrames = {}

    for column = 1, BoardConfig.SIZE do
        for row = 1, BoardConfig.SIZE do
            local frame = NewTileFrame(darkLayer, column, row, DARK_Z)
            frame.BackgroundColor3 = DARK_COLOR
            frame.Visible = false
            darkFrames[GetKey(column, row)] = frame
        end
    end

    UpdateDarkness()
end

function TerrainController.Init(boardFrame)
    board = boardFrame
    markLayer = NewLayer("Marks", MARK_Z)
    darkLayer = NewLayer("Darkness", DARK_Z)
    dangerLayer = NewLayer("Danger", DANGER_Z)

    TerrainController.Resize()
end

return TerrainController
