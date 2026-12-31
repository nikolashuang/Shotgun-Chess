# Shotgun Chess: Siege

> Copy of the **Siege** tab of the Google Doc "Shotgun Chess Game Notes", corrected to match the game (v0.9.8 plus the Dec 22 2026 code changes).
> Anything marked **(not in the game yet)** is an idea from the doc that the code doesn't have.

## Overview
Players are in a wave AND turn based system. They must defend their base from a march of enemy pieces trying to break through its doors. Resources are limited, and destroyed barriers stay gone unless replaced. After every boss wave and every Elite wave, Minsky and Markel come by to help restock: Markel hands out free shells and bandages and sells the rest for Silver, and Minsky sells artifacts and hand sewn dolls that give big buffs with a downside.
- PC only for now
- The team starts with 200 shells
  - Each King also starts with a full bag of 20 on top
- Players go into the supply room to refill their bag and pick up healing supplies
- The run opens in a setup intermission: pick a layout, place barriers, then press Ready for wave 1
- Time between waves (real time): 60 seconds, dropping by 10 every 20 waves down to 30
  - Clearing the board gives breathing room, or players can **Start Early** for up to 100 Gold and 150 Silver each. The bonus shrinks as the timer runs down
- Players get 30 seconds per turn, the supply room included. The turn timer stops while the board is clear
- On a clear board only moving, reloading, reviving and items work. They cost nothing, and energy is frozen
- Kills earn 3 Silver per wave point (a Pawn is 3); a boss is worth 25
  - Kills by Spiked and Detonate barriers give no Silver
  - Summoned pieces' kills count for their King
- Every wave held earns 20 Gold and 10 XP, even when leaving mid-run

## The Map
A 10x10 board in solo. This is the Classic layout:
- Outer wall on row 5: Heavy Barriers across, Light Barriers in the gap at E5 and F5 (3 wide in co-op)
- Inner L walls: C3, D3, C2, C1 and G3, H3, H2, H1, all Heavy, with Light Barriers at E3 and F3
- Supply room doors on E1 and F1; the King starts on E2
- Enemies spawn on rows 7 to 10
- The base zone is rows 1 to 4: enemy moves and attacks there only reach 1 tile
  - Stops Rooks, Bishops and Queens from sniping the base
  - Knights and other jumpers step like a King in the zone; outside it they can still jump barriers

Other layouts to pick from: Stronghold, Twin Gates and Custom (empty). Every run has 16 Heavy and 4 Light Barriers to build with. In co-op the layout is voted on.

## Waves
- Built with the point system, like Expedition
  - The first wave has 5 points
  - Every new wave adds 2
- Something BIG every 10 waves
  - Boss waves: 10, 30, 50, then every 20 waves
    - Wave 10: Monarch or Hunter
    - Wave 30: Bandit or Gunslinger
    - Wave 50: Reaper
    - After that, a random one of the 5 (custom bosses later)
    - Boss health starts from 50 and grows with the waves like everyone else's: 50, 78, 108, 138...
  - Elite waves: 20, 40, 60... add a Queen on top of the wave's points
    - From wave 40, they add 2 Queens
- No new waves come during a boss or Elite wave; the intermission starts once every enemy is dead
- Beating a boss brings all of his region's pieces into the waves for the rest of the run
  - e.g. beating the Monarch adds Regents and Guard Pawns
- From wave 11, every 10 waves (11, 21, 31...) enemies gain +25% health (max +15 per step) and +2 damage
  - Each step also makes every piece worth 1 more point, so fewer come and each kill pays 3 more Silver
  - The players' summons gain the same health and damage
  - Bosses gain the health only, not the damage or points
- Enemy AI rating: 1000

## The Base and Kings
The base has 200 health and can never be repaired; the run ends when it reaches 0 or every King is out.
- Enemies attack the doors (E1, F1) like a chess piece: they lunge, deal their damage to the base, and stay on their tile
  - Enemies can never stand on a door
  - Enemy Pawns that reach row 1 promote as normal
- Solo: 3 free respawns
  - The King comes back on E2 at 75% health and takes his next turn as normal
- Co-op: no free respawns, Kings revive each other
  - A fallen King stays standing on his tile, see-through; he can't be hit or act, and enemies ignore him
  - A King next to him uses Revive for 1 energy and he gets back up at 75% health
  - Everyone gets back up when an intermission starts
- Kings keep their Armory class (passive, special, ultimate)
- No summoning at the start: Summon and Command stay hidden until the King owns Minsky's Infantry Badge or Royal Infantry Pendant
  - Standard summon costs apply
  - Summons walk through Light Barriers like the King, and can't be placed on the doors

## Barricades
Every barrier blocks enemies and keeps its own health. Prices are Markel's, in Silver, and the limits are for the whole team per visit.

