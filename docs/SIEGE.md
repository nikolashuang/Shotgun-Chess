# Shotgun Chess — Siege

Hold the base against waves of pieces. Spec: Nikolas's Siege Mode notes plus his answers (Dec 8–9 2026). Anything not listed here is undecided — ask, don't invent.

Code: `src/shared/Siege/SiegeConfig.luau`, `src/server/Siege/SiegeRules.luau`, `src/server/Siege/SiegeService.luau`, `src/client/Controllers/SiegeController.luau`, `SupplyRoomController.luau`. Solo Siege is on **Singleplayer → Siege**; the co-op card stays locked.

**Status:** a first solo build is in the game (Dec 8). Done since (Dec 9): the new layout, the door button, all 5 barriers (Spiked, Detonate and Ballista included) with their redrawn sprites and damage stages, repair materials with the plank pile, and the Siege HUD (`SiegeHudController.luau`: action grid, quick select, Inventory, bag count, Summon/Command locked). Also done: door attacks on the base, respawns (75%), boss order and health, Elite Queens, wave holds, region pieces after a boss, wave-11 scaling, the bag on top of the team's shells, Doctor Rook's stock per player, and a placeholder intermission (a Ready button; Minsky and Markel come in Phase 2). Still to build: supply drops and supply room walking.

---

## Board and layout (10x10 solo; rows count from the bottom)
- **Outer wall, row 5:** a straight row of Heavy Barriers across the board with a gap of Light Barriers in the middle: 2 wide solo (E5, F5), 3 wide in co-op. No side walls.
- **Inner L walls (the last line):**
  - Left L: C3, D3, C2, C1.
  - Right L: G3, H3, H2, H1.
  - All Heavy, with Light Barriers in the 2-wide gap at E3 and F3.
- **Supply room doors:** E1 and F1. D1 and G1 are normal tiles.
- **King starts** on E2.
- **Enemies spawn** on rows 7–10.
- **Base zone: rows 1–4** (everything past the outer wall). Any enemy move or attack that starts or ends in the zone reaches only 1 tile. Knights and other jumpers step 1 tile like a King in the zone. Outside the zone, Knights can jump barriers.

## Barriers
| Barrier | Health | Players | Enemies | Markel price | Rarity / per-visit team limit |
|---|---|---|---|---|---|
| Heavy | 25 | Shoot through, can't walk through | Blocked | 75 Silver | Common (always) / 5 |
| Light | 10 | Shoot through; the King passes over it (2 tiles in a line, landing behind it), and the Reaper's Assimilate moves slide or step through it | Blocked | 50 | Common (always) / 5 |
| Spiked | 15 | Shoot through, can't walk through | Blocked; an enemy takes 2 damage every time it attacks it | 150 | Rare (40%) / 3 |
| Detonate | 15 | Shoot through, can't walk through | Blocked; when an enemy destroys it, it explodes for 5 damage in a 3x3, hitting enemies only (not when players break it) | 150 | Rare (40%) / 3 |
| Ballista | 20 | Can't shoot or walk through | Blocked | 200 | Legendary (10%) / 1 |

- **Ballista:** a King standing next to it fires it straight forward (up the board), 6 tiles. The bolt deals 8 damage to every enemy in line, passing through the players' own barriers and summons. It's a separate action (not his Shoot) for 1 energy, then a 3-turn cooldown. It doesn't build ultimate charge.
- **Repair:**
  - **A Build Mode tool, only during the intermission** (Dec 14): Place, Move, Repair, Destroy. Clicking any damaged barrier on the board repairs it (the King doesn't have to stand next to it), and damaged barriers are outlined while the tool is picked. No energy and no once-per-turn limit, like the other Build Mode tools.
  - 1 repair material from the team's plank pile for +25% health. The tool's hint shows how many are left.
  - With the Hard Hat: +50% for 1 material (buffed Dec 14, was 2).
- **Rebuilding:** destroyed barriers stay gone. Bought barriers are placed from the Inventory on **any free tile on the players' half of the board** (rows 1–5 solo, the bottom half of co-op's bigger boards; moving one follows the same limit; Dec 14), **only while the board is clear** (between waves or during the intermission; Dec 11). Once placed, they stay.

## Repair materials
- A team pool that starts at **30**.
- Shared by the whole team: repairs take straight from the pile, and nobody carries any (Dec 14). Hovering the supply room's **plank pile** shows how many are left; clicking it does nothing.
- More come from Markel and from supply drops.

