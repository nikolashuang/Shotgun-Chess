# Shotgun Chess — Game Design

Source: [Shotgun Chess design doc](https://docs.google.com/document/d/1gA-xHbcUpENdVX3_O49R_yyCUCjF6f7sPg0P0JDFYTQ/edit)

A reimagining of *Shotgun King: The Final Checkmate*. Players control an armed king, command summoned chess pieces, and wield fantasy shotguns that define their combat style. Supports single-player campaign (PvE) and multiplayer duels (PvP).

## Win Condition

Kill the enemy king.

## Board

- 10x10 board (columns A–J, rows 1–10). The player's king starts at E1.
- Co-op matches use a 16x16 board (not implemented).

## Turn System

The game is fully turn-based. All durations (stuns, souls, crafted weapons, etc.) are measured in turns.

Turns are energy-based:

- **Movement** — the king can move once per turn for **1 energy** (Nov 26 2026: was free), like a chess king: one tile in any of the 8 directions. It has its own Move button (default key W; Summon is S, End Turn is Space) at the top of the action panel; the king's steps only show, and a click only moves him, while Move is selected (same for Assimilate's bonus moves). Assimilate's bonus moves stay free.
- **Actions** — each action can be used **once per turn**, in any order, as long as there's energy to pay for it (prevents spam; used actions fade out in the action panel):
   - **Fire shotgun** — 1 energy
   - **Command a piece** — 1 energy per 2 tiles the piece travels, rounded up (min 1; a knight's jump counts as 2) — move or attack with one of your pieces using its normal chess movement
   - **Reload** — 1 energy, refills the shotgun's magazine
   - **Use special** — 2 energy
   - **Summon a piece** — the piece's cost (see Energy); placed on an empty tile within one tile of the king. Opening the summon menu is free.
   - **Use ultimate** — free once fully charged

The turn ends with **End Turn**.

### Enemy Turn

Campaign battles run the enemy AI (`ServerScriptService.AI.EnemyAIService`, tuning in `AIConfig`). Matches without an AI rating (the Duel test dummies) still use a fixed 5-second wait (`MatchConfig.ENEMY_TURN_TIME`).

- Every enemy piece may move OR attack on every enemy turn. *(The Active/Passive cycle from the design doc was removed in Nov 2026: too easy.)*
- **Stuns:** a stunned piece skips its enemy turns until the stun runs out. `MatchClass:StunPiece` applies one and shows stars circling the piece's head until it wears off.
- **Rotating priority:** acting pieces plan in Id order, rotated by one each enemy turn.
- **Planning (Nov 25 2026 revamp):** pieces plan one at a time on a shared board (`AI/AIBoard`). Each committed plan frees the piece's old tile and claims its new one, so later pieces see the lines it opens and the tiles it takes. Attacks then resolve first (checked against the board at the start of the turn) and moves run in plan order.
- **Utility scoring:** every option is scored against every directive at once: the sum of directive weight × how well the option serves it, minus risk. Weights start from `AIConfig.Weights` and shift with the board: Defend grows when the enemy King is in danger, Attack grows as the player's king loses health. Profiles: Default Defend > Attack > Evade > Position > Teamwork > Advance; Queens put Attack above Defend until only their King and Queen are left; Rooks lean on Position, Bishops on Position at 3–5 tiles from the player's king, Knights on Attack and Teamwork. Enemy Kings: Evade > Attack > Ability > Teamwork > Position > Advance. Pawns and Fallen Pawns: Advance > Attack, where Advance means stepping toward the promotion row; they keep marching even into danger.
   - Danger: only what the player can see. The player's king can step once (1 energy) and then blast (line of sight: non-piercing pellets never reach a tile behind an enemy piece) or slash with the Knife Shotty; it needs ammo, or energy to reload first, from next turn's energy. Only one white piece can be commanded per turn. Player class abilities aren't counted yet.
   - Risk: every option except a piece attack loses points for the damage the tile could take plus the piece's value (`AIConfig.PieceValue`) times its chance of dying there, and for allies within 1 tile the same blast could hit. Non-lethal risk is shared when several pieces are in reach, since the player's king only blasts one target a turn. Position, Teamwork and Advance only count as much as the piece is likely to survive the tile.
   - Defend: kill whatever threatens the enemy King, step into its line, or stand next to the King on the threat's side.
   - Evade: pieces press the attack until they're hurt: they only start actively retreating below 30% health, Kings below 50% (`AIConfig.EVADE_HEALTH`), and the pull grows as health drops. Above that they still avoid bad tiles through the risk cost. An evading Rook or Bishop slides at most 4 tiles (`AIConfig.SLIDE_CAP`, number is an assumption); attacks and normal moves use the full slide.
   - Bait check: attacking a cheaper summoned piece is priced as a trade (share of health lost × the attacker's value, × 1.5), so a Rook won't take a pawn planted next to the player's King for a point blank blast, while pawns still will, and anyone will when the player can't shoot next turn. Kills on valuable targets (a summoned Queen) can still be worth a sacrifice.
   - Position: line up an attack on the player's king and cover the tiles it could step to.
   - Teamwork: cover escape tiles no ally covers yet, finish targets an ally already hit this turn, close in from a side no ally holds, and threaten white pieces that threaten an ally.
   - Advance: close distance to the player's king. Stepping straight back to last turn's tile is scored down, and a piece that hasn't moved or attacked for a few turns is pushed forward.
   - A lone enemy King gets tired of running: every turn in a row it backs off cuts its Evade and its Attack goes up.
- **Enemy pieces** attack with chess capture rules and their normal damage, against the player's king or summoned pieces. Killing a summoned piece moves the attacker onto its square, and the AI scores that capture square (Position, Teamwork, Advance) as where the piece ends up.
- **Enemy Kings** hold and fire a Pump shotgun (`ShotgunConfig.ENEMY_KING`) with the same rules as the player's, aimed straight at a target. The gun points at the player's king until they fire, then at their last shot. They don't track ammo (assumption).
- **Ratings** set how often a piece takes a random option instead of its best one: 500 → 40%, 1000 → 25%, 1500 → 10%, 2000 → 5%, 2500 → 1% (max 2 per match). Campaign battles use 1000 (`CampaignConfig.AI_RATING`).
- **Debug:** `AIConfig.DEBUG = true`, or `workspace:SetAttribute("AIDebug", true)` during a playtest, prints every piece's weights, best options with their score per directive, and why it picked one.
- **Promotion (singleplayer only):** an enemy Pawn that reaches row 1 (moving or capturing) becomes a Knight (40%), Bishop (40%) or Rook (20%) at the new piece's full health (`PieceConfig.PROMOTIONS`). The player's pawns, Fallen Pawns and Practice AI pawns never promote.
- **Defeat:** the player's king dying ends the match as a Defeat.
- **Boss abilities (Nov 25 2026):** campaign boss Kings use their class (`AI/BossAbilityService`, rules in `AIConfig.Boss`, numbers from `ClassConfig` like the player's version). They have no energy or charge: the special comes back every 3 enemy turns, the ultimate can be used once per fight after dropping to half health. Using one doesn't cost the King his move or shot, and the board shows its name ("Morale!"). A stunned boss uses neither.
   - Monarch: Morale whenever at least one ally ends the turn where the player can hit it; Unyielding on a turn where allies attack.
   - Reaper: Reap drops a soul (red flame) for every piece that dies, allies included. Assimilate after shooting (or standing) to move like a soul's piece to the safest tile, when that cuts the danger by 2+. Reaper's High when the heal plus the extra damage on this turn's shot is worth 2+ souls.
   - Hunter: Trap Layout from the first turn: 2 hidden traps within 2 tiles of the King, nearest the player and on tiles white pieces could step onto. The player sees a trap only when it snaps (1 damage, 1 turn stun; knights jump them). Hunting Strike throws Pump-cone bolas when they catch the player's king (stunned 1 turn) or 2+ pieces (3 turns).
   - Bandit: Opportunist (+2 on shots at targets with no ally next to them). Conceal smokes the spot where the most value is in danger (the King counts most), and the player's attacks into it hit 50/50 until the next enemy turn. Ambush, before the turn is planned, jumps next to the player's king when the point blank shot from there kills, or deals 6+ without landing where the King would die.
   - Gunslinger (reworked Dec 14 2026): Deadly Rounds (his Pump pierces, -2 per unit passed). Quickdraw fires one revolver bullet after he's moved and shot, down the line within 3 tiles where it does the most (needs a target lined up). High Noon loads the Winchester at half health and fires one bullet each enemy turn after moving, until both are spent (the first waits for a line worth it; the second goes at anything it can hit). Both pierce like Deadly Rounds and roll the player's smoke per target.
   - **Player king stuns (campaign):** a boss trap or bolas skips the player's turns like in duels. A trap stepped on during your own turn costs the rest of that turn and the next.
   - The Dev Campaign King fights as `CampaignConfig.Regions.Dev.BossClass` so each boss can be tested.
- **Open design decisions (enemy AI):**
   - Visuals reused as placeholders: Reaper's High healing plays the boss's hit animation; with the player and boss both Bandit, only one smoke cloud shows at a time.

### Commanding Pieces

- Pieces move with normal chess movement and can't move onto an occupied tile. Sliding pieces are blocked by any piece.
- Pawns move one tile forward (toward the enemy side).
- Every highlighted choice on the board (moves, summon tiles, command targets) has a border, and the one under the cursor gets a thicker yellow border.
- Choosing Command outlines every piece you can choose in yellow; the chosen piece gets a spinning yellow arrow bobbing above it.
- **Attacking:** commanding a piece onto an enemy attacks it instead of moving. Targets follow chess capture rules: pawns attack diagonally forward, knights jump, sliding pieces hit the first piece in each line (friendly pieces block). The attacker hops to the enemy; if the hit kills it, the attacker takes the enemy's square like a chess capture, otherwise it returns to its own square. Enemy pieces capture the same way when they kill a summoned piece (attacks on the player's king never move the attacker). Survivors flash white like any hit; killed pieces fall over and crumble.
- Summon damage builds ultimate charge like any other damage to enemy pieces.

### Energy

- Each player gains 2 energy at the start of every turn (including the first), up to 8 (Nov 26 2026: was 1).
- Starting energy is 0. *(Assumption — confirm.)*
- Summon costs: Pawn 1, Knight 2, Bishop 2, Rook 3, Queen 6 (raised from 4 in Nov 2026 so the Queen is harder to get).
- Action costs: Move 1, Fire 1, Command 1+ (tiles ÷ 2, rounded up; `CombatConfig.COMMAND_TILES_PER_ENERGY`), Reload 1, Special 2, Ultimate 0. Only command tiles the player can afford are highlighted.
- Hovering an action button, or having an action selected, makes the energy it will spend flash between red and the empty-bar color on the energy bar; for a command, the hovered target sets the cost.
- Only one active Queen per king.
- Energy is also spent on fusion (cost undecided).

### Ultimate Charge

- 5 charge (Nov 24 2026: was 10) per point of damage actually dealt to enemies (overkill doesn't count) by the King's own weapons (shotgun and knife hits, Knife Shotty bleed, the Gunslinger's revolver; not High Noon's Winchester, see below) and, since 0.7.7 (Dec 2 2026), by the player's commanded summons. The Fallen Knight and Hunter traps don't charge it.
- 100 charge required to use an ultimate.

## Shotgun (Fire Action)

Every shotgun has a magazine. Firing spends ammo; you can't fire without enough. **Reload** costs 1 energy and refills the magazine.

Aiming follows the Shotgun King style: a curved arc centered on the king.

- The arc sits at the cursor's distance from the center of the king's tile, clamped between 1 and 3 tiles.
- The arc's angle is fixed (64°), so aiming closer draws a narrow arc and aiming farther draws a wide one.
- The shot is deterministic: the same aim always gives the same result, and the hit tiles are previewed while aiming.
- Every tile inside the cone between the king and the arc is hit.
- 5 pellets are spread evenly across the arc. They keep travelling past the arc along their line out to max range (3), hitting every tile they pass through. They stop at the board edge.
- **Point blank:** if an enemy is on the adjacent tile the shot points into (aim snapped to the nearest of 8 directions, or the cursor directly on an adjacent enemy), only that tile is hit and every pellet lands in it. Otherwise the normal cone fires.
- Shots don't pierce: each pellet, and each line of the cone, stops at the first enemy piece it hits. Enemies also shield what's behind them: a tile is only hit if the straight line from the king to that tile's center doesn't pass through an enemy tile (`ShotgunRules.HasLineOfSight`). Friendly pieces don't block. No shot pierces.
- Range, arc angle, pellet count and damage are per-shotgun tuning values in `ShotgunConfig.Shotguns`.
- Damage depends on the enemy's tile distance from the king, falling off linearly from `MaxDamage` at 1 tile to `MinDamage` at the shotgun's max range. Decimal damage is allowed. Each enemy takes damage once per shot.
- Friendly pieces aren't damaged. Undecided: friendly fire, and whether friendly pieces should block shots.
- Open question: because pellets always continue to max range, close and far aims currently cover nearly the same tiles.

## Shotguns

Shotguns are bought in the Shop with gold and equipped in the Armory. Only the Pump is owned at the start; unowned shotguns show as LOCKED. Prices were raised by 5,000 each (Nov 22 2026) when gold became buyable with Robux. Numbers marked *placeholder* are not in the design doc.

| Shotgun | Price | Ammo | Range | Arc | Damage | Notes |
|---|---|---|---|---|---|---|
| Pump (starter) | — | 5 | 3 | 64° | 5→2 | Basic shotgun |
| Double Barrel | 7000 | 2 | 3 | 64° | 3→2, x2 | Every shot fires both barrels: 2 shells, double damage. Holds one shot, so it reloads after every blast (Nov 2026). Range 2 to 3, damage 3.5→2.5 to 3→2 (Dec 24 2026) |
| Buck Barrel | 7100 | 4 | 3 | 64° | 5→3 | Knockback 1 tile |
| Long Barrel | 8500 | 2 | 4 | 24° *(placeholder)* | 5→2 | Very tight cone; ammo cut to 2 and damage set to the Pump's 5→2 (Dec 8 2026) |
| Knife Shotty | 7400 | 5 | 3 | 64° | 5→2 | Alt mode: knife swing |

**Knockback (Buck Barrel):** every enemy the shot hits and doesn't kill is pushed 1 tile straight away from the king (one of the 8 directions). If the tile is off the board or occupied, it stays put with no extra damage. Kings can't be knocked back. Enemies farther from the king are pushed first, so a line of enemies all move back together. The precise shot was removed (Nov 2026).

**Alt modes** — right click while aiming switches between normal and alt; left click fires.

- **Knife swing (Knife Shotty):** hits 2 adjacent tiles — the tile it points at plus its neighbor on the cursor's side. Needs an enemy in one of them. 5 damage and bleed (5% of the target's max health per turn for 3 turns, at least 1, bosses take 75% less; Dec 28 2026, `CombatConfig.Bleed`, ticking at the start of the bleeding piece's turn; reapplying adds its turns to the ones left, Dec 28 2026). Costs 1 energy like any shot but no ammo, so it works at 0 ammo.
- Point blank applies to normal shots of every shotgun.

## Classes

Chosen in the Armory alongside the shotgun. All numbers live in `ClassConfig`; each class's logic is a component in `ServerScriptService.Match.Classes` (`ClassicClass`, `MonarchClass`, `ReaperClass`, `HunterClass`, `GunslingerClass`, `OutlawClass`) that `MatchClass` calls into.

- The king starts with **no class**: normal turns and normal summons only. Special and Ultimate are hidden in the HUD while no class is equipped.
- Each class is unlocked by defeating a region's King (see Campaign): King's Training → Monarch, Hunter Forest → Hunter, Cliffside → Bandit, Outskirts → Gunslinger, Gravehollow → Reaper. Profiles that already cleared a region get its class when they load (this is how existing players got Monarch). Clicking the equipped class in the Armory unequips it.
- **Damage upgrades power abilities (Dec 14 2026, patch 0.9.5):** the King's damage bonus (`KingClass.DamageBonus`: Expedition's Gunsmith, Queen's Altar, Gun Maintenance and damage Artifacts; Siege's Gunsmith) adds to the Gunslinger's revolver and Winchester bullets, the Bandit's Opportunist bonus, the Hunter's bear traps and every soul of the Reaper's High (per soul), on top of the shotgun it already powered. Opportunist and Reaper's High land on shotgun shots, so there the upgrade counts twice (Nikolas's choice).
- **Bonuses add per barrel (Dec 24 2026):** everything that raises the King's shotgun damage (upgrades, Artifacts, Reaper's High, Opportunist) adds to each blast, so the Double Barrel gets it twice. Knife swings get it once. Unyielding boosts the whole shot by 50% (Dec 28 2026). Each Heavy Slug adds 50% of its own shell's, rounded up. Other players see both blasts (`EnemyShotFired` sends the blast count).
- **Ultimate button (Dec 14 2026, patch 0.9.5):** grayed out (`ChargingShade`) while charging; a glowing border with a spinning shine (`ReadyGlow`, `src/client/UI/UltimateGlow.luau`) once charged. A loaded High Noon Winchester counts as ready.
- **Special:** 2 energy, once per turn (Trap Layout costs 3 since 0.6.5 and Quickdraw 1 since Dec 14 2026, `SpecialCost` in `ClassConfig`). **Ultimate:** needs 100 charge, costs no energy, once per turn, spends the whole charge.
- Reaper's High and both of Monarch's abilities have no target and fire as soon as they're selected; the rest wait for an aim or clicks on the board.
- Numbers marked *placeholder* aren't in the design doc.
- **Class outfits (Nov 24 2026):** equipping a class dresses the King in that class's outfit; with no class he's the classic King. Rival Kings in duels wear their class's outfit, and campaign boss Kings wear the class their region unlocks. The Armory has a "Your King" panel beside the abilities showing the King idling in the equipped outfit. Each outfit is drawn once in `art/tools/class_outfits.py` (stills and a preview sheet in `art/skins/pieces/`); `art/tools/build_class_kings.py` maps it onto every King animation frame (squash, stretch, death rubble), sways the cloth (each class's `FABRIC` colors) while rigid items like weapons and hats stay put, and packs both teams into `art/ClassKingAtlas.png` with `ClassKingConfig.luau`. The King keeps his classic cream body, with the class shown through clothing:
  - **Monarch:** royal-red cloak fastened round his neck that wraps round him: the lighter front drapes over his shoulders and sides and ends mid-body with a gold hem, and the darker back hangs lower behind him, just past the top of the base; white ermine collar round the neck (flecks only at the sides); gold chain draped across the chest to a clasp in the front; crown and classic body unchanged.
  - **Hunter:** heavy shaggy fur coat hanging open behind him (down to the top of the base), fur collar behind the shoulders, bone-fang necklace.
  - **Bandit:** gray cloth mask over the lower face (no eyes), layered tattered scarves round the neck and shoulders, dark leather vest with crossed straps, belt with pouches and a pocket knife on his right side drawn at an angle pushing back behind him (shaded brass end cap facing the viewer, wooden handle and crossguard, blade narrowing and darkening as it recedes behind the base; handle outlined dark), ragged cloth flaps hanging from the belt.
  - **Gunslinger:** cowboy hat with the gold crown pinned to the band, red fringed poncho, bandolier of brass rounds, belt and buckle, and a leather holster high on the right hip, just under the poncho, with a revolver in it (outlined dark).
  - **Reaper:** wrapped in a dark cloak from the neck down ending in ragged tendrils, crown and bare head, scythe slung across his back.
  - These are class defaults, not crate skins, so Epic skins still need their own designs.

