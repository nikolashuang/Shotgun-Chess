local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local ShotgunConfig = require(ReplicatedStorage.Shared.Combat.ShotgunConfig)
local ClassConfig = require(ReplicatedStorage.Shared.Combat.ClassConfig)
local EarlyAccessConfig = require(ReplicatedStorage.Shared.Player.EarlyAccessConfig)
local ShotgunRules = require(ReplicatedStorage.Shared.Combat.ShotgunRules)
local DisgracedEffectsConfig = require(ReplicatedStorage.Shared.Sprites.DisgracedEffectsConfig)
local HonoredSingularityConfig = require(ReplicatedStorage.Shared.Sprites.HonoredSingularityConfig)
local ArmoryArt = require(ReplicatedStorage.Shared.UI.ArmoryArt)
local SkinConfig = require(ReplicatedStorage.Shared.Skins.SkinConfig)
local AtlasImage = require(script.Parent.Parent.UI.AtlasImage)
local AbilitySwap = require(script.Parent.Parent.UI.AbilitySwap)
local GunPreview = require(script.Parent.Parent.UI.GunPreview)
local AnimatedSpriteClass = require(script.Parent.Parent.UI.AnimatedSpriteClass)
local PlayerCard = require(script.Parent.Parent.UI.PlayerCard)
local ProfileController = require(script.Parent.ProfileController)
local BoardSkinController = require(script.Parent.BoardSkinController)
local IndexController = require(script.Parent.IndexController)
local EarlyAccessController = require(script.Parent.EarlyAccessController)

local LoadoutRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LoadoutRemote")

local EQUIPPED_COLOR = Color3.fromHex("F1D4AC")
local DEFAULT_COLOR = Color3.fromHex("E9E3D6")
local LOCKED_COLOR = Color3.fromHex("6A5D66")
-- Developer-only classes show in red so it's clear they're a dev spec
local DEV_COLOR = Color3.fromHex("E0483C")
local SELECTED_TAB_COLOR = Color3.fromHex("9C574B")
local TAB_COLOR = Color3.fromHex("271F29")
local LOCKED_SHADE = 0.35
-- Skin card height over width
local CARD_RATIO = 1.3
local KINDS = {"Passive", "Special", "Ultimate"}
-- The Skins tab's own two tabs. Slot is the equipped slot (a player attribute) and Kind the SkinConfig skin list
local SKIN_SECTIONS = {
    Guns = {Tab = "GunsTab", Kind = "Shotgun", Slot = "GunSkin", Default = SkinConfig.DEFAULT_GUN, Order = SkinConfig.GUN_ORDER,
        Hint = "Open Gun Skin Crates in the Shop. A skin fits every shotgun"},
    Boards = {Tab = "BoardsTab", Kind = "Board", Slot = "BoardSkin", Default = SkinConfig.DEFAULT_BOARD, Order = SkinConfig.BOARD_ORDER,
        Hint = "Open Gameboard Crates in the Shop to collect boards"},
}

local player = Players.LocalPlayer
local classBar = nil
local classRows = {}
local shotgunBar = nil
local gunImage = nil
local gunBody = nil
local dropdowns = {}
-- {Section, Name, Card} for every skin of every section
local skinCards = {}
-- The King idling in the equipped class's outfit, so players see how they'll look
local kingPreview = nil
local kingCaption = nil

-- Loadout tab: each side has a bar showing what's equipped; its dropdown lists what you own and picking one equips it
-- Skins tab: every gun and board skin as a card; owned ones equip on click
-- Index tab: every enemy, built by IndexController
local ArmoryController = {}

local function CloseDropdowns()
    for _, dropdown in pairs(dropdowns) do
        dropdown.List.Visible = false
        dropdown.Bar.Arrow.Text = "▼"
    end
end

