local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local IndexConfig = require(ReplicatedStorage.Shared.UI.IndexConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local PieceRules = require(ReplicatedStorage.Shared.Board.PieceRules)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)
local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local DevConfig = require(ReplicatedStorage.Shared.Player.DevConfig)
local StatusIconConfig = require(ReplicatedStorage.Shared.Sprites.StatusIconConfig)
local AnimatedSpriteClass = require(script.Parent.Parent.UI.AnimatedSpriteClass)
local BanditSprites = require(script.Parent.Parent.UI.BanditSprites)
local EffectSpriteClass = require(script.Parent.Parent.UI.EffectSpriteClass)
local GunslingerSprites = require(script.Parent.Parent.UI.GunslingerSprites)
local HunterSprites = require(script.Parent.Parent.UI.HunterSprites)
local SheetSprites = require(script.Parent.Parent.UI.SheetSprites)
local TextUtil = require(script.Parent.Parent.UI.TextUtil)
local UnyieldingSprites = require(script.Parent.Parent.UI.UnyieldingSprites)
local ProfileController = require(script.Parent.ProfileController)

local SELECTED_COLOR = Color3.fromHex("F1D4AC")
local CARD_STROKE_COLOR = Color3.fromHex("9C574B")
local EMPTY_TILE_COLORS = {Color3.fromHex("D49A77"), Color3.fromHex("9C574B")}
local PIECE_TILE_COLOR = Color3.fromHex("332A35")
local MOVE_COLOR = Color3.fromHex("F1D4AC")
local ATTACK_COLOR = Color3.fromHex("C8453A")
local BOTH_COLOR = Color3.fromHex("E8843C")
-- The movement diagram is GRID_SIZE tiles across, centered on a piece standing at the middle of the board
local GRID_SIZE = 7
local CENTER = 5
local TAB_ON_COLOR = Color3.fromHex("9C574B")
local TAB_OFF_COLOR = Color3.fromHex("332A35")
local MODE_TEXT = {
    Enemies = {Title = "Enemy Index", Hint = "Pick an enemy to learn how it fights", Empty = "Kill an enemy to add it to your Index"},
    Items = {Title = "Item Index", Hint = "Pick an Artifact to see what it does", Empty = "Pick up an Artifact to add it to your Index"},
    Effects = {Title = "Effect Index", Hint = "Pick a status effect to see what it does", Empty = ""},
}
-- The symbols shown over a unit's health bar, by Effect Id
local EFFECT_ICONS = {
    Bleeding = {Sprites = BanditSprites, Icon = "IconBleed"},
    Crippled = {Sprites = BanditSprites, Icon = "IconCripple"},
    Vulnerable = {Sprites = HunterSprites, Icon = "IconVulnerable"},
    Poisoned = {Sprites = SheetSprites.new(StatusIconConfig), Icon = "IconPoison"},
    HighNoon = {Sprites = GunslingerSprites, Icon = "IconHighNoon"},
    Unyielding = {Sprites = UnyieldingSprites, Icon = "IconUnyielding"},
}
-- The ones with no symbol show what plays on the unit instead (SpriteConfig.Effects)
local EFFECT_LOOKS = {Stunned = "Stun", Shielded = "Shield"}
-- Share of a card or the portrait an effect fills
local EFFECT_SIZE = 0.8
-- Enemy-only parts of the info panel, hidden on the other pages
local ENEMY_PARTS = {"Stats", "MovesTitle", "MoveGrid", "Legend"}

local cards = {}
-- Entry id -> its card's sprite, hidden until the enemy has been killed
local sprites = {}
local selectedId = nil
-- Dev accounts can see every entry, killed or not
local isShowingAll = false
local info = nil
local portrait = nil
local gridTiles = {}
-- "Enemies", "Items" or "Effects": which list the Index shows
local mode = "Enemies"
local indexBox = nil
-- Artifact name -> its card, and the names in card order
local itemCards = {}
local itemNames = {}
local selectedItem = nil
-- Effect Id -> its card
local effectCards = {}
local selectedEffect = nil
-- The picked effect in the info panel's portrait: an image, or an EffectSpriteClass
local effectPortrait = nil
-- Where the Notes sit on the Enemies page; the other pages stretch them under the name
local notesPosition = nil
local notesSize = nil

