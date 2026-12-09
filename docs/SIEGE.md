# Shotgun Chess — Siege

Hold the base against waves of pieces. Built from Nikolas's Siege Mode notes (Dec 8 2026). Solo Siege is playable from **Singleplayer → Siege**. The co-op Siege card on the Multiplayer screen stays locked.

Code: `src/shared/Siege/SiegeConfig.luau` (every number below), `src/server/Siege/SiegeRules.luau` (the match rules), `src/server/Siege/SiegeService.luau` (starting runs and rewards), `src/client/Controllers/SiegeController.luau` (HUD) and `SupplyRoomController.luau` (supply room).

---

## Phase 1 — Solo (done)

### Run
- **Ends** when the **base** (200 health) falls, or the King dies with no respawns left.
- **Solo respawns:** 3 free respawns. The King gets back up at full health on his start tile.
- **Turns:** 30 seconds each, then the turn ends by itself. This applies in the supply room too.
- **Waves:** a new wave arrives 60 seconds after the last one, or straight away once the board is clear. It's checked at the start of each enemy turn.

### Board (10x10)
- **Row 1 is the base.** Its two middle tiles (E1, F1) are the doors to the supply room. The King starts on E2.
- **Two barrier layers, 12 Heavy and only 4 Light:**
  - Row 4 has Heavy Barriers in columns A, B, D, G, I and J, with gaps at C, E, F and H.
  - Row 3 has Heavy Barriers in the same columns, and Light Barriers in C, E, F and H, right behind the gaps. That lets the King walk out through a gap.
- **Base zone (rows 1–3, past the outer barrier row):** an enemy move or attack that starts or ends in the zone reaches only 1 tile. This stops Rooks, Bishops and Queens from sniping the base or the King from across the board. Knights and other jumpers step like a King there, since they can't jump 1 tile.
- Enemies spawn on rows 7–10.

### Barriers
| Barrier | Health | Players | Enemies |
|---|---|---|---|
| Heavy | 25 | Shoot through, can't walk through | Blocked |
| Light | 10 | Shoot and walk through (the King steps 2 tiles through it in a line) | Blocked |

- **Repair** (button below the board): 1 energy, once a turn, a barrier next to the King, +25% of its health.
- Barriers can't be commanded and don't leave Reaper souls.
- Sprites live in `art/SpriteAtlasSiege.png` (`build_siege_sprites.py` in Blender, then `build_siege_atlas.py`).

### Waves
- **Budget:** wave 1 has 5 points, and every wave after adds 2.
- **Every 10th wave is big:**
  - **Boss waves** come on wave 10, then every 20 waves (30, 50…). The boss is a classed boss King with Expedition boss abilities.
  - **Elite waves** add a Queen on the 10ths in between (20, 40…). From wave 40 on, they add 2 Queens.
- **New enemies:** Regents from wave 11, Necromancers from wave 21.
- The whole army marches on the base row (Siege AI weights Advance ×4).

### Shells and the supply room
- **Shells:**
  - The team shares 200 shells.
  - Each King carries a bag of up to 20, and his gun reloads from the bag.
  - Kings start with a full bag, taken from the team's 200.
- **Supply room:** stepping onto a door tile slides the board up and the room in. The exit door slides it back.
  - **Ammo Cabinet:** fills the bag to 20 from the team's shells.
  - **Doctor Rook:** hands out healing items from the team's stock, one per click, into the King's own inventory. Clicking him opens his panel.
- **Inventory:** every King carries his own items and uses them from the buttons below the board, on the battlefield or in the supply room.
  - **Bandage:** heals 15% of max health, never past 65%. Free. A King carries up to 5.
  - **Medical Kit:** heals to full and costs 1 energy. A King carries up to 2.
  - The team's stock starts at 3 Bandages and 1 Medical Kit (assumed). Markel restocks it in Phase 2.

### Silver and rewards
- **Silver:** each kill pays its wave points in Silver (a Pawn pays 1). A boss King pays 25. Silver is spent at Minsky and Markel in Phase 2.
- **Rewards:** 20 Gold and 10 XP for every wave the base held. These pay out when the run ends or the player leaves.

---

## Assumptions to confirm (not in the notes)
- An enemy reaching the base crashes into it for its **remaining health**, and is removed (no Silver).
- Doctor Rook starts with **3 Bandages and 1 Medical Kit** before Markel's first restock.
- A King carries at most **5 Bandages and 2 Medical Kits**.
- In the base zone, **attacks** are limited to 1 tile as well as moves, so a King standing in the zone is safe from enemies outside it.
- Kings start with a **full bag**.
- Boss Kings have **30 health**, +15 for each boss after.
- Repair only reaches barriers **next to the King**.
- Rewards are **20 Gold / 10 XP per wave held**.
- Waves run on **real time**, so a fast player gets more turns per wave than a slow one.
- Knights can jump barriers, like they jump pieces.

## Phase 2 — Minsky and Markel (next)
- Both show up in the intermission after a beaten wave-10 boss.
- **Markel:**
  - Restocks at least 75 shells (or +50 per player) and some bandages.
  - Sells slugs: Venomous, Explosive, Heavy and Bouncing (10% chance each).
  - Sells Bandages, Vigor Potions, Medical Kits, Stim Shots and Royal Blood Vials (50%).
  - Sells barriers, including Spiked, Detonate and Ballista. The Ballista is a player-fired 6-tile, 8-damage shot on a 3-turn cooldown, for 1 energy.
- **Minsky:**
  - Sells 3 artifacts: Stealth Cloth, Winged Boots, Guardian Totem, Guardian Token, Handcrafted Scope, Silver Horseshoe, Pristine Pocket Watch, Infantry Badge, Royal Infantry Pendant and Hard Hat.
  - 25% of the time she also offers one hand-sewn doll: Double Edged, Sluggish, Resource, Liege or Repair.
- **Open questions:** how barriers are placed after buying, what slugs cost and how they're loaded, and Medical Kit/Vigor timing in turns.

## Phase 3 — Co-op Siege
- In multiplayer, a fallen King has to be **revived by the other Kings** (no free respawns).
- The co-op board grows by 4 per extra player (16x16, 20x20, 24x24; see GAME_DESIGN.md).
- **Economy rot:** a King sitting in the supply room misses the energy from turns his teammates play on the battlefield.
