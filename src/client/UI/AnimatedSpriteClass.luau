local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local RegionalSpriteConfig = require(ReplicatedStorage.Shared.Sprites.RegionalSpriteConfig)
local SiegeSpriteConfig = require(ReplicatedStorage.Shared.Sprites.SiegeSpriteConfig)
local ClassKingConfig = require(ReplicatedStorage.Shared.Sprites.ClassKingConfig)
local DisgracedEffectsConfig = require(ReplicatedStorage.Shared.Sprites.DisgracedEffectsConfig)
local RoninEffectsConfig = require(ReplicatedStorage.Shared.Sprites.RoninEffectsConfig)
local PieceConfig = require(ReplicatedStorage.Shared.Board.PieceConfig)
local SpeedController = require(script.Parent.Parent.Controllers.SpeedController)

local activeSprites = {}

-- The Disgraced One's small black crown, floating in front of the King's face; in sprite pixels and seconds
local CROWN_CLASS = "DisgracedOne"
local CROWN_BOB = 0.5
local CROWN_BOB_TIME = 2.4
-- Where the crown's top middle goes on each frame, just under his gold cross
local CROWN_SPOTS = {
    Idle = {{16, 9}, {16, 9}, {16, 9}, {16, 9}},
    Hop = {{16, 12}, {16, 6}, {16, 7}, {16, 9}, {16, 12}, {16, 9}},
    Hit = {{18, 12}, {14, 7}, {16, 9}},
    Recoil = {{16, 11}, {16, 10}, {16, 8}, {16, 9}},
}

local AnimatedSpriteClass = {}

AnimatedSpriteClass.__index = AnimatedSpriteClass

-- Regional enemies, Siege's barriers and the Altar of Carnage have their own sheets once uploaded; nil means the piece atlas
local EXTRA_SHEETS = {RegionalSpriteConfig, SiegeSpriteConfig, DisgracedEffectsConfig}

function AnimatedSpriteClass.GetSheet(pieceName)
    for _, sheet in ipairs(EXTRA_SHEETS) do
        if sheet.ASSET_ID ~= "rbxassetid://0" and sheet.Pieces[pieceName] then return sheet end
    end

    return nil
end

-- outfit is a class name: a King with one is drawn from the class King atlas, wearing that class's clothes
function AnimatedSpriteClass.new(pieceName, parent, team, outfit)
    local self = setmetatable({}, AnimatedSpriteClass)

    -- Regional enemies have their own sheet once it's uploaded; until then, and for pieces without a sprite of their
    -- own yet, another piece's sprite is borrowed and tinted
    self.Sheet = AnimatedSpriteClass.GetSheet(pieceName)
    self.isRegional = self.Sheet ~= nil
    local standIn = not self.isRegional and PieceConfig.SpriteStandIns[pieceName]

    self.PieceName = standIn and standIn.Sprite or pieceName
    self.Team = team or "White"

    self.Image = Instance.new("ImageLabel")
    self.Image.Name = pieceName .. "Sprite"
    self.Image.BackgroundTransparency = 1
    -- The Altar's sheet has bigger cells than the pieces'
    self.Cell = self.Sheet and self.Sheet.CELL or SpriteConfig.CELL
    self.Stride = self.Sheet and self.Sheet.STRIDE or SpriteConfig.STRIDE
    self.Image.ImageRectSize = Vector2.new(self.Cell, self.Cell)
    self.Image.ResampleMode = Enum.ResamplerMode.Pixelated
    self.Image.Interactable = false
    self.Image.ImageColor3 = standIn and standIn.Tint or Color3.new(1, 1, 1)
    self.Image.Parent = parent

    self.Anim = nil
    self.Frame = 1
    self.LastFrame = 0
    self.isPlaying = false
    self.OnFinished = nil

    self.Crown = nil

    self:SetOutfit(outfit)

    activeSprites[self] = true
    self:Play("Idle")

    return self
end

-- Swaps between the plain sprite and a class outfit (Kings only), keeping the current animation frame
function AnimatedSpriteClass:SetOutfit(outfit)
    -- The Ronin's straw hat and katana are on a sheet of their own
    local kings = RoninEffectsConfig.King.Classes[outfit or ""] and RoninEffectsConfig.King or ClassKingConfig
    -- Until the class King atlas is uploaded (id 0) every King keeps the classic look
    local isUploaded = kings.ASSET_ID ~= "rbxassetid://0"
    local classRows = isUploaded and self.PieceName == "King" and outfit and kings.Classes[outfit]

    self.Outfit = classRows and outfit or nil
    self:SetCrown(self.PieceName == "King" and outfit == CROWN_CLASS)

    if classRows then
        self.Rows = classRows
        self.TeamOffset = kings.Teams[self.Team] + (kings.Columns[outfit] or 0)
        self.Image.Image = kings.ASSET_ID
    elseif self.isRegional then
        self.Rows = self.Sheet.Pieces[self.PieceName]
        self.TeamOffset = self.Sheet.Columns[self.PieceName]
        self.Image.Image = self.Sheet.ASSET_ID
    else
        self.Rows = SpriteConfig.Pieces[self.PieceName]
        -- Special pieces (the Fallen Knight) have their own column and look the same on both teams
        self.TeamOffset = SpriteConfig.Columns[self.PieceName] or SpriteConfig.Teams[self.Team]
        self.Image.Image = SpriteConfig.ASSET_ID
    end

    if self.Anim then
        self:SetFrame(self.Frame)
    end