-- Turns the Index card grid and info panel into the enemy encyclopedia in the Armory
local IndexController = {}

local function GetHealth(entry)
    return entry.Boss and BossConfig[entry.Boss].HEALTH or PieceConfig.Health[entry.Piece]
end

local function GetDamageText(entry)
    if not entry.Boss then return tostring(PieceConfig.Damage[entry.Piece]) end

    local boss = BossConfig[entry.Boss]
    local parts = {}

    for _, attack in ipairs(entry.Attacks or {}) do
        table.insert(parts, string.format("%s %d", attack[1], boss[attack[2]].DAMAGE))
    end

    -- The Gunslinger King's two guns
    if boss.GUN_DAMAGE then
        table.insert(parts, string.format("Revolver %d", boss.GUN_DAMAGE.Revolver))
        table.insert(parts, string.format("Rifle %d", boss.GUN_DAMAGE.Rifle))
    end

    return table.concat(parts, ", ")
end

local function GetWhere(entry)
    if entry.Region then
        return string.format("%s, Siege, Boss Rush", ExpeditionConfig.Regions[entry.Region].DisplayName)
    end

    return entry.Where
end

-- On one of the 8 straight or diagonal lines out of the middle
local function IsOnLine(across, up)
    return across == 0 or up == 0 or math.abs(across) == math.abs(up)
end

-- Tiles the bosses' shared swing covers over every direction it can be aimed
local function GetSwingReach()
    local weapon = BossConfig.GetSwingWeapon()
    local aimRange = BossConfig.Swing.RANGE
    local reach = {}

    for across = -aimRange, aimRange do
        for up = -aimRange, aimRange do
            if across == 0 and up == 0 then continue end

            local _, tiles = ShotgunRules.GetFireResult(CENTER, CENTER, CENTER + across - 0.5, CENTER + up - 0.5, weapon, "Normal")

            for _, tile in pairs(tiles or {}) do
                reach[(tile.Column - CENTER) .. "," .. (tile.Row - CENTER)] = true
            end
        end
    end

    return reach
end

-- Tiles a boss's own weapon can hit from the middle of the diagram, as {column, row}
local function GetBossReach(boss)
    local reach = (GRID_SIZE - 1) // 2
    local swing = (boss.Scepter or boss.Slash or boss.Claw) and GetSwingReach() or {}
    local tiles = {}

    for across = -reach, reach do
        for up = -reach, reach do
            if across == 0 and up == 0 then continue end

            local distance = math.max(math.abs(across), math.abs(up))
            local isHit = swing[across .. "," .. up] == true

            if boss.Cleave then
                isHit = isHit or distance <= boss.Cleave.RADIUS
            elseif boss.Throw then
                -- The Bandit's daggers fly as far as the shotgun they copy, and he stabs down every line
                isHit = distance <= ShotgunConfig.Shotguns[boss.Throw.PATTERN].MaxRange
            elseif boss.Fangs then
                -- The Hunter also lunges down a line
                isHit = isHit or IsOnLine(across, up) and distance <= boss.Fangs.RANGE
            elseif boss.GUN_DAMAGE then
                -- The Gunslinger's straight lines, longer than the diagram
                isHit = IsOnLine(across, up)
            end

            if isHit then
                table.insert(tiles, {CENTER + across, CENTER + up})
            end
        end
    end

    return tiles
end

