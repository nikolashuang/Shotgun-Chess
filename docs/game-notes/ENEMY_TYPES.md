# Shotgun Chess: Different Enemy Types

> Copy of the **Different Enemy Types** tab of the Google Doc "Shotgun Chess Game Notes", corrected to match the game (v0.9.8 plus the Dec 22 2026 code changes).

Points are what a piece costs an army's budget. In Expedition, regular and Fallen pieces grow each Act: +20% health and +1 damage in Act II, +40% health and +2 damage in Act III (health rounded up; Kings gain health only). The Fallen Knight, the regional pieces and the encounter pieces keep the stats below.

## Regular pieces

**Pawn**
- 3 health, 1 damage, 1 point
- Promotes on the player's back row: Knight 40%, Bishop 40%, Rook 20%
- So do Guard, Scout, Dynamiter and Skirmisher Pawns. Fallen Pawns never promote

**Knight**
- 5 health, 3 damage, 3 points

**Bishop**
- 5 health, 3 damage, 3 points
- Armies alternate Bishop square colors

**Rook**
- 7 health, 4 damage, 5 points

**Queen**
- 9 health, 5 damage, 9 points
- Max 1 in Expedition, only in Elites and Bosses, where she's always fielded
- Siege's Elite waves add 1, or 2 from wave 40

**King**
- 50 health as a boss (50, 60, 70 by Act in Expedition; 50, 78, 108, 138... in Siege), 0 points
- Bosses only; fights with the region's class and a Pump

## Regional pieces

**Regent Knight (King's Throne)**
- 7 health, 4 damage, 4 points, Knight movement (jumps traps)
- 2 per army, or 1 when the budget only covers one. Siege has no minimum
- Rally: at the start of each enemy turn, if any ally is in the 3x3 around him, he gives them a 1-health shield and +1 damage until the next enemy turn instead of attacking. He can still move. Rallies don't stack
- With no ally near, he attacks like a Knight
- Each Regent covers his own half of the board

**Guard Pawn (King's Throne)**
- 4 health, 1 damage, 2 points, Pawn movement
- Max 5 per army
- Body Shield: a 4-health shield facing the player. It takes every hit from in front, and the hit that breaks it is absorbed whole. Once broken, front hits land as normal. Hits from the side or behind always land
- They join an army as a wall of 3 side by side, then grow to 5 before anything else is bought

**Archer Bishop (Thorned Forest)**
- 5 health, 3 damage, 3 points, Bishop movement
- Max 3 per army
- Snipe: fires an arrow in any direction (like a Queen) at the first unit within 4 tiles, instead of attacking
- 3-turn cooldown
- Attacks like a normal Bishop otherwise

**Scout Pawn (Thorned Forest)**
- 3 health, 1 damage, 2 points, Pawn movement
- Max 3 per army
- Bush Traps: hides a spike trap within 2 tiles of himself, as close to the King as he can. It deals 1 damage to the King or summon that steps on it
- Maximum of 3 traps out per Scout
- Traps disappear once touched
- Every other turn, and it doesn't use up his turn

**Prowler Rook (Cliffside)**
- 5 health, 5 damage, 5 points, Rook movement
- Max 2 per army
- Stealth: invisible for two of the player's turns. He can still be hit
- 2-turn cooldown
- Attacks like a normal Rook, and is revealed when he does

**Skirmisher Pawn (Cliffside)**
- 3 health, 2 damage, 2 points
- Max 5 per army
- Moves and attacks on any of the 3 tiles in front of him
- Dodge: 40% chance to sidestep a shot from the King's guns and take no damage (not the knife)
- 2-turn cooldown after a dodge
- Keeps the Dodge if he promotes

**Sharpshooter Knight (Outskirts)**
- 5 health, 3 damage, 5 points, Knight movement
- Max 3 per army
- Shots Fired: fires a revolver up to 3 tiles, aimed like a Queen, with no cooldown
- Each turn he either attacks like a Knight or fires

**Dynamiter Pawn (Outskirts)**
- 3 health, 3 damage, 3 points, Pawn movement
- Max 3 per army
- Fire in the Hole!: with a King within 4 tiles, throws 2 lit dynamites on tiles next to him. A quarter of the time one lands on his own tile
- They explode at the start of the next enemy turn, each hitting a 3x3 for 3 damage
- The King can't step into a marked area, only out of one
- 2-turn cooldown

**Necromancer Rook (Gravehollow)**
- 12 health, 3 damage, 7 points, Rook movement
- Max 2 per army
- Raise: uses his action to raise the most valuable fallen ally within 3 tiles at 50% max health (rounded up)
- 3-turn cooldown, 2 raises each
- Can't raise Kings, Queens or Necromancers; each piece can only be raised once per battle

**Grave Knight (Gravehollow)**
- 10 health, 4 damage, 5 points, Knight movement
- Max 2 per army
- Death's Grasp: grabs a King within 3 tiles and drags him in a straight line until he's next to the Knight. He can't be pulled through pieces
- Only used when another enemy could hit the tile he lands on. It's the Knight's whole turn
- 3-turn cooldown
- Follows other pieces to set it up

## Encounter pieces

**Fallen Knight (Gravehollow encounter)**
- 12 health, 5 damage, 3 points
- King + Knight movement
- Joins the player as a companion if beaten

**Fallen Pawn**
- 5 health, 2 damage, 1 point (7 health, 4 damage in Gravehollow)
- King + Pawn movement

**Fallen Bishop**
- 7 health, 4 damage, 3 points (10 health, 6 damage in Gravehollow)
- King + Bishop movement

**Fallen Rook**
- 9 health, 5 damage, 5 points (13 health, 7 damage in Gravehollow)
- King + Rook movement

**Sniper Bishop (Cliffside, Deadman Walking)**
- Can't be damaged and never moves
- Marks up to 2 path tiles each enemy turn, then fires on them the next enemy turn for 3 damage
- A summoned piece commanded onto it stuns it for 1 turn

**Ghost (Gravehollow, Haunted Mansion)**
- 4 health, 3 damage
- Moves and attacks up to 2 tiles in a straight line, passing through walls and pieces

**Zombie (Gravehollow, Haunted Mansion)**
- 8 health, 4 damage
- Moves and attacks 1 tile like a King, but only every other turn