### Classic (added Dec 25 2026)
The King every new player starts with (`ClassConfig.STARTER`; was Monarch), so they have a move set before their first class unlock. No outfit: he keeps the classic look. Every other class is still open from the start until class unlocks are designed; players who already have a class equipped keep it.
- **Passive [Resolve]:** every hit on the King deals 1 + 5% less damage, to a tenth of a point, but never less than 1 (Nikolas). A Rook's 4 becomes 2.8, a Pawn's 1 stays 1. It counts before shields, and for bleed and burn too (`ClassConfig.ReduceDamage`, called in `MatchClass:HurtKing` and `DamagePiece`).
- **Special [Stomp]:** 2 energy. Attacks an enemy on any of the 8 tiles next to the King for 5 damage; on a kill he takes its tile, like a commanded summon, without using his move. Follows a command's rules (smoke, Guard Pawn shields) and gains his damage upgrades and a teammate's Unyielding. Builds ultimate charge.
- **Ultimate [Castle]:** swaps places with any allied piece on the board, at any distance: summons, the Fallen Knight, teammates' Kings and their pieces. Not barriers, the Altar, Dangerous Payload's cart, downed Kings or Kings in Siege's supply room. Souls and traps on both tiles go off.
- Armory drawings: rendered in Blender from the King and Rook models (`resolve`, `stomp`, `castle` in `art/tools/build_armory_icons.py`), packed by `art/tools/build_classic_icons.py` into their own sheet (`ArmoryArt.CLASSIC_ICONS`).
- The Practice AI gets Resolve but doesn't use Stomp or Castle (it uses no class abilities).