local function GetTileStates(entry)
    local states = {}
    local pieceType = entry.Moves or entry.Piece

    local function Mark(column, row, state)
        local key = column .. "," .. row
        local current = states[key]
        states[key] = (current and current ~= state) and "Both" or state
    end

    local function IsNever()
        return false
    end

    local function IsAlways()
        return true
    end

    for _, move in ipairs(PieceRules.GetMoves(pieceType, "Black", CENTER, CENTER, IsNever)) do
        Mark(move.Column, move.Row, "Move")

        -- Sliding pieces capture along the same rays they move on
        if PieceRules.IsSlider(pieceType) then
            Mark(move.Column, move.Row, "Attack")
        end
    end

    if entry.Boss then
        for _, attackTile in ipairs(GetBossReach(BossConfig[entry.Boss])) do
            Mark(attackTile[1], attackTile[2], "Attack")
        end
    else
        for _, attack in ipairs(PieceRules.GetAttacks(pieceType, "Black", CENTER, CENTER, IsNever, IsAlways)) do
            Mark(attack.Column, attack.Row, "Attack")
        end
    end

    -- An Archer's bow, a Sharpshooter's revolver or a Dynamiter's dynamite, on top of how the piece strikes
    if entry.Shoots or entry.Throws then
        local range = entry.Shoots and PieceConfig[pieceType].RANGE or PieceConfig[pieceType].THROW_RANGE

        for across = -range, range do
            for up = -range, range do
                if (across ~= 0 or up ~= 0) and (entry.Throws or IsOnLine(across, up)) then
                    Mark(CENTER + across, CENTER + up, "Attack")
                end
            end
        end
    end

    return states
end

local function DrawGrid(entry)
    local states = GetTileStates(entry)
    local half = (GRID_SIZE - 1) // 2

    for _, tile in pairs(gridTiles) do
        local column = CENTER - half + tile.X
        local row = CENTER + half - tile.Y
        local state = states[column .. "," .. row]

        if column == CENTER and row == CENTER then
            tile.Frame.BackgroundColor3 = PIECE_TILE_COLOR
        elseif state == "Move" then
            tile.Frame.BackgroundColor3 = MOVE_COLOR
        elseif state == "Attack" then
            tile.Frame.BackgroundColor3 = ATTACK_COLOR
        elseif state == "Both" then
            tile.Frame.BackgroundColor3 = BOTH_COLOR
        else
            tile.Frame.BackgroundColor3 = EMPTY_TILE_COLORS[(tile.X + tile.Y) % 2 + 1]
        end
    end
end

local function IsUnlocked(entry)
    return isShowingAll or (ProfileController.Data.IndexKills or {})[entry.Id] == true
end

-- Nothing picked yet: every field waits for a kill
local function ClearInfo()
    selectedId = nil
    selectedItem = nil

    for _, itemCard in pairs(itemCards) do
        itemCard.UIStroke.Color = CARD_STROKE_COLOR
        itemCard.UIStroke.Thickness = 2
    end

    ExpeditionArt.SetArtifactIcon(info.Portrait.Stage, nil)

    for _, card in pairs(cards) do
        card.UIStroke.Color = CARD_STROKE_COLOR
        card.UIStroke.Thickness = 2
    end

    info.EnemyName.Text = "???"
    info.Where.Text = ""
    info.Stats.Health.Text = "Health: ???"
    info.Stats.Damage.Text = "Damage: ???"
    info.Notes.Text = MODE_TEXT[mode].Empty

    if portrait then
        portrait:Destroy()
        portrait = nil
    end

    for _, tile in pairs(gridTiles) do
        tile.Frame.BackgroundColor3 = EMPTY_TILE_COLORS[(tile.X + tile.Y) % 2 + 1]
    end
end

