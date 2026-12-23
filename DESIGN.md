# Project Grid: Design Document

Handover document for the developer of the first prototype.
Engine: Godot 4.7 (project already set up in this directory). Reference mockup: `screenshot.png`.

## How to read this document

Every rule carries one of two labels:

- **[Decided]** The designers have settled this. Implement it as written.
- **[Default]** Not settled. This is a suggested starting value so the prototype can be
  built. The developer may choose differently.

Two overriding requirements:

1. **Nothing is locked in.** The purpose of the prototype is to iterate once we can play
   it. Every number, every pattern, every enemy parameter and every [Default] rule should
   be changeable without rewriting code, ideally from data files or Godot resources.
2. **Modularity is crucial.** We will change existing features and add new ones (abilities,
   enemy types, tile types, effects, rules) many times. A modular structure matters more
   than polish or completeness. See section 11.

**Art is bare-bones on purpose.** Plain coloured boxes on a grid, as in `screenshot.png`,
are entirely sufficient: a blue square for the player, red squares for enemies, black
walls, and so on. Spend no time on sprites, animation or sound.

## 1. Concept

A turn-based game on a 2D grid. The player moves one tile per step with the arrow keys.
There are no ability buttons: abilities fire automatically when the player's recent moves
complete a specific movement pattern. Enemies and projectiles advance once per player step
(lock-step time).

One room is one stage. The long-term frame is a rogue-like made of such rooms, with ability
pickups and upgrades between and inside them. **The proof of concept (PoC) is a single
room.**

## 2. Scope of the PoC

In scope:
- One hand-built room, roughly as in the mockup (16x16 tiles, walls, an exit area, about
  six enemies).
- Player movement, the pattern system, two starting abilities.
- Two enemy types (chaser, shooter). A third "boss" type if time allows.
- Projectiles, health, win and lose states, restart.
- Fog of war and enemy activation range.
- The two pickup tiles, in simplified form.
- Hazard and slow terrain, in simplified form.

Out of scope for now: multiple rooms, procedural generation, meta progression, any art
beyond coloured boxes, sound, menus beyond restart.

## 3. Win and lose

- **[Decided]** The player wins the room by **reaching the exit or by killing all enemies**.
- **[Decided]** The player loses when their health reaches zero.
- **[Decided]** In a simultaneous kill the player gets the advantage (see section 5).

### 3.1 Runs (2026-12-12)

First step towards the systems overview of session 3 (2026-11-29): rooms are played one after
the other as a **run**.

- **[Decided]** Winning a room no longer ends the game: Enter leads into the next room. R
  starts a new run in room 1. Losing a room ends the run.
- **[Decided]** Health, abilities (with their upgrades) and moves carry over from room to
  room. Everything else (enemies, pickups, turn counter, move history) belongs to the room.
- **[Default]** No healing between rooms; healing is meant to come from end of room rewards.
- **[Default]** A run is 3 rooms long (`rooms_per_run`, 0 = endless). Until there are more
  rooms, every room of a run is `room_01`; a random pick from several fixed rooms is next on
  the TODO list.

### 3.2 Items and inventory (2026-12-12)

- **[Decided]** Items are data like abilities: one `.tres` per item in `data/items` with a
  name, a rarity and a list of effects (`ItemEffect`). A new effect kind is one new script.
- **[Decided]** The player keeps items for the whole run (inventory in `RunState`). A new run
  starts without items.
- **[Decided]** Items use the same rarities as weapons (`data/rarities`, see 16), so
  rewards of every kind roll on the same tiers.
- Passive effects for now:
  - **Max health**: more maximum health; the new points arrive filled.
  - **Shield**: each shield point blocks one point of damage before health.
    **[Decided] (2026-12-13):** shield (also called armor) can never be recovered: once
    used it is gone, and what is left carries over to the next room. An item gives it
    either once (Plated Armor) or at the start of every room, adding up (Buckler).
- Placeholder items: Heart Charm (common, +1 max health), Buckler (rare, +1 shield at the
  start of every room), Giant's Heart (legendary, +3 max health). They stay in the pool next
  to the first real items (3.5).
- Active items and consumables: see 3.4.

### 3.4 Active items and consumables (2026-12-12)

Decided by Jakob on 2026-12-12 (session interview):

- **[Decided]** Items come in three kinds (`ItemDef.kind`): **passive** (work on their own),
  **active** (used by the player, then a cooldown) and **consumable** (used once, then gone).
- **[Decided]** Using an item is **free**: it costs no move and the world does not react.
  Rule switch `item_use_costs_a_move` turns it into a step without moving (like a pass) to
  compare; the move history is untouched either way, so patterns are neither completed nor
  broken.
- **[Decided]** Items can be used at any time during the player's turn (before, between or
  after the moves), not during the enemy phase or while a choice is open.
- **[Decided]** Input: **F** uses the active item, **1-3** the consumables (while a choice is
  open the number keys pick instead). Clicking an item in the status column uses it too.
- **[Decided]** Slots: **1 active item, 3 consumables**, passive items unlimited (rule
  switches `active_item_slots`, `consumable_slots`). A new item beyond that opens a choice:
  give up one of the old ones or leave the new one behind.
- **[Decided]** Cooldowns are counted in **turns** and reset at the start of every room.
  Cooldown N: used in turn 1, ready again in turn N + 1.
- **[Decided]** Active items and consumables come from the end of room rewards, rolled with
  rarity like passive items. Pickups inside rooms may follow later.
- **[Decided]** "Restart room" puts back **everything** as it was when the player entered the
  room: enemies, tiles, health, upgrades and the whole inventory, except the item used for
  it.
