-- The Early Access gamepass: owners play new classes and modes first. Everyone who played before it existed is a tester
-- and has it for free. Take a name out of a list to open it to everyone
local EarlyAccessConfig = {
    -- Early Access classes' names, wherever a class is picked
    NAME_COLOR = Color3.fromHex("FFC83D"),

    -- 0 means the pass hasn't been created yet
    PASS_ID = 2134434412,
    ROBUX = 399,

    -- ClassConfig names
    CLASSES = {"Ronin"},
    -- Mode names, checked with CanPlayMode where the server starts the mode. Boss Events are wired already, by boss name
    -- or "BossRush". In co-op only the host needs access
    MODES = {},
}

-- The server sets the attribute (pass owners, testers and developers), so clients can't give it to themselves
function EarlyAccessConfig.HasAccess(player)
    return player:GetAttribute("EarlyAccess") == true
end

function EarlyAccessConfig.IsEarlyClass(className)
    return table.find(EarlyAccessConfig.CLASSES, className) ~= nil
end

function EarlyAccessConfig.CanUseClass(player, className)
    return not EarlyAccessConfig.IsEarlyClass(className) or EarlyAccessConfig.HasAccess(player)
end

function EarlyAccessConfig.CanPlayMode(player, modeName)
    return not table.find(EarlyAccessConfig.MODES, modeName) or EarlyAccessConfig.HasAccess(player)
end

return EarlyAccessConfig