local function IsOver(gui, position)
    local corner = gui.AbsolutePosition
    local size = gui.AbsoluteSize

    return position.X >= corner.X and position.Y >= corner.Y and position.X <= corner.X + size.X and position.Y <= corner.Y + size.Y
end

-- Developer-only classes are red and Early Access ones gold; the rest take the usual color
local function GetClassColor(name, usualColor)
    if ClassConfig.IsDevOnly(name) then return DEV_COLOR end
    if EarlyAccessConfig.IsEarlyClass(name) then return EarlyAccessConfig.NAME_COLOR end

    return usualColor
end

-- Ability text is "Name: description"
local function SplitAbility(text)
    local name, description = string.match(text, "^(.-):%s*(.*)$")

    return name or text, description or ""
end

local function ShowClass()
    local name = player:GetAttribute("Class")
    local class = name and ClassConfig.Classes[name]

    classBar.Label.Text = class and class.DisplayName or "No Class"
    classBar.Label.TextColor3 = GetClassColor(name, DEFAULT_COLOR)
    kingPreview:SetOutfit(class and name or nil)
    kingCaption.Text = class and class.DisplayName .. " outfit" or "Classic"

    for _, kind in ipairs(KINDS) do
        local row = classRows[kind]

        if class then
            local title, description = SplitAbility(class[kind])

            row.Text.Title.Text = title
            row.Text.Body.Text = AbilitySwap.GetText(description)
            ArmoryArt.SetIcon(row.IconBox.Icon, name .. kind)
        else
            row.Text.Title.Text = "Locked"
            row.Text.Body.Text = "Pick a class from the class bar."
            ArmoryArt.SetIcon(row.IconBox.Icon, nil)
        end
    end
end

local function ShowShotgun()
    local name = player:GetAttribute("Shotgun") or ShotgunConfig.STARTER
    local weapon = ShotgunConfig.Shotguns[name]
    local damage = string.format("%g-%g", weapon.MaxDamage, weapon.MinDamage)

    if weapon.Blasts > 1 then
        damage ..= " x" .. weapon.Blasts
    end

    -- The dev classes fight with their own weapon whatever shotgun is equipped: it's named in red and can't be swapped
    local className = player:GetAttribute("Class")
    local classWeapon = ShotgunRules.GetWeapon(name, className)
    local isClassWeapon = ClassConfig.IsDevOnly(className)

    shotgunBar.Label.Text = isClassWeapon and classWeapon.DisplayName or weapon.DisplayName
    shotgunBar.Label.TextColor3 = isClassWeapon and DEV_COLOR or DEFAULT_COLOR
    shotgunBar.Arrow.Visible = not isClassWeapon
    dropdowns.Shotgun.isLocked = isClassWeapon

    if classWeapon.IsSlash then
        GunPreview.Clear(gunImage)
        AtlasImage.SetRect(gunImage, nil, {AssetId = DisgracedEffectsConfig.ASSET_ID, Rect = DisgracedEffectsConfig.Effects.SlashHand.Rects[1]})
        gunBody.Text = string.format("The Disgraced One's weapon: his bare hand. Slash cuts through everything in its spread. Each one spends 1 of his %d cursed energy; Channel brings it all back.\n\nEnergy %d   Range %d   Damage %g", classWeapon.MaxAmmo, classWeapon.MaxAmmo, classWeapon.MaxRange, classWeapon.MaxDamage)
        return
    end

    if classWeapon.IsSingularity then
        GunPreview.Clear(gunImage)
        AtlasImage.SetRect(gunImage, nil, {AssetId = HonoredSingularityConfig.ASSET_ID, Rect = HonoredSingularityConfig.Effects.SingularityHand.Rects[1]})
        gunBody.Text = string.format("The Honored One's weapon: Blue. Singularity hits every enemy in its spread (nothing blocks it) and pulls them 1 tile closer. Each one spends 1 of his %d cursed energy; Channel brings it all back.\n\nEnergy %d   Range %d   Damage %g", classWeapon.MaxAmmo, classWeapon.MaxAmmo, classWeapon.MaxRange, classWeapon.MaxDamage)
        return
    end

    GunPreview.Set(gunImage, name, player:GetAttribute("GunSkin"))
    gunBody.Text = string.format("%s\n\nAmmo %d   Range %d   Damage %s", weapon.Description, weapon.MaxAmmo, weapon.MaxRange, damage)