- **[Decided]** Teleport moves the player to a random free tile (walkable, no tile effect,
  no unit, no projectile).
- Placeholder content:

| Item | Kind | Rarity | Effect |
|---|---|---|---|
| Shockwave Amulet | active, every 4 turns | Rare | 1 damage to every enemy next to you (diagonals too) |
| Thunder Horn | active, every 6 turns | Rare | stuns every enemy within 2 tiles for 2 turns |
| Healing Potion | consumable | Common | restores 2 health (not at full health) |
| Bomb | consumable | Rare | 2 damage to every enemy within 2 tiles |
| Teleport Scroll | consumable | Common | teleports you to a random free tile |
| Hourglass | consumable | Legendary | restarts the room as you entered it |

### 3.5 The first item pool (2026-12-13)

Decided by the designers on 2026-12-13. Players of every class can be offered
these nine (`data/items`). All are passive items.

- **[Decided]** Permanent items (passive and active) are **unique**: one the player already
  has is not offered again. Consumables can be offered again.
- **[Decided]** Everything an item does shows in the log ("Shiny Sneakers: 1 extra step
  this turn").

| Item | Rarity | Effect |
|---|---|---|
| Glasses | Common | +6 vision range; walls block sight as before |
| Walking Stick | Common | every 40 steps: heal 1 |
| Breakfast | Common | +1 max health, filled |
| Plated Armor | Common | +4 shield, once |
| Jar of Snails | Common | trail that stuns enemies walking along it |
| Four Leaf Clover | Rare | the next reward offer rolls one rarity higher (counter 1, then 0) |
| Shiny Sneakers | Rare | 10% chance each turn to start with an extra step |
| Wide Cloak | Rare | enemies notice you 2 tiles later |
| Vikings Amulet | Legendary | a kill refreshes your moves |

Details:
- **Glasses:** the activation range of enemies stays capped by the vision radius (section
  8), so with Glasses enemies still notice the player at 5.
- **Walking Stick:** every move counts as one step, whatever kind it is (a diagonal step, a
  knight jump, one move into slow terrain); standing still and teleporting do not. The count
  carries over from room to room. A heal at full health is lost and the count starts over.
  The status column shows the count (e.g. 23/40).
- **Plated Armor:** see Shield in 3.2. Damage it takes keeps the room flawless, and the
  Hourglass puts it back as it was when the player entered the room.
- **Jar of Snails:** every tile the player steps off becomes trail. A tile left in turn N
  lasts through the enemy phases of turns N, N+1 and N+2. An enemy that walks from one trail
  tile onto another is stunned for one turn (skips its next action). A tile is not used up
  by a stun. Trail tiles show as a green tint.
- **Four Leaf Clover:** every roll of the next reward offer (both items and the weapon) lands
  one rarity tier higher than it would have. If that tier has nothing left, the next higher;
  only if no higher tier has anything left, a lower one. Legendary stays legendary. The
  clover stays in the inventory with a counter that starts at 1 and drops to 0 with that
  offer; at 0 it does nothing more (and, as a permanent item, is not offered again).
- **Shiny Sneakers:** rolled at the start of every turn, the first turn of a room included.
  The status column shows the moves of the turn ("move 1/3").
- **Wide Cloak:** activation range 5 becomes 3. An enemy the player damages wakes up anyway
  (switch `damage_activates_enemies`).
- **Vikings Amulet:** every kill counts, separately, whatever caused it (an ability, a knife,
  an item). The first kill of a turn refills the moves to as many as the turn started with
  (two, or three after the Sneakers; a kill on the last move gives two more). Every further
  kill in the same turn gives +1 move. It stays one turn: the enemies act once, after the
  last move; cooldowns count it once; Back Off! sees one turn.
  **[Decided] (2026-12-23):** kills in the enemy phase (a parry, the Bag of Dice, a hazard)
  count too; their moves are added to the next turn. **[Default]** By the same rule as
  above: +2 (a full refresh) for the first kill of the turn, +1 for every further one. A
  turn that starts with more moves this way also refreshes to that number.

### 3.6 Fighter items (2026-12-23)

Decided by the designers on 2026-12-23.

- **[Decided]** An item can belong to classes (`classes` in `data/items`, class ids; empty =
  everyone). It is only offered to players who have one of them, in the same roll as the
  shared items. Once owned, it stays and keeps working, whatever classes the player has.
- **[Decided]** Every ability is **melee or ranged** (`melee`, a tick on the ability).
  Ranged: Nova, Piercing Shot, Back Off!, Knife Throw, Arcane Bolt and Volley. All others
  are melee, Spear Throw included. The tick says nothing about the reach. Damage from used
  items (Bomb, Shockwave Amulet) is not melee.

| Item | Rarity | Effect |
|---|---|---|
| Spinach | Common | melee hits deal +1 damage |
| Momentum | Common | while the whole turn goes in one direction, melee hits deal +1 damage per move after the first |
| Close Combat Manual | Rare | 50% chance to parry attacks from the 8 tiles around you; the attacker takes the damage |
| Bag of Dice | Rare | the first enemy each turn to walk away from beside you takes 2 damage |
| Fighting Spirit | Legendary | you can't drop from above 1 health to 0 within one turn; at 1 health x2 damage, and the first hit each turn is ignored |

Details:
- **Order of damage bonuses:** all multiplications come before all additions. A Spear Throw
  (1) at 1 health with all three items deals 1 x 2 + 1 (Spinach) + 1 (Momentum) = 4. The log
  lists what the items added.
- **Spinach:** +1 on every enemy the hit damages. Parry and dice damage are melee, so it
  counts for them too.
- **Momentum:** the second move in the same direction gives +1, a third (Shiny Sneakers,
  Vikings Amulet) +2, and so on. Any other move ends it for that turn. Diagonal steps build
  momentum like ordinary ones; standing still and knight jumps never do, not even several
  in a row. **[Default]** Only moves to a neighbouring tile count, so a longer custom move
  from the sandbox builds none. Parry and dice damage get the bonus as well.
- **Close Combat Manual:** everything but projectiles and terrain can be parried: the
  chaser's hit, its strike after a step, the boss slam. The player ignores the hit (no
  health, no shield lost) and the attacker takes its full damage as melee damage.
