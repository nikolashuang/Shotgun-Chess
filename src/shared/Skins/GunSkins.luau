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

-- Returns {AssetId, X, Y, Detail, Colors}, or nil when the gun keeps its original sprite (the default skin, the sidearms)
-- X and Y are sheet pixels; the sheet has Detail pixels for every sprite pixel
function GunSkins.GetArt(gunName, skinName, isFlipped)
    local skin = SkinConfig.Skins.Shotgun[skinName or SkinConfig.DEFAULT_GUN]
    local layout = SkinConfig.GUN_SHEET_LAYOUT
    local column = layout.Columns[gunName]
    if not skin or not column then return nil end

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

return GunSkins
