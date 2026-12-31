# Shotgun Chess: Expedition

> Copy of the **Expedition** tab of the Google Doc "Shotgun Chess Game Notes", corrected to match the game (v0.9.8 plus the Dec 22 2026 code changes).
> Anything marked **(not in the game yet)** is an idea from the doc that the code doesn't have.

## 1. Overview
- Expedition is a replayable roguelike mode separate from the story-driven Campaign.
- Each Expedition consists of 3 Acts.
  - One region is randomly selected from each Act's pool at the start of the run.
  - Regions in the same Act share the same starting points and selection chance.
  - Each region has its own enemy pool, AI behavior and (from Act II) exclusive encounters.
- Each Act ends with a Boss Battle.
- Defeating all 3 bosses completes the Expedition.
- More regions can be added to each Act's pool later.
- The shotgun and class equipped at the start stay for the whole run.
- Enemy AI rating: 1000, or 2000 in Elite Mode.

## 2. Map Generation
- Each Act generates a branching map from a seed.
  - 10 layers of 4 nodes (40 nodes), plus the Boss.
  - Each node links straight up, and 40% of the time also into a neighboring lane. Some branches replace the straight link.
  - Paths split and converge but never cross. At least 3 links join the two middle lanes.
- Players can view the entire map of their current Act.
  - Encounter categories are visible.
  - Which Mystery it is stays hidden until entered, then it's locked in and can't be rerolled.
- Players can only travel to connected nodes.
  - One encounter per layer; the rest are skipped.
  - No backtracking unless a checkpoint is restored.
- All paths converge at the Boss Battle.
- The next Act's map opens after beating the Boss.
- Maps and encounters persist through checkpoints.
- A full Expedition is 33 encounters, including the 3 Bosses.

### Encounter Distribution
Generation weights, not guaranteed counts.
- Normal Battle: 25%
- Mystery: 45% (Regional Encounters are part of this pool, not a separate node)
- Elite Battle: 15%
- Shop: 10%
- Rest Site: 5%
- Boss Battle: guaranteed at the end of each Act

### Generation Restrictions
- The first layer is always Normal Battles.
- The last layer before the Boss is all Rest Sites.
- Every route passes 2 or 3 Rest Sites, that last one included.
- Each Act has at least one Shop.
- Rest Sites never sit next to Rest Sites on a route, and the same goes for Elites.
- Regional Encounters can each appear once per run, only in their own region.
- The same universal Mystery never comes up twice in a row, and paid ones only appear if the player can afford the cheapest option.

## 3. Progression
### Expedition Pouch
- Silver
  - Temporary currency for everything bought during the run.
  - Carries between Acts, lost when the run ends.
- Gold
  - Permanent currency, spent outside Expedition. Inside it can only be wagered at the Gambler or lost by abandoning the Payload.
- XP
  - Permanent account progression.
- Beating Act III pays all the Gold and XP to the player's account.
- Abandoning or losing the run forfeits them.

| Reward | Gold | XP | Silver |
|---|---|---|---|
| Normal Battle | 100 | 50 | 15 |
| Elite Battle | 200 | 100 | 30 |
| Boss Battle | 500 | 250 | 50 |
| Encounter fight | 100 | 50 | 10 |
| Other Mystery | 0 | 25 | 0 |
| Rest Site | 0 | 20 | 0 |

Gold and XP are multiplied by the Act: 1x, 1.5x, 2x.