- **Bag of Dice:** the enemy has to walk from one of the 8 tiles around the player to a tile
  outside them. Once per turn, as melee damage. The player walking away does not count. With
  the current enemies, which all walk toward the player, this almost never happens.
- **Fighting Spirit:** works before the shield, so an ignored hit costs no shield. At 1
  health it doubles all damage by the player: abilities, knives, items, parry and dice.
  **[Default]** On a big hit it also comes first: with 2 health and 1 shield, a slam for 2 is
  cut to 1, which the shield takes. **[Default]** A parried hit does not use up the ignored
  hit of that turn. Damage from terrain counts as a hit.

### 3.3 End of room rewards (2026-12-12)

- **[Decided]** After every cleared room except the last of a run, the player picks one
  reward before going on. Losing a room gives nothing.
- **[Decided]** Each item slot of the offer rolls **like a weapon roll** (see 16): first a
  rarity by its weight in `data/rarities`, then an item of that rarity from the pool (every
  item in `data/items`). Rarities without an item left are left out of the roll. One offer
  never shows the same item twice, nor a permanent item the player already has (3.5). Weapons and items share the roll (`RarityPool`).
- **[Decided]** A **flawless** room (no health lost) rolls on better odds.
  **[Default]** Damage the shield blocks does not count as lost health. After a flawless
  room the weight of Rare counts double and that of Legendary triple (with 70/25/5 the
  chances go from 70/25/5 to about 52/37/11 percent).
- **[Default]** Offer: 2 items, 1 weapon, 1 ability upgrade (+1 damage, picked at random
  among the abilities the player has) and "Heal 2" (only offered when health is not full).
  All of it is in `data/rewards.tres`.
- **[Decided]** The weapon slot is the weapon roll of section 16: only weapons the player
  does not carry and whose patterns their moves can walk. Picking one drops the weapon
  carried longest, as for any weapon.
- **[Decided]** The run carries the whole loadout into the next room: classes, moves,
  weapons and their abilities with the upgrades.
- Not yet from the overview: money, levels and class changes as rewards. Each is
  one more `ChoiceOption` in `extra_options` once the system behind it exists.

## 4. Movement and time

- **[Decided]** Lock-step time. The world advances only when the player makes a valid move.
- **[Decided]** The player moves one tile in one of four directions per step. No diagonals.
  - Since 2026-11-29 this is the default moveset, not a fixed rule: a move is "the player
    moves by an offset", and move types are data (`data/moves`: step, stand still, diagonal
    step, knight jump). The shipped player only steps; the sandbox can give them others.
    Ability patterns are lists of such offsets and can contain any move.
