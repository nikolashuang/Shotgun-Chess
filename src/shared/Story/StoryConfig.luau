-- Story Mode chapters: each line is narrated over its scene's painting, and a new scene crossfades in
local StoryConfig = {}

-- Pixelated to the Mystery art spec by art/tools/build_story_art.py
StoryConfig.IMAGES = {
    TwoKings = "rbxassetid://106181783739076",
    Throne = "rbxassetid://121672608435959",
    Clash = "rbxassetid://72123277287652",
    Spared = "rbxassetid://74290888623281",
    Peace = "rbxassetid://140193989578962",
}

-- Pan is the way the painting drifts while it's on screen
StoryConfig.CHAPTERS = {
    Prologue = {
        Title = "Prologue",
        Scenes = {
            {
                Image = "TwoKings",
                Pan = Vector2.new(1, 0),
                Lines = {
                    "Long ago, there stood two Great Kings.",
                    "Celestial, the guardian of life, capable of generating immense power and shielding those beneath his reign.",
                    "Accursed, the master of death, capable of consuming life and reanimating those who had fallen.",
                    "Despite their opposing natures, the two were inseparable. Friends, rivals, and equals, they sought to reach the pinnacle of power together.",
                    "Or so Celestial believed.",
                },
            },
            {
                Image = "Throne",
                Pan = Vector2.new(-1, 0),
                Lines = {
                    "Behind Accursed's ambition lay an insatiable hunger. Dominion over life and death was no longer enough.",
                    "He desired control over nature itself, over the minds of every piece, and ultimately, over Celestial himself.",
                    "He no longer wished to stand at the pinnacle alongside his friend.",
                    "He wished to stand there alone.",
                },
            },
            {
                Image = "Clash",
                Pan = Vector2.new(0, -1),
                Lines = {
                    "Their ambitions eventually collided, and the two Great Kings fought.",
                },
            },
            {
                Image = "Spared",
                Pan = Vector2.new(1, 0),
                Lines = {
                    "Celestial emerged victorious.",
                    "Yet, as he stood before his defeated rival, he could not bring himself to deliver the final blow. Beneath all that hatred and greed, he still saw the friend with whom he had once shared a dream.",
                    "And so, he spared him.",
                },
            },
            {
                Image = "Peace",
                Pan = Vector2.new(0, 1),
                Lines = {
                    "Years passed. Kingdoms prospered, generations flourished, and peace returned to the lands.",
                    "Everything seemed perfect.",
                    -- The painting darkens to blood red under this one
                    {Text = "...Or was it?", Ominous = true},
                },
            },
        },
    },
}

return StoryConfig