| Barrier | Health | Price | Chance | Limit |
|---|---|---|---|---|
| Heavy | 25 | 75 | Always | 5 |
| Light | 10 | 50 | Always | 5 |
| Spiked | 15 | 150 | Rare (40%) | 3 |
| Detonate | 15 | 150 | Rare (40%) | 3 |
| Ballista | 20 | 200 | Legendary (10%) | 1 |

- **Heavy:** players can shoot through it but can't move through it
- **Light:** players can shoot and move through it. A King passes up to 2 in a line and lands right behind them; nothing can stop on one
- **Spiked:** shoot through, can't move through; enemies take 15% of their max health every time they hit it
- **Detonate:** shoot through, can't move through
  - When an enemy destroys it, it explodes in a 3x3 for 5 damage + 85% of each enemy's max health (not when players break it)
- **Ballista:** players can't shoot or move through it
  - A King standing next to it fires it straight up the board, 6 tiles, for 10 damage + 75% of max health to every enemy in line
  - Passes through the players' own barriers and summons
  - Its own action, costs 1 energy, then 3 turns of cooldown, gives no ultimate charge

Percentage damage is rounded up.

**Build Mode** (opened from the Inventory, only during an intermission)
- Place and Move work on the players' half of the board
- Destroy takes a barrier down into the team's shared stock. It keeps its damage
- Barriers can be placed by dragging, and drop in with an animation
- Repair costs 1 repair material for +25% health, on any barrier, with no energy
  - With the Hard Hat: +50% for 1 material
- Bought barriers go into the same stock
- Destroyed barriers stay gone

**Repair materials:** one team pool (the plank pile), starting at 30
- Repairs take straight from it; nobody carries any
- +10 every 10th wave, and Markel sells more

## Minsky and Markel
They show up for the intermission after every boss and every Elite wave, once every enemy is dead. (Not in the opening setup.)
- A wagon tavern (3 wide, 2 tall) sits on D8 to F9, Minsky (an old Queen) on D7 and Markel (an old King) on F7
- Kings move freely with no turns or energy, can use the supply room, and can build and repair
- It ends once more than half the Kings click Ready. Then every King goes back to his starting tile and the next wave starts
- **Markel's free restock:** 75 shells (+50 per extra player) and +1 Bandage per player

**Markel sells hardware supplies**
- All types of barricades (see above)
- Medical items: Bandages and Medical Kits always, Vigor Potions and Stim Shots 40% each, 2 to 5 of each per visit for the team
  - Bandage 5, Vigor Potion 15, Medical Kit 20, Stim Shot 25 Silver. They go to Doctor Rook's stock
- Shells: 20 for the team for 30 Silver, no limit
- Repair Materials: 5 for the team for 30 Silver, no limit
- Royal Blood Vial: every visit, one per player, 75 Silver, +3 max health and heals 3
- 10% chance of selling a type of ammo slug: 20 for 40 Silver, one bundle per player, kept in the Inventory and picked when reloading
  - Venomous Slugs: poison for 20% of max health a turn for 3 turns; a new hit restarts it
  - Explosive Slugs: every piece hit takes 10 + 75% of its max health on top of the shot. Enemies around it (3x3) take 5 + 50% of theirs + the shot's damage
  - Heavy Slugs: +50% shotgun damage
  - Bouncing Slugs: removed for now

**Minsky sells artifacts and dolls**
- 3 artifacts per visit, own stock per player, no duplicates
- Each King holds 5; dolls take a slot. Minsky sells more slots, up to 10, starting at 150 Silver and doubling up to 2000
- He buys artifacts and dolls back for half price

| Artifact | Silver | Effect |
|---|---|---|
| Stealth Cloth | 200 | Every kill turns you invisible for one turn |
| Winged Boots | 180 | Move twice per turn |
| Guardian Totem | 250 | Survive a killing blow at 50% health, then it shatters |
| Guardian Token | 120 | A 10 health shield on a killing blow, recharges every intermission |
| Handcrafted Scope | 150 | +1 shotgun range, tighter spread |
| Silver Horseshoe | 75 | +25% Silver |
| Pristine Pocket Watch | 100 | +1 energy every 3 turns |
| Infantry Badge | 100 | Summon Pawns, Knights and Bishops |
| Royal Infantry Pendant | 150 | Summon Rooks and Queens |
| Hard Hat | 90 | Repairs restore 50% |
| Silver Stock | 90 | Your first shot each turn is free |
| Golden Stock | 250 | Shoot twice per turn |
| Worn Cleats | 120 | Your first move each turn is free |
| Power Clasps | 400 | Gain 3 energy per turn instead of 2 |
| Cavalry Drape | 500 | Summon more than once per turn |
| Horn Flute | 500 | Command more than once per turn |
| Hunter's Souvenir | 300 | Summons' kills give back 1 energy |

**Minsky's Hand Sewn Dolls** (25% chance, only 1 shows up)