local function Select(entry)
    if not IsUnlocked(entry) then return end

    selectedId = entry.Id

    for id, card in pairs(cards) do
        card.UIStroke.Color = id == selectedId and SELECTED_COLOR or CARD_STROKE_COLOR
        card.UIStroke.Thickness = id == selectedId and 3 or 2
    end

    info.EnemyName.Text = entry.Boss and BossConfig[entry.Boss].DisplayName or entry.Name
    info.Where.Text = GetWhere(entry)
    info.Stats.Health.Text = "Health: " .. GetHealth(entry)
    info.Stats.Damage.Text = "Damage: " .. GetDamageText(entry)
    info.Notes.Text = TextUtil.TrimPeriod(entry.Notes)

    if portrait then
        portrait:Destroy()
    end

    portrait = AnimatedSpriteClass.new(entry.Piece, info.Portrait.Stage, "Black", entry.Outfit)
    portrait.Image.Size = UDim2.fromScale(1, 1)
    portrait.Image.ZIndex = info.Portrait.Stage.ZIndex + 1

    DrawGrid(entry)
end

--ITEMS--

local function IsItemFound(name)
    return isShowingAll or (ProfileController.Data.IndexItems or {})[name] == true
end

-- Expedition Artifacts in their icon order, then the Siege-only ones by name
local function GetItemNames()
    local names = {}

    for name in pairs(ExpeditionConfig.Artifacts.Pool) do
        table.insert(names, name)
    end

    table.sort(names, function(a, b)
        local orderA = ExpeditionArt.ArtifactOrder[a] or math.huge
        local orderB = ExpeditionArt.ArtifactOrder[b] or math.huge
        if orderA ~= orderB then return orderA < orderB end

        return a < b
    end)

    return names
end

local function GetItemWhere(name)
    local artifact = ExpeditionConfig.Artifacts.Pool[name]
    local places = {}

    if not artifact.SiegeOnly then
        table.insert(places, artifact.Cursed and "Expedition (Minsky's Market)" or "Expedition")
    end

    if SiegeConfig.Minsky.Artifacts[name] or SiegeConfig.Minsky.Dolls[name] then
        table.insert(places, "Siege (Minsky)")
    end

    return "Found in: " .. table.concat(places, ", ")
end

local function SelectItem(name)
    if not IsItemFound(name) then return end

    local artifact = ExpeditionConfig.Artifacts.Pool[name]
    selectedItem = name

    for itemName, itemCard in pairs(itemCards) do
        itemCard.UIStroke.Color = itemName == name and SELECTED_COLOR or CARD_STROKE_COLOR
        itemCard.UIStroke.Thickness = itemName == name and 3 or 2
    end

    if portrait then
        portrait:Destroy()
        portrait = nil
    end

    info.EnemyName.Text = artifact.DisplayName
    info.Where.Text = GetItemWhere(name)
    info.Notes.Text = TextUtil.TrimPeriod(artifact.Description)
    ExpeditionArt.SetArtifactIcon(info.Portrait.Stage, name, 1)
end

local function RefreshItems()
    local firstFound = nil

    for _, name in ipairs(itemNames) do
        local itemCard = itemCards[name]
        local isFound = IsItemFound(name)

        itemCard.EnemyName.Text = isFound and ExpeditionConfig.Artifacts.Pool[name].DisplayName or "???"
        itemCard.Unknown.Visible = not isFound
        itemCard.AutoButtonColor = isFound
        ExpeditionArt.SetArtifactIcon(itemCard.Stage, isFound and name or nil, 1)

        if isFound and not firstFound then
            firstFound = name
        end
    end

    if selectedItem and IsItemFound(selectedItem) then
        SelectItem(selectedItem)
    elseif firstFound then
        SelectItem(firstFound)
    else
        ClearInfo()
    end
end

--EFFECTS--

local function NewEffectImage(effectId, stage)
    local zIndex = stage.ZIndex + 1
    local symbol = EFFECT_ICONS[effectId]

    if symbol then
        local image = symbol.Sprites.New(symbol.Icon, stage, UDim2.fromScale(0.5, 0.5), 1, zIndex)
        image.Size = UDim2.fromScale(EFFECT_SIZE, EFFECT_SIZE)

        return image
    end

    local look = EffectSpriteClass.new(EFFECT_LOOKS[effectId], stage)
    local fit = EFFECT_SIZE / math.max(look.Width, look.Height)
    look.Image.Size = UDim2.fromScale(look.Width * fit, look.Height * fit)
    look.Image.ZIndex = zIndex
    look.BasePosition = UDim2.fromScale(0.5, 0.5)

    return look
