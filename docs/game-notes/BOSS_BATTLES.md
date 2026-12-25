# Shotgun Chess: Boss Battles

> Copy of the **Boss Battles** tab of the Google Doc "Shotgun Chess Game Notes", corrected to match the game (v0.9.8 plus the Dec 22 2026 code changes).

## Monarch: Overview
Monarch is a commander-based boss who relies on his army to overwhelm the player. Unlike the playable Monarch, he does not carry a shotgun and instead uses a Royal Scepter. He specializes in summoning reinforcements, strengthening his pieces, and coordinating attacks across the board.
- Starts with 50 health, on F10 of a 10x10 board, with no pieces out
- Uses his own set of abilities, separate from the playable Monarch
- Can have a maximum of 40 points worth of allied pieces on the board
  - Monarch himself does not count towards these points
- Has two phases; the second starts automatically at 35% health (17 HP)
  - In phase 2 the Royal Scepter and King's Horn hit harder
- While stunned he casts nothing, and drops a swing he was winding up

## Royal Scepter (Basic Attack)
- Deals 4 damage (6 in phase 2)
- Hits the 3 tiles in front of him: 3 wide and 1 deep
- Used when the King or a summon stands there. The tiles are marked, then hit on the next enemy turn

## Royal Decree
On turn 1, then every 5 turns, Monarch summons one of three formations around himself, each with an equal chance.
- Only picks from formations that fit under the 40-point army limit. If none fit, nothing is summoned
- A piece whose tile is taken lands on the nearest free one
- New pieces wait until the next enemy turn to act
- Uses the existing stats and abilities of each summoned piece
- Permanently disabled once Maiden's Plan activates

### Royal Guards
- Summons 2 Rooks and 2 Regents
  - Rooks spawn directly to the left and right of Monarch
  - Regents spawn 2 tiles to either side and 1 tile forward
- Total of 18 points
- The Regents strengthen the surrounding pieces through their Rally ability

### Bishop Artillery
- Summons 4 Bishops
  - 2 on each side of Monarch, 2 tiles away horizontally
  - One on the same row as Monarch and one a row in front
  - 2 on light tiles and 2 on dark tiles
- Total of 12 points

### Royal Escort
- Summons 2 Knights and 5 Guard Pawns
  - Knights spawn directly to the left and right of Monarch
  - Guard Pawns form a horizontal line of 5 directly in front of him
- Total of 16 points

### Maiden's Plan
- Activates the moment Monarch drops to 35% health (17 HP)
  - A single hit that takes him from above 35% to 0 kills him and skips it
- Can only activate once per battle, and ignores the 40-point limit
- Summons 1 Queen, 2 Knights and 2 Bishops
  - Queen spawns directly to the left of Monarch
  - Knights spawn 2 tiles to his left and 1 tile to his right
  - Bishops spawn directly in front of the Knights
- Total of 21 points
- Monarch gains a 15-point shield for 2 turns
  - Any remaining shield expires after that
  - Players can still damage and break through it
  - It's meant to give the formation time to attack and discourage players from immediately killing Monarch
- Royal Decree is permanently disabled for the rest of the battle
  - Monarch can still use all of his other abilities
  - Players no longer have to worry about reinforcements and can focus on his remaining army

## Morale
Every 2 turns, starting on turn 2.
- Allies within 2 tiles of Monarch get a shield of 2 + 20% of their max health (rounded up) and +1 damage
- Lasts until the next enemy turn
- Cannot stack with itself

## Infantry's Judgement
Every turn, Monarch commands his army to perform coordinated attacks around the player's King.
- Up to 3 pieces that cover the most tiles in the 3x3 around a King hold still and mark every tile there they could hit
- Marked tiles are highlighted, and players get a turn to react
- On the next enemy turn, each piece strikes what's on its tiles for its own damage, if it's alive, not stunned and hasn't been moved
- This replaces those pieces' regular attacks. The turn they strike they can still move
- The King always has at least one tile in reach left unmarked by Judgement, unless other attacks cover them all

## King's Horn
Every 3 turns, starting on turn 3, Monarch sounds his Royal Horn, calling down a barrage of arrows.
- Centered on the player's King (a random King in co-op)
- 3x3 area, 6 damage (8 in phase 2)
- Players are given 2 turns to escape
- The area is highlighted and stays in the same position once targeted
- Monarch and his army keep moving and attacking while the arrows are incoming
  - Monarch can still use his other abilities during these turns
- Only one arrow barrage can be active at a time

## Unyielding
Used when at least half of his pieces are below 35% of their max health, then a 5 turn cooldown.
- All allied pieces gain +2 damage for 2 turns
- All allied pieces recover 10% of their max health (rounded up, at least 1), never past their max
- Does not heal Monarch himself

## Reaper: Overview
Reaper is a resource-based boss who feeds on what dies. He starts with a large army, fills a Soul Bar from souls and the damage he deals, and spends it on undead reinforcements or his own health.
- Starts with 50 health on F10, with a 50-point army: 2 Queens, 2 Necromancers, 2 Grave Knights, 8 Pawns
- Can have a maximum of 50 points worth of allied pieces on the board (pieces his Necromancers raise can go over it)
- Carries a scythe, not a shotgun
- While stunned he does nothing, and drops an attack he was winding up
- A "!!" over his head warns that he's about to attack, and the tiles he'll hit are marked. The attack lands on the next enemy turn, and he holds still until then

