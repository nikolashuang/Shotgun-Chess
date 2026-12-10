local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SiegeArt = require(ReplicatedStorage.Shared.UI.SiegeArt)
local SupplyRoomPath = require(script.Parent.SupplyRoomPath)

-- Room units a second
local WALK_SPEED = 3.2

-- A King walking around the supply room's picture in his class outfit, along paths around the props
local RoomKingClass = {}

RoomKingClass.__index = RoomKingClass

-- parent is the room's art; depthOf(y) gives the ZIndex for a King standing that far back
function RoomKingClass.new(parent, className, x, y, depthOf)
    local self = setmetatable({}, RoomKingClass)

    local cells = SiegeArt.SUPPLY_ROOM_CELLS
    local frame = SiegeArt.KING_FRAME
    self.Image = Instance.new("ImageLabel")
    self.Image.Name = "RoomKing"
    self.Image.BackgroundTransparency = 1
    self.Image.Size = UDim2.fromScale(frame.X / cells.X, frame.Y / cells.Y)
    self.Image.AnchorPoint = Vector2.new(SiegeArt.KING_FEET.X / frame.X, SiegeArt.KING_FEET.Y / frame.Y)
    self.Image.ResampleMode = Enum.ResamplerMode.Pixelated
    self.Image.ImageRectSize = frame * SiegeArt.SHEET_SCALE
    self.Image.Parent = parent

    self.X, self.Y = x, y
    self.Path = {}
    -- Called once he reaches the end of his walk, unless he's sent somewhere else first
    self.OnArrive = nil
    self.Anim = "Idle"
    -- The way he last walked, so he keeps facing it
    self.Facing = "WalkRight"
    self.AnimStart = time()
    self.DepthOf = depthOf

    self:SetClass(className)
    self:Place()

    return self
end

function RoomKingClass:SetClass(className)
    self.Image.Image = SiegeArt.KING_SHEETS[className] or SiegeArt.KING_SHEETS.Classic
end

function RoomKingClass:Place()
    local u, v = SupplyRoomPath.ToCells(self.X, self.Y)
    local cells = SiegeArt.SUPPLY_ROOM_CELLS
    self.Image.Position = UDim2.fromScale(u / cells.X, v / cells.Y)
    self.Image.ZIndex = self.DepthOf(self.Y)
end

function RoomKingClass:SetAnim(anim)
    if anim == self.Anim then return end
    self.Anim = anim
    self.AnimStart = time()
end

-- Walks to the nearest open floor to (x, y); onArrive runs when he gets there
function RoomKingClass:WalkTo(x, y, onArrive)
    self.Path = SupplyRoomPath.Find(self.X, self.Y, x, y)
    self.OnArrive = onArrive
    if #self.Path == 0 then
        self:Arrive()
    end
end

-- Stands him straight on a spot, for arriving through the door
function RoomKingClass:Teleport(x, y)
    self.X, self.Y = x, y
    self.Path = {}
    self.OnArrive = nil
    self:SetAnim("Idle")
    self:Place()
end

function RoomKingClass:Arrive()
    self:SetAnim("Idle")
    local onArrive = self.OnArrive
    self.OnArrive = nil
    if onArrive then onArrive() end
end

function RoomKingClass:Update(dt)
    local target = self.Path[1]
    if target then
        local dx, dy = target[1] - self.X, target[2] - self.Y
        local distance = math.sqrt(dx * dx + dy * dy)
        local step = WALK_SPEED * dt
        if distance <= step then
            self.X, self.Y = target[1], target[2]
            table.remove(self.Path, 1)
        else
            self.X, self.Y = self.X + dx / distance * step, self.Y + dy / distance * step
        end

        -- Straight up or down the room he keeps facing the way he last turned
        if math.abs(dx) > 0.05 then
            self.Facing = dx > 0 and "WalkRight" or "WalkLeft"
        end
        self:SetAnim(self.Facing)
        self:Place()

        if #self.Path == 0 then
            self:Arrive()
        end
    end

    local anim = SiegeArt.KING_ANIMS[self.Anim]
    local frame = anim.Start + math.floor((time() - self.AnimStart) / anim.FrameTime) % anim.Frames
    local size = self.Image.ImageRectSize
    local columns = SiegeArt.KING_COLUMNS
    self.Image.ImageRectOffset = Vector2.new(frame % columns * size.X, frame // columns * size.Y)
end

function RoomKingClass:Destroy()
    self.Image:Destroy()
end

return RoomKingClass
