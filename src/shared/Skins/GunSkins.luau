local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkinConfig = require(ReplicatedStorage.Shared.Skins.SkinConfig)
local SpriteConfig = require(ReplicatedStorage.Shared.Sprites.SpriteConfig)

-- Where a gun's skinned sprite is; skins only change how a gun is drawn, never its shape, stats or timings
local GunSkins = {}

-- A skin's setting for one gun: its own override in Guns, or the skin's shared one
local function GetSetting(skin, gunName, key)
    local override = skin.Guns and skin.Guns[gunName]
    if override and override[key] ~= nil then return override[key] end

    return skin[key]
end

-- nil for guns that can't be skinned (the sidearms)
local function GetSkin(gunName, skinName)
    if not SkinConfig.GUN_SHEET_LAYOUT.Columns[gunName] then return nil end

    return SkinConfig.Skins.Shotgun[skinName or SkinConfig.DEFAULT_GUN]
end

-- Returns {AssetId, X, Y, Detail, Colors}, or nil when the gun keeps its original sprite (the default skin, the sidearms)
-- X and Y are sheet pixels; the sheet has Detail pixels for every sprite pixel
function GunSkins.GetArt(gunName, skinName, isFlipped)
    local layout = SkinConfig.GUN_SHEET_LAYOUT
    local column = layout.Columns[gunName]
    local skin = GetSkin(gunName, skinName)
    if not skin then return nil end

    local sheet = SkinConfig.GUN_SHEETS[GetSetting(skin, gunName, "Sheet")]
    if not sheet then return nil end

    local row = GetSetting(skin, gunName, "Row") * 2 + (isFlipped and 1 or 0)

    return {
        AssetId = sheet.AssetId,
        X = column * sheet.Detail,
        Y = row * layout.RowHeight * sheet.Detail,
        Detail = sheet.Detail,
        Colors = GetSetting(skin, gunName, "Colors"),
    }
end

-- The gun's sheet for AtlasImage.SetRect; nil for the original sprite
function GunSkins.GetSheet(gunName, skinName)
    local art = GunSkins.GetArt(gunName, skinName, false)
    if not art then return nil end

    local rect = SpriteConfig.Rects[SpriteConfig.Guns[gunName].Rect]

    return {AssetId = art.AssetId, Rect = {art.X, art.Y, rect[3] * art.Detail, rect[4] * art.Detail}}
end

-- How the skin fires (Effects in SkinConfig); nil when it fires like the plain gun
function GunSkins.GetEffects(gunName, skinName)
    local skin = GetSkin(gunName, skinName)

    return skin and GetSetting(skin, gunName, "Effects")
end

-- The config of a skin made of moving parts; nil for skins that are only painted on
function GunSkins.GetRig(gunName, skinName)
    local skin = GetSkin(gunName, skinName)

    return skin and GetSetting(skin, gunName, "Rig")
end

-- The moving parts' sounds, by what they're for (Sounds in SkinConfig)
function GunSkins.GetSounds(gunName, skinName)
    local skin = GetSkin(gunName, skinName)

    return skin and GetSetting(skin, gunName, "Sounds")
end

-- Every sound any skin uses, for loading them ahead
function GunSkins.GetAllSounds()
    local soundIds = {}
    local function AddSound(soundId)
        if soundId and not table.find(soundIds, soundId) then
            table.insert(soundIds, soundId)
        end
    end

    for _, skin in pairs(SkinConfig.Skins.Shotgun) do
        for gunName in pairs(SkinConfig.GUN_SHEET_LAYOUT.Columns) do
            local effects = GetSetting(skin, gunName, "Effects")
            AddSound(effects and effects.FireSound)

            for _, soundId in pairs(GetSetting(skin, gunName, "Sounds") or {}) do
                AddSound(soundId)
            end
        end
    end

    return soundIds
end

return GunSkins