## The base
- **Base health 200**, which can never be repaired.
- Enemies attack the **door tiles (E1, F1)** like a chess piece. They lunge, deal their damage to the base, and go back to their tile.
- Enemies can never stand on a door tile.
- **The run ends** when the base reaches 0 or every King is out.
- Enemy Pawns that reach row 1 (D1, G1 or outside the walls) promote as normal.

## Kings
- **Solo respawns:** 3. The King comes back on E2 at **75%** health and takes his next turn as normal (Dec 21; it used to be skipped).
- **Co-op revive (Phase 3):**
  - A fallen King stays standing on his tile, see-through, with his gun dropped. He can't be hit, can't act, and enemies ignore him.
  - Hovering him shows **Revive** over his body during a wave, so players know he can be revived (Dec 11).
  - Another King next to him uses **Revive** for **1 energy** (was 6 until Dec 11; hovering him blinks the 1 on the energy bar), and he gets back up at **75%** health.
  - Co-op Kings get no free respawns.
- **Classes:** Kings keep their Armory class (passive, special, ultimate).
- **No summoning:** Summon and Command are **hidden** until the King owns Minsky's **Infantry Badge** (Pawns, Knights, Bishops) or **Royal Infantry Pendant** (Rooks, Queens). Standard summon costs apply. Summons' kills pay their King Silver.

## Turns and waves
- **Turns:** 30 seconds each, then the turn ends by itself (the supply room too).
- **Wave timer:** 60 seconds of **real time**, always running. Clearing the board early gives breathing room until the timer is up, or lets the players start the next wave early (below). When it hits zero the wave arrives straight away, even mid-turn; enemies that arrive during the player's turn act on the coming enemy turn, and the turn gets a fresh 30 seconds.
- **Early start (Dec 10):** with the board clear, a **Start Early** button brings the next wave in right away and pays every King still in the run.
  - **Bonus:** up to 100 Gold and 150 Silver each, shrinking evenly with the wave timer to nothing at 0:00 (set by Nikolas so players can snowball; `EARLY_BONUS`). Silver is paid at once; the Gold is added to the run's rewards.
  - **Co-op:** starts once more than half the Kings still in the run have pressed it, the same vote as the intermission's Ready. A new wave clears the votes.
  - Not offered while a boss or Elite wave is up, or during the intermission.