end

local function ClearEffectPortrait()
    if not effectPortrait then return end

    effectPortrait:Destroy()
    effectPortrait = nil
end

local function SelectEffect(effect)
    selectedEffect = effect

    for effectId, effectCard in pairs(effectCards) do
        effectCard.UIStroke.Color = effectId == effect.Id and SELECTED_COLOR or CARD_STROKE_COLOR
        effectCard.UIStroke.Thickness = effectId == effect.Id and 3 or 2
    end

    if portrait then
        portrait:Destroy()
        portrait = nil
    end

    ExpeditionArt.SetArtifactIcon(info.Portrait.Stage, nil)
    ClearEffectPortrait()

    info.EnemyName.Text = effect.Name
    info.Where.Text = "From: " .. effect.From
    info.Notes.Text = TextUtil.TrimPeriod(effect.Notes)
    effectPortrait = NewEffectImage(effect.Id, info.Portrait.Stage)
end

local function BuildGrid(gridFrame)
    for y = 0, GRID_SIZE - 1 do
        for x = 0, GRID_SIZE - 1 do
            local frame = Instance.new("Frame")
            frame.Name = "Tile"
            frame.BorderSizePixel = 0
            frame.Size = UDim2.fromScale(1 / GRID_SIZE, 1 / GRID_SIZE)
            frame.Position = UDim2.fromScale(x / GRID_SIZE, y / GRID_SIZE)
            frame.ZIndex = gridFrame.ZIndex + 1
            frame.Parent = gridFrame

            table.insert(gridTiles, {X = x, Y = y, Frame = frame})
        end
    end
end

function IndexController.Build(box)
    local list = box:WaitForChild("List")
    local template = box:WaitForChild("EnemyCard")
    local layout = list:WaitForChild("UIGridLayout")
    info = box:WaitForChild("Info")

    BuildGrid(info:WaitForChild("MoveGrid"))

    for i = 1, IndexConfig.SLOTS do
        local entry = IndexConfig.Entries[i]
        local card = template:Clone()
        card.LayoutOrder = i
        card.Visible = true

        if entry then
            card.Name = entry.Id
            card.EnemyName.Text = entry.Name
            card.Unknown.Visible = false

            local sprite = AnimatedSpriteClass.new(entry.Piece, card.Stage, "Black", entry.Outfit)
            sprite.Image.Size = UDim2.fromScale(1, 1)
            sprite.Image.ZIndex = card.Stage.ZIndex + 1
            sprites[entry.Id] = sprite

            card.Activated:Connect(function()
                Select(entry)
            end)

            cards[entry.Id] = card
        else
            -- Room for enemies added later
            card.Name = "Empty" .. i
            card.EnemyName.Text = ""
            card.AutoButtonColor = false
        end

        card.Parent = list
    end

    itemNames = GetItemNames()

    for itemOrder, itemName in ipairs(itemNames) do
        local itemCard = template:Clone()
        itemCard.Name = itemName
        itemCard.LayoutOrder = itemOrder
        itemCard.Visible = false

        itemCard.Activated:Connect(function()
            SelectItem(itemName)
        end)

        itemCards[itemName] = itemCard
        itemCard.Parent = list
    end

    for effectOrder, effect in ipairs(IndexConfig.Effects) do
        local effectCard = template:Clone()
        effectCard.Name = effect.Id
        effectCard.LayoutOrder = effectOrder
        effectCard.Visible = false
        effectCard.EnemyName.Text = effect.Name
        effectCard.Unknown.Visible = false
        NewEffectImage(effect.Id, effectCard.Stage)

        effectCard.Activated:Connect(function()
            SelectEffect(effect)
        end)

        effectCards[effect.Id] = effectCard
        effectCard.Parent = list
    end

    -- Square cards at any screen size
    local function Resize()
        local width = list.AbsoluteSize.X * layout.CellSize.X.Scale
        layout.CellSize = UDim2.new(layout.CellSize.X.Scale, 0, 0, width)
    end

    list:GetPropertyChangedSignal("AbsoluteSize"):Connect(Resize)
    Resize()

    indexBox = box
    notesPosition = info.Notes.Position
    notesSize = info.Notes.Size

    local tabs = box:WaitForChild("ModeTabs")
    tabs.EnemiesButton.Activated:Connect(function()
        IndexController.SetMode("Enemies")
    end)
    tabs.ItemsButton.Activated:Connect(function()
        IndexController.SetMode("Items")
    end)
    tabs:WaitForChild("EffectsButton").Activated:Connect(function()
        IndexController.SetMode("Effects")
    end)

    local devButton = box:WaitForChild("DevButton")
    devButton.Visible = DevConfig.IsDev(Players.LocalPlayer)
    devButton.Activated:Connect(function()
        isShowingAll = not isShowingAll
        devButton.Label.Text = isShowingAll and "Dev: Show Killed" or "Dev: Show All"
        IndexController.Refresh()
    end)

    ProfileController.OnChanged(IndexController.Refresh)
    IndexController.Refresh()