- **[Decided]** There is **no wait action** (in the shipped game; "stand still" exists as a
  move type for the sandbox, and counts as one of the turn's moves).
  - Reasoning: movement is both positioning and attacking. Being unable to pass a turn makes
    every step a commitment, and an unwanted pattern completion is part of the game.
- **[Decided]** An invalid move (into a wall, off the grid) is rejected. No turn passes,
  nothing in the world steps, and the move is not added to the move history.
- **[Default]** Moving into a tile occupied by an enemy is an invalid move.
- **[Decided] after the second playtest (2026-11-25):** the player makes **two moves per
  turn**; enemies, projectiles and hazards act once, after the second move. Abilities are
  evaluated on every move since 2026-11-27 (see 6.1). Rule switch `player_moves_per_turn`; the
  phases that wait for the turn end are flagged `turn_end_only` in `data/rules.tres`.
  Walking into a projectile's tile mid-turn is a hit; crossing a hazard mid-turn is not.
- **[Default]** If the player has no valid move at all (boxed in), a key press passes the
  turn without moving and without adding to the move history. Alternative to try: this
  counts as a loss.

## 5. Step resolution

- **[Decided]** Player and enemies resolve **simultaneously** within a step.
- **[Decided]** When kills happen in the same step, the player has the advantage.

**[Default]** Suggested order to implement this:

1. The player moves. The move is appended to the move history.
2. Abilities completed by this move trigger. Their damage and stun are applied.
3. Enemies killed in step 2 are removed and do not act. Enemies stunned in step 2 skip
   their action this step.
4. Win check: exit reached or no enemies left. If true, the player wins, even if step 5
   would have killed them.
5. Remaining enemies act and projectiles advance, all decided from the same board state.
   Damage to the player is applied.
6. Lose check.
7. Vision and fog are updated.

**[Default]** If the player and an enemy want to enter the same empty tile in the same
step, the player gets it and the enemy stays where it is.

## 6. Pattern abilities

This is the core of the game and should be the most carefully built system.

### 6.1 Matching rules

- **[Decided]** The game keeps a history of the player's **successful** moves. Only that
  sequence matters. Taking damage, being stunned, or rejected inputs do not break or alter
  it.
- **[Decided]** An ability triggers at the moment the **most recent moves** equal its
  pattern exactly (suffix match). What came before the pattern is irrelevant.
- **[Decided]** Patterns can be **rotated** in 90° steps. They are **never mirrored**.
  Rotation can be disallowed per ability, so it must be a per-ability setting.
  - **[Decided] (2026-11-27):** mirroring is now a per-ability switch, `mirrorable`, off by
    default, so every existing ability behaves as before. With it on, the left-right mirror
    image of the pattern also fires ("up, right" also on "up, left") and the area flips
    with it, in every rotation if the ability is rotatable too.
- **[Decided]** **Different abilities can overlap.** One move can count toward several
  abilities, and all of them trigger. Example: the first two moves of the loop are an
  L-strike, so both fire in the course of one loop.
- **[Decided]** **The same ability cannot overlap with itself.** A move that was part of a
  triggered instance of an ability cannot be part of another instance of that same ability.
  - Reasoning: without this, walking a continuous clockwise circle would fire the L-strike
    and the loop on every single step, which makes spinning in place the dominant strategy.
  - Suggested implementation: store, per ability, the history index of its last trigger. A
    new match is valid only if its first move comes after that index.
  - Resulting behaviour on a continuous clockwise circle: the L-strike fires every second
    step and the loop every fourth step.
- **[Decided] 2026-11-27, replacing the rule from the second playtest:** an ability
  triggers on the move that completes its pattern, on **any move of a turn**, and a
  pattern may start in one turn and end in the next. The enemies still act only after
  the last move of a turn.
  - The earlier rule (abilities trigger only on the last move of a turn, and a pattern no
    longer than a turn must lie inside that turn) is kept as the rule switch
    `abilities_only_at_turn_end`, off by default.
- **[Decided] (2026-11-29):** if several abilities trigger on the same move, they resolve
  by **priority**, a number on every ability (`priority`, 1 resolves first). The player
  does not choose the order. Priorities run from 1 to the number of moves in the game:
  Spear Throw 1, Spear Thrust 2, L-strike 3, Loop 4, Lance 5, Zigzag 6, Recoil 7, then the
  Fan of Knives moves 8 to 11. Equal numbers (e.g. a new sandbox ability) fall back to the
  order of the ability list.
- **[Decided] (2026-12-13):** the abilities that came with the weapons get the next numbers:
  Arcane Bolt 12, Nova 13, Piercing Shot 14, Volley 15.

Consequences worth knowing while building and testing:
- With rotation and no mirroring, every clockwise turn is an L-strike, and a
  counter-clockwise turn is never one. Counter-clockwise movement is the "quiet" way to
  move.
- The loop traces a 2x2 square, so it needs three free neighbouring tiles.

### 6.2 Effect areas

- **[Decided]** The effect area is anchored at the tile where the pattern **ended**, and it
  rotates together with the pattern.
- **[Default]** The player is not harmed by their own abilities.
- **[Default]** Walls do not block ability effects.

### 6.3 Starting abilities

Numbers are placeholders taken from the mockup. Offsets are (x, y) relative to the end
tile, in the canonical orientation, with x to the right and y upward.

**[Decided] after the first playtest:** the mockup areas (an off-centre 2x2 for the L-strike,
the four diagonals for the loop) were too hard to aim. Areas are now defined relative to
the player: **stun hits the tiles around the player, damage hits a cone in front**. "In
front" is the direction of the last move of the pattern. To allow this, each effect of an
ability can have its own area; an effect without one uses the ability's area.

| Ability | Canonical pattern | Rotatable | Effect | Area (offsets from end tile) |
|---|---|---|---|---|
| L-strike | up, right (ends facing right) | yes | 1 turn stun | the 8 tiles around the player |
| | | | 1 damage | cone in front: (1,0), (2,1), (2,0), (2,-1) |
| Loop | up, left, down, right (counter-clockwise, ends facing right) | yes | 8 damage | cone in front: (1,0), (2,1), (2,0), (2,-1) |

**[Decided] after the first playtest:** the loop runs **counter-clockwise**. Consequences:
the two starting abilities no longer share moves, so walking a loop does not fire
L-strikes on the way (clockwise turns are L-strikes, a counter-clockwise square is the
loop). Counter-clockwise movement is therefore no longer fully "quiet": single
counter-clockwise turns still fire nothing, but four in a row complete a loop. The
statements in 6.1 about the loop containing an L-strike describe the original clockwise
loop; overlap between different abilities still works as specified.

- **[Default]** The cone is one tile directly in front, then three tiles behind it. Its
  size and the damage numbers are unchanged placeholders.

**[Decided] after the second playtest (2026-11-25):** with two moves per turn, the starting
abilities are replaced. L-strike and loop stay in `data/abilities` but are no longer used.
Every turn is now one of three things: straight on (spear throw), there and back (spear
thrust) or round a corner (movement only).

| Ability | Canonical pattern | Rotatable | Effect | Area (offsets from end tile) |
|---|---|---|---|---|
| Spear throw | up, up | yes | 1 damage | 3 tiles ahead: (0,1), (0,2), (0,3) |
| Spear thrust | down, up (step and step back) | yes | 2 damage | 2 tiles ahead: (0,1), (0,2) |

"Ahead" is the direction of the second move, so left then right strikes to the right. The
spear thrust leaves the player on the starting tile, which makes it the only way to hold
a position; the "no wait action" principle of section 4 is softened on purpose.
Pickups follow: the upgrade tile offers +1 damage on either spear attack, and recoil is
no longer offered by the new-ability tile (its pattern equals the spear thrust).
- The patterns themselves are unchanged. If they are still too hard to pull off, shorter or
  different patterns are a data change in `data/abilities`.

The original mockup areas, for reference: L-strike (0,0), (-1,0), (0,1), (-1,1); loop
(-1,-1), (1,-1), (-1,1), (1,1).

- **[Default]** "1 turn stun" means the enemy skips its next action.

### 6.4 The Fan of Knives (2026-11-29, a weapon since 2026-12-13)

- **[Decided] (2026-12-13):** the **Fan of Knives** is a **common weapon**
  (`data/weapons/fan_of_knives.tres`) with the four knife moves below. Like every weapon it
  can be rolled as an end of room reward (section 16); the player starts with the Spear.
- **[Decided] (2026-12-13):** move **tags are abolished** in exchange for weapons. The
  weapon a move belongs to takes their place: Spear Throw and Spear Thrust belong to the
  Spear, the knife moves to the Fan of Knives.
- **[Decided]** The Fan of Knives brings **5 knives** (`ammo` on the weapon), shared by all
  its moves. The knife bar in the status column shows one knife per knife; a used one is
  greyed out and fainter.
- **[Decided] (2026-12-13):** the knives **refill between rooms**: every room starts with
  all 5 in hand.
- **[Decided] (2026-12-13):** without the Fan (and any other knife move, see below) the
  player has no knives. Dropping it (for
  example by taking another weapon with the single weapon slot) removes its knives cleanly:
  in hand, stuck in enemies and on the ground. Taking it again brings them back with the
  number that was in hand when it was dropped, so dropping and taking it again never
  refills; the next room refills as usual. **[Default]** Knives that were stuck in enemies
  or lying on the ground when the Fan was dropped are not counted; they come back with the
  next room.
- **[Decided] (2026-12-13, after the merge test):** whenever the player has **any move
  that uses knives**, they have the knives, whatever weapon carries the move: a custom
  sandbox weapon, or a knife move learned onto another weapon. The number and the name
  come from the Fan of Knives (5 knives). The knives go only once the player has neither
  the Fan nor any knife move. **[Default]** Swapping one weapon with knife moves for another
  therefore keeps the knives where they are (in hand, stuck, on the ground), and Twist &
  Pull counts as a knife move, since it pulls knives.
- **[Decided] (2026-12-13):** the Hourglass (restart the room) restores the knives as they
  were on entering the room.
- **[Decided]** A knife that hits an enemy **sticks** in it; the enemy shows a small knife
  with the count. A thrown knife that hits nothing **lies on the ground**: in front of the
  wall that stopped it, or on the 10th field. When an enemy with knives in it dies, they
  all drop on its tile, including the knife that killed it. Several knives can lie on one
  tile. Stepping onto them picks them all up, and they can be used by a move fired on that
  same step. Enemies walk over them.
- **[Decided]** Ability conditions only count enemies the player can see; enemies hidden in
  fog can still be hit by a knife that happens to fly into them.

| Move | Pattern | Condition (besides the pattern) | Effect |
|---|---|---|---|
| Knife Stab | up | an enemy right in front, a knife in hand | 1 damage +1 per knife already in it; the knife sticks |
| Knife Throw | up | no enemy 1-2 fields ahead, an enemy 3-10 fields ahead before a wall, a knife in hand | the knife flies up to 10 fields: sticks in the first enemy (same damage as the stab), else drops in front of the wall or on the 10th field |
| Back Off! | any move, then down, down | the move before differs from the two downs (any other move: the opposite step, a sideways or diagonal step, a knight jump, standing still); both downs in the same turn; no enemy in the two fields just crossed; an enemy 3-10 fields back along the throw line before a wall; a knife in hand | the same throw, back the way the player came (up) |
| Twist & Pull | up, down | an enemy on the field in front of the up step, at the moment of the down step | 3 damage per knife in it; all its knives return to the hand, so none drop if it dies |

All four are rotatable and mirrorable (their patterns are straight, so mirroring changes
nothing). Consequences worth knowing:
- Knife Stab fires on every move that ends facing an enemy, so the up step of Twist & Pull
  usually stabs first.
- Down, down is also a Spear Throw and up, down is also a Spear Thrust; both fire alongside.
- **[Decided] after the first knife test (2026-11-29):** Back Off! fired too often on plain
  down, down. It now needs a move in another direction just before, and the two downs must
  be one whole turn (with two moves per turn, the lead-in move is the last move of the
  previous turn). Walking straight on therefore never fires it.
- **[Decided] (2026-12-13):** with move types (section 4) the lead-in can be any kind of
  move, as long as it is not the same down step: a diagonal step, a knight jump and
  standing still count too.
- **[Decided] (2026-12-13, after the merge test):** like Knife Throw, Back Off! only throws
  when it sees an enemy to throw at: a visible enemy 3-10 fields back along its throw line,
  before a wall.
- Back Off! throws over the two fields just crossed, so it can never hit a wall right in
  front. A knife that would land on the player's own tile goes straight back into the hand.
- With one knife left and two knife moves firing on the same move, the one with the higher
  priority takes it and the other does not fire. The next-move preview shows this.
- Conditions use what the player could see when making the move (vision is updated at the
  end of the step).

## 7. Health

- **[Decided]** Rough shape: the player has **low** health, the melee enemy has **high**
  health, the ranged enemy has **lower** health.
- **[Default]** Starting numbers:

| Unit | Health |
|---|---|
| Player | 3 |
| Chaser | 2 (was 8) |
| Shooter | 2 |
| Boss | 6 (was 24) |

**[Decided] after the second playtest:** chaser 2, boss 6. A spear thrust kills a chaser or
a shooter, a spear throw needs two hits; the boss takes three thrusts.

## 8. Enemies

- **[Decided]** The enemy shown in the mockup (double arrows, 2 damage on the surrounding
  3x3) is scrapped for now.
- **[Decided]** Enemies have no pattern mechanics of their own. They take one simple action
  per step.
- **[Decided]** Enemies stay idle until the player is within an activation range X.
- **[Default]** Activation range is 5 tiles and is never larger than the player's vision
  radius, so nothing activates unseen. Once active, an enemy stays active.

### 8.1 Chaser (melee)
- **[Decided]** Runs at the player and damages them.
- **[Default]** Moves one tile per step along the shortest path. If it is adjacent to the
  player (four directions) at the start of its action, it attacks for 1 damage instead of
  moving.
- **[Decided] after the second playtest:** after its step the chaser also strikes the next
  tile in the walking direction (1 damage) if the player stands there. It threatens the
  player from two tiles away, but only in a straight line. Switch `attack_after_move` on
  the chase behaviour; the boss's chase base does not use it.
- Note: with two player moves per enemy step, the player outruns chasers and projectiles
  easily. Projectile speed 2 is the obvious next variant to try.

### 8.2 Shooter (ranged)
- **[Decided]** Shoots at the player. A shot creates a **projectile that travels in steps**
  like everything else; it is not an instant hit.
  - Reasoning: a travelling projectile is its own warning. The player sees it coming and
    can step out of its path, so no separate telegraph is needed.
- **[Default]** Fires along a straight line in one of four directions when the player is in
  that row or column with no wall between, within 8 tiles. Fires at most once every 3
  steps. Otherwise it moves one tile to line up with the player.
- **[Default]** Projectiles move 1 tile per step, deal 1 damage, and are destroyed by walls
  and on hitting the player. A projectile hits if it enters the player's tile or if the two
  swap tiles in the same step. Projectiles pass through other enemies and are not affected
  by player abilities.
  - Note: at 1 tile per step a projectile can never catch a player running straight away
    from it. Speed 2 is the obvious variant to try.

### 8.3 Boss
- **[Decided]** Does "a bit more complex stuff". Nothing more is defined.
- **[Default]** Lowest priority. A simple first version: a chaser with more health that,
  every few steps, marks the 3x3 around itself and deals 2 damage there on the next step.
  This reuses the scrapped mockup enemy and adds the game's only telegraphed attack.

## 9. Vision and fog of war

- **[Decided]** There is fog of war with a limited vision range, and it is linked to enemy
  activation.
- **[Default]** Vision radius 6 tiles. Walls block line of sight. Tiles seen once stay on
  the map in a dimmed state; enemies and projectiles are shown only inside current vision.
- **[Default]** The exit is visible from the start, so the player has a goal to route
  toward.

## 10. Tiles

| Tile in mockup | Meaning | Status |
|---|---|---|
| White | Floor | [Decided] |
| Black | Wall, blocks movement | [Decided] |
| Cyan | Exit area; entering any exit tile wins | [Decided] |
| Gray | Hazard and/or slow terrain | [Decided] in kind, semantics open |
| Green with arrow | Upgrade an existing ability, pick one of three | [Decided] |
| Yellow star | Gain a new ability, pick one of three | [Decided] |

### 10.1 Hazard and slow terrain
Both are wanted; neither is defined. The mockup uses one gray colour for both, so they need
two distinct looks.

- **[Default]** Hazard: 1 damage to any unit that ends a step on it.
- **[Default]** Slow, following the designers' idea: one key press commits the player to
  that direction for two steps, and the two steps together advance one tile. The world
  steps twice. The move history receives **one** entry, so slow terrain costs time but does
  not change which patterns can be completed across it.
- **[Default]** Both affect enemies as well as the player.

### 10.2 Pickups
- **[Decided]** In the full game both pickups offer a choice of three.
- **[Decided]** For the PoC the choice may be missing or trivial.
- **[Default]** Build the pick-one-of-N screen, but feed it placeholder options, for
  example "+1 damage on L-strike" for the upgrade tile and one extra ability for the star
  tile. An example third ability: three moves in the same direction deal 2 damage to the
  three tiles ahead.
- **[Default]** Picking up does not cost an extra step, and the world is paused while the
  choice is open.

## 11. Modularity and configurability

Required, not optional. This is the most important quality of the implementation.

### 11.1 Modularity

The test for the architecture: **adding a new ability, enemy type, tile type or effect
should mean adding one new data file or one small script, without editing the core loop
or existing features.** Concretely:

- **Rules separate from presentation.** Grid state, move history, pattern matcher and step
  resolution live in their own layer with no dependency on rendering or input. Drawing and
  UI only read that state. This also lets the rules be tested without the scene tree.
- **Abilities are data plus composable effects.** An ability is a pattern, an area and a
  list of effects (damage, stun, later push, heal, and so on). A new effect kind is one new
  small unit, usable by every ability. Upgrades are modifications of that data.
- **Enemy behaviour is pluggable.** Each enemy type combines shared stats with a behaviour
  unit (chase, shoot, boss logic) behind a common "decide your action for this step"
  interface. The step resolution does not know which types exist.
- **Tile types are pluggable.** Each tile type defines what happens on entering, on ending
  a step on it, and whether it blocks movement or sight. Hazard, slow, exit and pickups are
  all instances of this, not special cases in the movement code.
- **Rule variants are switches**, not code edits, so two versions of an open rule can be
  compared quickly.
- **Step resolution is an explicit ordered list of phases** (section 5), so phases can be
  reordered or new ones inserted.

### 11.2 Configurability

At minimum the following must be editable as data:

- **Abilities**: pattern (list of directions), rotatable yes/no, effect area offsets,
  damage, stun duration.
- **Enemy types**: health, damage, activation range, movement and attack parameters, fire
  interval, projectile speed and damage.
- **Player**: health, vision radius.
- **Rules as switches**: boxed-in behaviour, moving into enemies, self-damage, walls
  blocking effects, hazard and slow behaviour, whether terrain affects enemies.
- **Room layout**: tiles, start position, enemy placement, pickup placement. A plain text
  or tilemap format that a designer can edit is enough.

In Godot, custom `Resource` types for abilities, effects, enemy types and tile types fit
this well.

## 12. Interface needs

Because abilities fire from movement alone and there is no wait action, the player must be
able to see what a step will do. Suggested for the prototype:

- A panel listing the current abilities with their pattern and area, as in the mockup.
- The last few moves, shown as arrows or as a trail on the grid.
- For each of the four possible next moves, a preview of which abilities it would trigger
  and which tiles they would hit.
- Health of the player and of visible enemies.
- A clear flash on the affected tiles when an ability fires.
- Restart key.
- **[Decided] (2026-11-25):** the enemy phase can be shown as a separate beat. After the
  player's last move of a turn the board shows "ENEMY TURN", then all enemies and
  projectiles act at once. Only when something active is on the board; the outcome is the
  same either way. Toggle with P (stored in `local/settings.cfg`); off means seamless as
  before. Core: `Game.pause_before_enemies`, the phase flagged `opens_enemy_phase`.

## 13. Open questions for the designers

These were left open on purpose. The developer picks a starting behaviour (the [Default]
entries above) and we decide after playing.

1. What happens when the player is boxed in?
2. Can the player move into an enemy, and how do contested tiles resolve?
3. Exact semantics of hazard and slow terrain, and whether they affect enemies.
4. Concrete health and damage numbers.
5. Fog of war rules and activation range.
6. Shooter details: firing directions, rate, projectile speed, whether abilities can
   destroy projectiles.
7. What the boss does.
8. Which abilities may not be rotated.
9. Content of the upgrade and new-ability choices.
10. Confirmation of the L-strike area reading (section 6.3).

## 14. Implementation notes (first prototype)

Written by the developer. Everything here is a [Default] chosen while building, where the
document left a detail open. All of it is data or a switch unless stated otherwise.

**Where things are**

| To change | Edit |
|---|---|
| Rule switches, order of step phases | `data/rules.tres` |
| Player health, vision radius, classes, weapons | `data/player.tres` |
| Weapons (which abilities each has, rarity, ammo such as the 5 knives) | `data/weapons/*.tres` |
| Rarities (roll weight) | `data/rarities/*.tres` |
| Items (rarity, kind, classes, effects and their numbers) | `data/items/*.tres` |
| Classes (which moves each has) | `data/classes/*.tres` |
| Abilities (pattern, rotatable, melee or ranged, area, effects, conditions, priority) | `data/abilities/*.tres` |
| Enemy types and their behaviour parameters | `data/enemies/*.tres` |
| Tile types, hazard damage, slow cost, pickup options | `data/tiles/*.tres` |
| Room layout | `data/rooms/room_01.txt` (legend in the file) |

A new tile or enemy type is a new file in its folder with its own `symbol`; it is picked up
automatically and can then be typed into the room file. New effect, condition, behaviour,
tile-effect or phase kinds are one small script each under `src/core`. Rules live in `src/core` and do
not touch the scene tree; `src/view` only draws. Rules tests:
`godot --headless --path . --script res://tests/run_tests.gd`.

**Sandbox (2026-11-27)**

`Ctrl+D` opens a debug and editing layer over the running game. It edits the room (paint
tiles, place enemies and the player start, change the size), the abilities (create, delete,
pattern, rotatable, mirrorable, melee, effects, shared area and an own area per effect, which ones
the player starts with), the player's move types (the tiles a move reaches, whether it
jumps, which ones the player has) and the numbers of the player, the enemy types and the tile types.
Fog off and invulnerability are testing aids in the same layer. Closing the layer restarts
the room with the edits; switching only a testing aid does not restart.

