local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)
local GunSkins = require(ReplicatedStorage.Shared.Skins.GunSkins)
local AtlasImage = require(script.Parent.AtlasImage)
local MechGunClass = require(script.Parent.MechGunClass)

-- Behind the gun, light enough for the skins' dark outlines to show
local BACKDROP = Color3.fromHex("5F5160")

-- The reload shown off when a mechanical skin is hovered or tapped
local DEMO_SHELLS = 4
local DEMO_EMPTY_TIME = 0.45
local DEMO_SHELL_TIME = 0.43

-- Image -> the MechGunClass standing in for its picture
local mechs = setmetatable({}, {__mode = "k"})
local isPlaying = setmetatable({}, {__mode = "k"})

-- A shotgun drawn in a skin wherever the UI shows one. Skins with moving parts are the real thing, not a picture of it
local GunPreview = {}

-- Takes the moving gun off an image that's about to show something else
function GunPreview.Clear(image)
    if mechs[image] then
        mechs[image]:Destroy()
        mechs[image] = nil
        image.ImageTransparency = 0
    end
end

function GunPreview.Set(image, gunName, skinName)
    AtlasImage.SetRect(image, SpriteConfig.Guns[gunName].Rect, GunSkins.GetSheet(gunName, skinName))

    local mech = mechs[image]
    if mech and mech.GunName == gunName and mech.SkinName == skinName then return end

    GunPreview.Clear(image)
    if not GunSkins.GetRig(gunName, skinName) then return end

    mechs[image] = MechGunClass.new(image, gunName, skinName)
    mechs[image]:SetAmmo(1, 1)
    image.ImageTransparency = 1
end

-- Moves the dial, on skins that have one
function GunPreview.SetAmmo(image, ammo, maxAmmo)
    if mechs[image] then
        mechs[image]:SetAmmo(ammo, maxAmmo)
    end
end

-- Runs the gun dry and reloads it; nothing for skins without moving parts
function GunPreview.PlayReload(image)
    local mech = mechs[image]
    if not mech or isPlaying[mech] then return end
    isPlaying[mech] = true

    task.spawn(function()
        mech:SetAmmo(0, DEMO_SHELLS)
        task.wait(DEMO_EMPTY_TIME)
        mech:BeginReload()

        for i = 1, DEMO_SHELLS do
            mech:LoadShell()
            mech:SetAmmo(i, DEMO_SHELLS)
            task.wait(DEMO_SHELL_TIME)
        end

        mech:EndReload()
        task.wait(1.5)
        isPlaying[mech] = nil
    end)
end

function GunPreview.Build(frame, gunName, skinName)
    local image = Instance.new("ImageLabel")
    image.Name = "Gun"
    image.BackgroundTransparency = 1
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.Position = UDim2.fromScale(0.5, 0.5)
    image.Size = UDim2.fromScale(0.92, 0.92)
    image.ZIndex = frame.ZIndex
    image.Parent = frame
    frame.BackgroundColor3 = BACKDROP

    GunPreview.Set(image, gunName, skinName)

    frame.MouseEnter:Connect(function()
        GunPreview.PlayReload(image)
    end)
end

return GunPreview
