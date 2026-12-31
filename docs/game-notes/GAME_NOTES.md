# Shotgun Chess: Game Notes

> Copy of the **Shotgun Chess Notes** tab of the Google Doc "Shotgun Chess Game Notes", corrected to match the game (v0.9.8 plus the Dec 22 2026 code changes).
> Anything marked **(not in the game yet)** is an idea from the doc that the code doesn't have.

A Reimagine and huge Inspiration of Shotgun King: The Final Checkmate, but with a twist of weapons, PvP duels and being able to command an army to aid you in your battles.

**Shotgun Chess is a tactical PvP/PvE strategy game where players control an armed king, command summoned chess pieces, and wield fantasy shotguns that define their combat style.**

*(2 images in the Google Doc here)*

## Turn System
- Each action costs energy and can be used once per turn
  - Moving the King costs 1 energy
  - Shooting costs 1 energy
  - Commanding costs 1 energy per 2 tiles the piece travels (rounded up)
  - The Summon menu is free to open; the cost is the piece you summon
  - Specials cost 2 energy, unless the class sets its own: Trap Layout 3, Quickdraw 1, Conceal 4
  - Ultimates are free once charged
  - Reloading costs 1 energy and fills the gun
- Players move like the king in chess: 8 directions, one space
- Types of actions they can use
  - Move the King
  - Fire shotgun
  - Use special
  - Summon a piece
    - Within 1 space of the King
  - Command a piece
    - Moves and attacks like it would in chess
    - A kill moves the piece onto the enemy's square; otherwise it stays where it was
  - Use an Ultimate
    - Built up by damaging enemies: 5 charge per point of damage, from the King's weapons, bleed and commanded pieces. Traps don't build it
    - At 100 you can use the ultimate ability
  - Reload your weapon
- Players gain 2 energy at the start of every turn, the first one included
- Players can store up to 8 energy
  - Pawns cost 1 energy
  - Knights and Bishops cost 2 energy
  - Rooks cost 3
  - Queens cost 6
    - Only one active Queen at a time

Default keys: Move W, Shoot Q, Special E, Ultimate F, Summon S, Command A, Reload R, End Turn Space.

## Classes
New players start as the Monarch. Damage upgrades from Expedition and Siege also add to traps, Opportunist, Reaper's High (per soul) and the Gunslinger's bullets.

- **Monarch**
  - Passive [Loyalty]: Queens always cost 4
  - Special [Morale]: Your King and all your pieces gain a 2 health shield for 2 turns
  - Ultimate [Unyielding]: Your King and all your pieces deal +2 damage on their next attack