### Upgrades
- Only for the current run, and carried between encounters and Acts.
- They can improve King max HP, shotgun damage, ammo capacity, summon HP, summon damage, starting Ultimate charge and healing after battles. Max energy can be lowered.
- Damage upgrades also power class abilities (traps, Opportunist, Reaper's High, revolver and Winchester).
- All upgrades reset when the Expedition ends, and never affect Campaign or PvP.

### Artifacts
- Passive benefits that complement existing mechanics rather than force a build.
- Maximum of 5, no duplicates.
- Where they come from
  - Elite Battles drop one random Artifact, which the player can take or leave.
  - Shops sell them for Silver.
  - The Haunted Mansion's Artifact chest.
- Replacement
  - Holding 5, a new one replaces a chosen Artifact or is declined.
  - Discarded Artifacts can't be recovered.
- They carry between Acts, are saved at checkpoints, and reset when the Expedition ends.

| Artifact | Silver | Effect |
|---|---|---|
| Enchanted Bead | 50 | Begin each combat with +1 energy |
| Horn Flute | 120 | Command more than once per turn |
| Guardian Token | 70 | When a hit would kill you, gain a 7 health shield first. Recharges after 3 Normal or Elite Battles |
| Guardian Totem | 100 | When a hit would kill you, revive at 50% max HP with +1 energy next turn. Shatters after one use |
| Handcrafted Scope | 80 | +1 shotgun range, and a spread 1 tile narrower |
| Cavalry Drape | 120 | Summon more than once per turn |
| Bandolier | 40 | +1 ammo (+2 with the Double Barrel) |
| Magic Emblem | 50 | Start each combat with a 2 health shield that lasts until broken |
| Stealth Cloth | 85 | Your kills turn you invisible for a turn, and you can't be targeted |
| King's Pillow | 40 | Resting heals 15% more |
| Bellowing Trumpet | 60 | Commands cost 1 energy per 5 tiles |
| Badge of Honor | 60 | Your Pawns promote to a Knight or Bishop on the last row |
| Winged Boots | 80 | Move twice per turn |
| Silver Horseshoe | 50 | 25% more Silver |
| Golden Toad | 40 | 10% more Gold |
| Pristine Pocket Watch | 50 | +1 energy every 3 turns |
| Royal Blood Vial | 50 | +3 max HP when picked up |
| Worn Cleats | 60 | Your first move each turn is free |
| Silver Stock | 60 | Your first shot each turn is free |
| Golden Stock | 100 | Shoot twice per turn |

**Rarities (Dec 29 2026):** like Siege, set by the Artifact's price, at lower prices. Each Shop slot, Elite drop and Haunted Mansion chest rolls a rarity, then a random Artifact in it. Held ones are out of the roll, and a rarity with nothing left is skipped. Cursed Dolls have no rarity.

| Rarity | Silver | Chance | Artifacts |
|---|---|---|---|
| Common | under 60 | 50% | Bandolier (40), King's Pillow (40), Golden Toad (40), Enchanted Bead (50), Magic Emblem (50), Silver Horseshoe (50), Pristine Pocket Watch (50), Royal Blood Vial (50) |
| Rare | 60-79 | 30% | Silver Stock (60), Worn Cleats (60), Bellowing Trumpet (60), Badge of Honor (60), Guardian Token (70) |
| Epic | 80-99 | 12% | Handcrafted Scope (80), Winged Boots (80), Stealth Cloth (85) |
| Legendary | 100+ | 8% | Guardian Totem (100), Golden Stock (100), Cavalry Drape (120), Horn Flute (120) |

> **Stealth Cloth:** its in-game text says summons' kills don't count, but in the code a kill by a commanded piece does trigger it.

**Minsky's Cursed Dolls** (50 Silver each, only from Minsky's Market)