| Doll | Silver | Effect |
|---|---|---|
| Double Edged Doll | 150 | +10% damage dealt and taken, from every source |
| Sluggish Doll | 120 | Moving costs 2 energy, +2 shotgun range |
| Resource Doll | 120 | With an empty bag, reload with your health (1 per shell, stops at 1) |
| Liege Doll | 90 | Summoning costs 50% less (rounded up), -5% shotgun damage |
| Puppeteer Doll | 90 | Every Command costs 1 energy. Summons deal 10% less damage, shotguns 5% less |

Percentage changes round to the nearest point, and a hit never drops below 1. The Repair Doll was removed.

## The Supply Room
The board slides up out of view to bring the room in, and slides back down when they leave.
- The King can go in from any tile inside the L walls (D1 to G2) with the door button, on his turn, for free
- Unrestricted movement with the King's own sprite
  - Click the floor to walk; click something to walk over and use it
- Turns keep going while he's inside. In co-op his turn ends by itself so teammates don't wait on him
- He comes back out on the tile he went in from

> **Different from the doc:** it says a King in the room is safe, off the board, and gains no energy. In the code his King stays on his tile, where enemies can still hit him, and he gains energy as normal.

- **Ammo Cabinet:** one click loads the gun and fills the bag; hovering it shows how many team shells are left
- **Gunsmith:** each upgrade has its own price, doubling each time
  - +1 damage to the King's shots and abilities, or room for 1 more shot (+2 shells with the Double Barrel): from 50 Silver, up to 2000
  - Bigger bag: +5 room each, up to 40. 400, 800, 1600, then 3200 Silver
- **Doctor Rook:** hands out items from the team's stock
  - Starts with 5 Bandages and 1 Medical Kit per player
- **Plank pile:** shows the team's repair materials
- The player's own shells, Silver and turn time show along the bottom

**Items**, used on the King's own turn, as many as he has

| Item | Effect | Energy | Carry |
|---|---|---|---|
| Bandage | Heals 15%, never past 75% | Free | 5 |
| Medical Kit | Heals to full | 1 | 2 |
| Vigor Potion | Heals 12% at the start of each of the next 3 turns, and 10% less damage taken | Free | 2 |
| Stim Shot | +2 energy at the start of each of the next 4 turns (still capped at 8) | Free | 2 |

- Vigor Potions and Stim Shots stack, and wait while the board is clear
- Items are used from the Inventory or from quick select

## Siege HUD
Siege has its own layout of the game HUD.
- Actions in a two-column grid: Move (W), Shoot (Q), Summon (S), Command (A), Reload (R). The Inventory is on Tab
  - Summon and Command stay hidden until the Badge or Pendant, and the rest shift up
- Quick select: 2 slots on Z and X, rebindable in Settings > Keybinds; drag items in from the Inventory
- The bag count (Bag 18/20) sits by the shotgun
- Above the board: Silver and respawns, the wave and timers, and the Base health
- Right side: the Inventory, Build Mode or the summon cards
- The Ballista is clicked on the board while standing next to it: shows its line, click again to fire

## Supply Drops (not in the game yet)
- 15% chance at each new wave: a crate falls with a parachute onto a random tile on rows 6 to 10
- Lasts 5 turns, has 7 health; enemies can break it but don't go out of their way to
- A King next to it opens it for free
- Holds a random mix of: 2 to 5 repair materials, 20 to 30 shells, 5 to 10 Bandages, 2 to 3 Medical Kits, 30 to 50 Silver
  - Shells, materials and medical items go to the team pools; Silver goes to the King who opened it

## Co-op
- 2 to 4 players. The board is square: 12x12, 14x14 or 16x16, always fully on screen (no minimap)
- Wave points: x1.75, x2.5 or x3.25 for the players still in the run
- The walls stay centered and the outer wall stretches to the edges with a 3-wide gap. The L walls and doors stay in the middle
- Shells, materials, barriers and Doctor Rook's stock are shared. Silver, bag, items and artifacts are each King's own

## Bug Fixes
- [x] Let summons go through gates
- [x] White damage markers on health update when damage changes
- [x] When the Reaper boss dies, his souls dissolve unless a Reaper on the player team can take them

## To Add
- [x] Upgraded ammo bag: +5 room each, from 400 Silver, 2x every upgrade, max 40
- [x] A way to get more ammo into the crate (Markel sells shells)
- [x] 2k plateau for upgrades
- [x] Adding ammo to the bag reloads the gun too
- [x] Move and remove blocks
- [x] Visual bug: random pieces staying on the board *(the board is now swept at every wave and intermission; worth confirming in a playtest)*
- [x] Drag placing, with a barricade drop animation
- [x] Sell and replace artifacts
- [x] Minsky upgrades the artifact bag
- [x] The entire inner barrier area can enter the supply room
- [x] Barrier and ammo slug damage from Markel is percentage based
- [x] Summons scale along with the enemies
- [x] Supply room images load ahead of time, so highlights don't lag
- [x] Bolder, bigger counts for the shells and materials left
- [x] See your Silver in the supply room
- [ ] Buff bandages to heal up to 85% *(they were at 85%, then lowered to 75% in v0.9.3)*