## Soul Bar
- Holds 40 Soul Points and starts empty. He needs at least 20 to cast Resurrection or Soul Consumption, once a turn, and only pays for what he uses
- Absorbing a soul gives its piece's worth: Pawn 1, Knight 3, Bishop 3, Rook 5, Queen 9, Necromancer 7, Grave Knight 5
- An undead piece's soul gives half. Pieces a Necromancer raised leave no soul
- Each point of health his own attacks take from a player's King gives 1
- Every enemy turn he chooses which souls within 2 tiles to absorb, most valuable first. He may leave one for Assimilate

## Scythe Slash (Basic Attack)
- 5 damage to everything in the Double Barrel's spread
- 1 turn cooldown: after it lands he can't start another attack, Cleave included, until the next enemy turn. Cleave starts the same cooldown

## Repositioning
- During that cooldown, if a King is within 2 tiles he has a 50% chance to back off up to 2 tiles, out of reach if he can, to the safest tile or the one with the best souls

## Cleave
- 4 damage to everything in the 5x5 around him, 3 turn cooldown

## Death's Grasp
- Only used when he can attack
- Pulls up to 2 Kings within 3 tiles next to him at once, 3 turn cooldown

## Assimilate
- Uses up any soul on the board to move like its piece, 3 turn cooldown

## Resurrection
- From 20 Soul Points, raises undead for 1 Soul Point per point of pieces, up to 40 points with a full bar (less if the 50-point army limit is close; never cast with room for under 10)
- Can raise Pawns, Knights, Bishops, Rooks (2), Necromancers (2), Grave Knights (2) and a Queen (1) per cast
- Undead have 80% of the normal health (Pawn 2, Knight 4, Bishop 4, Rook 6, Queen 7, Necromancer 10, Grave Knight 8) and normal damage, movement and cost
- New undead wait until the next enemy turn to act

## Soul Consumption
- From 20 Soul Points, heals 1 health for every 2 he spends: 10 from 20, 20 from a full bar. He never spends more than his wounds need
- Chosen over Resurrection at half health or lower while he still has at least 15 points of pieces, or when there's no room for more undead

## Gunslinger King: Overview
Gunslinger King is a mounted ranged boss who rides between firing lines with a revolver and a rifle.
- Starts with 50 health on F10, with 4 Sharpshooter Knights and no way to bring in more
- Moves like a King or a Knight, once a turn, and can act in the same turn
- Does one thing a turn: fires a gun, reloads, throws his lasso or throws dynamite. High Noon comes on top
- While stunned he does nothing

## Revolver and Rifle
- The playable Gunslinger's guns at a quarter of the damage: revolver 1 damage, 4 tiles, 6 bullets; rifle 2 damage, 5 tiles, 2 bullets. Straight and diagonal lines, through everyone on them, -2 damage for each one passed
- No warning before a shot. One reload fills both guns; hover him to see the bullets he has left

## Lasso
- Ropes a King within 3 tiles for 2 turns, 5 turn cooldown. He's Crippled, so he can't move, but can do everything else
- Every time Gunslinger rides off, the King is dragged onto the tile he left for 1 damage. If that tile is taken, nothing happens

## Dynamite
- One Dynamiter Pawn stick (3 damage, 3x3, goes off next enemy turn) anywhere on the board, 4 turn cooldown

## High Noon
- At the end of his turn, marks up to 2 Kings within 6 tiles for his next 3 turns. His own two guns deal 25% more to them, rounded to the nearest point (rifle 2 to 3; the revolver stays at 1). 6 turn cooldown

## Boss Rush
On the Boss Events screen. All five bosses in one run, alone or with a party of up to 4.
- Act 1: Monarch and Hunter in a random order. Act 2: Gunslinger and Bandit in a random order. Act 3: Reaper
- Health and max health carry over between fights; everything else starts fresh. A King who fell while his party won gets back up at half health
- After every boss but the last, Doctor Rook rolls in with his Medical Wagon. Each King picks one: Treatment (heal to full) or Vitality (+3 max health and +3 health)
- The next boss starts once every King has picked

## Boss Attack Indicators
- A Spider-Sense-like mark appears above the player while their tile is about to be hit
- Tiles affected by an upcoming attack are highlighted
- Attacks that take multiple turns to activate carry their remaining turns
- Once an attack area is locked in, it does not follow the player
- This system will be reused for future bosses

## Boss Events and Developer Testing
Boss Events is a separate mode on the Multiplayer screen for special boss encounters.
- It opens on the Featured card, Boss Rush and a second Coming Soon card. No event is live yet, so players see all three locked
- Developers get a Dev button at the top right that lists every boss to test one at a time
- Picking a boss opens its party lobby: up to 4 players, or start alone
- Developers can host any boss, whether or not its event is active, and invite anyone. Players can only host bosses whose event is active
- The board stays 10x10. A King who falls is out for the rest of the fight, and it's lost once every King has fallen
- **Party scaling:** +25% of the solo value for every extra player (125%, 150%, 175%), rounded to the nearest point. It covers the boss's and his army's health and damage, his attacks, shields and heals, his army limit, and the Reaper's starting army, Soul Bar and Resurrection points. Cooldowns, ranges, durations and the Monarch's formations stay the same
- **Modes:** Normal bosses play at a 2000 AI rating, Elite at 2500. Nothing else changes in Elite
- Monarch is the first boss to use the redesigned boss combat system
- Developer testing does not grant progression rewards
- Existing Expedition bosses and playable classes stay unchanged until the new boss system has been tested

## To Be Determined
- Rewards for players
- Whether Maiden's Plan should be protected from lethal damage skipping it
- Whether Regent Rally, Morale and Unyielding should stack. Right now they all add up

Already settled in the game: starting formation, board size, cooldowns, formation placement on taken tiles, Royal Decree near the army limit, Maiden's Plan and the limit, when summoned pieces can act, and Infantry's Judgement's attack patterns.
