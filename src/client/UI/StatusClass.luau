local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BanditSprites = require(script.Parent.BanditSprites)
local GunslingerSprites = require(script.Parent.GunslingerSprites)
local HunterSprites = require(script.Parent.HunterSprites)
local SpeedController = require(script.Parent.Parent.Controllers.SpeedController)

-- In tiles: each symbol and the turns left beside it, over the health bar
local ICON_SIZE = 0.54
local NUMBER_WIDTH = 0.28
local ENTRY_GAP = 0.06
local ROW_GAP = 0.04

local FONT = Font.new("rbxasset://fonts/families/Fondamento.json", Enum.FontWeight.Bold)
local NUMBER_COLOR = Color3.fromHex("F4F4F4")
local STROKE_COLOR = Color3.fromHex("271F29")

-- The name that rises off a unit as it's afflicted, in tiles and seconds
local NAME_WIDTH = 2.4
local NAME_HEIGHT = 0.6
local NAME_RISE = 0.7
local NAME_TIME = 1.5
-- Two landing at once are read one after the other
local NAME_STAGGER = 0.45
local NAME_Z = 9
-- A symbol swells as it's gained
local POP_SCALE = 1.7
local POP_TIME = 0.35

-- Inside the rig, down from its top: the wound on the body
local WOUND_Y = 0.45
local EFFECT_Z = 5
-- The chain is tight by this frame, stays on it while Crippled lasts, then drops
local CHAIN_HOLD = 7

local STATUSES = {
    {Key = "Bleed", Sprites = BanditSprites, Icon = "IconBleed", Name = "Bleeding", Color = Color3.fromHex("FF5A52")},
    {Key = "Cripple", Sprites = BanditSprites, Icon = "IconCripple", Name = "Crippled", Color = Color3.fromHex("C9D1DC")},
    {Key = "Root", Sprites = HunterSprites, Icon = "IconRoot", Name = "Rooted", Color = Color3.fromHex("D09A5E")},
    {Key = "Vulnerable", Sprites = HunterSprites, Icon = "IconVulnerable", Name = "Vulnerable", Color = Color3.fromHex("FF8A7A")},
    -- Stays up while it lasts, with or without the health bar: the Gunslinger boss's guns hit whoever wears it harder
    {Key = "HighNoon", Sprites = GunslingerSprites, Icon = "IconHighNoon", Name = "High Noon", Color = Color3.fromHex("FFD86B"), isPinned = true},
}

local function GetTurns(turns)
    local all = {}

    for _, status in ipairs(STATUSES) do
        all[status.Key] = turns[status.Key] or 0
    end

    return all
end

-- The statuses on one unit: the symbols with their turns left over its health bar, which fade in and out with
-- it, and what plays on the unit as they land, tick and end
local StatusClass = {}

StatusClass.__index = StatusClass