| Doll | Effect |
|---|---|
| Double Edged Doll | Take +1 damage from every hit. Deal +1 damage with your shots and summons |
| Flame Doll | Your pellets burn: 1 damage for 2 turns. Each shot adds heat, and the gun can't fire at 4. Reloading a hot gun clears all its heat instead of loading |
| Straw Doll | Damage to your King or summons is split between your allies, at least 2 each. Who shares is random, but Kings (co-op teammates included) come before summons |
| Gluttonous Doll | +1 max HP and +1 HP every 3 kills (raised enemies don't count). All healing reduced by 75% |
| Shackled Doll | Moving costs 2 energy. +2 damage to the King's shots and abilities |
| Puppeteer Doll | Every Command costs 1 energy. Summons deal 1 less damage, never below 1 |

### Builds
- Summoning Build: more summon HP and damage, cheaper commands, and several commands or summons per turn.
- Shotgun Damage Build: more damage, for eliminating enemies with powerful single shots.
- Players aren't restricted to these. Builds should emerge from upgrades and Artifacts.

## 4. Health, Checkpoints and Failure
### Health
- The King starts at 15 HP. Current and max HP carry between encounters and Acts.
- Health only comes back through encounters, abilities, upgrades and Artifacts.

### Checkpoints
- Rest Sites are checkpoints in Normal Expedition, saved just before the choice.
- They hold the whole run: Act, regions, maps, progress, enemy points, HP, upgrades, Artifacts, Shop stock, the companion and the pouch.
- Dying restores the last one and discards everything after it. It carries over into the next Act.
- After restoring, the player can pick a different option or route.
- Dying before the first checkpoint ends the run.

### Leaving
- A solo run saves as it goes. Leaving a battle midway saves the board and turn, and it resumes from there.
- Regional Encounters restart against the same army, but the King keeps the damage he took.
- Co-op runs aren't saved.

### Failure
- Normal, Elite and Boss Battles
  - Normal: back to the last checkpoint.
  - Elite: the run ends.
- Mystery and Regional Encounters
  - The King dying in one counts as a normal defeat.
  - Losing the Payload with the King alive just means no reward, and the run goes on. There's no HP or Gold penalty.

## 5. Enemy Generation and Scaling
### Starting Points
- Act I: 6
- Act II: 12
- Act III: 18

### Piece Values
- Pawn 1, Knight 3, Bishop 3, Rook 5, Queen 9, King 0
- Unique pieces have their own, listed in [ENEMY_TYPES.md](ENEMY_TYPES.md)

### Encounter Points
- Normal Battle: current points
- Elite Battle: current points +6
- Boss Battle: current points +12
- Winning a Normal or Elite Battle raises the current points by 3
- Combat Mysteries use the current points but don't raise them
- Points reset to the next Act's starting value

### Stat Scaling
- Act I uses the base stats.
- Act II: +20% max HP and +1 damage. Act III: +40% max HP and +2 damage.
  - Both are over the base stats (not compounded), and HP is rounded up.
  - The damage bonus is the same for every piece, Pawns included.
- Boss Kings start from 50 HP and get the HP scaling only: 50, 60, 70 by Act. Their damage comes from their class and Pump.
- Not scaled: the Necromancer, Fallen Knight, every other regional piece, Sniper Bishops, Ghosts and Zombies.
- Fallen Pawns, Bishops and Rooks **are** scaled.
- Player summons don't scale with Acts; they need upgrades and Artifacts.

### Building an Army
- Start from the encounter's point budget and the region's enemy pool.
- Elites and Bosses set aside 9 points for the Queen. Bosses add the King for free.
- Points for 2 Pawns are held back.
- King's Throne buys its 2 Regents first (1 if that's all the budget covers).
- The rest goes to random major pieces, weighted so armies mix in Knights and Bishops, Rooks are rarer, and the region's own pieces show up often.
- Leftover points become Pawns.
- Restrictions
  - Maximum of 5 Pawns and 1 Queen, plus each unique piece's own limit.
  - Queens only in Elites and Bosses, Kings only in Bosses.
  - Bishops alternate between light and dark tiles.
  - Enemies spawn on rows 7 to 10.

### Regional AI
- All regions use the same AI with different weights and risk tolerance.
- Those shift decisions rather than force strict priorities.
- Pieces recognize good attacks, defend important allies and punish mistakes.
- Traditional chess movement, unless a piece says otherwise.

## 6. Regions
### Act I: 6 Starting Points
**King's Throne** (boss: Monarch)
- Identity: discipline and traditional chess strategy.
- AI: defends more, attacks a little less, works together, and avoids bad trades.
- Unique pieces: Regent, Guard Pawn.
- Exclusive encounters: none yet.

