local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpeditionConfig = require(ReplicatedStorage.Shared.Expedition.ExpeditionConfig)

local MysteryConfig = ExpeditionConfig.Mystery

-- What each Mystery's panel says, and what a choice did once it's made
local EncounterText = {}

-- Encounter panels: title, body, and choices left to right as {Choice, Label, Note, Extra}
EncounterText.Panels = {
    Gunsmith = {
        Title = "Wandering Gunsmith",
        Body = "A mysterious gunsmith offers to upgrade your weapon.",
        Choices = {
            {"Upgrade", string.format("Upgrade (%d Silver)", MysteryConfig.Gunsmith.COST), string.format("+%d damage to your King's shots and abilities", MysteryConfig.Gunsmith.DAMAGE)},
            {"Leave", "Leave", ""},
        },
    },
    Ambush = {
        Title = "Ambush!",
        Body = "Enemy pieces burst out of hiding and surround you.",
        Choices = {
            {"Challenge", "Fight", "Start surrounded in the middle of the board"},
            {"Endure", "Break Through", string.format("Take %d damage and keep walking", MysteryConfig.Ambush.DAMAGE)},
        },
    },
    Altar = {
        Title = "Queen's Altar",
        Body = "An altar to a fallen Queen asks for an offering.",
        Choices = {
            {"Blood", "Blood Offering", string.format("-%d health, +%d max health", MysteryConfig.Altar.BLOOD_COST, MysteryConfig.Altar.BLOOD_HEALTH)},
            {"Royal", "Royal Sacrifice", string.format("-%d health, +%d damage to your King's shots and abilities", MysteryConfig.Altar.ROYAL_COST, MysteryConfig.Altar.ROYAL_DAMAGE)},
            {"Leave", "Leave", ""},
        },
    },
    Barracks = {
        Title = "Abandoned Barracks",
        Body = "The King finds an abandoned barracks still stocked with weapons and armor.",
        Choices = {
            {"Armor", "Reinforced Armor", string.format("+%d max health for every summoned piece", MysteryConfig.Barracks.HEALTH)},
            {"Weapons", "Weapons Training", string.format("+%d damage for every summoned piece", MysteryConfig.Barracks.DAMAGE)},
        },
    },
    Doctor = {
        Title = "Wandering Doctor",
        Body = "A wandering doctor offers the King treatment.",
        Choices = {
            {"Treatment", "Treatment", "Restore health to full"},
            {"Vitality", "Vitality", string.format("+%d max health and +%d health", MysteryConfig.Doctor.VITALITY, MysteryConfig.Doctor.VITALITY)},
        },
    },
    HolyRook = {
        Title = "Statue of a Holy Rook",
        Body = "A weathered statue offers one of two blessings.",
        Choices = {
            {"Power", "Blessing of Power", string.format("Start battles with %d Ultimate charge, -%d max health", MysteryConfig.HolyRook.POWER_CHARGE, MysteryConfig.HolyRook.POWER_HEALTH)},
            {"Vitality", "Blessing of Vitality", string.format("Heal %d after every battle, -%d max energy", MysteryConfig.HolyRook.VITALITY_HEAL, MysteryConfig.HolyRook.VITALITY_ENERGY)},
            {"Leave", "Leave", ""},
        },
    },
    Gambler = {
        Title = "Gambler",
        Body = "A suspicious stranger offers to double your coin. Or take it.",
        Choices = {
            {"Wager", string.format("Wager %d Gold", MysteryConfig.Gambler.WAGER), "From your pouch. 50% double, 50% lose", "Gold"},
            {"Wager", string.format("Wager %d Silver", MysteryConfig.Gambler.WAGER), "50% double, 50% lose", "Silver"},
            {"Leave", "Walk Away", ""},
        },
    },
    DeadmanWalking = {
        Title = "Deadman Walking",
        Body = "Two Sniper Bishops watch the cliff path. Reach the far end, and stay off the red tiles: they're shot next turn. When they pin you down, step back or stun a sniper.",
        Choices = {
            {"Fight", "Cross the Cliff", "Summoned Rooks and Queens can stun a sniper"},
        },
    },
    DangerousPayload = {
        Title = "Dangerous Payload",
        Body = "Escort the payload up the board. It rolls one row every 2 turns while Rooks and Bishops hunt it.",
        Choices = {
            {"Challenge", "Escort the Payload", "Lose the payload and the reward is lost"},
            {"Leave", "Abandon it", string.format("Lose %d pouch Gold", ExpeditionConfig.Exclusives.DangerousPayload.LEAVE_GOLD)},
        },
    },
    HauntedMansion = {
        Title = "Haunted Mansion",
        Body = "A dark mansion haunted by Ghosts and Zombies. Treasure waits in its halls for anyone who reaches the far door.",
        Choices = {
            {"Challenge", "Enter the Mansion", "Ghosts drift through walls, Zombies are slow"},
            {"Leave", "Continue walking", ""},
        },
    },
    FallenKnight = {
        Title = "Fallen Knight",
        Body = "Loyalty keeps him on his dead King's throne, but that could change...",
        Choices = {
            {"Challenge", "Challenge the Knight", "He and his army fight to the end"},
            {"Leave", "Continue walking", ""},
        },
    },
}

-- What an encounter choice did, shown in its panel before it closes
function EncounterText.Describe(summary)
    local name = summary.Encounter
    local choice = summary.Choice

    if name == "Gunsmith" then
        return choice == "Upgrade" and "Your King hits harder. +1 damage to his shots and abilities." or "You leave the gunsmith behind."
    elseif name == "Altar" then
        if choice == "Blood" then return "The altar drinks your blood. +2 max health." end
        if choice == "Royal" then return "The altar accepts your sacrifice. +2 damage to your King's shots and abilities." end
        return "You walk away from the altar."
    elseif name == "Barracks" then
        return choice == "Armor" and "Your pieces will march in reinforced armor." or "Your pieces will strike harder."
    elseif name == "Doctor" then
        return choice == "Treatment" and "The doctor patches you up. Health restored." or "The doctor's tonic leaves you stronger."
    elseif name == "HolyRook" then
        if choice == "Leave" then return "You leave the statue untouched." end
        return choice == "Power" and "Power surges through you, at a cost." or "A calm settles over you, at a cost."
    elseif name == "Gambler" then
        if choice == "Wager" then
            return summary.Won and string.format("You win! +%d %s.", summary.Wager, summary.Currency) or string.format("You lose %d %s.", summary.Wager, summary.Currency)
        end
        return "You walk away with your coin."
    elseif name == "FallenKnight" then
        return "You walk on, leaving the Knight to his throne."
    elseif name == "HauntedMansion" then
        return "You leave the mansion to its ghosts."
    elseif name == "DangerousPayload" then
        return string.format("You leave the payload to the hunters. -%d Gold.", summary.LostGold or 0)
    elseif name == "Ambush" then
        return string.format("You break through the ambush. -%d health.", MysteryConfig.Ambush.DAMAGE)
    end

    return ""
end

return EncounterText