- The edits are a `Design` (`src/core/design.gd`): independent copies of everything in
  `data/`. Nothing is written back to `data/`; a design that should become the shipped game
  is carried over by hand.
- The design is saved in `local/sandbox_design.tres` and loaded on every start, until
  "Reset to defaults" removes it. `local/` is git-ignored and inside the project; the game's
  own code writes nowhere else (Godot itself still keeps logs and caches in its user data
  folder). To share a design, send that file.
- Ability priority and conditions (enemy ahead, no enemy ahead, needs a knife, with their
  distances) are edited in the same ability tab; the knife effects are listed with the
  other effect kinds.
- Not in the sandbox: the rule switches, pickup contents, new kinds of enemy behaviour, the
  ammo of a weapon (`ammo` in `data/weapons`).
- A design saved before new abilities were added does not list them; "Reset to defaults"
  brings them in (and discards the edits).
- The fields under "Numbers" are generated from the exported properties, so a new exported
  number shows up by itself. A new ability effect kind is one more line in `EFFECT_KINDS`
  in `src/view/sandbox/ability_editor.gd`.
- View smoke test: `godot --headless --path . --script res://tests/run_view_smoke.gd`.

**Choices made where the document was silent**

- **Slow terrain** applies when *entering* a slow tile (tile `move_cost = 2`). On the first
  step the unit stays where it is, on the second it arrives. The tile the player is
  committed to is reserved, so no enemy can take it meanwhile.