-- torsoY is how far down the rig the middle of the body is, where the chain goes round it
function StatusClass.new(rigFrame, barLayer, torsoY)
    local self = setmetatable({}, StatusClass)

    self.RigFrame = rigFrame
    self.TorsoY = torsoY
    self.Turns = GetTurns({})
    self.Entries = {}
    self.BodyChain = nil
    -- What the health bar last asked for, held back while a pinned status is on
    self.BarTransparency = 1

    self.Row = Instance.new("CanvasGroup")
    self.Row.Name = rigFrame.Name .. "Status"
    self.Row.AnchorPoint = Vector2.new(0.5, 1)
    self.Row.BackgroundTransparency = 1
    self.Row.GroupTransparency = 1
    self.Row.Interactable = false
    -- Room for a symbol to swell into
    self.Row.Size = UDim2.fromScale((#STATUSES * (ICON_SIZE + NUMBER_WIDTH + ENTRY_GAP) + ICON_SIZE) / BoardConfig.SIZE, ICON_SIZE * POP_SCALE / BoardConfig.SIZE)
    self.Row.Parent = barLayer

    return self
end

function StatusClass:IsActive()
    for _, status in ipairs(STATUSES) do
        if self.Turns[status.Key] > 0 then return true end
    end

    return false
end

-- Tiles the row adds on top of the health bar
function StatusClass:GetHeight()
    return self:IsActive() and ICON_SIZE + ROW_GAP or 0
end

-- top is the board position of the top of the unit's bars
function StatusClass:Place(top)
    self.Row.Position = top - UDim2.fromScale(0, ROW_GAP / BoardConfig.SIZE)
end

function StatusClass:IsPinned()
    for _, status in ipairs(STATUSES) do
        if status.isPinned and self.Turns[status.Key] > 0 then return true end
    end

    return false
end

function StatusClass:Fade(transparency, info)
    self.BarTransparency = transparency
    TweenService:Create(self.Row, info, {GroupTransparency = self:IsPinned() and 0 or transparency}):Play()
end

function StatusClass:SetVisible(isVisible)
    self.Row.Visible = isVisible
end

local function NewEntry(row, status)
    local rowTiles = row.Size.X.Scale * BoardConfig.SIZE
    local rowHeight = row.Size.Y.Scale * BoardConfig.SIZE

    local entry = Instance.new("Frame")
    entry.Name = status.Key
    entry.BackgroundTransparency = 1
    entry.AnchorPoint = Vector2.new(0, 1)
    entry.Size = UDim2.fromScale((ICON_SIZE + NUMBER_WIDTH) / rowTiles, ICON_SIZE / rowHeight)
    entry.Parent = row

    local icon = status.Sprites.New(status.Icon, entry, UDim2.fromScale(ICON_SIZE / 2 / (ICON_SIZE + NUMBER_WIDTH), 0.5), 1, 1)
    icon.Name = "Icon"
    icon.Size = UDim2.fromScale(ICON_SIZE / (ICON_SIZE + NUMBER_WIDTH), 1)

    local number = Instance.new("TextLabel")
    number.Name = "Turns"
    number.BackgroundTransparency = 1
    number.AnchorPoint = Vector2.new(1, 0.5)
    number.Position = UDim2.fromScale(1, 0.5)
    number.Size = UDim2.fromScale(NUMBER_WIDTH / (ICON_SIZE + NUMBER_WIDTH), 0.95)
    number.FontFace = FONT
    number.TextScaled = true
    number.TextColor3 = NUMBER_COLOR
    number.TextStrokeColor3 = STROKE_COLOR
    number.TextStrokeTransparency = 0
    number.Parent = entry

    return entry
end

-- Active symbols sit side by side, centered
function StatusClass:Layout()
    local rowTiles = self.Row.Size.X.Scale * BoardConfig.SIZE
    local entryWidth = ICON_SIZE + NUMBER_WIDTH
    local active = {}

    for _, status in ipairs(STATUSES) do
        if self.Turns[status.Key] > 0 then
            self.Entries[status.Key] = self.Entries[status.Key] or NewEntry(self.Row, status)
            self.Entries[status.Key].Turns.Text = tostring(self.Turns[status.Key])
            table.insert(active, self.Entries[status.Key])
        elseif self.Entries[status.Key] then
            self.Entries[status.Key]:Destroy()
            self.Entries[status.Key] = nil
        end
    end

    local total = #active * entryWidth + math.max(#active - 1, 0) * ENTRY_GAP

    for index, entry in ipairs(active) do
        local left = (rowTiles - total) / 2 + (index - 1) * (entryWidth + ENTRY_GAP)
        entry.Position = UDim2.fromScale(left / rowTiles, 1)
    end
end

-- The status's name in its color, rising off the unit's head
function StatusClass:ShowName(status, delayTime)
    task.delay(delayTime, function()
        if not self.RigFrame.Parent or not self.Row.Parent or self.Turns[status.Key] <= 0 then return end

        local start = self.Row.Position - UDim2.fromScale(0, ICON_SIZE / BoardConfig.SIZE)

        local label = Instance.new("TextLabel")
        label.Name = "StatusName"
        label.BackgroundTransparency = 1
        label.AnchorPoint = Vector2.new(0.5, 1)
        label.Position = start
        label.Size = UDim2.fromScale(NAME_WIDTH / BoardConfig.SIZE, NAME_HEIGHT / BoardConfig.SIZE)
        label.FontFace = FONT
        label.Text = status.Name .. "!"
        label.TextScaled = true
        label.TextColor3 = status.Color
        label.TextStrokeColor3 = STROKE_COLOR
        label.TextStrokeTransparency = 0
        label.ZIndex = NAME_Z
        label.Interactable = false
        label.Parent = self.Row.Parent

        local riseTime = SpeedController.Scale(NAME_TIME)
        TweenService:Create(label, TweenInfo.new(riseTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Position = start - UDim2.fromScale(0, NAME_RISE / BoardConfig.SIZE),
        }):Play()

        local fade = TweenService:Create(label, TweenInfo.new(riseTime * 0.35, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, riseTime * 0.65), {
            TextTransparency = 1,
            TextStrokeTransparency = 1,
        })
        fade.Completed:Connect(function()
            label:Destroy()
        end)
        fade:Play()
    end)
end

function StatusClass:Pop(key)
    local icon = self.Entries[key].Icon
    local size = UDim2.fromScale(ICON_SIZE / (ICON_SIZE + NUMBER_WIDTH), 1)

    icon.Size = UDim2.fromScale(size.X.Scale * POP_SCALE, size.Y.Scale * POP_SCALE)
    TweenService:Create(icon, TweenInfo.new(SpeedController.Scale(POP_TIME), Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Size = size}):Play()
end

-- The chain stays wrapped round the torso for as long as the unit is Crippled
function StatusClass:WrapChain(isInstant)
    if self.BodyChain then
        self.BodyChain:Destroy()
    end

    self.BodyChain = BanditSprites.New("CrippleGain", self.RigFrame, UDim2.fromScale(0.5, self.TorsoY), 1, EFFECT_Z)
    BanditSprites.Play(self.BodyChain, "CrippleGain", isInstant and CHAIN_HOLD or 1, CHAIN_HOLD)
end

function StatusClass:DropChain()
    local bodyChain = self.BodyChain
    if not bodyChain then return end

    self.BodyChain = nil
    BanditSprites.Play(bodyChain, "CrippleGain", CHAIN_HOLD + 1, BanditSprites.GetFrameCount("CrippleGain"), function()
        bodyChain:Destroy()
    end)
end

-- turns has the turns left of each status by its Key. isSilent puts them back on a rebuilt rig without the show.
-- Returns whether something new landed
function StatusClass:Set(turns, isSilent)
    local before = self.Turns
    self.Turns = GetTurns(turns)
    self:Layout()

    self.Row.GroupTransparency = self:IsPinned() and 0 or self.BarTransparency

    local gained = 0

    for _, status in ipairs(STATUSES) do
        if self.Turns[status.Key] > before[status.Key] and not isSilent then
            self:Pop(status.Key)
            self:ShowName(status, SpeedController.Scale(gained * NAME_STAGGER))
            gained += 1
        end
    end

    if self.Turns.Bleed > before.Bleed and not isSilent then
        BanditSprites.PlayOnce("BleedGain", self.RigFrame, UDim2.fromScale(0.5, WOUND_Y), 1, EFFECT_Z)
    elseif self.Turns.Bleed < before.Bleed and not isSilent then
        BanditSprites.PlayOnce("BleedTick", self.RigFrame, UDim2.fromScale(0.5, WOUND_Y), 1, EFFECT_Z)
    end

    if self.Turns.Cripple > before.Cripple then
        self:WrapChain(isSilent)
    elseif self.Turns.Cripple <= 0 then
        self:DropChain()
    end

    return gained > 0
end

function StatusClass:Clear()
    self.Turns = GetTurns({})
    self:Layout()

    if self.BodyChain then
        self.BodyChain:Destroy()
        self.BodyChain = nil
    end
end

function StatusClass:Destroy()
    self:Clear()
    self.Row:Destroy()
end

return StatusClass