### Monarch (added Nov 24 2026)
- **Passive [Loyalty]:** Queens always cost 4 energy instead of 6 (Dec 22 2026: was only the first each match). Still one active Queen at a time. The Queen summon card always shows the lower cost.
- **Special [Morale]:** every King and piece on your team (teammates' too, in co-op and 2v2; Dec 23 2026) gets a shield of 2 + 20% of their own max health (rounded up; Dec 22 2026: was a flat 2) that soaks up damage before health. It lasts two turns, coming off at the start of your second turn after casting (0.6.5: was your next turn), and shows as a light-blue border on the health bar. Boss Monarchs shield their own King the same way.
- **Ultimate [Unyielding]:** every King and piece on your team (teammates' too, in co-op and 2v2; Dec 23 2026) has their next attack boosted by 50% of its own damage, rounded up (Nikolas, Dec 28 2026: was 50% of the Monarch's shotgun damage for everyone): a Pawn's 1 becomes 2, a Queen's 5 becomes 8. It covers any attack: shots, knife swings, commands and class abilities (not traps or Altars going off). Upgrades are boosted too. Every target of one attack takes the boost, and each unit keeps it until it attacks. A shield symbol with the extra damage ("+3") stays over the unit's health bar until then, on the Monarch boss's pieces too. It also covers commanded attacks and the Fallen Knight's attack. Shot and command damage previews include it. Boss Monarchs in Expedition and Siege use their own Pump (+3) for their King's shots and their pieces.
- Armory drawings: Loyalty is the King's gold crown, Morale a silver heater shield, Unyielding the King's red banner rippling in the wind with his crown on it.

### Reaper
- **Passive [Reap]:** every piece that dies leaves a soul on its tile, allies included (Nov 2026): a black orb in greenish-blue flame with a faint ghost of its piece. Queens leave souls too. Kings end the match, so they never do. When your rival is a Reaper, you see their souls in red flame; your own stay blue.
- **Special [Assimilate]:** pick a soul; it's used up and the king's move this turn uses that piece's movement (Knight jumps, Rook/Bishop/Queen slides, Pawn steps forward). It's a bonus move that doesn't count as the king's movement (and costs no energy), so it works after the king has already moved (Nov 2026); picking the soul goes straight into choosing the move tile (0.7.7). Unused, it expires at the end of the turn. In Siege, its slides and steps pass through Light Barriers (the gates), though he can't stop on one (Dec 14 2026). Souls show as just the soul flame; hovering one names the piece it came from (0.7.7). An enemy unit stepping on a soul scatters it for every Reaper (0.7.7 nerf), except the capture that dropped it; a unit only scatters souls no Reaper on its own team can take.
- **Ultimate [Reaper's High]:** absorb every soul on the board. Heal 2 HP per soul, at most 8 HP per use (Nov 24 2026), and +1 damage per soul on every hit of the next shot. Needs at least one soul.

### Hunter
- **Passive [Collector]:** each enemy death has a 25% chance to give +1 energy, shown as a lightning bolt floating up. *(+1 is a placeholder.)*
- **Special [Trap Layout]:** 3 energy (0.6.5). Place 2 bear traps (Nov 24 2026: was 3) on empty tiles within 2 of the king; click 2 tiles (fewer if there aren't 2 free). Only the player sees them. An enemy that moves or is knocked onto one takes 1 damage (Nov 24 2026: was 3) and is stunned 1 turn. Any move or attack whose line crosses a trap stops on the trap's square and springs it, cancelling the rest of the move or attack, so traps also shield the king and allies. Knights jump over traps they cross and are only caught by landing on one; enemy Kings are affected. The trap clamps shut over the piece, floats up and fades.
- **Ultimate [Hunting Strike]:** aimed and thrown exactly like a Pump shot (Nov 2026: was Double Barrel): same 3-tile cone, range, line of sight and point blank (`HuntingStrike.Weapon`), previewed with the same arc. Every enemy in the hit tiles is stunned for 3 turns and deals no damage; Kings, rival and campaign boss alike, are stunned for 1 turn (Nov 24 2026: boss Kings were immune, duel Kings took 3). A bolas flies to each one and stays wrapped around it while it's stunned. Only throws if it would catch at least one enemy, so the charge isn't wasted. (Replaced the old 5-tile radius in Nov 2026.)

### Gunslinger
- **Passive [Deadly Rounds]** (Nov 2026, replaced Deadeye): no body blocking for any shotgun; blasts pass through every piece. Each target takes -2 damage for every enemy the blast passed through on the way to it (nerfed from -0.5, Nov 2026). Point blank shots go through the adjacent enemy and on in a straight line to max range. Applied to the weapon itself (`ShotgunRules.GetWeapon(name, "Gunslinger")` sets `Pierces`), so the aim preview matches.
- **Special [Quickdraw]** (Dec 14 2026, replaced Fan the Hammer): selecting it pulls out the revolver; deselecting it puts it away for the shotgun (client side, nothing is held on the server).
  - With it out, clicking fires one bullet down a straight line of **4 tiles** (3 until Dec 14), snapped to the 8 chess directions: **1 energy, once per turn** (it's the Special). It **pierces** like Deadly Rounds: 3 damage to the first enemy, -2 for each enemy passed. No miss roll; enemy smoke, Guard Pawn shields and Skirmisher dodges still apply. Quickdraw stays selected after the shot so the cylinder can be seen rolling.
  - The revolver holds **6 bullets**. Pressing **Reload** while Quickdraw is out loads the revolver (1 energy, the Reload action) and keeps it out; the shotgun keeps its own shells.
  - The HUD shows the revolver's icon and its **cylinder** while it's out.
  - **Sounds** (Nikolas's files, `art/sfx/Gunslinger`): `RevolverShot` and `RifleShot` for the two guns; a revolver Reload plays `RevolverCock`, then `RevolverSpin` (the last half second of the clean reload file) while the HUD cylinder spins 2 turns as the bullets drop in.
- **Ultimate [High Noon]** (Dec 14 2026, replaced High Noon's Bounty): selecting it pulls out the Winchester; deselecting puts it away. Selectable with full charge, or with a bullet left.
  - Clicking fires one bullet down a straight line of **5 tiles** (8 directions), **7 damage**, piercing like the revolver: **free, once per turn** (it's the Ultimate).
  - The first shot spends the charge and loads **2 bullets**; the second can be fired on a later turn with no charge. The Winchester can't be reloaded (Reload with it out says so).
  - **Charge cap while loaded (Dec 14 2026):** with both bullets left no charge builds; after the first bullet it builds back to **50**, after the second to 100 (`GunslingerClass:GetChargeCap`).
  - The HUD shows the Winchester and its rounds while it's out. While it has bullets the High Noon button keeps glowing and its cost reads **Equip**, or **Equipped** while it's in his hands.
  - **Slung on his back (Dec 14 2026):** the board King (`class_outfits.gunslinger`) and the supply room King (`outfit_gunslinger` in `build_supply_king.py`) carry the Winchester across the back, barrel over the right shoulder. With High Noon out the board King switches to the `GunslingerDrawn` outfit (no rifle); only on the player's own screen, since the drawn gun is client side. Class King atlas `128274823294144`, supply room sheet `132635413461032`.
  - Not kept in a saved Expedition battle: leaving mid-fight resets the revolver to 6 and empties the Winchester (the charge spent on it isn't refunded).
  - **Art (Dec 14 2026):** the revolver (a Smith & Wesson Model 29) and the Winchester (a case-hardened 1873) are drawn pixel by pixel from Nikolas's photos by `art/tools/build_sidearms.py`. With the revolver out, the HUD shows its **cylinder** in place of the shells: 6 chambers, a shot empties the top one and rolls the next up, and a Reload drops the bullets back in one by one (`client/UI/RevolverCylinder.luau`). The Winchester's bullets show as **rifle rounds** in the shells' row. **Armory drawings (Dec 14 2026):** Quickdraw shows the in-game revolver sprite at 2x (`SPRITES` in `build_armory_art.py`); High Noon is a 3D Winchester, muzzle up to the right, over a red aiming cross (`high_noon` in `build_armory_icons.py`). Armory sheet asset `103947653401012`; every other tile was checked identical to the previous sheet.
  - **Atlas (Dec 14 2026):** `build_atlas.py` had fallen behind the live atlas (no Fallen Bishop, Fallen Rook, Necromancer, Shield or Heal), so `art/tools/extract_atlas_frames.py` cut those finished frames out of the Dec 8 sheet (`art/SpriteAtlas_live_dec8.png`) into `art/frames`, and `build_atlas.py` now takes them as they are (`PREBUILT_SPECIAL`, `EFFECTS` entries with `None`). Its output was checked sprite by sprite (416 sprites) against the live sheet. Atlas asset `127614416890334` (Dec 25 2026: that repack had brought back the Fallen Pawn's eyes, so they were recolored on the live sheet; a repack must keep `FallenPawn` without `add_pawn_eyes`).
  - Not kept in a saved Expedition battle: leaving mid-fight brings him back with the shotgun out, a full revolver and no Winchester (the charge spent on it isn't refunded).

### Bandit

*Shown in game as the Bandit (renamed from Outlaw, Nov 2026). Code still uses the `Outlaw` key and `OutlawClass`, so saved unlocks and loadouts keep working.*
- **Passive [Opportunist]:** +2 damage (Nov 24 2026: was +1) on shotgun hits against an isolated enemy, meaning one with no allied piece (its own King included) within 1 tile.
- **Special [Conceal]:** throw a smoke bomb at any tile up to 3 away; a 3x3 cloud centers there for 1 enemy turn (Nov 2026: was 2). Every enemy attack into it has a 50% chance to hit, rolled separately for each target: piece attacks, knife swings, shotgun blasts and the Gunslinger's revolver and Winchester bullets (Nov 24 2026: enemy pieces used to be unable to attack into it at all). A piece that misses still lunges but deals no damage. Pellets still stop on it. Hovering previews the cloud.
- **Ultimate [Ambush]:** jump the king to any empty tile next to an enemy (`Ambush.MaxEnemyDistance`, 1). Doesn't use the turn's move. (Nov 24 2026: the +2 damage on the next shot was removed.)

### Health Bars

Health bars (pieces, kings, the info card and the Expedition run panel) are plain fills with no dividers (Dec 26 2026), so they stay readable at 100+ health; only the energy bar has them. The board sits above the other HUD panels, so health bars and names over the back row show on top of the King's health card and the top bar.

**Enemy Index** (Armory, Nov 28 2026): a card stays a question mark ("???") until the player has killed that kind of enemy; kills are saved in the profile (`IndexKills`, keyed by Index entry, Kings by the class they fight with) by `MatchClass:RecordKill`. Dev accounts get a **Dev: Show All** button that reveals every entry without touching the profile.

**Info card** (Nov 28 2026): a card under the energy bar (`InfoCardController`) with tabs along its bottom. Enemy: hovering an enemy shows its name, health (and shield), damage (Kings show their shotgun's damage at each range; Sniper Bishops their damage per marked tile) and how it moves. Yours: the King's shotgun damage at each range and every summon's damage, with run bonuses included, plus the summon health and damage bonuses. Surrender (duels only, while surrendering is allowed): the whole card becomes the Surrender button; the tab hides, and the card goes back to Yours, once surrendering isn't allowed. The Duels place's HUD doesn't have the card yet.

## Story Mode

The old Campaign becomes Story Mode. Its card on the Singleplayer screen is locked ("Coming Soon") until the story is written.

## Expedition (Nov 27 2026)

A replayable roguelike run, separate from Story Mode. Spec: the Expedition design doc pasted Nov 27 2026. Tuning lives in `ExpeditionConfig`, rules in `ExpeditionRules`, map generation in `ExpeditionMap`, the server in `ExpeditionService`, armies in `Expedition/EncounterRules`, the screen in `ExpeditionController`, art ids in `ExpeditionArt`.

### Structure

- Three Acts. When a run starts, one region is rolled from each Act's pool: Act I **King's Throne** or **Thorned Forest**, Act II **Cliffside** or **Outskirts**, Act III **Gravehollow**. More regions are added by putting them in a pool.
- Each Act is a branching map laid out like the old Campaign map: 4 lanes with a node on every one of 10 layers (40 nodes) plus the Boss. Each node links straight up, 40% of the time also into a neighboring lane, and 35% of those branches replace the straight link when the node above still has another way in. Routes never cross (Dec 1 2026): two neighboring lanes can't branch into each other on the same layer. At least 3 links join the two middle lanes so the map never splits down the middle. Every lane ends at the Act's Boss. The map is built from a seed kept in the run, so the server, the client and a restored checkpoint all get the same map.
- One node per layer; only nodes linked from the current one can be entered. Skipped nodes stay behind.
- Generation weights: Battle 25, Mystery 45 (the spec's 20% Regional is folded in), Elite 15, Shop 10, Rest 5. Layer 1 is always Battle. Rest Sites and Elites never sit next to their own kind on a route. Every Act gets at least one Rest Site and one Shop.
- **Regional Encounters are Mysteries** (Nov 27 2026): there is no separate Regional node. A Mystery node rolls from the universal Mysteries plus the current region's Regional Encounters not yet met this run, so those can only appear in their own region. Mystery nodes show only the "?" badge; the encounter is rolled on entry and kept in the run so it can't be rerolled.
- Beating the Boss opens the next Act. Beating Act III completes the Expedition. 33 encounters including the 3 Bosses.

### The Map Screen

- Portrait paper map in a scroll frame that opens at the bottom (layer 1) and follows the King up. The legend is a paper slip on the right, the run panel (health, Silver, upgrades, Artifacts, pouch, Abandon) on the left, the node info and Fight/Enter button under the legend. The run panel shows the King's portrait beside his health and a bar with one segment per max health, Silver on its own highlighted row, then a Shotgun row (the equipped shotgun's icon and its damage at each tile of range with the run's bonus included, the bonus shown after it) and a Summons row (a Pawn icon with the run's summon health and damage bonuses), the other upgrades on one wrapped line, the run's 5 Artifact slots, and the pouch. Battles show their Gold, Silver and XP rewards as icons on the play card. Currency icons are Nikolas's paintings (`art/expedition/currency_icons_source.png`), cut by `art/tools/build_currency_icons.py`.
- Every map and the legend sit on Nikolas's painted parchment (`art/expedition/parchment_source.png`, cut by `art/tools/build_parchment.py`). On the map it's a tall sheet (the page with its middle stretch repeated) that scrolls with the routes: a run opens on the bottom of the paper, and the top edge only comes into view when scrolled up to the Boss. About 40% of the sheet shows at once. Every region uses the same plain parchment with no border trim (Dec 1 2026; the old Blender trims from `art/tools/build_expedition_art.py` are no longer used). Each region also has its own ink and route color (Gravehollow's walked route is a ghostly green); all Expedition text uses the game font (Nov 28 2026).
- Encounter badges are Nikolas's painted pixel badges (`art/expedition/encounter_badges_source.png`), cut and packed by `art/tools/build_encounter_badges.py` into `encounter_badges.png`: crossed sword and shotgun (Battle), Queen with laurels (Elite), King between banners (Boss), question mark in mist (Mystery), market stall (Shop), campfire camp (Rest). Visited nodes are dimmed with a check. Routes (Dec 1 2026): the walked route is solid in the region's ink, routes the King can still reach are dashed with clear badges, everything out of reach fades back, and hovering a node lights every route from the King through it to the Boss. (The earlier single-ink Blender icons are kept in `art/expedition/expedition_encounter_icons.*` but unused.)

### Progression Inside a Run

- **Silver** is the run's currency for every purchase. Battles pay Silver (Battle 15, Elite 30, Boss 50, encounter fights 10) and Treasure Hunts pay 5–60. It carries between Acts and is lost when the run ends.
- **Gold and XP** collect in the pouch (Battle 100/50, Elite 200/100, Boss 500/250, encounter fights 100/50, other encounters 25 XP, Rest 20 XP; x1 / x1.5 / x2 by Act) and are only paid out when Act III is beaten. Abandoning forfeits them.
- **Upgrades** last for the run only and never touch Campaign, PvP or the profile: King max health, shotgun damage, ammo capacity (Gun Maintenance), summon health and damage, starting Ultimate charge, heal after battles, max energy.
- **Artifacts:** up to 5, no duplicates. Elites drop one, Shops sell them for Silver. Holding 5, a new one replaces a chosen slot or is left behind. Elites, Shops and the Haunted Mansion's chest only give normal Artifacts; Cursed Dolls only come from Minsky's Market. See Artifacts below.

### Health, Checkpoints and Failure

- King health (current and max) carries between every encounter and Act.
- **Rest Sites** (Normal only) save a checkpoint just before the choice: Rest (heal 70% of missing health; the Fallen Knight heals the same share) or Gun Maintenance (+1 ammo capacity, +2 on the Double Barrel). Dying restores the last checkpoint: same maps, same encounters, same Shop stock, and the Rest choice can be made again. Dying before any checkpoint ends the run.
- **Battles** lost: Normal restores the checkpoint; Elite Expeditions end the run.
- **Encounter penalties** that kill the King follow the same defeat rules.
- Leaving mid-run saves it exactly where the player left.

### Enemies

- Point budgets: Act starting allocation 6 / 12 / 18 (Elite mode +5: 11 / 17 / 23). Normal Battle = allocation, Elite = +6. Bosses have no budget, they bring their own army. Winning a Normal or Elite Battle raises the allocation by 3; encounter fights use it without raising it. A new Act resets it to that Act's start.
- Costs: Pawn 1, Knight 3, Bishop 3, Rook 5, Queen 9, King 0, Necromancer 7, Regent 4, Guard Pawn 2, Archer Bishop 3, Scout Pawn 2, Grave Knight 5, Prowler Rook 5, Skirmisher Pawn 2, Sharpshooter Knight 5, Dynamiter Pawn 3. Elites always field one Queen (her 9 comes out of the budget). 2 points are kept for Pawns, Knights/Bishops/Rooks (and Necromancers in Gravehollow) spend most of the rest with Rooks likelier as the budget grows, then Pawns fill (max 5). Max 1 Queen, 2 Necromancers, 2 Regents, 5 Guard Pawns, 3 Archer Bishops, 3 Scout Pawns, 2 Grave Knights, 2 Prowler Rooks, 5 Skirmisher Pawns, 3 Sharpshooter Knights, 3 Dynamiter Pawns. Region pools add: King's Throne Regents and Guard Pawns, Thorned Forest Archer Bishops and Scout Pawns, Cliffside Prowler Rooks and Skirmisher Pawns, Outskirts Sharpshooter Knights and Dynamiter Pawns, Gravehollow Necromancers and Grave Knights. Bishops (Archers included) alternate square colors.
- Enemies spawn on rows 7–10 (the back of the 10×10 board).
- Armies with a King are beaten by killing the King, armies without one by clearing every enemy piece.
- **Act scaling** (Patch 0.6.6, `ExpeditionConfig.Scaling`): health +20% in Act II and +40% in Act III over base, rounded up; damage +1 in Act II and +2 in Act III for every scaled piece, Pawns included. **Boss fights scale on their own (Dec 28 2026, `Scaling.BossHealthByAct`, `BossDamageByAct`):** the boss's and his whole army's health is 100% / 150% / 200% and damage 100% / 125% / 150% by Act, regional pieces included (boss health 35 / 53 / 70 solo). Regional pieces (Regent, Guard Pawn, Archer Bishop, Scout Pawn, Prowler Rook, Skirmisher Pawn, Sharpshooter Knight, Dynamiter Pawn, Grave Knight) keep the stats in their spec and aren't scaled. The Necromancer and Fallen Knight keep their own stats. Player summons don't scale with Acts. Promoted pawns take the Act's stats for their new piece.
- **Boss Kings** (since 0.10.0, Dec 25 2026) are the Boss Events bosses, fought like in Boss Rush: King's Throne Monarch, Thorned Forest Hunter, Cliffside Bandit, Outskirts Gunslinger, Gravehollow Reaper. Own army only, 10x10 board, his health +100% of the solo value and everything else +25% per extra player, plus the Act's scaling (`ExpeditionBoss.luau`).
- **Regional AI:** every region uses the same AI with its own directive multipliers and risk tolerance (`ExpeditionConfig.Regions[...].AIWeights` / `Risk`): King's Throne defends and avoids bad trades, Thorned Forest weights position (blocking escape tiles) and teamwork, Cliffside position and advance (confinement), Outskirts attack with low risk aversion, Gravehollow defends its Necromancers and trades freely.

### Necromancer (Gravehollow)

Rook variant: 12 health, 3 damage, 7 points, Rook movement. Before planning, a Necromancer whose raise is ready spends its action raising the most valuable fallen ally within 3 tiles onto its free death tile at half its max health (rounded up), with its Act-scaled damage; the raised piece can't act until the next enemy turn. 3-turn cooldown, 2 raises each. Can't raise Kings, Queens or Necromancers; a piece is raised once per battle; raised pieces drop no Reaper souls. The AI keeps it back (high Evade) and walks it toward fallen allies while a raise is ready. Its sprite (Nov 28 2026) is the Rook recolored deep purple with a lavender outline, a staff with a green orb slung across its back (`art/tools/build_atlas.py` `SPECIAL`, `add_staff`); before that it was the Rook tinted green.

### Regent (King's Throne, Patch 0.6.6, reworked Dec 8 2026)

Knight variant: 7 health, 4 damage, 4 points, Knight movement (jumps traps like a Knight), King's Throne only. **Rally is his action:** at the start of each enemy turn (after Necromancers raise), a Regent with any ally in the 3×3 around him rallies them instead of attacking: each gets a 1-health shield until the next enemy turn and +1 damage (`PieceConfig.Regent`). A rallying Regent can still move. Rallies don't stack between Regents, and last turn's rally wears off before the next. With no ally near, he attacks like a Knight. AI weights favour Teamwork and Position (`AIConfig.Weights.Regent`).

- **Min and max 2 per army** (Dec 8 2026, `Enemies.MinCount`): King's Throne armies buy their Regents before anything else, as many as the budget allows; when the points only cover one, that army has one.
- **Each Regent covers half the board** (Dec 8 2026): the first spawns on the left half, the second on the right (`EncounterRules`), and each keeps to the half he started in (`piece.HomeLeft`; the AI takes `AIConfig.REGENT_HALF_PENALTY` off a move per tile it ends outside his half).

### Guard Pawn (King's Throne, Dec 8 2026)

Pawn variant: 4 health, 1 damage, 2 points, Pawn movement, max 5 per army.

- **Body Shield:** always raised toward the player (the way it marches). Since Dec 14 2026 (all modes) the shield has **4 health** (`PieceConfig.GuardPawn.SHIELD`) instead of being unbreakable. Hits from any tile in front of it (straight or diagonal) go into the shield: shotgun blasts, the Gunslinger's revolver and Winchester bullets, commanded pieces' attacks and the Fallen Knight's. The hit that breaks it is absorbed whole (no spill-over), and a hit on the shield leaves no bleed, burn, slug effect or knockback. Once it's at 0, front hits land as normal. Hits from the sides (same row) or from behind always land. Effects that don't come from a direction (bleed, burn, traps) aren't blocked (`PieceRules.IsShieldBlocked`, `MatchClass:DamagePiece`'s `fromRow`). Its health shows as a thinner blue bar (no ticks) just above the pawn's health bar, and it's kept in saved battles. When it breaks (Dec 23 2026) the shield cracks, bursts and crumbles to dust as the hit lands (the `GuardBreak` effect), and the pawn is drawn without it from then on (`GuardPawnBare`).
- **Wall:** Guard Pawns join an army 3 at a time the first time they're picked (`Enemies.GroupSize`), then the wall grows to 5 before anything else is bought, also using the points held back for Pawns, and every Guard Pawn in an army spawns side by side in one row, as far forward as there's room. In an Ambush they surround the King individually.
- The AI knows its front is safe (`AIBoard.GetKingDamage`), and the damage preview shows nothing for a blocked hit.
- Promotes like a normal Pawn on the player's back row (the shield goes with it).

### Archer Bishop (Thorned Forest, Dec 8 2026)

Bishop variant: 5 health, 3 damage, 3 points, Bishop movement and attacks, max 3 per army.

- **Snipe:** instead of attacking or moving, fires an arrow along any straight or diagonal line (like a Queen) at the first unit within 4 tiles, for its own damage (`PieceConfig.ArcherBishop`). Smoke, Stealth Cloth and the like stop it as they stop any enemy attack. 3-turn cooldown (fires on turn N, next on N+4). Drawn as a single shot from its tile with a "Snipe" callout.
- The AI likes to sit 3–4 tiles from the player's King (`AIConfig.PREFERRED_RANGE`), and hurt Archers lose slide range like Bishops.

### Scout Pawn (Thorned Forest, Dec 8 2026)

Pawn variant: 3 health, 1 damage, 2 points, Pawn movement, max 3 per army.

- **Bush Traps:** at the start of the enemy turn (before planning), a ready Scout hides a spike trap on a free tile within 2 tiles of itself, the one closest to the player's King (`PieceConfig.ScoutPawn`). Laying it doesn't use up the Scout's turn. Every other turn (lays on N, next on N+2). At most 3 traps out per Scout (Dec 8 2026); a dead Scout's traps stay on the board.
- Traps are invisible. Any white unit stepping on one, the King or a summon (Dec 8 2026), takes 1 damage and breaks it. Enemy pieces don't set them off. Traps are saved with the battle when the player leaves.
- Promotes like a normal Pawn (the trap ability goes with it).

### Regional Piece Art (Dec 8 2026)

Every regional piece is drawn in its region's colors (body, shade, detail and outline), with a pixel prop, by `art/tools/build_regional_atlas.py` onto its own sheet, `art/SpriteAtlasRegional.png` (the main atlas is at Roblox's 1024 px limit), with its layout in the generated `RegionalSpriteConfig`. The same sheet holds the dynamite and explosion effects. Until its `ASSET_ID` is set, pieces fall back to their tinted stand-ins in the same region colors (`PieceConfig.SpriteStandIns`).

| Region | Colors | Pieces and props |
|---|---|---|
| King's Throne | Royal red, gold trim | Regent (gold crown), Guard Pawn (steel kite shield with a red cross) |
| Thorned Forest | Moss green | Archer Bishop (longbow on his back), Scout Pawn (leaf tuft) |
| Cliffside | Slate blue-grey | Prowler Rook (dark face mask, pale eyes), Skirmisher Pawn (red headband) |
| Outskirts | Dusty desert tan | Sharpshooter Knight (cowboy hat), Dynamiter Pawn (bundle of lit dynamite) |
| Gravehollow | Deep purple (the Necromancer's) | Grave Knight (ghostly grasping hand over his shoulder) |

### Grave Knight (Gravehollow, Dec 8 2026)

Knight variant: 10 health, 4 damage, 5 points, Knight movement and attacks (jumps traps), max 2 per army. Fights beside the Necromancer.

- **Death's Grasp:** at the start of the enemy turn (before planning), a ready Grave Knight grabs the nearest King exactly 2 tiles away and drags him in a straight line until he's next to the Knight, stopping early at anything in the way (pieces, walls, tiles a Regional Encounter keeps the King off); it can't pull through pieces. No damage. It only grabs when another enemy piece could strike the tile the King lands on, and the grab is the Knight's whole turn (`PieceConfig.GraveKnight`). 3-turn cooldown. The rest of the army plans after the drag, around where the King landed. Traps on the landing tile go off.
- The AI keeps it close to its allies (`AIConfig.Weights.GraveKnight`, high Teamwork).

### Prowler Rook (Cliffside, Dec 8 2026)

Rook variant: 5 health, 5 damage, 5 points, Rook movement and attacks, max 2 per army.

- **Stealth:** a ready Prowler vanishes at the start of the enemy turn, for 2 of the player's turns, then stays visible for 2 turns before the next Stealth (`PieceConfig.ProwlerRook`). Attacking reveals him early.
- While hidden the player can't see him: no sprite, health bar or hover card, and aim previews and highlights treat his tile as empty (`PieceController.GetAt`). The server still knows where he is, so a shot or command into his tile hits him, and each hit makes him shine through for a moment before fading out again. A killing hit brings him back to die.

### Skirmisher Pawn (Cliffside, Dec 8 2026)

Pawn variant: 3 health, 2 damage, 2 points, max 5 per army. Moves and attacks on any of the 3 tiles in front of it (straight ahead or either forward diagonal).

- **Dodge:** each time a shot from the King's gun would hit it (shotgun blasts and the Gunslinger's revolver and Winchester; not the knife), 40% chance to sidestep it and take nothing. After a successful dodge it can't dodge for 2 turns (`PieceConfig.SkirmisherPawn`).
- Promotes on the player's back row and keeps its Dodge (`piece.HasDodge`).

### Sharpshooter Knight (Outskirts, Dec 8 2026)

Knight variant: 5 health, 3 damage, 5 points, Knight movement and attacks (jumps traps), max 3 per army.

- **Shots Fired:** instead of attacking like a Knight, fires its revolver at the first unit along any straight or diagonal line within 3 tiles, for its own damage, with no cooldown (`PieceConfig.SharpshooterKnight`). Works like the Archer's Snipe: it's the whole turn.

### Dynamiter Pawn (Outskirts, Dec 8 2026)

Pawn variant: 3 health, 3 damage, 3 points, Pawn movement and attacks, max 3 per army.

- **Fire in the Hole!:** with a King within 4 tiles, throws 2 lit dynamites onto random free tiles within 1 of him, and a quarter of the time one lands right on his tile. Throwing is the Pawn's whole turn; 2-turn cooldown (`PieceConfig.DynamiterPawn`).
- The sticks go off at the start of the next enemy turn: every white unit within 1 tile of a stick (its 3×3) takes 3 damage, twice if caught by both. The Bandit's smoke keeps it out like any enemy attack.
- Until then their blast areas are tinted red on the board, and the King can't step into a blast area from outside one (he can always step out of one). Lit dynamite is saved with the battle.

### Artifacts (Patch 0.6.6)

Tuning, prices and rarities live in `ExpeditionConfig.Artifacts.Pool`. In-fight effects are in `MatchClass` (`--ARTIFACTS--`), run effects in `ExpeditionService` / `ExpeditionRules`.

| Artifact | Effect |
|---|---|
| Enchanted Bead | +1 energy at the start of each combat. |
| Horn Flute | Command any number of times a turn (each still costs energy). |
| Guardian Token | When a hit would kill the King, he gains a 7-health shield first (it lasts until broken). Recharges after 3 Battles or Elites won. |
| Guardian Totem | When a hit would still kill him, the King is set to 50% of his max health and gets +1 energy next turn. Shatters after one use. |
| Handcrafted Scope | Shotgun +1 range, spread narrowed so it's 1 tile narrower at max range (never below 10°; Dec 1 2026, was 14° narrower). |
| Calvary Drape | Summon any number of times a turn. |
| Bandolier | +1 ammo. |
| Magic Emblem | 2-health shield at the start of each combat, lasting across turns until broken. |
| Stealth Cloth | A kill by the King's own weapons hides him until his next turn: enemies can't attack or shoot him. Summons' kills don't count. |
| King's Pillow | Rest heals 85% of missing health (70% + 15%). |
| Bellowing Trumpet | Commands cost 1 energy per 5 tiles (Dec 1 2026, was 3; normally 2), minimum 1. |
| Badge of Honor | A player Pawn reaching the last row opens a box under it with Knight and Bishop portraits; the player picks one (full health). It waits until picked. |
| Winged Boots | Two moves per turn, each paying its cost. |
| Silver Horseshoe | +25% Silver earned (rounded down). |
| Golden Toad | +10% Gold earned (rounded down). |
| Pristine Pocket Watch | +1 energy on turns 3, 6, 9… of each combat. |
| Royal Blood Vial | +3 max health and +3 health when picked up. |
| Worn Cleats | First move each turn costs 0 (Dec 29 2026, was each combat). |
| Silver Stock | First shot each turn costs 0. |
| Golden Stock | Two shots per turn, each paying its cost (with the Silver Stock, only the first is free). |

**Rarities (Dec 29 2026):** like Siege, set by the Artifact's price, at lower prices. Each Shop slot, Elite drop and Haunted Mansion chest rolls a rarity, then a random Artifact in it. Held ones are out of the roll, and a rarity with nothing left is skipped. Cursed Dolls have no rarity.

| Rarity | Silver | Chance | Artifacts |
|---|---|---|---|
| Common | under 60 | 50% | Bandolier (40), King's Pillow (40), Golden Toad (40), Enchanted Bead (50), Magic Emblem (50), Silver Horseshoe (50), Pristine Pocket Watch (50), Royal Blood Vial (50) |
| Rare | 60-79 | 30% | Silver Stock (60), Worn Cleats (60), Bellowing Trumpet (60), Badge of Honor (60), Guardian Token (70) |
| Epic | 80-99 | 12% | Handcrafted Scope (80), Winged Boots (80), Stealth Cloth (85) |
| Legendary | 100+ | 8% | Guardian Totem (100), Golden Stock (100), Cavalry Drape (120), Horn Flute (120) |

Minsky's Cursed Dolls (`Cursed = true`): **Double Edged** (the King takes +1 from every enemy hit; +1 to his shotgun hits per blast and to summons' damage), **Straw** (a hit on the King or a summon is split across allies, at least 2 each; the one hit always takes a share, then players' Kings (his own, then co-op teammates' in random order), then his summons at random; the Fallen Knight is left out), **Gluttonous** (+1 max health and health every 3 kills by the player's side, Necromancer-raised pieces excluded; all healing (Rest, Treatment, after-battle, Reaper's High) is cut to 25%, rounded down), **Shackled** (moving costs 2 energy, Worn Cleats' free move still free; +2 shotgun damage). **Flame** (Dec 1 2026: shotgun pellets apply Burn, 1 damage at the start of each of the target's next 2 turns, ticking with bleeds; a new burn restarts it. Each blast adds 1 Heat up to 4; at 4 the gun won't fire (knife swings still work), and a Reload with any Heat clears it all instead of loading). **Puppeteer** (Dec 1 2026: every Command costs 1 energy, beating the Trumpet; summons deal 1 less damage, never below 1). Icons: `art/expedition/artifacts/ArtifactIcons.png` (`ExpeditionArt.ARTIFACT_ICONS`, built by `art/tools/build_artifacts.py`), shown in the run panel slots, the replace prompt, the Shop cards and the HUD info card.

### Shop (Patch 0.6.6)

3 random Artifacts the run doesn't hold, bought with Silver; stock is rolled once per node and kept in the run. 20% of Shops are **Minsky's Market** (`Shop.MINSKY_CHANCE`, kept in `run.MinskyShops`), which stock only Cursed Dolls; the panel's title reads "Minsky's Market".

### Universal Mystery Encounters

Rolled on entry, never the same one twice in a row (`ExpeditionConfig.Mystery`):
- **Wandering Gunsmith:** 50 Silver for +1 damage to the King's shots (fall-off included) and abilities, or leave.
- **Ambush:** either Fight (the current allocation, with the King surrounded in the middle of the board, no damage) or Break Through (take 3 damage and move on; not offered if it would kill the King).
- **Queen's Altar:** Blood Offering (-4 health, +2 max health), Royal Sacrifice (-6 health, +2 damage to the King's shots and abilities), or leave. Neither can kill.
- **Treasure Hunt:** 10×10 dig site, 5 digs, each uncovers 3×3. Each region has its own ground strung out by a survey grid (`art/tools/build_treasure_board.py`); each dig leaves a crater over its whole 3×3 (clipped at the board's edge), and the chest is shown when the hunt ends. Over the board the cursor becomes a Blender-drawn shovel (`art/tools/build_shovel.py`) and the 3×3 it would dig lights up. Silver 60/50/40/30/20 by dig, 5 if never found.
- **Abandoned Barracks:** Reinforced Armor (+1 max health for summoned pieces) or Weapons Training (+1 damage for summoned pieces).
- **Wandering Doctor:** Treatment (heal to full) or Vitality (+2 max health, +2 health). Art: an armless Rook in a soft coat stands by the desk with a mortar floating in front of his middle, as if he were holding it, grinding on its own (`art/tools/build_doctor.py`).
- **Statue of a Holy Rook:** Blessing of Power (start battles with 25 Ultimate charge, -2 max health) or Blessing of Vitality (heal 2 after each battle, -1 max energy), or leave.
- **Gambler:** exactly three options: Wager 50 Gold (from the pouch), Wager 50 Silver, or Walk Away. A wager is a 50/50 to double it or lose it; each needs 50 of that currency.

Holy Rook, Dangerous Payload, Deadman Walking and Haunted Mansion use Nikolas's paintings (`art/campaign/mystery/HolyRook.png`, `DangerousPayload.png`, `DeadmanWalking.png`, `HauntedMansion.png`); Gambler uses Nikolas's painting (`art/campaign/mystery/Gambler.png`, dice and coins on a table). Choice buttons sit low on the screen (y 0.80) with the King's health at the top right (clear of Roblox's top bar).

**Mystery art spec** (Nov 28 2026): every Mystery background is pixelated by `art/tools/build_mystery_art.py` to the same 418×235 grid (4 source pixels per cell, saved at 2x; lightened from 6 on Nov 28 2026) in one shared 64-color palette (`art/campaign/mystery/MysteryPalette.png`), and the Gunsmith and Doctor animations and the Fallen Knight's eye are snapped to the same cell size. New Mystery art goes through the same script.

### Regional Encounters (rolled from the Mystery pool, only in their region)

- **Gravehollow — Fallen Knight:** fight him (10 health, King + Knight movement, his 3 points out of the allocation) and a supporting army bought with the rest: Pawns, Knights, Fallen Bishops and Fallen Rooks (Nov 28 2026; no Kings or Queens; +2 health, +1 damage on top of Act scaling). Fallen Pawns, Bishops and Rooks have their normal piece's stats +2 health and +1 damage (the army bonus isn't added again on top), and a normal piece's points, movement and AI; and wear the Fallen Knight's teal recolor and aura (`art/tools/build_atlas.py` `SPECIAL`), or keep walking. Win and he joins as a companion for the rest of the run: starts right of the King, acts on his own, health carries over, gone for good if he dies (unless a checkpoint brings him back).
- **Regional Encounters with their own board** (Nov 28 2026) each have a module in `src/server/Expedition/Encounters/` that `MatchClass` runs through `match.Rules` (walls, King-only zones, allowed summons, a hook at the start of each enemy turn, and their own win/fail check). The client draws their board with `TerrainController`. Tuning lives in `ExpeditionConfig.Exclusives`. Winning pays the encounter-fight reward and never raises the allocation.
- **Cliffside — Deadman Walking:** starts as soon as it's entered (after its rules panel). The King can only stand on the 2-wide path (columns E–F); everything else is cliff (pieces can still cross it, but summons can only be placed on the path). Two Sniper Bishops sit on the board's edges, one in column A and one in column J, each on a random row from 3–8 (never the same row), rolled every fight. Each sniper is ringed in its own color (orange, violet) and its marks share that color, so the player can see which sniper will shoot which tile; a stunned sniper's ring turns gray. Marks draw under the pieces. They can't be hurt, don't move, and don't act through the normal AI. Every enemy turn each sniper marks 2 path tiles (red): the first sniper always marks the King's tile plus one near it, the second marks rows ahead. The marks are shot at the start of the next enemy turn for 3 damage to whatever white unit stands there. At least one tile the King can reach is always left unmarked. About a third of volleys (`PIN_CHANCE` 0.35, never two in a row, never while the King is on row 1) **pin him down** instead: the first sniper marks both tiles of his row and the second both tiles of the row ahead, with a "Pinned Down!" callout, so he has to step back or stun a sniper with a summoned Rook or Queen to keep moving. Only Rooks and Queens can be summoned. A summoned piece commanded onto a sniper stuns it for 1 turn instead of damaging it, which cancels its pending marks and its next aim. Reaching row 10 wins; the King dying is a normal defeat.
- **Outskirts — Dangerous Payload:** Escort the Payload, or Abandon it for -100 pouch Gold (`LEAVE_GOLD`, never below 0; Nov 28 2026). The payload (30 HP, can't be commanded) starts on E1 with the King beside it on D1, and rolls one row up its track at the start of every second enemy turn (`ROLL_TURNS`), giving the player time to reposition. Anything standing in front of it holds it up until its next roll. It's delivered on the roll after it reaches row 10 (20 turns if it's never blocked). The army is only Rooks and Bishops, bought with the allocation, and they all hunt the payload: it's their top target, they move to tiles where they can hit it, and they ignore their own risk. Every 3 enemy turns (3, 6, 9 and so on) a new wave of Rooks and Bishops worth half the allocation arrives on the back rows, however many are still alive (they start acting the turn after). Delivering wins; losing the payload **fails** the encounter (no reward and no after-battle heal, but the run continues); the King dying is a normal defeat.
- **Gravehollow — Haunted Mansion:** Enter the Mansion or keep walking. A fixed 10×10 maze (`HauntedMansion.LAYOUT`) of walls that block every unit. The King starts on A1, the exit is J10, and he can't squeeze diagonally between two walls. Everything more than 2 tiles from the King is pitch dark (pieces there are hidden); the exit always glows. **Ghosts** (4 HP, 3 damage) move and attack up to 2 tiles in a straight line, passing through walls and pieces. **Zombies** (8 HP, 4 damage) move and attack 1 tile like a King, but only every other turn. Neither scales with Acts. Chests: two of Gold (+50 pouch Gold each) and one Artifact (an Artifact, or 30 Silver while none are left to find). They're picked up by stepping on them and only paid out if the King reaches the exit.

### Elite Expedition

Same structure, +5 to every Act's starting allocation, Rest Sites keep their choices but save no checkpoint, and any defeat ends the run (upgrades, Artifacts, companion and pouch are lost). Chosen when starting a run.

### Co-op Expedition (Nov 29 2026)

Up to 4 players run one Expedition together. Lobby, votes and party state live in `ExpeditionParty`; the run flow is in `ExpeditionService` (every step works on a group: one solo player, or every party member); tuning is in `ExpeditionConfig.Coop`.

- **Lobby:** the Multiplayer screen's **Expedition** card makes a party (`PartyView`). The host invites players in the same server (an invite pop-up like duel challenges), picks Normal or Elite, and starts once at least 2 players are in (`Coop.MIN_PLAYERS`). Starting takes every member to the Expedition map.
- **Party invites (Dec 22 2026):** anyone in the server can be invited, even in a single player game or another party, unless they're in a multiplayer game (a duel, co-op Siege, or a co-op Expedition, between its fights too), which shows as Busy. The invite pops up anywhere else and names the party ("Siege Party", "Expedition Party", "2v2 Party"). Accepting leaves whatever they were in, the same as leaving it themselves (a solo Expedition is saved), and opens the party screen. If the party has already started or is full, nothing is left. The player lists show the party each player is in. 2v2 invites still need level 10; 1v1 challenges still can't reach a player in a match.
- **Shared and personal:** the map, Act, path, open encounter, allocation and the Fallen Knight are shared (kept on the lead run and copied to everyone). Each player keeps their own Silver, pouch (Gold and XP paid to them on completing Act III), health, upgrades, Artifacts, Shop stock and Treasure Hunts. A co-op run is never saved: leaving the party (Leave Party on the map, or leaving the server) drops your share, and the rest play on, sized for who's left.
- **Votes (Nov 29 2026):** only the next map node and Mysteries that can end in a fight (`Coop.VOTED_ENCOUNTERS`: Ambush, Fallen Knight, Deadman Walking, Dangerous Payload, Haunted Mansion) are voted on: fight, or walk away / Break Through. The result applies to everyone (Break Through can only be voted when it kills no one). Votes can be changed until decided. Once someone votes, the others have 30 seconds (`VOTE_TIME`); then the most votes wins, and ties are a coin flip. The map's party bar shows everyone's vote and the time left.
- **Own choices:** everything else each player does for themselves: their own Rest Site pick (and checkpoint), their own Shop (own stock, own Minsky roll), their own Treasure Hunt dig site, and their own choice at the Gunsmith, Altar, Barracks, Doctor, Holy Rook and Gambler. Once a player is done they wait. The party bar lists who is still choosing, and the node closes once everyone has finished (or left). The Fallen Knight rests once per Rest Site. Elites drop an Artifact for each player; Haunted Mansion chests pay every player.
- **Fights:** one board, team turns. Every King is a board piece, and the enemies move once every King still standing has ended his turn. The board grows by 2 per extra player (12×12, 14×14, 16×16), enemy tiles shift with it (back 4 rows, Boss Queen/King in the middle of the back row, Ambush centre), and the Kings start side by side in the middle of the back row. The AI plays against the weakest King still standing; the other Kings are targets like any white piece.
- **Budgets:** every enemy budget (start, battle growth, Elite and Boss) is multiplied by party size and rounded half up: 1× / 1.75× / 2.5× / 3.25×, so Act starts are 6/11/15/20, 12/21/30/39 and 18/32/45/59.
- **Fallen Kings:** a King who falls is out for the rest of that fight (his summons stay where they are). If the party wins (or a Regional Encounter fails with Kings still standing), he's revived at 50% max health (`REVIVE_HEALTH`), rounded up. If every King falls, Normal parties go back to the last Rest Site together (only if everyone has a checkpoint); otherwise the run ends for everyone.
- **Regional Encounters stretched:** Deadman Walking gives each King his own 2-wide lane, with one more sniper than there are Kings. Snipers are dealt out between the Kings, and every King still standing must reach the far row. Dangerous Payload rolls up the middle column with the Kings alternating on either side of it. The Haunted Mansion's maze is scaled up to the bigger board (wider halls, same layout). Every King lights the dark around him, and the first King to reach the exit wins for the party.

### Developer Tools

Patch 0.6.6: `ExpeditionRemote` `DevArtifact <name>` grants any Artifact (`Clear` empties the slots), and the Dev Encounters list has **Minsky's Market**.

Dev accounts can send `ExpeditionRemote` `DevEncounter <name>` (pins the next Mystery roll, Regional Encounters included), `DevOpen <name>` (opens that encounter right away on the next available node) and `DevAct <1-3>` (jumps to an Act's map) for testing. The Expedition screen has a dev-only **Dev Encounters** button listing every encounter (Battle, Elite, every region's Boss, each Mystery, each Regional Encounter with its region, Rest Site, Shop); clicking one sends `DevOpen`, which opens it right away on the run's next node (dropping anything left open there), and battles use the run's current region and allocation. Picking a Boss (Dec 24 2026) first moves the run to the start of that region's map with its Act's starting allocation, and heals the King to full. It also has a dev-only **Dev Maps** button: it shows any region's map from a fresh random seed without touching the real run (◀ ▶ change region, New Map rerolls, Exit returns to the run). Nodes can be inspected but not entered.

### Progression

- Gold buys shotguns. XP raises the account level. Each level needs 100 more XP than the last: 100 for level 2, 200 for level 3, and so on (`ProgressionRules.GetExpToLevel`).
- **Multiplayer is open to everyone** (Nov 29 2026, level 5 lock removed). Only Duels inside it are level locked.
- **Duels unlock at level 10** (`ProgressionConfig.DUELS_UNLOCK_LEVEL`, 4,500 total XP), checked on the server. Below that the Duels card shows "Duels [Lv 10]" and can't be opened.
- Every class is unlocked from the start (Nov 27 2026; they used to come from beating Campaign Kings).
- **Dev panel:** a Developer button on the main menu, shown only to the accounts in `DevConfig.USER_IDS` (Snoothe3rd). It can unlock everything (all shotguns, classes and the Multiplayer unlock level), add 1000 Gold, or reset the profile. The server checks the account on every request.
- Saved in a DataStore (`PlayerProfile_v1`): gold, XP, owned shotguns, unlocked classes, the Expedition in progress, equipped loadout, settings and keybinds. If the profile can't load (e.g. Studio API access off), a temporary profile is used and never saved.

## Multiplayer (PvP Duels)

Unlocks at level 10 (the Multiplayer screen itself has no level lock). Uses the same rules as the campaign (`MatchClass`), with two human sides instead of the AI.

- **Screens:** Multiplayer opens on a **Duels** card (room for more multiplayer modes beside it). Duels opens two cards: **Queue** (searches in place, click again to cancel; pairs the two players who have waited longest) and **Challenge** (the player list on its own screen). Back steps out one screen at a time. Card drawings come from `art/tools/build_armory_icons.py` (sheet in `ArmoryArt`).
- **Practice** (the last card on the **Singleplayer** screen, after Campaign and Siege; no level needed): Choose Difficulty picks the AI rating (500–2500 in steps of 500, `DuelConfig.PRACTICE_RATINGS`) and the AI king's shotgun and class. It's a normal duel (coin flip for White, 5:00 clock) against `PracticeAIService`, with no rewards.
- **Practice mode cards** (Dec 14 2026, patch 0.9.5): Practice opens on three cards like Singleplayer's (`PracticeView.Modes` in the Studio UI): **1v1 AI** (Duels drawing) and **Sandbox** (Practice drawing) open their setup panel (the Mode picker is gone), and **Base Builder** (Siege drawing) starts straight away. Back steps from a panel to the cards, then out of Practice. Base Builder is locked on phones and tablets like Siege.
- **Practice Base Builder** (Dec 14 2026): a solo Siege match with the player's loadout (`SiegeService.CreateBuilderMatch`, `SiegeRules.new(true)`, `StartMatch "SiegeBuilder"`). The board starts empty; Build Mode's stock holds the standard layout's barriers (16 Heavy, 4 Light) to place, move and remove on his half. It stays in the opening intermission: no Ready, no waves, no Silver, respawns or base card, no rewards. Nothing is saved; leaving through the Menu ends it.
- **Practice Sandbox** (0.7.8): Practice's Mode picker switches between 1v1 AI and Sandbox. Sandbox uses the player's pick of any shotgun and class (owned or not), starting on the Classic King, on a normal board with no enemies. Tools beside the board: Place Piece (enemies: any AI piece incl. Kings, the 5 bosses (Dec 30 2026: dummies with their look, 35 health and bleed resistance, one of each at a time), Fallen pieces, Necromancer, Regent, Ghost, Zombie; allies: Pawn–Queen, commandable), Remove Piece (no soul, no charge), Set Health (Dec 30 2026: any piece's or your King's, 1 to 999, typed or stepped by 5; going over the max raises the max), Move King (any empty tile, no move spent, no traps), Refill (full energy, ammo, health and ultimate, every action ready again). Enemies are dummies that never act (enemy turn is the usual timed wait); no clock, no rewards, it never ends until the player leaves through the Menu. Actions are unlimited in Sandbox: no energy is spent, no action is used up, moves are unlimited and the ultimate stays charged (ammo is still spent, Reload is free). The hovered tile previews the picked tool (light for Place/Move King on an empty tile, red over a piece for Remove).
- **Practice AI (simple for now):** each turn it moves the king to the tile with the best shot (or toward your King), then shoots; with no shot it attacks with a piece if it can. It reloads when empty, saves energy for a randomly picked piece and summons it near its king, and uses spare energy to push a piece forward. The rating is its chance of picking a worse move (`AIConfig.Ratings`). It doesn't use class specials or ultimates yet. Smarter player techniques get added over time.
- **Challenges:** a challenge shows the target an Accept/Decline popup on any menu screen for 30 seconds (`DuelConfig.CHALLENGE_TIMEOUT`). Players already in a match show as Busy.
- **Setup:** kings only, no starting pieces. A coin flip picks White, who moves first from E1; Black starts on the mirrored tile (F10). Each player brings their equipped shotgun and class.
- **View:** the server turns the board 180° for Black, so both players see themselves at the bottom as White.
- **Chess clock:** 5:00 per player (`DuelConfig.CLOCK`), running only on that player's turn. Shown next to End Turn.
- **Winning:** kill the enemy King, or the enemy's clock reaches 0. Leaving the match (Back to Menu or quitting) forfeits.
- **Kings on the board:** in duels each king is a target for the other side's shots, commands, traps, bleed and stuns. Kings still can't be knocked back. Hunting Strike's bolas stun the rival King in duels (campaign boss Kings are immune). **A stunned King skips its whole turn:** it shows as "Stunned - Turn Skipped" for a moment (`MatchConfig.STUN_SKIP_TIME`), its clock doesn't run, and play passes on. A King that walks into a trap loses the rest of that turn and the whole next one; bolas (3 turns) skip three.
- **Stuns** count the stunned piece's own turns, not including the turn it was stunned on, and wear off at the end of the last one. Smoke protects its owner's units from the other player's shots and commands.
- **Rewards (placeholder):** win 150 Gold + 100 XP, loss 50 Gold + 30 XP, forfeit nothing (`DuelConfig`).

## Visual Style

- Board effects (stun stars, command arrow) are built and rendered in Blender by `art/tools/build_effects.py` (run with `art/ShotgunChessSprites.blend` open), then packed into the sprite atlas by `art/tools/build_atlas.py` as `SpriteConfig.Effects`.

- Palette: `#332A35` (panels), `#9C574B` (borders, dark tiles), `#D49A77` (secondary text, light tiles), `#F1D4AC` (highlights), `#E9E3D6` (text). Derived shades: `#271F29` and `#1E1820` for backgrounds, `#C8644F` for warnings and enemy text, `#4A3D48` for empty bars.
- Font: Grenze Gotisch Bold, the closest built-in Roblox font to the logo lettering (Roblox can't load custom fonts). UI text is Title Case because blackletter is hard to read in all caps.
- The menu uses the logo image (`CampaignArt.LOGO`) instead of text.
- Hovering a main menu button opens a gold ribbon behind its label from the middle outward and turns the label dark. The ribbon is built in Blender by `art/tools/build_ribbon.py`; `art/tools/build_menu_art.py` outlines it and generates the CRT textures. Asset ids live in `MenuArt`.

## Pieces

| Piece  | Health | Attack Damage |
|--------|--------|---------------|
| King   | 15     | —             |
| Pawn   | 3      | 1             |
| Bishop | 5      | 2             |
| Knight | 5      | 2             |
| Rook   | 7      | 2             |
| Queen  | 9      | 4             |

### Low-Health Movement (enemy AI)
Hurt enemy Rooks, Bishops, Queens and Necromancers lose movement range so the player isn't chasing them across the board (`AIConfig.LOW_HEALTH_RANGE`). Applies to AI-controlled pieces only (singleplayer and Practice); the player's summons and human rivals' pieces keep full range. Pawns, Knights and Kings are unaffected.

| Health | Max slide |
|---|---|
| Above 66% | Full |
| 34–66% | 3 tiles |
| 33% or less | 1 tile |

Moves only — attacks still reach the first piece down a line at any distance. Stacks with the evade cap (`AIConfig.SLIDE_CAP`); the shorter cap wins.

## Settings

- **CRT filter** (on by default): scanlines, a vignette and a soft band rolling down the screen, drawn over every screen. Toggled with the CRT Filter button in Settings (main menu and pause menu) and saved in the profile (`Settings.CRT`, defaults in `SettingsConfig`).

## Controls

Default keybinds, rebindable in **Settings** and saved in the profile (`Keybinds`, only the actions moved off their default key):

| Action | Key |
|---|---|
| Fire shotgun | 1 |
| Special | E |
| Ultimate | 3 |
| Summon | 4 |
| Command | 5 |
| Reload | R |
| End turn | X |

Right click toggles a shotgun's alt mode while aiming.

## Removed Mechanics

- **Enemy Active/Passive cycle** — enemies act every turn instead (Nov 2026).

- **Interrupt Cards / defensive interrupts** — discarded entirely (Nov 2026).

## Shop

One scrolling page (`ShopController`, prices in `ShopConfig`), top to bottom:

1. **Featured Skins** (placeholder) and **Skin Crates** (see Skins). Featured skins will get boosted crate rates.
2. **Shotguns** — bought with gold (see Shotguns).
3. **Gold** (Robux): 1,000 for 50, 10,000 for 400, 50,000 for 1,400 ("Best Value!!!", tag pulses), 100,000 for 3,000.
4. **Boosts** (Robux): 2x Gold or 2x XP, 50 Robux for 1 hour of **play time** each (only counts down while in a server, either place). Buying again adds another hour. Doubles what's earned from campaign payouts (applied when the pouch pays out) and duel rewards; bought gold is never doubled.
5. **Donations** (Robux): 500, 1,000, 1,500, 2,000. Grant nothing.

Robux items are Developer Products (ids in `ShopConfig`, icons in `art/shop`). `PurchaseService` grants each purchase once: the purchase id is saved with the profile before the receipt is marked granted, and both places take receipts.

### Early Access gamepass (Dec 27 2026)

399 Robux, on a card in the Shop, under the 2x boosts. New classes and modes are locked behind it; everything out at launch stays free, and locked ones open to everyone when Nikolas decides.

- **Testers:** everyone with a saved profile from before it existed has it for free (`Tester` in the profile).
- **Locking something:** add its name to `CLASSES` or `MODES` in `EarlyAccessConfig`. Classes and Boss Events are wired; any other new mode needs a `CanPlayMode` check where the server starts it.
- **Co-op:** only the host needs it for a locked mode. A locked class needs it whoever's hosting.
- **Locked now:** the Ronin class.
- **Purchases:** `EarlyAccessService` unlocks only once Roblox confirms the pass is owned, since a client can fake a finished purchase.
- **Gifting (Dec 29 2026):** the Gift button on the Shop card picks a player in the same server who doesn't have access. It's a developer product at the pass's price (`ShopConfig.GiftPass`), with regional pricing off. The receiver keeps access for good, but Roblox won't list the pass in their inventory. `GiftService` saves who it's for before the purchase opens, and gifts are kept in their own data store, so one still arrives if either player leaves. The dev panel can also gift the pass for free to a player in the same server.

### Gold Economy (Nov 22 2026)

First clear of each region, from the real maps (low end: lanes heavy on Mysteries; high end: battle lanes with good Treasure Hunts):

| Region | Gold |
|---|---|
| King's Training | 525–1,275 |
| Hunter Forest | 1,200–2,150 |
| Cliffside | 1,875–3,025 |
| Outskirts | 2,550–3,900 |
| Gravehollow | 3,225–4,775 |
| **Campaign** | **~9,400–15,100** |

- Afterwards: replays pay 20% (~950 per Gravehollow run), duels 150 per win / 50 per loss.
- All four buyable shotguns cost 30,000; a full first clear buys about 2. The rest is ~17 Gravehollow replays or ~107 duel wins.
- Gold per Robux: 20 (1k pack), 25 (10k), 35.7 (50k, best value), 33.3 (100k). One shotgun ≈ 350–425 Robux at the base rate; the whole campaign's gold ≈ 730 Robux.

## Skins

Cosmetic only: skins never change stats, hitboxes or timings, and don't depend on class. Equipped in the Armory's Skins tab (Guns / Gameboards). Config in `SkinConfig`, crate rolls on the server in `CrateService`.

| Rarity | Boards | Guns |
|---|---|---|
| Common | Plain recolors, no extra detail | Plain recolors |
| Rare | Richer palettes and pairings, thin accent border on every tile | Distinctive finishes and materials, or detailed artwork and engravings |
| Epic | Detailed themed redesigns, mostly static | Unique look, visual effects and firing sound: Blood Moon |
| Legendary | Animated | Unique models and custom animations, sounds and effects: Clockwork |

- **Crates are separate rolls** (Dec 25 2026): each crate has its own `Odds` in `SkinConfig.Crates` and only drops skins of its own kind. A crate without `Odds` stays closed.
- **Gameboard Crate** odds: Common 80%, Rare 15%, Epic 4.5%, Legendary 0.5%. A rarity with no skins drops the next one down. 1,000 Gold or 10 for 8,000.
- **Gun Skin Crate** (open since Dec 26 2026): the same odds and prices as boards, but its own roll. There is no Uncommon tier (Nikolas, Dec 26 2026).
- **King Skin Crate** (was Piece Skin Crate) says Coming Soon. King skins will be variants of the classes' looks.
- **Duplicates** refund 10% of the gold paid for that crate (100 from a single, 80 each from a 10-pack). No pity system for now.
- **Board skins:** Classic (default, owned by everyone, never drops). Common: Crimson, Azure, Onyx, Moss. Rare: Black & Gold, Ivory & Crimson, Royal Buckshot (Shotgun King-inspired palette). Epic: Ruined Chessboard (cracked stone slabs), Abandoned Castle.
- Epic boards are one 192x192 pixel image of the whole board (16 px per tile), rendered by `art/tools/build_board_skins.py` into `art/skins/boards`, so cracks and rubble run across tiles.
- **Gun skins, Collection I** (Dec 25 2026): one equipped skin covers every shotgun. The original look is the default. The Gunslinger's revolver and Winchester aren't skinned.
  - Common: Crimson, Azure, Onyx, Moss, Violet, Ember. Rare: Battleworn, Gilded, Jade, Porcelain, Dragon Etching, Sovereign.
- **Blood Moon** (Epic, Dec 26 2026): blackened steel, crimson furniture, a crescent on the receiver and glowing moon phases down the barrel, on the original gun shapes and with the original animations (custom ones are for Legendaries).
  - Firing: crimson muzzle flash with a pale center, crimson tracers, red sparks where pellets stop, its own sound, and wispy crimson barrel smoke for 1–1.5 seconds after every blast. Knife Shotty swings have none of it.
  - The smoke is only looks: it's drawn on each player's screen, under the pieces and marks, and has nothing to do with stealth or the Bandit's smoke.
- **Clockwork** (Legendary, Dec 26 2026, first version; being reviewed piece by piece): a brass and blackened steel machine with walnut furniture and gear-shaped slugs, drawn as about 20 loose parts per gun that code moves (`MechGunClass`). The parts and both poses come from `art/tools/build_clockwork.py`, which writes `ClockworkConfig`. Grips and muzzles match the original guns.
  - **HUD dial** (Nikolas, Dec 26 2026): with Clockwork equipped, a half dial replaces the shells on the game HUD (`AmmoDial`): marks for the shells, red at empty, the exact count in a window underneath. It never grows: with a bigger magazine (Siege) each shot just moves the needle less. Any moving-part skin can have one by giving its config a `HudDial`. The Gunslinger's sidearms still show their own rounds.
  - **Dial on the gun:** the needle shows ammo out of max ammo, red at empty. Your own follows the HUD's count; other Kings' come from the server (`KingAmmo`).
  - **Reload** (second pass, Dec 26 2026): the locks pop and hold a beat, the barrels and stock slam in, and the box turns upright on the screen so the dial can be read. The crank turns once per shell with the needle climbing alongside it, the box squeezes, bursts open, locks and lets off steam. About 1.4 seconds for one shell, plus a turn of the crank for each one more. It's only looks: the shells are in at once, and a shot in the middle slams the gun back together. Timings are at the top of `MechGunClass`.
  - **Firing:** gears kick round, the piston cycles, steam hisses out of the vents puff after puff; golden flash, hot sparks that fall and cool, and small gears flying at the head of each pellet's streak, which ricochet off whatever they hit (looks only). Two gears turn slowly at rest, silently.
  - **Preview:** hovering or tapping it in the Armory plays the reload.
  - **Sounds** (Nikolas's files, Dec 26 2026, cut into `art/sfx/GunSkins`): the shot; the reload (`Click`, `Crank`, `Lock`) from the cranking gears mixed with the air blast: a puff under each crank, and the full blast on the clunk as it locks, so `Steam` is left out; the quieter `Vent` after a shot is the air blast alone. The crank is heard once per turn, in place of the pump.
- **Moving-part skins** set `Rig` to a config like `ClockworkConfig`; the rest of the system is shared.
- **Firing effects** are a skin's `Effects` in `SkinConfig`, every part optional (flash, tracer, impact, smoke, `FireSound`); what's left out stays plain. Drawn by `GunEffects` from one white sheet (`art/tools/build_gun_effects.py`) that each skin tints. At most 36 puffs and 48 sparks play at once.
  - Painted over the guns' own sprites by `art/tools/build_gun_skins.py` into `art/skins/guns`, so shapes never change. The engraved Rares and Blood Moon are painted at 4x detail. `GunSkins` finds a skin's art; a skin's `Guns` table overrides it for one gun.
  - Everyone in a match sees each King's gun skin (`KingClass.GunSkin`, taken from the player as the fight begins). AI Kings use the default.
- Each player sees their own equipped board, in the campaign and in duels.

## Open Design Decisions

Not yet specified in the design doc. Do not implement guesses without confirming.

- Fusion rules and cost
- Starting energy (prototype uses 0)
- Class placeholders: Collector energy amount, trap placement range, Deadeye cone/range numbers, what counts as an "isolated" piece
- Enemy King shotgun ammo, and whether bosses use their class abilities
- Regional King and Queen boss abilities (the class abilities now exist for them to use)
- Expedition: Artifact prices (placeholders) and Shop stock size, the Flame Doll's tuning (Burn and Heat numbers), Regent sprite, whether Rally stacks between Regents (it doesn't for now), King's Throne and Thorned Forest Regional Encounters, the Regional Encounter assumptions listed in the Expedition section (sniper patterns, payload waves, Ghost/Zombie stats, the Mansion layout and its chest rewards, failure penalties), how often Treasure Hunts find Artifacts, Silver amounts (placeholders), whether Elite Expedition needs unlocking, whether Rest heals the Fallen Knight (currently the same 70%)
- Act I regional pieces (Dec 8 2026), built with these assumptions:
  - **Guard Pawn walls are rare early:** two Regents (8) plus a 3-Pawn wall (6) need about 16 points, so walls show up from mid Act I and in Elites, nearly always at the full 5. A shot fired from the same row counts as from the side.
  - **Archer Snipe** replaces both its attack and its move that turn, and hits the first unit in the line (it can't shoot past one).
  - **Scout traps:** placed within 2 tiles of the Scout, closest to the player's King; laying one is free (the Scout still moves or attacks); enemy pieces never set them off.
  - Guard and Scout Pawns promote like normal Pawns, losing their ability.
- Act II and III regional pieces (Dec 8 2026), built with these assumptions:
  - **No Act scaling:** their spec numbers are used as they are in Act II and III, like the Necromancer and Regent. Normal Act II Rooks (9 health, 5 damage) outlast a Prowler (5, 5).
  - **Grave Knight** only grabs when another enemy could strike where the King lands, deals no damage, and sits that turn out.
  - **Prowler:** goes back into Stealth whenever it's ready (2 turns hidden, 2 visible). The player bumping into his tile with a step does nothing.
  - **Dynamiter:** throws only with a King within 4 tiles; the blast only hurts white units (the King and summons), and a unit in both blasts is hit twice; it explodes even on a King hidden by the Stealth Cloth.
- Exact ranges/arcs for Double Barrel and Long Barrel
- Duel reward amounts and ranked play; whether bolas should skip 3 King turns or fewer
- Duels with two Outlaws show only the most recent smoke cloud on each screen
- Skins: how much featured skins boost crate rates, King skins (class variants) and their crate's odds

## Prototype Test Setup

- Five black dummy pieces (Pawn E3, Knight G3, Bishop C4, Rook I4, Queen F5) with their normal health. They don't act. Configured in `MatchConfig.TEST_DUMMIES`.
