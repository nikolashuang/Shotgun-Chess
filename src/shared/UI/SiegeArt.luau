-- Asset ids for art/tools/build_supply_room_art.py outputs in art/siege
local SiegeArt = {
    -- The supply room players retreat into from the Siege battlefield; the interactables are full-canvas layers over it
    SUPPLY_ROOM = "rbxassetid://81069993576297",
    AMMO_CABINET = "rbxassetid://100013769507932",
    AMMO_CABINET_HOVER = "rbxassetid://82744322021880",
    DOCTOR_ROOK = "rbxassetid://87940131145409",
    DOCTOR_ROOK_HOVER = "rbxassetid://112463264383136",

    -- The art is this many cells; the boxes below are in cells (left, top, width, height)
    SUPPLY_ROOM_CELLS = Vector2.new(400, 225),
    AMMO_CABINET_BOX = {32, 25, 95, 93},
    DOCTOR_ROOK_BOX = {297, 63, 56, 51},
    -- The open door in the back wall leads back up to the battlefield
    EXIT_DOOR_BOX = {182, 38, 36, 60},
}

return SiegeArt
