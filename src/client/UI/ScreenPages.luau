local Players = game:GetService("Players")

-- The full-screen pages the menus switch between. RestScreen and MysteryScreen are overlays that stay enabled and
-- show their own panels, so they're never switched off here
local PAGES = {"SingleplayerScreen", "MultiplayerScreen", "ExpeditionScreen", "ArmoryScreen", "ShopScreen"}

local ScreenPages = {}

-- Closes every page and the main menu, except the one named (which is opened)
function ScreenPages.Show(pageName)
    local playerGui = Players.LocalPlayer.PlayerGui

    for _, name in ipairs(PAGES) do
        local page = playerGui:FindFirstChild(name)

        if page then
            page.Enabled = name == pageName
        end
    end

    local menu = playerGui:FindFirstChild("MainMenu")
    if menu then
        menu.Enabled = false
    end
end

return ScreenPages
