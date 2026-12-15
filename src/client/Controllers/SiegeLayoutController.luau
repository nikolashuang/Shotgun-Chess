local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)
local SiegeUI = require(script.Parent.Parent.UI.SiegeUI)
local ExpeditionUI = require(script.Parent.Expedition.ExpeditionUI)

local BoardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BoardRemote")

local PANEL_Z = 15
-- art/siege/SiegeLayoutPreviews.png: rows 1-5 of each template on the Classic board, 500x250 each, two to a row in
-- TEMPLATE_ORDER. Until it's uploaded (0), the cards draw plain colored tiles instead
local PREVIEW_ASSET = "rbxassetid://98826455374917"
local PREVIEW_SIZE = Vector2.new(500, 250)
-- The previews show the players' half of the 10x10 board: rows 1-5
local PREVIEW_COLUMNS = 10
local PREVIEW_ROWS = 5
local LIGHT_TILE = Color3.fromHex("8C7B68")
local DARK_TILE = Color3.fromHex("4A3C33")
local HEAVY_COLOR = Color3.fromHex("8293B4")
local LIGHT_COLOR = Color3.fromHex("E6C47C")
local DOOR_COLOR = Color3.fromHex("A8823F")

-- Siege's opening intermission: a screen of wall templates to start from. Picking one puts its walls up (Custom
-- leaves a bare board); every barrier already up goes back into Build Mode's stock first. In co-op picking is a vote
local SiegeLayoutController = {}

local SOLO_HINT = "Your barriers go back into Build Mode, then the layout goes up. Close to keep the board as it is."
local COOP_HINT = "Vote for a layout. It goes up once more than half the party votes for it."

local panel = nil
local cards = {}
-- Co-op: the layout the walls were last set up from, so the screen closes for everyone when a vote changes it
local appliedTemplate = nil
local isCoop = false
-- Whether picking is allowed right now (the opening intermission, solo or co-op), and whether this opening already
-- showed the screen by itself
local canPick = false
local hasAutoShown = false

local function GetPreviewTypes(template)
    local types = {}

    for _, layer in ipairs(SiegeConfig.Templates[template]) do
        for _, column in ipairs(layer.Columns) do
            types[column .. "," .. layer.Row] = layer.Type
        end
    end

    for _, tile in ipairs(SiegeConfig.DOOR_TILES) do
        types[tile[1] .. "," .. tile[2]] = "Door"
    end

    return types
end