- **Hazard** also damages a unit that stays on it (boxed in, or wading into slow terrain),
  since it "ends a step" there. Enemies path around hazards when another route exists.
- **Mockup gray tiles**: the cross left of the star room is hazard, the tiles leading into
  the star room are slow.
- **Activation** is checked at the end of a step, so a newly activated enemy first acts on
  the following step. It needs range *and* line of sight (switch), and an idle enemy that
  takes damage activates (switch).
- **"N tiles"** for vision and activation is a straight-line (Euclidean) radius. Manhattan
  and Chebyshev are available as a switch.
- **Stun** does not stack: a new stun replaces a shorter remaining one.
- **Chaser** attacks only if it is adjacent after the player's move. At equal speed it
  therefore never hits a player who keeps moving away; it hits when the player moves
  alongside or toward it, or is cornered.
- **Shooter**: the projectile appears on the shooter's tile and already advances one tile in
  the step it is fired. While lined up but reloading, the shooter stands still.
- **Projectile and sidestep**: a player who steps *into* a projectile's tile from the side
  is not hit (only entering the player's tile or swapping counts, as written).
- **Boss**: chases; every 4th action it marks the 3x3 around itself instead of moving, and
  on its next action deals 2 damage there. A stun delays the slam, it does not cancel it.
- **Win check runs twice**, after abilities and again after enemies and hazards, both before
  the lose check, so every simultaneous kill goes to the player.
- **Moving into an enemy**: besides "invalid" there is a "swap places" variant to try.
- **Boxed in**: besides "pass the turn" and "lose" there is a "nothing happens" variant.
- **Pickups**: the choice opens after the step in which the tile is entered has resolved.
  A newly gained ability can use moves made before it was picked up.
- **Placeholder content**: upgrade tile offers L-strike +1 damage, L-strike +1 stun, Loop +4
  damage. Star tile offers Lance (three in a line, 2 damage on the three tiles ahead),
  Zigzag (up, right, up: 2 damage and stun on the row ahead) and Recoil (up, down: 1 damage
  and 2 turn stun all around).
- **Room 01** has six enemies: three chasers, two shooters and the boss below the exit.

## 15. Classes (2026-12-12)

- **[Default]** A class is a named set of move types (`data/classes`: Fighter steps, Mage
  steps and stands still, Ranger steps and steps diagonally). The player has the moves of
  all their classes, at most `max_classes` (2) classes, and starts as a Fighter.
- **[Default]** Moves limit the reward pools: an ability is only offered if the player's
  moves can walk its pattern. Rule switch `moves_limit_pools`.

## 16. Weapons (2026-12-12)

- **[Default]** A weapon is a named set of abilities (`data/weapons`: Spear, Sword, Staff,
  Bow, and the Fan of Knives of 6.4, which also brings 5 knives). The player has the abilities of the weapons they carry, at most `max_weapons` (1),
  and starts with the Spear. Picking up another when full drops the one carried longest.
- **[Decided]** Abilities only come from weapons. The new-ability pickup adds the ability
  to the weapon carried longest **[Default]**; it leaves with that weapon.
- **[Default]** A weapon is only offered if the player's moves can walk all its patterns
  (same switch as in 15), so the Staff needs a Mage and the Bow a Ranger.
- **[Decided]** Weapons have a rarity. A roll picks the rarity first, by weight, then a
  weapon of that rarity (`WeaponPool`). **[Default]** `data/rarities`: Common 70, Rare 25,
  Legendary 5; rarities with no weapon the player can get are left out of the roll.
  Halberd (rare) and Runeblade (legendary) are placeholders. The end of room rewards offer
  one rolled weapon (see 3.3).

## 17. Decision log

| # | Decision | Reasoning |
|---|---|---|
| 1 | Win by exit or by killing all enemies | A room is one stage of a future rogue-like; both fleeing and fighting should be valid. |
| 2 | No wait action | Every step is a commitment; movement and attack are the same resource. |
| 3 | Invalid moves cost no turn | Otherwise a wall bump would be a hidden wait action. |
| 4 | Suffix matching on successful moves only | Simple to reason about; damage and stuns do not disturb the player's input sequence. |
| 5 | Rotation yes, mirroring no, rotation optional per ability | Keeps patterns directional and leaves room for abilities tied to a fixed direction. |
| 6 | Different abilities overlap and all trigger | Rewards routes that chain several patterns. |
| 7 | An ability cannot overlap with itself | Prevents continuous circling from firing everything on every step. |
| 8 | Effect area anchored at the end tile | The effect lands where the player is when the pattern completes. |
| 9 | Simultaneous resolution with player advantage | Fair lock-step, without the player losing a trade they also won. |
| 10 | Mockup enemy scrapped; chaser, shooter, boss instead | Simple enemies first, so the pattern system can be judged on its own. |
| 11 | Shooter uses stepping projectiles | Fits lock-step and gives the player something to dodge. |
| 12 | Enemies activate by range; fog of war planned | Lets the player approach groups deliberately instead of fighting the whole room at once. |
| 13 | Pickups simplified for the PoC | The choice system matters for the rogue-like, not for testing the core mechanic. |
| 14 | Open points are developer defaults and must be configurable | The design will be tuned by playing the first prototype. |
| 15 | Modularity is a top requirement | Features will be changed and added repeatedly; each addition should be a new unit, not an edit to the core. |
| 16 | Art is coloured boxes only | The prototype tests the mechanic; the mockup's look is enough. |
| 17 | Stun around the player, damage in a cone in front; areas per effect | First playtest: the mockup areas were too hard to aim and control. |
| 18 | Loop runs counter-clockwise | First playtest; also separates it from the clockwise L-strike. |