end

-- Swaps the card grid and info panel between enemies, Artifacts and status effects
function IndexController.SetMode(newMode)
    mode = newMode

    local isEnemies = mode == "Enemies"

    for modeName in pairs(MODE_TEXT) do
        indexBox.ModeTabs[modeName .. "Button"].BackgroundColor3 = modeName == mode and TAB_ON_COLOR or TAB_OFF_COLOR
    end

    indexBox.Title.Text = MODE_TEXT[mode].Title
    indexBox.Hint.Text = MODE_TEXT[mode].Hint
    indexBox.List.CanvasPosition = Vector2.zero

    for _, card in pairs(cards) do
        card.Visible = isEnemies
    end

    for _, child in ipairs(indexBox.List:GetChildren()) do
        if child:IsA("GuiButton") and child.Name:sub(1, 5) == "Empty" then
            child.Visible = isEnemies
        end
    end

    for _, itemCard in pairs(itemCards) do
        itemCard.Visible = mode == "Items"
    end

    for _, effectCard in pairs(effectCards) do
        effectCard.Visible = mode == "Effects"
    end

    for _, partName in ipairs(ENEMY_PARTS) do
        info[partName].Visible = isEnemies
    end

    info.Notes.Position = isEnemies and notesPosition or UDim2.fromScale(0.04, 0.37)
    info.Notes.Size = isEnemies and notesSize or UDim2.fromScale(0.92, 0.58)

    IndexController.Refresh()
end

-- Killed enemies show their card; the rest stay a question mark until the first kill
function IndexController.Refresh()
    if mode == "Effects" then
        SelectEffect(selectedEffect or IndexConfig.Effects[1])
        return
    end

    ClearEffectPortrait()

    if mode == "Items" then
        RefreshItems()
        return
    end

    ExpeditionArt.SetArtifactIcon(info.Portrait.Stage, nil)
    local firstUnlocked = nil

    for _, entry in ipairs(IndexConfig.Entries) do
        local card = cards[entry.Id]
        local isUnlocked = IsUnlocked(entry)

        card.EnemyName.Text = isUnlocked and entry.Name or "???"
        card.Unknown.Visible = not isUnlocked
        card.AutoButtonColor = isUnlocked
        sprites[entry.Id].Image.Visible = isUnlocked

        if isUnlocked and not firstUnlocked then
            firstUnlocked = entry
        end
    end

    local selected = selectedId and cards[selectedId] and IndexConfig.Entries[cards[selectedId].LayoutOrder]

    if selected and IsUnlocked(selected) then
        Select(selected)
    elseif firstUnlocked then
        Select(firstUnlocked)
    else
        ClearInfo()
    end
end

return IndexController