**Thorned Forest** (was Overgrowth and Hunter's Forest; boss: Hunter)
- Identity: teamwork and overlapping threats.
- AI: much more weight on Position and Teamwork, so it covers escape tiles together. Example: a Rook threatens the King while Bishops cover the diagonals.
- Unique pieces: Archer Bishop, Scout Pawn.
- Exclusive encounters: none yet.

### Act II: 12 Starting Points
**Cliffside** (boss: Bandit)
- Identity: confinement and movement restriction.
- AI: the most weight on Position, plus Advance. It cuts off space rather than stacking immediate threats.
- Unique pieces: Prowler Rook, Skirmisher Pawn.
- Exclusive encounter: Deadman Walking.

**Outskirts** (boss: Gunslinger)
- Identity: aggression and offensive pressure.
- AI: attacks more, evades and defends less, and accepts more risk.
- Unique pieces: Sharpshooter Knight, Dynamiter Pawn.
- Exclusive encounter: Dangerous Payload.

### Act III: 18 Starting Points
**Gravehollow** (boss: Reaper)
- Identity: necromancy, attrition and resource management.
- AI: defends and attacks a bit more, and trades more freely.
- Unique pieces: Necromancer, Grave Knight.
- Exclusive encounters: Fallen Knight, Haunted Mansion.

**Necromancer details**
- 12 HP, 3 damage, 7 points, Rook movement, max 2 per army.
- Raises a fallen ally within 3 tiles, on its death tile, at 50% max HP (rounded up). The most valuable one goes first.
- Raised pieces keep their Act-scaled damage and can't act until the following enemy turn.
- It takes his action, with a 3-turn cooldown and 2 raises each.
- Can't raise Kings, Queens or other Necromancers. Each piece is raised once per battle, and its tile must be free.
- Raised pieces cost no points and leave no souls.
- AI: stays behind the army, walks toward the fallen when a raise is ready, and attacks otherwise.

The other unique pieces are in [ENEMY_TYPES.md](ENEMY_TYPES.md).

## 7. Universal Encounters
### Normal Battle
- An army built from the current points. Winning raises them by 3.

### Elite Battle
- +6 points, and always a Queen.
- Drops one random Artifact to take or leave.
- Winning raises the points by 3.

### Boss Battle
- +12 points, always a King and a Queen, on F10 and E10 (their traditional spots).
- The King fights with the region's class. Killing him wins, whatever is left of his army.
- Leads to the next Act, or completes the Expedition.

### Mystery Encounters
**Wandering Gunsmith**
- Pay 50 Silver for +1 damage to the King's shots and abilities, falloff included.
- Leave.

**Ambush**
- Break Through: take 3 damage (not available if it would kill the King).
- Fight: an army with the current points, with the King surrounded in the middle of the board.

**Queen's Altar**
- Blood Offering: sacrifice 4 HP for +2 max HP.
- Royal Sacrifice: sacrifice 6 HP for +2 damage to the King's shots and abilities.
- Leave.
- An offering that would kill the King can't be picked.

**Treasure Hunt**
- Search a 9 x 9 board. Each dig reveals 3 x 3, and there are 5 digs.
- Silver for finding it on dig 1 to 5: 60, 50, 40, 30, 20. Never finding it pays 5.

**Abandoned Barracks** (pick one, lasts the whole run)
- Reinforced Armor: +1 max HP for all summoned pieces.
- Weapons Training: +1 damage for all summoned pieces.

**Wandering Doctor** (pick one)
- Treatment: restore HP to full.
- Vitality: +2 max HP and +2 HP.

**Statue of a Holy Rook**
- Blessing of Power: begin each battle with 25 Ultimate charge, -2 max HP.
- Blessing of Vitality: restore 2 HP after winning a battle, -1 max energy.
- Leave.

**Gambler**
- Wager 50 Gold or 50 Silver: 50% to double it, 50% to lose it.
- One wager per encounter.
- Walk Away.

### Rest Site
- Pick one:
  - Rest: restore 70% of missing HP. The Fallen Knight heals the same share.
  - Gun Maintenance: +1 ammo capacity (+2 for the Double Barrel) for the rest of the run.
- Creates a checkpoint in Normal, not in Elite.

### Shop
- Sells 3 random Artifacts for Silver.
- Every Shop has its own stock, and it doesn't reroll.
- Players may leave without buying.
- 20% chance to be **Minsky's Market**, which only sells Cursed Dolls.

## 8. Regional Encounters
Alternative objectives that test more than shotgun combat. They reward the encounter fight's Gold, XP and Silver, and never raise the enemy points.

### Cliffside: Deadman Walking
- Objective: cross the cliff while avoiding sniper attacks. The fight can't be declined.
- Board
  - The King is restricted to a 2 x 10 path.
  - Two Sniper Bishops sit on the board's edges, on random rows from 3 to 8.
- Mechanics
  - Each enemy turn the snipers mark path tiles, and fire on them the next one for 3 damage.
  - Sometimes they pin the King down, so he has to step back or stun one. There's always at least one safe tile in reach.
  - Only Rooks and Queens can be summoned, and only onto the path.
  - Commanding one onto a sniper stuns it for 1 turn instead of dealing damage.
- Completion: reach the far end.

### Outskirts: Dangerous Payload
- Objective: escort a payload across the board, or abandon it for 100 pouch Gold (never below 0).
- Payload
  - 30 HP.
  - Rolls forward 1 tile every other turn. Anything in front of it holds it up.
  - 20 turns to deliver if nothing blocks it.
- Enemies
  - Only Rooks and Bishops, bought with the current points.
  - They go for the payload and disregard their own survival.
  - A new wave worth half the points arrives every 3 turns, however many are left.
- Completion: deliver the payload. Losing it means no reward.

### Gravehollow: Fallen Knight
- A Knight whose loyalty prevents him from abandoning his dead King's throne.
- Challenge the Knight
  - He has 12 HP, 5 damage and King + Knight movement, and takes 3 of the current points.
  - The rest buys his army: only Fallen Pawns, Bishops and Rooks.
- Victory
  - He joins as a companion for the rest of the Expedition, with 12 HP and the same movement.
  - He acts on his own.
  - Spawns to the right of the King, or on the nearest free tile.
  - His health carries between encounters.
  - If he dies he's gone, unless a checkpoint brings him back.
- Or continue walking.

### Gravehollow: Haunted Mansion
- Objective: get through a dark maze haunted by undead pieces.
- Enter the Mansion
  - The King starts at A1 and leaves at J10. He only sees 2 tiles around him.
  - Ghosts drift up to 2 tiles through walls. Zombies move 1 tile every other turn.
  - Two chests of 50 Gold and one with an Artifact, paid only if the King makes it out.
- Or continue walking.

## 9. Elite Mode
- Same structure as Normal.
- Each Act starts with 5 more points: 11, 17, 23.
- Points grow the same way after that.
- Rest Sites keep their options but don't create checkpoints.
- Dying ends the run: upgrades, Artifacts, companion and unclaimed rewards are all lost.
- Enemy AI rating is 2000, and tiles enemies threaten aren't highlighted while moving.

## 10. Co-op
*(The doc has an image here, "Multiplayer Expedition Scaling". It couldn't be copied, so this is what the game does.)*
- 2 to 4 players on one board, with team turns.

| Players | Board | Enemy points |
|---|---|---|
| 2 | 12x12 | x1.75 |
| 3 | 14x14 | x2.5 |
| 4 | 16x16 | x3.25 |

- The party votes on map nodes and on Mysteries that can end in a fight. Once someone votes the rest have 30 seconds, and ties are a coin flip.
- Every other choice is each player's own, and the party waits until all are done.
- Silver, pouch, health, upgrades, Artifacts and Shop stock are per player.
- A King who falls comes back at 50% max HP if the others win.
- If every King falls, a Normal party returns to its checkpoint only if everyone has one.
- Deadman Walking has 2 Sniper Bishops and a 2-wide lane per King, and every standing King has to cross.

## 11. Implementation Guidelines
- Keep Expedition-specific systems separate from shared combat systems.
- Keep these configurable: Act and region pools, map and encounter generation, enemy points and scaling, regional AI weights, unique enemies, Artifacts, companions, and encounter rewards.
- Encounters with their own board rules each have their own module, not code in the main controller.
- Keep maps, encounters and Shop stock through checkpoints.
- Never let Expedition upgrades change permanent player stats.
- Leave unfinished content configurable rather than inventing mechanics.

Tuning is in `src/shared/Expedition/ExpeditionConfig.luau`.

## 12. Deferred Content and Playtesting
### Deferred **(not in the game yet)**
- King's Throne exclusive encounters
- Thorned Forest exclusive encounters
- More regional companions
- Future regions: Shroudkeep, The Citadel

### To Playtest and Balance
- Expedition length and layer count
- Encounter distribution
- Enemy health and damage scaling
- Silver economy and Shop prices
- Summoning and shotgun build effectiveness
- Regional encounter difficulty and rewards
- Elite Mode difficulty

*(1 more image in the Google Doc here)*
