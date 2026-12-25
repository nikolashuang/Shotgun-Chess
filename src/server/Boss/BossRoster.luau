-- Each boss's board rules, by name; Boss Events, Expedition and Siege all fight the same ones
local BossRoster = {
    Monarch = require(script.Parent.MonarchBoss),
    Reaper = require(script.Parent.ReaperBoss),
    Bandit = require(script.Parent.BanditBoss),
    Hunter = require(script.Parent.HunterBoss),
    Gunslinger = require(script.Parent.GunslingerBoss),
}

return BossRoster