end

-- Rebuilds a dropdown's options from what the player owns
local function FillDropdown(dropdown)
    for _, option in pairs(dropdown.List:GetChildren()) do
        if option:IsA("TextButton") then
            option:Destroy()
        end
    end

    local equipped = player:GetAttribute(dropdown.Kind)
    local height = dropdown.Bar.AbsoluteSize.Y

    for i, entry in ipairs(dropdown.GetOptions()) do
        local option = dropdown.Template:Clone()
        option.Name = entry.Name
        option.LayoutOrder = i
        option.Size = UDim2.new(1, 0, 0, height)
        option.Label.Text = entry.DisplayName
        option.Label.TextColor3 = entry.Name == equipped and EQUIPPED_COLOR or DEFAULT_COLOR
        if dropdown.Kind == "Class" then
            option.Label.TextColor3 = GetClassColor(entry.Name, option.Label.TextColor3)
        end

        local isLocked = dropdown.Kind == "Class" and not EarlyAccessConfig.CanUseClass(player, entry.Name)
        if isLocked then
            option.Label.Text = entry.DisplayName .. " (Early Access)"
        end
        option.Visible = true
        option.Parent = dropdown.List

        option.Activated:Connect(function()
            if isLocked then
                EarlyAccessController.Prompt()
            elseif entry.Name ~= equipped then
                LoadoutRemote:FireServer("Equip", dropdown.Kind, entry.Name)
            end

            CloseDropdowns()
        end)
    end
end

local function BindDropdown(kind, box, barName, getOptions)
    local template = box:WaitForChild("OptionTemplate")
    template:FindFirstChildOfClass("UIAspectRatioConstraint"):Destroy()

    local dropdown = {
        Kind = kind,
        Bar = box:WaitForChild(barName),
        List = box:WaitForChild(barName .. "List"),
        Template = template,
        GetOptions = getOptions,
    }

    dropdown.Bar.Activated:Connect(function()
        -- A dev class's own weapon can't be swapped (see ShowShotgun)
        if dropdown.isLocked then return end

        local isOpen = dropdown.List.Visible

        CloseDropdowns()
        if isOpen then return end

        FillDropdown(dropdown)
        dropdown.List.Visible = true
        dropdown.Bar.Arrow.Text = "▲"
    end)

    dropdowns[kind] = dropdown

    return dropdown.Bar
end

local function GetOwnedClasses()
    local options = {}

    for _, name in ipairs(ClassConfig.ORDER) do
        if ProfileController.Data.Classes[name] then
            table.insert(options, {Name = name, DisplayName = ClassConfig.Classes[name].DisplayName})
        end
    end

    return options
end

local function GetOwnedShotguns()
    local options = {}

    for _, name in ipairs(ShotgunConfig.ORDER) do
        if ProfileController.Data.Shotguns[name] or name == ShotgunConfig.STARTER then
            table.insert(options, {Name = name, DisplayName = ShotgunConfig.Shotguns[name].DisplayName})
        end
    end

    return options
end

