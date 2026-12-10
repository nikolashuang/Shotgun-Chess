local KeybindConfig = {
    ORDER = {"Move", "Fire", "Special", "Ultimate", "Summon", "Command", "Reload", "EndTurn", "Inventory", "Repair", "QuickSlot1", "QuickSlot2"},

    DisplayNames = {
        Move = "Move",
        Fire = "Fire Shotgun",
        Special = "Special",
        Ultimate = "Ultimate",
        Summon = "Summon",
        Command = "Command",
        Reload = "Reload",
        EndTurn = "End Turn",
        Inventory = "Inventory (Siege)",
        Repair = "Repair (Siege)",
        QuickSlot1 = "Quick Select 1 (Siege)",
        QuickSlot2 = "Quick Select 2 (Siege)",
    },

    -- Enum.KeyCode names
    Defaults = {
        Move = "W",
        Fire = "Q",
        Special = "E",
        Ultimate = "F",
        Summon = "S",
        Command = "A",
        Reload = "R",
        EndTurn = "Space",
        Inventory = "Tab",
        Repair = "V",
        QuickSlot1 = "Z",
        QuickSlot2 = "X",
    },

    -- Short badge labels for keys whose names are too long
    KeyLabels = {
        Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
        Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
        LeftShift = "LShift", RightShift = "RShift",
        LeftControl = "LCtrl", RightControl = "RCtrl",
        LeftAlt = "LAlt", RightAlt = "RAlt",
        Space = "Space", Tab = "Tab", Return = "Enter", Backspace = "Bksp",
        CapsLock = "Caps", Backquote = "`", Minus = "-", Equals = "=",
        LeftBracket = "[", RightBracket = "]", Semicolon = ";", Quote = "'",
        Comma = ",", Period = ".", Slash = "/", BackSlash = "\\",
        Up = "Up", Down = "Down", Left = "Left", Right = "Right",
    },

    -- Keys that can't be bound
    RESERVED = {"Escape", "Unknown"},
}

return KeybindConfig