- **Reaper**
  - Passive [Reap]: Every piece that dies leaves a soul, allies included (Kings don't). An enemy stepping on a soul scatters it
  - Special [Assimilate]: Use up a soul for a bonus move like its piece. It doesn't count as the King's move
  - Ultimate [Reaper's High]: Absorb every soul on the board. Heal 2 HP per soul (up to 8) and gain +1 damage per soul on your next shot
- **Hunter**
  - Passive [Collector]: Dead enemies have a 25% chance of dropping 1 energy
  - Special [Trap Layout] (3 energy): Lay 2 bear traps within 2 tiles that enemies can't see. 1 damage and a 1 turn stun. Knights jump over them
  - Ultimate [Hunting Strike]: Throw bolas in the Pump's spread (3 tiles). Enemies are stunned for 3 turns, Kings for 1
- **Gunslinger**
  - Passive [Deadly Rounds]: Shots pierce everything and lose 2 damage for every enemy passed through
  - Special [Quickdraw] (1 energy): Pull out a revolver and fire up to 4 tiles in any of the Queen's 8 directions for 3 damage. Pierces like Deadly Rounds. 6 bullets; Reload while it's out loads the revolver
  - Ultimate [High Noon]: Pull out a Winchester with 2 bullets. Fires up to 5 tiles in the 8 directions for 7 damage, one shot per turn, and pierces the same way. With both bullets left no charge builds; after the first it builds up to 50, after the second up to 100
- **Bandit** (called Outlaw in the code)
  - Passive [Opportunist]: +2 damage to isolated enemies, meaning no ally of theirs is within 1 tile
  - Special [Conceal] (4 energy): Throw a 3x3 smoke bomb up to 3 tiles away for 1 turn. Nothing inside can be hurt by enemy attacks or shots
  - Ultimate [Ambush]: Jump to any empty tile next to an enemy
- **Crusader** [Update 2] **(not in the game yet)**
  - Passive [Knight's Armory]: King has a sword and shield, player can swap between them with right click
  - Special [Slash/Parry]
    - Sword: Swing in a 3x3 area around the king dealing 4 damage + 2 bleed
    - Shield: Gain a +5 health shield for as long as the shield is equipped. Switching to the sword loses all shields. Stackable
  - Ultimate [Silence/Savior]
    - Sword: Deal 5 damage and stun the enemy for 2 turns
    - Shield: Give all allies a +2 health shield excluding you. Stackable
- **Outlaw** [Update 2] **(not in the game yet)**. The name is already the Bandit's id in the code, so this class will need its own id
  - Passive [Steady Shooter]: +1 damage on any weapon if you didn't move that turn
  - Special [Blinding Light]: Throw a flash grenade on a 3x3 area 2 tiles away from you, stun the enemies for 1 turn
  - Ultimate [Lock and Loaded]: Charge a railgun shot that targets one enemy within 6 tiles. Deal 6 damage and apply frail, making them take extra damage for the next 2 turns
- Different health per class [MAYBE] **(not in the game yet)**: every King has 15

### Dev Classes
Only developer accounts can equip these.

- **Honored One**
  - Passive [Absolute Barrier]: Takes no damage from anything
  - Weapon [Singularity], in place of the shotgun: the Pump's spread but 4 tiles long, 8 damage, pierces, pulls enemies 1 tile in. 5 charges
  - Special [Repulsion / Max Singularity]: Right click swaps between the two
    - Repulsion (4 energy): a 5 tile wide blast to the board's edge, 30 damage, knocks enemies back 2 tiles
    - Max Singularity (2 energy): an orb rolls once around you through the 5x5 for 15 damage and pulls enemies 1 tile in. A kill leaves an orb where it ends, for 3 turns
    - Hidden Ability [Oblivion]: Fire Repulsion into that orb to wipe out every enemy on the board
  - Ultimate [Cognitive Overload]: Stun all enemies on the board for 3 turns
- **Disgraced One** *(not in the Google Doc)*
  - Passive [Intimidate]: Enemies within 2 tiles can't move
  - Weapon [Slash], in place of the shotgun: the Pump's spread but 4 tiles long, 8 damage, pierces. 5 orbs
  - Special [Global Slash / Flame Arrow]: Right click swaps between the two
    - Global Slash (4 energy): 10 tiles wide to the board's edge, 1000 damage
    - Flame Arrow (2 energy): hits the first enemy in a line and blows up in a 5x5 for 10 damage
  - Ultimate [Altar of Carnage]: A 3x3 Altar with 20 health rises behind the King. Every enemy takes 5 damage at the start of each of your turns until it's destroyed

## Shotguns
Damage falls off evenly from 1 tile away to max range. Shots that don't pierce never hit anything behind an enemy.

| Shotgun | Price (Gold) | Range | Damage, close to max range | Ammo |
|---|---|---|---|---|
| Pump (starter) | Free | 3 | 5 to 2 | 5 |
| Double Barrel | 7000 | 2 | 7 to 5 | 2, both fired per shot |
| Buck Barrel | 7100 | 3 | 5 to 3 | 4 |
| Knife Shotty | 7400 | 3 | 5 to 2 | 5 |
| Long Barrel | 8500 | 4 | 5 to 2 | 2 |

*(5 shotgun images in the Google Doc here)*

- **Double Barrel:** needs a reload after every shot
- **Buck Barrel:** knocks enemies back 1 tile (not Kings; a blocked push does nothing)
- **Knife Shotty:** right click to swing at 2 adjacent tiles for 5 damage and bleed (1 damage a turn for 3 turns). It's the turn's Shoot action but uses no ammo, so it works with an empty gun
- **Long Barrel:** very tight spread
- **Akimbo Shotguns** (7900 Gold) **(not in the game yet)**
  - Range of a normal pump shotgun
  - 2 ammo
  - 3.5 damage per shot, one ammo each
  - Players can aim the next shot
  - All cost 1 energy
- **Bolt Action Shotgun** (9000 Gold) **(not in the game yet)**

## Board Size
- 10x10
- Co-op Expedition and Siege: 12x12 for 2 players, 14x14 for 3, 16x16 for 4

## Pieces
Commanding costs spaces / 2 (round up).

*(1 image in the Google Doc here)*

- Pawn (3 Health) deals 1 damage
- Bishop (5 Health) deals 3 damage
- Knight (5 Health) deals 3 damage
- Rook (7 Health) deals 4 damage
- Queen (9 Health) deals 5 damage
- King (15 Health)

## Singleplayer
- **Campaign:** A story mode which holds the game's main premise and the story behind Shotgun Chess. Locked ("Coming Soon") for everyone but developers. See [STORY.md](STORY.md)
- **Expedition:** A roguelike mode across 3 acts of battles, mystery encounters and artifacts. See [EXPEDITION.md](EXPEDITION.md)
- **Siege:** A wave-based survival mode where players protect their base and manage resources. PC only for now. See [SIEGE.md](SIEGE.md)
- **Practice:** no rewards
  - 1v1 AI: a duel against an AI rated 500 to 2500, with your pick of its shotgun and class
  - Sandbox: place any pieces, bosses included, and set their health; enemies never act
  - Base Builder: build a Siege base with no waves (PC only)

## Multiplayer
The Multiplayer screen has Duels (level 10), co-op Expedition, co-op Siege (PC only) and Boss Events. Boss Events has no live events yet, so only developers can fight there ([BOSS_BATTLES.md](BOSS_BATTLES.md)).

Duels use a hybrid of cross-server matchmaking and instanced duels.
- Players can duel without being in the same public server
- Matchmaking, server communication and teleporting all use Roblox's built-in services, with no third-party hosting

**Duel rules**
- Kill the enemy King, or run out their clock: 5:00 per player
- Win: 150 Gold and 100 XP. Loss: 50 Gold and 30 XP. Forfeiting or surrendering pays nothing

**Server structure**
- Maximum of 30 players per server (what the place is set to in Studio; the doc planned 10)
- Players can play their own Expeditions independently
- Players can challenge others in their server, with no teleport
- Players can wait in the global queue while staying in their server

**Reserved duel server**
- Separate Roblox place dedicated to PvP
- A unique reserved server for each global duel
- Waits up to 45 seconds for both players, then a 3 second countdown
- When the duel ends, players return to the main game with their rewards

**Local challenges**
- Player A sends a challenge to Player B, who has 30 seconds to accept or decline
- If accepted, the server sets up an isolated match with its own board, turn state and combat information
- It ends when a victory condition is met, and both players return to what they were doing
- Several duels can run at once in one server

**Global queue (1v1)**
- Player selects Global Queue and their server registers them in the shared queue (MemoryStoreService)
- A matchmaking coordinator pairs two players and reserves a duel server
- Both players' servers receive the match, and TeleportService sends each player there
- The duel begins once both arrive

**Modes**
- Duels
  - 1v1: Global Queue and Challenge
  - 2v2: Challenge, through a lobby where the host invites each position. The 2v2 queue is **(not in the game yet)**
  - If a 2v2 teammate leaves, the other player keeps fighting alone (and can command their summons) or surrenders
    - Winning alone pays double. If they surrender instead, the winners get 10%
  - Ranked **(not in the game yet)**: 1v1s and 2v2s, only through global matchmaking
- Expedition: 2 to 4 players
- Siege: 2 to 4 players
- Trading **(not in the game yet)**: teleports to a trading chat room where players can send and receive trade requests

## Game Shop
- Featured Skins: "Coming Soon" in the game. Planned to show higher crate rates for a featured skin
- Skin Crates: 1000 Gold each, or 10 for 8000
  - Only the Gameboard crate has skins so far; Gun Skin and Piece Skin crates are "Coming Soon"
  - Odds: Common 80%, Rare 15%, Epic 4.5%, Legendary 0.5%. A duplicate refunds 10% of its price
- Shotguns (prices above already include the 5000 Gold upcharge)
- Gold for Robux
  - 1000 Gold for 50 Robux
  - 10k Gold for 400 Robux
  - 50k Gold for 1400 Robux (Best Value!!!)
  - 100k Gold for 3000 Robux
- 2x XP or 2x Gold: 1 hour of play time for 50 Robux each
- Donations: 500, 1000, 1500 or 2000 Robux

## Enemy AI Hierarchy
Enemies act every turn. All pieces get to act on the enemy turn.

The rating is how often a piece takes a random option instead of its best one.

| Rating | Mistakes |
|---|---|
| 500 | 40% of the time |
| 1000 | 25% |
| 1500 | 10% |
| 2000 | 5% |
| 2500 | 1%, at most 2 in a match |

Expedition and Siege use 1000. Elite Expeditions use 2000.

The priorities below are weights, not a strict order: every option is scored against all of them at once, minus its risk. Each region and unique piece shifts the weights.

**Default priority**
1. Defend: if the enemy King is on the board, protect him from you
   - Attacking the threat, blocking its line or standing guard all count
   - Queens put Attack above Defend until only the King and Queen are left, then swap
2. Attack: if a target is in range
   - Weighs whether a pawn bait next to the player's King is worth a point blank blast
3. Evade: reposition away from shotgun blasts
   - Only below 30% health
   - Rooks and Bishops evade at most 4 tiles, so they can't hop across the map
   - Hurt Rooks, Bishops and Queens also move less: 3 tiles at 66% health or below, 1 tile at 33% or below. Attacks keep their full reach
4. Position: block off directions you can move in
5. Teamwork: support nearby allies and help trap the King
6. Advance: move toward you without compromising too much

**King priority**
1. Evade (only below 50% health)
2. Attack, always with a Pump
3. Ability or Ultimate, for Expedition and Siege bosses. The Special is ready every 3 enemy turns; the Ultimate is used once per fight, at half health or below
   - Reaper: Assimilate away after attacking
   - Monarch: shield allies that would end the turn where the player can hit them
   - Hunter: bear traps from the start, on tiles the player is likely to cross
   - Bandit: Conceal when he or valuable pieces are in danger
   - Gunslinger: shotgun, then Quickdraw. High Noon fires one bullet a turn
4. Teamwork
5. Position
6. Advance

**Pawn priority**
1. Advance, to promote
2. Attack

**Rotating movement priority:** Every enemy plans in a rotating conveyor-belt order. The first piece gets priority when reserving destinations, and the order rotates each enemy turn.

**Execution:** All enemies plan before anyone acts. Attacks go first, then the moves, so earlier movements don't unfairly affect later decisions and destinations don't overlap.

## Tutorial
Every player goes through it once. It's played with the Pump and no class.
- The OuterForge Games logo greets us, then two red drapes open
- The King's Advisor, a Rook with a book, talks the player through it from a dialogue box
- The lessons, in order:
  1. Moving
  2. Energy and ending the turn (moving costs 1, you regain 2)
  3. Shooting a training dummy. The King starts with one shell, so this empties the gun
  4. Summoning a Queen
  5. Commanding her onto a dummy, and how distance costs more energy
  6. Reloading and keeping track of ammo
- The Advisor says they're ready for conquest, and the drapes close and reopen on the main menu

## Bug Fixes
- [x] Health does not update for other players when a player pops a med kit *(the code now sends it to teammates; not playtested here)*

## Suggestions
- [x] More materials every 10 waves (+10 to the plank pile)
- [ ] Supply drops
- [ ] View teammates' stats
- [ ] Spectatable matches