-- Owned skins equip on click; ones you don't own yet show dimmed
local function ShowSkins()
    local ownedSkins = ProfileController.Data.Skins or {}

    for _, entry in ipairs(skinCards) do
        local section = SKIN_SECTIONS[entry.Section]
        local card = entry.Card
        local skin = SkinConfig.Skins[section.Kind][entry.Name]
        local owned = ownedSkins[section.Kind] or {}
        local isEquipped = entry.Name == (player:GetAttribute(section.Slot) or section.Default)
        local isOwned = skin.Starter or owned[entry.Name] == true
        local rarity = SkinConfig.Rarities[skin.Rarity]

        card.UIStroke.Color = isEquipped and EQUIPPED_COLOR or rarity.Color
        card.UIStroke.Thickness = isEquipped and 3 or 2
        card.Preview.Shade.Visible = not isOwned
        card.SkinName.TextColor3 = isOwned and DEFAULT_COLOR or LOCKED_COLOR

        if isEquipped then
            card.Status.Text = "Equipped"
            card.Status.TextColor3 = EQUIPPED_COLOR
        elseif isOwned then
            card.Status.Text = rarity.DisplayName
            card.Status.TextColor3 = rarity.Color
        else
            card.Status.Text = "Locked - " .. rarity.DisplayName
            card.Status.TextColor3 = LOCKED_COLOR
        end
    end
end

-- Gun skins are shown on the shotgun you have equipped
local function ShowGunPreviews()
    local gunName = player:GetAttribute("Shotgun") or ShotgunConfig.STARTER

    for _, entry in ipairs(skinCards) do
        if entry.Section == "Guns" then
            GunPreview.Set(entry.Card.Preview.Gun, gunName, entry.Name)
        end
    end
end

local function BuildSkins(box)
    local grid = box:WaitForChild("Grid")
    local template = box:WaitForChild("SkinCard")
    local layout = grid:WaitForChild("UIGridLayout")
    local hint = box:WaitForChild("Hint")

    local function ShowSection(shownName)
        for _, entry in ipairs(skinCards) do
            entry.Card.Visible = entry.Section == shownName
        end
        for otherName, other in pairs(SKIN_SECTIONS) do
            box[other.Tab].BackgroundColor3 = otherName == shownName and SELECTED_TAB_COLOR or TAB_COLOR
        end

        hint.Text = SKIN_SECTIONS[shownName].Hint
        grid.CanvasPosition = Vector2.zero
    end

    for sectionName, section in pairs(SKIN_SECTIONS) do
        for i, name in ipairs(section.Order) do
            local card = template:Clone()
            card.Name = name
            card.LayoutOrder = i
            card.SkinName.Text = SkinConfig.Skins[section.Kind][name].DisplayName

            if section.Kind == "Board" then
                BoardSkinController.BuildPreview(card.Preview, name)
            else
                GunPreview.Build(card.Preview, player:GetAttribute("Shotgun") or ShotgunConfig.STARTER, name)
            end

            -- Skins you don't own yet show dimmed under a shade
            local shade = Instance.new("Frame")
            shade.Name = "Shade"
            shade.Size = UDim2.fromScale(1, 1)
            shade.BackgroundColor3 = TAB_COLOR
            shade.BackgroundTransparency = LOCKED_SHADE
            shade.BorderSizePixel = 0
            shade.ZIndex = card.Preview.ZIndex + 1
            shade.Parent = card.Preview

            card.Parent = grid

            card.Activated:Connect(function()
                if section.Kind == "Shotgun" then
                    GunPreview.PlayReload(card.Preview.Gun)
                end
                if name == player:GetAttribute(section.Slot) then return end
                if card.Preview.Shade.Visible then return end

                LoadoutRemote:FireServer("Equip", section.Slot, name)
            end)

            table.insert(skinCards, {Section = sectionName, Name = name, Card = card})
        end

        box:WaitForChild(section.Tab).Activated:Connect(function()
            ShowSection(sectionName)
        end)
    end

    ShowSection("Guns")

    -- Cards keep their shape at any screen size
    local function Resize()
        local width = grid.AbsoluteSize.X * layout.CellSize.X.Scale
        layout.CellSize = UDim2.new(layout.CellSize.X.Scale, 0, 0, width * CARD_RATIO)
    end

    grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(Resize)
    Resize()