- **Board clear:** with no enemies left (the intermission included), only moving, reloading, repairing, Revive and the Inventory (items, placing barriers) work, also after clearing a wave early; Shoot, Special, Ultimate, Summon, Command and the Ballista are locked until the next wave. Downed co-op Kings must be revived by hand after an early clear, and get back up by themselves at 75% health when the intermission starts (Dec 11, `SiegeConfig.FREE_PLAY_ACTIONS`). What's allowed is free and can be used again (no once-per-turn), the turn timer stops, and each King's energy is frozen where it was (ending a turn gains nothing) until the next wave arrives. Materials, shells, items and the Ballista's cooldown still count.
- **Budget:** wave 1 has 5 points, and each wave adds 2.
- **Boss waves: 10, 30, 50…**
  - The first three follow Expedition's Acts, with either region's boss King:
    - Wave 10: Monarch (King's Throne) or Hunter (Thorned Forest).
    - Wave 30: Bandit (Cliffside) or Gunslinger (Outskirts).
    - Wave 50: Reaper (Gravehollow).
  - From wave 70 on, a random one of the 5. Nikolas will add custom bosses later.
  - **Since 0.10.0 (Dec 25 2026):** the Boss Events bosses, each with his own army on top of the wave's points (`SiegeBoss.luau`). The Hunter has no bushes. They go for Kings first; with none they can walk to, they break barriers and hit the doors for 5 (`BOSS_STRIKE`). Walls stop their leaps and teleports, and the base zone's 1-tile rule applies to them.
  - **Boss health:** every boss has 35 base health (Dec 28, was 50), +35 for every extra player, and scales with the waves like every other enemy: solo 35 on wave 10, 55 on wave 30, 84 on wave 50, 114 on wave 70.
- **From wave 100 (Nikolas, Dec 25 2026):** a boss comes every 10 waves (100, 110, 120…) with **3 Queens** on top of his army and the wave's points, the same in co-op. These replace the Elite waves (`LATE_BOSS_FROM`, `LATE_BOSS_QUEENS`).
- **Elite waves: 20, 40, 60, 80** add a Queen on top of the wave's points, and 2 Queens from wave 40.
- **No new waves while a boss or an Elite wave's Queens are alive.**
- **Opening intermission (Dec 14):** the run starts in an intermission with no enemies, so the Kings can set up; Ready brings wave 1. It has no wagon camp: Minsky and Markel don't show up and there's no restock (shells and bandages). Kings can still walk around freely. The HUD reads "Setting up" instead of a wave number, "Set up your defenses - press Ready to start wave 1" stays on the board until wave 1 comes, and the Ready button's outline pulses gold until pressed.
- **Intermission:** starts once every enemy is dead after a boss or Elite wave. No new waves come at all between the boss or Elite wave and the intermission.
- **New enemies:** beating a boss brings in **all of his region's pieces** for the rest of the run. Example: Monarch adds Regents and Guard Pawns. There's no fixed Regent/Necromancer order.
- **AI rating (Nikolas, Dec 25 2026):** the enemies' AI gets 500 better every 20 waves: 1000 on waves 1–19, 1500 on 20–39, 2000 on 40–59, 2500 on 60–79 and 3000 from 80 on, bosses included, solo and co-op. It changes as the wave arrives, for every enemy on the board (`SiegeConfig.GetAIRating`, set in `SiegeRules:SendWave`). The 2500 rating's limit of 2 mistakes counts from wave 60; 3000 never makes a mistake.
- **Scaling from wave 11:** every 10 waves (11, 21, 31…) enemies gain +25% health (each step adding at most +15) and +2 damage. Each step also makes every piece worth +1 point (waves 11–20: Pawn 2, Knight/Bishop 4, Rook 6, Queen 10), so the wave's budget buys fewer of them and the board doesn't overcrowd. Elite Queens are still added on top of the budget. Bosses get the health but not the damage (Dec 22).

## Shells
- The team pool starts at **200**. Each King also starts with a full bag of **20 extra on top**.
- The gun reloads from the bag. The **Ammo Cabinet** fills the bag to 20 in one click.

## Supply room
- The King stands on a door tile, then clicks the **door button over the door tiles** to go in. Going in is free.
- **Inside:**
  - The King walks around:
    - **PC:** right-click to walk, left-click to interact. Left-clicking something far away walks him over and uses it.
    - **Mobile:** tap the floor to walk; tapping an interactable walks over and uses it.
  - He uses **his board King sprite**, with his class outfit.
- **Interactables:**
  - **Ammo Cabinet:** fills the bag to 20.
  - **Doctor Rook:** hands out Bandages, Medical Kits, Vigor Potions and Stim Shots from his stock.
  - **Plank pile:** hover only, shows the team's materials left (Dec 14).
- **While inside:**
  - Turns keep going.
  - He **gains no energy** (economy rot, solo too).
  - He's **off the board and safe**.
- He comes out on the door he went in by.

## Items and inventory
- Each King carries his own items:
  - **Bandage:** heals 15%, never past 75% (Dec 14). Free to use. Carry up to 5.
  - **Medical Kit:** heals to full. 1 energy. Carry up to 2.
  - **Vigor Potion:** heals 12% at the start of each of his next 3 turns (36% total; since Dec 14 it can heal past 65%, up to full) and he takes 10% less damage for those turns. Free. Carry up to 2.
  - **Stim Shot:** +2 energy at the start of each of his next 4 turns, still capped at 8. Free. Carry up to 2.
- **Using items:** only on his own turn, as many as he has. Vigor Potions and Stim Shots **stack**.
- **Doctor Rook's stock** starts at **+5 Bandages and +1 Medical Kit per player**.
- **Inventory button:** shows everything a King carries (items, special slugs, bought barriers). Barriers are placed from it.
- **Quick select:** 2 slots on **Z and X**, rebindable in Settings → Keybinds. Items are dragged into the slots from the Inventory.
- **Siege HUD (Siege only; mockup approved Dec 9):**
  - **Left, Actions:** smaller buttons in a two-column grid: Move (W), Shoot (Q), Summon (S), Command (A), Reload (R), Inventory (Tab). Repair moved into Build Mode (Dec 14). Summon and Command are hidden until the King owns the Infantry Badge or Pendant, and the rest shift up to fill.
  - **Quick select:** a row of 2 slots (Z, X) under the grid.
  - **Shotgun area:** shows the bag count ("Bag 18/20"). Hovering the Ammo Cabinet shows how many team shells are left.
  - **Above the board:** Silver and respawns on the left, the wave and timers in the middle, and the Base health card on the right.
  - **Ballista:** clicked on the board while standing next to it. That shows its 6-tile line, and a second click fires.
  - **Door button:** sits over the door tiles on the board.
  - **Right panel:** below the Abilities. It shows the Inventory or the summon cards, depending on whether Inventory or Summon was picked.
  - **Inventory:** a grid of slots with counts. Placeholder tiles for now; Blender icons later. Clicking a slot selects it and shows its description with a Use button.
  - **Repair materials:** not in the Inventory (nobody carries them); the team's count shows on Build Mode's Repair hint and over the plank pile.
  - **Turn count and End Turn:** stay below the board.
  - **Mockup:** https://claude.ai/artifact/6th3HtnbJtbrGQFLLSCQFZ

## Silver and rewards
- **Silver:** each kill pays 3× the enemy's wave points (a Pawn pays 3; was 1× until Dec 10), and a boss pays 25. From wave 11, kills pay more along with the enemies' points (a Pawn pays 3, 6, 9, 12…). Bosses stay at 25. Summons' kills count for their King.
- **Rewards:** 20 Gold and 10 XP per wave held, plus the Gold from early starts, paid even when leaving mid-run.

## Supply drops
- **Chance:** 15% at each new wave.
- **Where:** a random tile on rows 6–10, dropping in as a **crate falling with a parachute**.
- **Lasts** 5 turns. It has 7 health. Enemies can break it but don't go out of their way to.
- **Opening:** free. A King stands next to it and clicks it.
- **Contents:** random, from one kind to all of these:
  - 2–5 repair materials.
  - 20–30 shells.
  - 5–10 Bandages.
  - 2–3 Medical Kits.
  - 30–50 Silver.
- **Where the loot goes:**
  - Shells, materials and medical items go to the team pools (shells and materials pools, Doctor Rook's stock).
  - Silver goes to the King who opened it.

## Intermission: Minsky & Markel (Phase 2)
- **When:** after every boss and every Elite wave, once every enemy is dead.
- **Setup:**
  - A **wagon tavern**, 3 wide and 2 tall, sits on **D8–F9**.
  - **Minsky** (an old Queen) stands on **D7** and **Markel** (an old King) on **F7**.
  - Both are drawn in Blender as classic old pieces with cracks showing their age.
- **Moving:** Kings move freely, with no turns or energy. Clicking a tile walks there, and clicking Minsky or Markel walks over and opens their shop.
- **During the break:** Kings can use the supply room and place bought barriers.
- **Ending it:** it lasts until everyone clicks **Ready**. Then every King is teleported back to his starting tile and the next wave starts.
- **Markel's free restock:**
  - 75 shells, +50 per extra player.
  - +1 Bandage per player, into Doctor Rook's stock.
- **Markel's shop:**
  - **Barriers:** see the table above.
  - **Bandages and Medical Kits** are always stocked. **Vigor Potions and Stim Shots** each have a 40% chance. Each stocked item has a random 2–5 for the whole team per visit.
  - Prices: Bandage 5, Vigor Potion 15, Medical Kit 20, Stim Shot 25 (set by Claude; tune).
  - Bought medical items go to Doctor Rook's stock.
  - **Royal Blood Vial:** 50% chance per visit, one per player. +3 max health and heals 3 when bought. 75 Silver (set by Claude).
  - **Special slugs:** 10% chance per visit that one random type is stocked. A bundle is 20 shells for 40 Silver. Slugs are carried in the Inventory, separate from the bag. The King picks which ammo type Reload loads.
    - **Venomous:** poisons for 3 turns. Each turn it deals its turns left as damage, then loses one: 3, 2, 1. Every hit adds 3 more turns, and so more damage (Nikolas, Dec 28 2026; was 20% of max health a turn, restarted by a new hit). Bosses take 70% less, at least 1.
    - **Explosive:** every piece hit sets off a 2-damage 3x3 blast, enemies only. It's extra on top of the shot and hits the center piece too.
    - **Heavy:** +2 shotgun damage.
    - **Bouncing:** removed for now.
- **Minsky:**
  - Each player has their own stock: 3 random artifacts.
  - **Rarities (Dec 25), by price:** Common under 150 (50%), Rare 150-199 (30%), Epic 200-249 (12%), Legendary 250+ (8%). Each slot rolls a rarity, then a random artifact in it; a rarity with nothing left is skipped.
  - Owned artifacts and dolls are out of the roll until sold (or, for a Guardian Totem, shattered). Dolls have no rarity.
  - Max 5 artifacts, and dolls take a slot.
  - 25% chance of one doll per visit, from the 4 below (the Repair Doll was removed Dec 14). A King can own any number of dolls.
  - Prices are about 1.5× Expedition's (set by Claude; tune):

    | Artifact / doll | Silver |
    |---|---|
    | Stealth Cloth | 90 |
    | Winged Boots | 105 |
    | Guardian Totem | 120 |
    | Guardian Token | 120 |
    | Handcrafted Scope | 90 |
    | Silver Horseshoe | 75 |
    | Pristine Pocket Watch | 90 |
    | Infantry Badge | 100 |
    | Royal Infantry Pendant | 150 |
    | Hard Hat | 90 |
    | Double Edged Doll | 75 |
    | Sluggish Doll | 75 |
    | Resource Doll | 75 |
    | Liege Doll | 90 |

  - **Guardian Token** recharges after every intermission.
  - **Resource Doll:** with an empty bag, Reload costs 1 health per shell, and stops at 1 health.
  - **Sluggish Doll:** +2 shotgun range, and moving costs 2 energy.
  - **Liege Doll:** summoning costs 50% less (rounded up), and shotguns deal −2 damage.
  - **Double Edged Doll:** +1 damage dealt and taken from every source.

## Co-op (Phase 3)
- **Board:** square like Expedition: 12x12 for 2 players, 14x14 for 3, 16x16 for 4.
- **View:** the whole board is always on screen. No minimap or follow camera (removed Dec 9).
- **Layout:** the walls stay centered and stretch to the edges. The outer wall keeps a 3-wide middle gap, and the L walls and doors stay in the middle.
- **Revives:** see Kings.

## Shops and Gunsmith (built Dec 9)
Numbers follow the Google design doc where it differs from this one (Royal Blood Vial 15%, Guardian Token +10 shield).
- **Code:** `SiegeShop.luau` (stock, buying, artifacts), `SiegeWalk.luau` (walking through the camp), `SiegeShopController.luau` (shop screens), `SupplyPanelController.luau` (Doctor Rook, Gunsmith), `SiegeUI.luau` (shared panels). Tuning is in `SiegeConfig` (`Markel`, `Minsky`, `Slugs`, `Items`, `Gunsmith`); Siege-only artifacts are in `ExpeditionConfig.Artifacts.Pool` with `SiegeOnly = true`.
- **Walking:** during the intermission, clicking a tile with no action picked walks there; clicking a merchant walks over and opens his shop. Buying needs the King next to the merchant.
- **Gunsmith:** +1 damage or +1 ammo capacity (+2 with the Double Barrel), then a Yes/No prompt below. Each has its own price: 50, doubling every time that one is bought (separate since Dec 10).
- **Slugs:** picked in the Inventory, then Reload loads them; the last shell in fires first. One bundle of 20 per player per visit.
- **Vigor Potions and Stim Shots** don't tick while the board is clear.
- **Not done:** Markel selling repair materials (no price decided), icons for the 6 Siege-only artifacts, the medical items and the slugs.

## Art
- **Supply room:** `art/siege/SupplyRoom.blend` and `build_supply_room.py` / `build_supply_room_art.py`. The plank pile is its own interactable layer.
- **Barrier sprites:** `build_siege_sprites.py` (Blender, renders into `art/frames/Siege_*`) and `build_siege_atlas.py` (packs `art/siege/SiegeAtlas.png`, writes `SiegeSpriteConfig.luau`; pass the uploaded asset id). Redrawn Dec 9:
  - **Heavy Barrier:** a block of plain stone.
  - **Light Barrier:** swing gates. They swing open when a King walks through and shut behind him.
  - **Spiked Barrier:** the stone block with iron spikes sticking out.
  - **Detonate Barrier:** the stone block packed with dynamite.
  - **Ballista:** a ballista mounted on a stone base, aimed up the board. Firing shows a bolt sprite flying up the 6 tiles (no tile flash).
  - **Damage stages:** 3 looks by health: intact above 66%, cracked from 33% to 66%, crumbling below 33%. Repairs move them back up.
- **Minsky and Markel:** drawn and in the intermission since Dec 9 (`SiegeArt.MERCHANT_SHEET`). Classic Queen and King in yellowed ivory with cracks; her coronet is missing a point and his cross an arm. `build_merchants.py` (Blender, saves `art/siege/Merchants.blend`) and `build_merchant_atlas.py` (packs `art/siege/MerchantAtlas.png`, 4 idle frames each).
- **Wagon tavern:** drawn and in the intermission since Dec 9 (`SiegeArt.TAVERN_SHEET`, shown by `SiegeCampController.luau`). Its tiles and the merchants' are solid while it is up, and anyone standing there is moved aside (`SiegeRules:PlaceCamp`). 3 tiles wide and 2 tall (the chimney sticks up into row 10): wooden wagon with a shingle roof, striped awning, flickering lanterns and chimney smoke. `build_tavern.py` (Blender, saves `art/siege/Tavern.blend`) and `build_tavern_atlas.py` (packs `art/siege/TavernAtlas.png`, 4 idle frames of 80x64).
- **Still to draw:** the parachute crate.