local function BuildPreview(parent, template, index)
    if PREVIEW_ASSET ~= "rbxassetid://0" then
        local image = Instance.new("ImageLabel")
        image.Name = "Preview"
        image.BackgroundTransparency = 1
        image.Position = UDim2.fromScale(0.06, 0.06)
        image.Size = UDim2.fromScale(0.88, 0.7)
        image.Image = PREVIEW_ASSET
        image.ImageRectOffset = Vector2.new((index - 1) % 2 * PREVIEW_SIZE.X, (index - 1) // 2 * PREVIEW_SIZE.Y)
        image.ImageRectSize = PREVIEW_SIZE
        image.ScaleType = Enum.ScaleType.Fit
        image.Parent = parent
        return
    end

    local preview = Instance.new("Frame")
    preview.Name = "Preview"
    preview.BackgroundTransparency = 1
    preview.Position = UDim2.fromScale(0.06, 0.06)
    preview.Size = UDim2.fromScale(0.88, 0.7)
    preview.Parent = parent

    local aspect = Instance.new("UIAspectRatioConstraint")
    aspect.AspectRatio = PREVIEW_COLUMNS / PREVIEW_ROWS
    aspect.Parent = preview

    local types = GetPreviewTypes(template)

    for row = 1, PREVIEW_ROWS do
        for column = 1, PREVIEW_COLUMNS do
            local tileType = types[column .. "," .. row]
            local tile = Instance.new("Frame")
            tile.BorderSizePixel = 0
            tile.Position = UDim2.fromScale((column - 1) / PREVIEW_COLUMNS, (PREVIEW_ROWS - row) / PREVIEW_ROWS)
            tile.Size = UDim2.fromScale(1 / PREVIEW_COLUMNS, 1 / PREVIEW_ROWS)
            tile.Active = false

            if tileType == "HeavyBarrier" then
                tile.BackgroundColor3 = HEAVY_COLOR
            elseif tileType == "LightBarrier" then
                tile.BackgroundColor3 = LIGHT_COLOR
            elseif tileType == "Door" then
                tile.BackgroundColor3 = DOOR_COLOR
            else
                tile.BackgroundColor3 = (column + row) % 2 == 0 and DARK_TILE or LIGHT_TILE
            end

            tile.Parent = preview
        end
    end
end

function SiegeLayoutController.Show()
    if not canPick then return end

    panel.Visible = true
end

function SiegeLayoutController.Hide()
    panel.Visible = false
end

function SiegeLayoutController.CanPick()
    return canPick
end

function SiegeLayoutController.Update(turnState)
    local siege = turnState and turnState.Siege
    canPick = siege ~= nil and siege.isOpening == true and turnState.Phase ~= "Over"

    if not canPick then
        hasAutoShown = false
        appliedTemplate = nil
        panel.Visible = false
        return
    end

    isCoop = turnState.Coop == true
    panel.Hint.Text = isCoop and COOP_HINT or SOLO_HINT

    for template, card in pairs(cards) do
        SiegeUI.SetPicked(card, siege.Template == template)

        local voters = isCoop and siege.TemplateVoters and siege.TemplateVoters[template] or {}
        local votes = #voters
        local isMine = siege.TemplateVote == template
        card.Votes.Visible = isCoop
        -- The name moves left to make room for the votes
        card.Label.Size = UDim2.fromScale(isCoop and 0.5 or 0.88, 0.15)
        card.Label.TextXAlignment = isCoop and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
        card.Votes.Text = string.format("%s%d/%d", isMine and "Your vote  " or "", votes, siege.TemplateVotesNeeded or 1)
        card.Votes.TextColor3 = isMine and SiegeUI.TITLE_COLOR or SiegeUI.DIM_COLOR

        -- The voters' avatars, along the top of the preview; redrawn only when they change
        local key = table.concat(voters, ",")
        local row = nil
        if card:GetAttribute("Voters") ~= key then
            card:SetAttribute("Voters", key)
            ExpeditionUI.SetVoteIcons(card, voters, false)
            row = card:FindFirstChild("VoteIcons")
        end
        if row then
            row.AnchorPoint = Vector2.new(1, 0)
            row.Position = UDim2.fromScale(0.92, 0.09)
            row.Size = UDim2.fromScale(0.84, 0.2)
            row:FindFirstChildOfClass("UIListLayout").HorizontalAlignment = Enum.HorizontalAlignment.Right
        end
    end

    if isCoop and appliedTemplate and appliedTemplate ~= siege.Template then
        panel.Visible = false
    end
    appliedTemplate = siege.Template

    -- The Base Builder already picked one on the Practice screen
    if not hasAutoShown and not siege.isBuilder then
        hasAutoShown = true
        panel.Visible = true
    end
end

local init = false
function SiegeLayoutController.Init()
    if init then return end
    init = true

    local root = Players.LocalPlayer.PlayerGui:WaitForChild("GameHUD"):WaitForChild("Root")
    local frame = root:WaitForChild("BoardFrame")

    -- Over the board like the shops, leaving Ready and End Turn below it clear
    panel = SiegeUI.NewPanel(root, "SiegeLayouts", UDim2.fromScale(frame.Position.X.Scale + 0.02, frame.Position.Y.Scale + 0.06),
        UDim2.fromScale(frame.Size.X.Scale - 0.04, frame.Size.Y.Scale - 0.16), PANEL_Z)
    SiegeUI.NewText(panel, "Title", "Choose a Layout", UDim2.fromScale(0.04, 0.03), UDim2.fromScale(0.6, 0.09), SiegeUI.TITLE_COLOR, Enum.TextXAlignment.Left)
    SiegeUI.NewText(panel, "Hint", SOLO_HINT,
        UDim2.fromScale(0.04, 0.12), UDim2.fromScale(0.92, 0.06), SiegeUI.DIM_COLOR, Enum.TextXAlignment.Left)
    SiegeUI.AddClose(panel, UDim2.fromScale(0.89, 0.03), UDim2.fromScale(0.07, 0.08), SiegeLayoutController.Hide)

    -- Two by two under the title
    local width, height = 0.44, 0.36
    local left, top, gap = 0.04, 0.21, 0.04

    for i, template in ipairs(SiegeConfig.TEMPLATE_ORDER) do
        local column, row = (i - 1) % 2, (i - 1) // 2
        local card = SiegeUI.NewButton(panel, template .. "Card", UDim2.fromScale(left + column * (width + gap), top + row * (height + gap)), UDim2.fromScale(width, height))

        BuildPreview(card, template, i)
        SiegeUI.NewText(card, "Label", SiegeConfig.TEMPLATE_NAMES[template], UDim2.fromScale(0.06, 0.8), UDim2.fromScale(0.88, 0.15))
        local votes = SiegeUI.NewText(card, "Votes", "", UDim2.fromScale(0.56, 0.8), UDim2.fromScale(0.4, 0.13), SiegeUI.DIM_COLOR, Enum.TextXAlignment.Right)
        votes.Visible = false

        -- Solo it goes up straight away; co-op keeps the screen open to watch the votes
        card.Activated:Connect(function()
            BoardRemote:FireServer("SiegeTemplate", template)
            if not isCoop then
                panel.Visible = false
            end
        end)
        cards[template] = card
    end
end

return SiegeLayoutController