end

local function BindTabs(root, loadoutBoxes, skinsBox, indexBox)
    local tabs = {Loadout = root:WaitForChild("LoadoutTab"), Skins = root:WaitForChild("SkinsTab"), Index = root:WaitForChild("IndexTab")}

    local function Select(name)
        for _, box in pairs(loadoutBoxes) do
            box.Visible = name == "Loadout"
        end
        skinsBox.Visible = name == "Skins"
        indexBox.Visible = name == "Index"

        for tabName, tab in pairs(tabs) do
            tab.BackgroundColor3 = tabName == name and SELECTED_TAB_COLOR or TAB_COLOR
        end

        CloseDropdowns()
    end

    for name, tab in pairs(tabs) do
        tab.Activated:Connect(function()
            Select(name)
        end)
    end

    Select("Loadout")
end

local init = false
function ArmoryController.Init()
    if init then return end
    init = true

    local screen = player.PlayerGui:WaitForChild("ArmoryScreen")
    local root = screen:WaitForChild("Root")
    PlayerCard.Bind(screen:WaitForChild("Profile"))

    local classBox = root:WaitForChild("ClassBox")
    local shotgunBox = root:WaitForChild("ShotgunBox")

    classBar = BindDropdown("Class", classBox, "ClassBar", GetOwnedClasses)
    shotgunBar = BindDropdown("Shotgun", shotgunBox, "ShotgunBar", GetOwnedShotguns)

    for _, kind in ipairs(KINDS) do
        classRows[kind] = classBox:WaitForChild(kind)
    end

    local previewPanel = classBox:WaitForChild("KingPreview")
    kingCaption = previewPanel:WaitForChild("Caption")
    kingPreview = AnimatedSpriteClass.new("King", previewPanel:WaitForChild("Tiles"):WaitForChild("Stage"), "White")
    kingPreview.Image.Size = UDim2.fromScale(1, 1)
    kingPreview.Image.ZIndex = 3

    gunImage = shotgunBox:WaitForChild("Art"):WaitForChild("Gun")
    gunImage.Parent.MouseEnter:Connect(function()
        GunPreview.PlayReload(gunImage)
    end)
    gunBody = shotgunBox:WaitForChild("Info"):WaitForChild("Body")

    -- Clicking anywhere outside an open dropdown (and its bar, which toggles it itself) closes it
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end

        -- Input positions skip the top bar inset, but this screen ignores it
        local position = Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()

        for _, dropdown in pairs(dropdowns) do
            if not dropdown.List.Visible then continue end
            if IsOver(dropdown.List, position) or IsOver(dropdown.Bar, position) then continue end

            CloseDropdowns()
        end
    end)

    screen:GetPropertyChangedSignal("Enabled"):Connect(CloseDropdowns)

    local skinsBox = root:WaitForChild("SkinsBox")
    BuildSkins(skinsBox)

    local indexBox = root:WaitForChild("IndexBox")
    IndexController.Build(indexBox)
    BindTabs(root, {classBox, shotgunBox}, skinsBox, indexBox)

    player:GetAttributeChangedSignal("Class"):Connect(ShowClass)
    player:GetAttributeChangedSignal("Class"):Connect(ShowShotgun)
    player:GetAttributeChangedSignal("Shotgun"):Connect(ShowShotgun)
    player:GetAttributeChangedSignal("Shotgun"):Connect(ShowGunPreviews)
    player:GetAttributeChangedSignal("GunSkin"):Connect(ShowShotgun)
    player:GetAttributeChangedSignal("GunSkin"):Connect(ShowSkins)
    player:GetAttributeChangedSignal("BoardSkin"):Connect(ShowSkins)
    ProfileController.OnChanged(ShowSkins)
    AbilitySwap.Changed:Connect(ShowClass)
    ShowClass()
    ShowShotgun()
    ShowSkins()
end

return ArmoryController
