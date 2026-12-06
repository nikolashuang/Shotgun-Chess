local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpeditionArt = require(ReplicatedStorage.Shared.Expedition.ExpeditionArt)
local ProfileController = require(script.Parent.Parent.ProfileController)

-- The run every Expedition screen shows: the player's own (or their share of their party's), or the dev map browser's
local ExpeditionRun = {}

-- Dev map browser: a stand-in run that shows one region's map without touching the real run
ExpeditionRun.Preview = nil

function ExpeditionRun.Get()
    return ExpeditionRun.Preview or ProfileController.Data.Expedition
end

-- In a co-op party every choice on the map is a vote; the server starts fights for everyone once one wins
function ExpeditionRun.IsParty()
    return ProfileController.Data ~= nil and ProfileController.Data.InParty == true and not ExpeditionRun.Preview
end

function ExpeditionRun.GetTheme(run)
    return ExpeditionArt.Themes[run.Regions[run.Act]]
end

return ExpeditionRun