end

-- Swaps to another piece's sprite on the same sheet (a Guard Pawn without his shield), keeping the current frame
function AnimatedSpriteClass:SetPiece(pieceName)
    if not self.Sheet or not self.Sheet.Pieces[pieceName] then return end

    self.PieceName = pieceName
    self.Rows = self.Sheet.Pieces[pieceName]
    self.TeamOffset = self.Sheet.Columns[pieceName]

    if self.Anim then
        self:SetFrame(self.Frame)
    end
end

-- cell is how many sprite pixels wide the parent is
function AnimatedSpriteClass.NewCrown(parent, cell)
    local rect = DisgracedEffectsConfig.Effects.FloatCrown.Rects[1]

    local crown = Instance.new("ImageLabel")
    crown.Name = "FloatCrown"
    crown.BackgroundTransparency = 1
    crown.Image = DisgracedEffectsConfig.ASSET_ID
    crown.ImageRectOffset = Vector2.new(rect[1], rect[2])
    crown.ImageRectSize = Vector2.new(rect[3], rect[4])
    crown.ResampleMode = Enum.ResamplerMode.Pixelated
    crown.AnchorPoint = Vector2.new(0.5, 0)
    crown.Size = UDim2.fromScale(rect[3] / cell, rect[4] / cell)
    crown.Interactable = false
    crown.Parent = parent

    return crown
end

function AnimatedSpriteClass:SetCrown(isShown)
    if not isShown then
        if self.Crown then
            self.Crown:Destroy()
            self.Crown = nil
        end
        return
    end

    if self.Crown then return end

    self.Crown = AnimatedSpriteClass.NewCrown(self.Image, SpriteConfig.CELL)
    self:StepCrown(time())
end

-- Follows his face, bobbing gently, and fades with him; it's gone once he falls
function AnimatedSpriteClass:StepCrown(now)
    if not self.Crown then return end

    local spots = CROWN_SPOTS[self.Anim or "Idle"]
    self.Crown.Visible = spots ~= nil
    if not spots then return end

    local spot = spots[self.Frame] or spots[1]
    local bob = math.sin(now / CROWN_BOB_TIME * math.pi * 2) * CROWN_BOB
    self.Crown.Position = UDim2.fromScale(spot[1] / SpriteConfig.CELL, (spot[2] + bob) / SpriteConfig.CELL)
    self.Crown.ImageTransparency = self.Image.ImageTransparency
    self.Crown.ZIndex = self.Image.ZIndex
end

-- Siege's barriers show cracks as they lose health: each damage stage is its own column on their sheet
function AnimatedSpriteClass:SetHealthShare(share)
    local sheet = self.Sheet
    if not sheet or not sheet.StageColumns or self.Outfit then return end

    for stage, threshold in ipairs(sheet.StageHealth) do
        if share >= threshold or stage == #sheet.StageHealth then
            self.TeamOffset = sheet.StageColumns[stage]
            break
        end
    end

    if self.Anim then
        self:SetFrame(self.Frame)
    end
end

function AnimatedSpriteClass:SetFrame(frame)
    self.Frame = frame
    self.Image.ImageRectOffset = Vector2.new(self.TeamOffset + (frame - 1) * self.Stride, self.Rows[self.Anim])
end

function AnimatedSpriteClass:Play(anim, onFinished)
    -- Nothing interrupts a death: a late hop or hit would drop its onFinished, leaving the dead piece on the board
    if self.Anim == "Death" then return end

    if not self.Rows[anim] then
        if onFinished then
            onFinished()
        end
        return
    end

    self.Anim = anim
    self.OnFinished = onFinished
    self.LastFrame = time()
    self.isPlaying = true
    self:SetFrame(1)
end

function AnimatedSpriteClass:Step(now)
    if not self.isPlaying then return end

    -- A sheet can have animations of its own (the Light Barrier's Swing, the Ballista's Fire)
    local info = (self.Sheet and self.Sheet.Anims and self.Sheet.Anims[self.Anim]) or SpriteConfig.Anims[self.Anim]
    -- Looping idles keep their pace; only one-shot animations follow the speed setting
    local frameTime = info.Looped and info.FrameTime or SpeedController.Scale(info.FrameTime)
    if now - self.LastFrame < frameTime then return end

    self.LastFrame = now

    if self.Frame < info.Frames then
        self:SetFrame(self.Frame + 1)
        return
    end

    if info.Looped then
        self:SetFrame(1)
        return
    end

    local onFinished = self.OnFinished
    self.OnFinished = nil

    -- Death holds its last frame
    if self.Anim == "Death" then
        self.isPlaying = false
    else
        self:Play("Idle")
    end

    if onFinished then
        onFinished()
    end
end

function AnimatedSpriteClass:Destroy()
    activeSprites[self] = nil
    self.Image:Destroy()
end

RunService.RenderStepped:Connect(function()
    local now = time()

    for sprite in pairs(activeSprites) do
        sprite:Step(now)
        sprite:StepCrown(now)
    end
end)

return AnimatedSpriteClass
