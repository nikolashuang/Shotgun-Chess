-- Ability, menu card and campaign pouch drawings rendered by art/tools/build_armory_icons.py and packed by build_armory_art.py
local ArmoryArt = {
    ICONS = "rbxassetid://103947653401012",
    -- The Classic King's three, rendered with the rest and packed into their own sheet by art/tools/build_classic_icons.py, side by side
    CLASSIC_ICONS = "rbxassetid://92022145958649",
    ClassicOrder = {"ClassicPassive", "ClassicSpecial", "ClassicUltimate"},
    -- The dev classes' redrawn passives, packed by build_classic_icons.py too; they replace the ones in ICONS
    DEV_ICONS = "rbxassetid://128970929936772",
    DevOrder = {"HonoredOnePassive", "DisgracedOnePassive"},
    -- The Ronin's three, packed by build_classic_icons.py too
    RONIN_ICONS = "rbxassetid://119207916578959",
    RoninOrder = {"RoninPassive", "RoninSpecial", "RoninUltimate"},
    -- Pixels per icon (64 px render plus a 1 px outline each side), packed left to right, top to bottom
    TILE = 66,
    COLUMNS = 4,

    -- Icons are named <Class><Kind> with kinds Passive, Special and Ultimate, matching ClassConfig
    IconOrder = {
        "ReaperPassive", "ReaperSpecial", "ReaperUltimate",
        "HunterPassive", "HunterSpecial", "HunterUltimate",
        "GunslingerPassive", "GunslingerSpecial", "GunslingerUltimate",
        "OutlawPassive", "OutlawSpecial", "OutlawUltimate",
        "Siege", "Duels", "Practice", "Queue", "Challenge",
        "Pouch", "GlobalQueue", "SiegeCoop",
        "MonarchPassive", "MonarchSpecial", "MonarchUltimate",
        "HonoredOnePassive", "HonoredOneSpecial", "HonoredOneUltimate",
        "DisgracedOnePassive", "DisgracedOneSpecial", "DisgracedOneUltimate",
    },
}

-- Shows one icon from its sheet on an ImageLabel
function ArmoryArt.SetIcon(image, name)
    local classicIndex = table.find(ArmoryArt.ClassicOrder, name)
    local devIndex = table.find(ArmoryArt.DevOrder, name)
    local roninIndex = table.find(ArmoryArt.RoninOrder, name)
    local index = classicIndex or devIndex or roninIndex or table.find(ArmoryArt.IconOrder, name)

    if not index then
        image.Image = ""
        return
    end

    index -= 1
    image.Image = classicIndex and ArmoryArt.CLASSIC_ICONS or devIndex and ArmoryArt.DEV_ICONS or roninIndex and ArmoryArt.RONIN_ICONS or ArmoryArt.ICONS
    image.ImageRectOffset = Vector2.new(index % ArmoryArt.COLUMNS, index // ArmoryArt.COLUMNS) * ArmoryArt.TILE
    image.ImageRectSize = Vector2.new(ArmoryArt.TILE, ArmoryArt.TILE)
    image.ResampleMode = Enum.ResamplerMode.Pixelated
end

return ArmoryArt
