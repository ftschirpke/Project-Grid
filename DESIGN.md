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
- **[Decided]** (2027-01-02) Winning a room does not force the player on. After the reward,
  X goes back into the room, whether it was won by killing all enemies or by stepping onto
  the exit (by mistake, or to fight on). Enemies left keep fighting; entering the exit again
  or Enter leads into the next room, without a second reward. In the last room the exit
  then ends the run.
- **[Decided]** Health, abilities (with their upgrades) and moves carry over from room to
  room. Everything else (enemies, pickups, turn counter, move history) belongs to the room.
- **[Default]** No healing between rooms; healing is meant to come from end of room rewards.
- **[Default]** A run is 3 rooms long (`rooms_per_run`, 0 = endless). Since 2026-12-29
  every room is generated (see 17).

### 3.2 Items and inventory (2026-12-12)

- **[Decided]** Items are data like abilities: one `.tres` per item in `data/items` with a
  name, a rarity and a list of effects (`ItemEffect`). A new effect kind is one new script.
- **[Decided]** The player keeps items for the whole run (inventory in `RunState`). A new run
  starts without items.
- **[Decided]** Items use the same rarities as weapons (`data/rarities`, see 16), so
  rewards of every kind roll on the same tiers.
- Passive effects for now:
  - **Max health**: more maximum health; the new points arrive filled.
  - **Shield**: shield points at the start of every room, each blocks one point of damage
    before health. **[Default]** Shield does not carry over to the next room.
- Placeholder items: Heart Charm (common, +1 max health), Buckler (rare, 1 shield per
  room), Giant's Heart (legendary, +3 max health).
- Active items and consumables: see 3.4.

### 3.4 Active items and consumables (2026-12-12)

Decided by Jakob on 2026-12-12 (session interview):

- **[Decided]** Items come in three kinds (`ItemDef.kind`): **passive** (work on their own),
  **active** (used by the player, then a cooldown) and **consumable** (used once, then gone).
- **[Decided]** Using an item is **free**: it costs no move and the world does not react.
  Rule switch `item_use_costs_a_move` turns it into a step without moving (like a pass) to
  compare; the move history is untouched either way, so patterns are neither completed nor
  broken.
  - After a free item the closing phases of a step run (`settles_free_items` in
    `data/rules.tres`): dead enemies leave, win and lose checks, vision, noticing. A free
    item can therefore win or lose the room.
- **[Decided]** Items can be used at any time during the player's turn (before, between or
  after the moves), not during the enemy phase or while a choice is open.
- **[Decided]** Input: **F** uses the active item, **1-3** the consumables (while a choice is
  open the number keys pick instead). Clicking its slot in the hotbar (see 12) uses it too.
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

### 3.3 End of room rewards (2026-12-12)

- **[Decided]** After every cleared room except the last of a run, the player picks one
  reward before going on. Losing a room gives nothing.
- **[Decided]** Each item slot of the offer rolls **like a weapon roll** (see 16): first a
  rarity by its weight in `data/rarities`, then an item of that rarity from the pool (every
  item in `data/items`). Rarities without an item left are left out of the roll. One offer
  never shows the same item twice. Weapons and items share the roll (`RarityPool`).
- **[Decided]** A **flawless** room (no health lost) rolls on better odds.
  **[Default]** Damage the shield blocks does not count as lost health. After a flawless
  room the weight of Rare counts double and that of Legendary triple (with 70/25/5 the
  chances go from 70/25/5 to about 52/37/11 percent).
- **[Decided] (2026-12-13)** The offer is sorted from the most common option to the rarest
  (order of `data/rarities`), so the rarest sits on the right. Options without a rarity
  (upgrade, healing) come first.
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
- **[Default]** If several abilities trigger on the same move, they resolve in the order
  they are listed in the player's ability list.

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
- **[Decided] (2027-01-01)** An enemy is **unaware** or **alerted** (8.6). Unaware it
  follows an idle pattern, alerted it fights or searches. This replaces "idle until the
  player is within an activation range, then active for good".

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
- **(2027-01-01)** Kept as a type, but out of generated rooms (threat 0) and out of
  room 01: turret (8.4) and kiter (8.5) take its place for now.
- **[Decided]** Shoots at the player. A shot creates a **projectile that travels in steps**
  like everything else; it is not an instant hit.
  - Reasoning: a travelling projectile is its own warning. The player sees it coming and
    can step out of its path, so no separate telegraph is needed.
- **[Default]** Fires along a straight line in one of four directions when the player is in
  that row or column with no wall between, within 8 tiles. Fires at most once every 3
  steps. Otherwise it moves one tile to line up with the player.
- **[Default]** Projectiles move 1 tile per step, deal 1 damage, and are destroyed by walls
  and on hitting the player. A projectile hits if it enters the player's tile or if the two
  meet head-on in the same step. Projectiles pass through other enemies and are not affected
  by player abilities.
  - Note: at 1 tile per step a projectile can never catch a player running straight away
    from it. Speed 2 is the obvious variant to try.

### 8.3 Boss
- **[Decided]** Does "a bit more complex stuff". Nothing more is defined.
- **[Default]** Lowest priority. A simple first version: a chaser with more health that,
  every few steps, marks the 3x3 around itself and deals 2 damage there on the next step.
  This reuses the scrapped mockup enemy and adds the game's only telegraphed attack.
- **[Decided] (2027-01-01)** The boss protects the exit more than it hunts, and should
  not be easy to walk past. **[Default]** Its base is a guard instead of a chaser
  (`GuardBehavior`): it stands on the player's shortest way to the exit, 2 steps in front
  of the exit (`hold_distance`). It strikes a player within 2 walking steps
  (`strike_reach`) and steps toward one within 3 (`engage_distance`), but never farther
  than 4 steps from the exit (`leash`). Out of sight it blocks the way from where it last
  saw the player. Unaware it patrols 3 stops within 3 steps of the exit.
- **[Default] (2027-01-01)** The countdown to a slam only runs while the player is within
  3 walking steps (`slam_range`).
- **[Decided] (2027-01-02)** Bosses come in two kinds (`EnemyDef.boss`). **Mini bosses**
  are strong enemies at the end of a normal generated room; the exit stays open, but
  beating one moves every rolled rarity of that room's reward one step rarer
  (`RewardTable.boss_tiers_up`). **Main bosses** get their own chamber with a sealed exit
  (not built yet); their symbol stands on the exit tiles of the room before.
- **[Decided] (2027-01-02)** Rooms 1 and 2 of a run end with a mini boss, room 3 with a
  main boss. The run's **boss plan** (`GameConfig.boss_plan`, editable in the sandbox)
  names the boss of each room by enemy id. The boss of today is now called the **Warden**
  (a mini boss).
- **[Decided] (2027-01-02)** A plan entry can also be **random mini** or **random main**
  (`@mini`, `@main`): a boss of that kind from the run's seed, one the run has not met yet
  while there are others. **[Default]** The shipped plan is random mini, random mini,
  random main, so a run meets two different mini bosses and one main boss.
- **[Decided] (2027-01-02)** A boss is built from parts: a behaviour for between attacks
  (the Warden: a guard) plus a list of telegraphed attacks (`BossAttack`). Each attack
  counts down while the player is in its reach, marks its tiles, and hits them on the
  boss's next action; the first attack due in the list wins. **[Default]** Two kinds so
  far: **slam** (the square around the boss, `radius`, `reach` in walking steps) and
  **line** (a beam along the player's row or column, up to `reach` tiles or a wall).
  Every attack has `interval` and `damage`.
- **[Decided] (2027-01-02)** The first main boss is the **Death Belladonna** (Jakob's design,
  first called "Totenglocke", renamed 2027-01-02): a bell on a platform over the abyss.
  Reworked after the first playtest (it felt static): it now **moves** one tile per action
  (`AlignBehavior`) towards a spot from which its push would slam the player into a
  pillar or throw them over the abyss, else into line with the player. After each strike
  its next action is such a step (`moves_after_strike`), so it moves even when an attack
  is always due.
  - **Shield** (`BossShield`, one charge): swallows a hit whole and throws the player
    **2 tiles** away (after the attack, so the rest of it lands where aimed); back after 3
    player moves from the break. A pulsing blue bubble shows it.
  - **Toll**: the 3x3 around it the moment the player stands next to it, 2 damage.
  - **Shockwave** (`ShockwaveAttack`): as soon as the player is within 4 tiles towards it,
    3 lanes wide, it marks the wave; then 1 damage and a push of **3 tiles**. The marking
    shows where the player would land.
  - **Sound wave** (line attack): the moment the player is in its row or column, 2 to 8
    tiles away, 1 damage. Pillars block it.
  - **Slams**: thrown into a wall, pillar or the room edge before a push is done costs
    **2 damage** (all of its pushes).
- **[Decided] (2027-01-02)** A push onto the **abyss** (tile `fall_damage`) costs 1 health
  and the player stays at the edge; nobody walks onto the abyss.
- **[Decided] (2027-01-02)** A main boss brings its **chamber** (`EnemyDef.chamber`, a room
  file) instead of a generated room; its exit is **sealed** while it lives (drawn crossed
  out). The exit tiles of the room before carry the boss's **symbol** on their usual
  colour, and hovering one names the boss. **[Default]** The symbols are placeholders
  (`EnemyDef.sigil`: the Death Belladonna a bell); every boss gets its own art later.
- **[Decided] (2027-01-02)** As its shield returns the Death Belladonna rings: the 3x3 around it
  is marked on its last action before the shield is back, then everyone there is pushed
  two tiles away, with slams (`ShieldRingAttack`). Above half health the ring only pushes, so the
  player learns it safely; from half health on (phase 2) it also deals 1 damage.
- **[Decided] (2027-01-02)** **Battering Ram** (mini boss, German working title
  "Rammbock", after Oskar's idea): chases; when the player stands in its row or column
  within 4 tiles it marks a **charge** (`ChargeAttack`) and runs it on its next action,
  2 damage to whoever is in the way (it stops there). Dodged, it runs into the wall or the
  room edge: stunned for 2 actions, double damage meanwhile. **[Open]** A generator rule
  that promises pillars near it; walls are common enough for now.
- **[Decided] (2027-01-02)** **Pack Alpha** (mini boss, German working title "Rudel", after
  Oskar's ambush idea): the first time it acts on the player it howls and three chasers
  come running from different sides, 3 to 7 steps from the player (`SummonAttack`). It
  chases and bites for 2. When it falls, every other enemy skips two actions
  (`followers_stunned_on_death`). **[Open]** The ambush around an exit in the middle of the
  room needs a generator rule; for now the alpha guards the exit like every boss.
- **[Decided] (2027-01-02)** **Mirror Shade** (mini boss, German working title "Spiegel"):
  walks the player's moves of each turn mirrored left to right (`MirrorBehavior`), into
  hazards too, so the player can steer it. Every ability the player fires is marked again
  around the shade, mirrored, and hits for 1 on its next action (`EchoAttack`).
- **[Decided] (2027-01-02)** **The Eye** (main boss, German working title "Das Auge"). Reworked
  after the first playtest (it was beaten in moments and the pillars were decoration):
  a fight about lines of sight.
  - **Order:** it waits until the player comes close, **blinks** first, and only a blink
    unlocks the next gaze (`primes`, `needs_priming`): blink, gaze, open, blink, ... A
    player who stays away is not attacked, but cannot hurt it either.
  - **Gaze** (`GazeAttack`, right after each blink): it marks every tile it can see in the
    half of the room towards the player, its own row or column included (180 degrees);
    the shadows behind pillars stay free. Worked out on the chamber: the half hits 46% of
    the room, and from 40% of the tiles in sight only a shadow can be reached in time (a
    quarter hit 24%, and almost everyone could just step aside). It winds up for a whole action (`windup` 2: drawn faint, then full) and
    strikes on the action after that, so the player has four moves to reach a shadow;
    everyone still in sight takes 2 damage.
  - A pillar that shelters the player from a gaze **cracks**, the second time it
    crumbles, so the player has to move from pillar to pillar.
  - **Weak pillar** (`weak_pillar`): it always marks one standing pillar the player can
    hide behind (framed in its colour, with its symbol). Hits glance off it (blue
    bubble) until the marked pillar breaks, which happens when the player shelters behind
    it from two gazes. Then it is **dazed**: it does nothing and takes every hit the
    player lands in their next turn; on its next action its guard is back and it marks
    another pillar. This replaced a window of 3 open moves after each gaze: from a shadow
    it took at least 6 moves (7 on average) to reach the Eye. It keeps watching when it
    cannot see the player.
  - **Blink**: whoever stands next to it is pushed 2 tiles away, 2 damage on a slam; it
    does not open the eye, so camping next to it does not pay.
  - **Phase 2** (from half health): the gaze covers three quarters of the room (270
    degrees: 65% of the room, a shadow the only way out from 54% of the tiles in sight),
    and after each gaze the 3 pillars nearest to the player crack (`PillarCrackAttack`).
    From no tile is a gaze unavoidable.
  - Chamber 15x15: three free tiles around the Eye in every direction, then a ring of 8
    pillars and 4 more near the walls; 6 health. A main boss's telegraph shows on every known tile of its chamber.
- **[Decided] (2027-01-02)** **Patchwork** (main boss, German working title "Flickwerk",
  after Oskar's Frankenstein idea): stands on a raised platform over the abyss, reached
  over two bridges. It throws a **gnome** at the tile the player stands on (1 damage, the
  gnome lands there and chases; `ThrowAttack`). The gnomes come out of two **gnome cages**
  (enemies with 2 health): each cage broken adds an action between throws, with none left
  it throws plain boulders (1 damage, every 4 actions). Between throws it walks its
  platform and strikes a player next to it for 2, but never steps onto a bridge
  (`FencedChaseBehavior`). From half health the bridges (three tiles long) fall
  (`CollapseAttack`): it first throws the player down into the middle of the arena (no
  damage), then **leaps** after them onto the 3x3 around them (2 damage, lands next to
  them, then rests one action; `LeapAttack`). **[Default]** It takes one tile, not 2x2 as
  in the mockup: units are one tile for now.
- **[Decided] (2027-01-02)** A boss shows a **health bar** above the board (a
  tick at half health where phase 2 begins): a main boss from the start, a mini boss once
  seen. It sits centred over the board, under the move arrows, so it never covers the
  board. A main
  boss's chamber is known from the start and the boss is aware of the player at once;
  the boss is drawn even in the fog, and so are fixed objects like cages.
- **[Decided] (2027-01-02)** The sandbox has a **Bosses** tab: the boss plan per room,
  and per enemy type whether it is a boss (none, mini, main), its numbers, what it does
  between attacks, its shield and its attacks (add, remove, tune). A new kind of attack is a script
  plus one line in the tab; its numbers show up by themselves.

### 8.4 Turret (ranged, 2027-01-01)
- **[Decided]** Never moves. **[Default]** Fires like the shooter (same projectile, once
  every 3 steps) within 6 tiles, sees 6 tiles, 2 health, threat 3. No idle pattern.

### 8.5 Kiter (ranged, 2027-01-01)
- **[Decided]** Stays back: shoots and keeps its distance.
- **[Default]** Fires like the turret when lined up and ready. Otherwise it backs off
  while the player is closer than 3 walking steps (`keep_distance`), preferring a tile
  in a firing line, and walks to the nearest firing line that keeps the distance. With no
  way back it lines up at any distance. Out of sight it holds its tile. Sees 6 tiles,
  2 health, threat 4. Unaware it paces 2 tiles to either side of its post.

### 8.6 Awareness and idle patterns (2027-01-01)
- **[Decided]** Two states. **Unaware**: the enemy runs its idle pattern. **Alerted**: it
  remembers where it last saw the player; while it sees them it fights, without sight it
  searches, and after `pursuit_steps` own actions without sight it is unaware again (0
  gives up at once). **[Default]** 3 for chaser and boss, 2 for turret and kiter.
- **[Decided]** Every enemy type has its own `sight_range` (line of sight needed), which
  may be smaller than, equal to or larger than the player's vision. **[Default]** Chaser 5,
  turret, kiter and boss 6, with the rule switch `enemy_sight_capped_by_vision` on: no
  enemy sees farther than the player, so nothing notices them from the fog.
- **[Decided]** A hit by the player counts as a sighting at the player's position
  (switch `damage_alerts_enemies`). Terrain damage tells an enemy nothing. A hit on the
  last move of a turn is answered in the same enemy phase.
- **[Decided]** Idle patterns move enemies for real, so the player can watch an enemy
  before it notices them. The guarantees of generated rooms (17) hold at the start of a
  room only. An idle pattern with a post walks back to it first.
- **[Default]** Patterns (`EnemyDef.idle`, none = stands still): **wander** (chaser: walks
  to a random tile, rests 2 actions, picks the next; an optional leash keeps it near its
  post), **pace** (kiter), **patrol** (boss; the stops are derived by the enemy itself,
  spread as far apart as its surroundings allow).
- **[Default]** What searching means is up to the type: chaser and shooter walk to where
  they last saw the player, turret and kiter wait, the boss blocks the way to the exit.
- **[Default]** A telegraphed attack is carried out whatever the enemy knows by then.
- **[Default]** Enemies keep off hazards and exit tiles (`enemies_avoid`) unless there is
  no other way, and stop beside one they are searching.

## 9. Vision and fog of war

- **[Decided]** There is fog of war with a limited vision range, and it is linked to what
  enemies see (8.6).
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

**[Default]** (2027-01-02) T switches between the plain look and art, for trying out pictures
(stored in `local/settings.cfg`, off at first). `src/view/art.gd` lists every picture by
hand: tiles, player, enemies, projectile, fog. What has none keeps its plain look; a tile
without one is its colour shaded over the empty tile. The tilemap is one row of square tiles.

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
- **Enemy types**: health, damage, sight range, pursuit steps, idle pattern, movement and
  attack parameters, fire interval, projectile speed and damage.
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

### 12.1 Cards, hotbar and attack feedback (2026-12-13)

Picked by the team from a page of mockups (Session 4).

- **[Decided]** Every choice shows its options as **cards** in a row: colour box with a sign
  for the kind, rarity band, name, kind, description and the number key. All cards have
  one size; long text is cut off. The rarest tier glows. (`ItemCard`; options report
  `get_kind()`, `get_rarity()`, `get_color()`.) Turning the cards over one by one, from
  left to right, is a later addition.
- **[Decided]** A **hotbar under the board** holds passive items, the active item (F), the
  consumables (1-3) and the weapons, one slot each. Empty slots are dashed so the limits
  show; a cooldown shades its slot like a clock. Hovering a slot shows the item's card.
- **[Decided]** Telegraphed attacks are drawn **in the attacker's colour**, each enemy with
  its own inset, with an arrow from the enemy (left out when the attack surrounds it).
  Hovering a marked tile shows who strikes it and the damage added up. Health that the
  marked attacks would take if the player stays **blinks red** (after the shield).
  Telegraphs carry their damage (`Unit.telegraph_damage`).
- **[Decided] (2027-01-01)** An enemy shows what it knows in its box: greyed while
  unaware, "!" on red in the corner while it sees the player, "?" on yellow while it
  searches. The enemy phase is also shown for an unaware enemy that idles in view.
- **[Decided]** Hit feedback: the attacker **lunges** towards its target, damage **rises as
  a number** from the unit hit ("blocked" for the shield), and a hit on the player **shakes
  the board** and lets its edge glow red.
- Not yet: the enemies act one after the other, so every lunge in an enemy phase plays at
  the same moment.

### 12.2 Moves of the turn (2026-12-28)

- **[Decided]** A row of big arrows above the board shows the moves of the turn, one arrow
  per move (`player_moves_per_turn`): green while still to make, grey once made.
  (`MoveIndicator`, `Game.turn_moves_used()`.)
- **[Default]** The arrows count world steps, so wading into slow terrain greys out two.
  All arrows are grey while the enemy phase is shown and once the room is won or lost.
  The row takes board height: tiles are 32 px instead of 36 px at 1280x720.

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
| Weapons (which abilities each has, rarity) | `data/weapons/*.tres` |
| Rarities (roll weight) | `data/rarities/*.tres` |
| Classes (which moves each has) | `data/classes/*.tres` |
| Abilities (pattern, rotatable, area, effects) | `data/abilities/*.tres` |
| Enemy types and their behaviour parameters | `data/enemies/*.tres` |
| Tile types, hazard damage, slow cost, pickup options | `data/tiles/*.tres` |
| Room layout | `data/rooms/room_01.txt` (legend in the file) |
| Generated rooms (size, rules, budget) | `data/rooms/generated.tres`, threat per enemy in `data/enemies/*.tres` |

A new tile or enemy type is a new file in its folder with its own `symbol`; it is picked up
automatically and can then be typed into the room file. New effect, behaviour, tile-effect
or phase kinds are one small script each under `src/core`. Rules live in `src/core` and do
not touch the scene tree; `src/view` only draws. Rules tests:
`godot --headless --path . --script res://tests/run_tests.gd`.

**Sandbox (2026-11-27)**

`Ctrl+D` opens a debug and editing layer over the running game. It edits the room (paint
tiles, place enemies and the player start, change the size), the abilities (create, delete,
pattern, rotatable, mirrorable, effects, shared area and an own area per effect, which ones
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
- Not in the sandbox: the rule switches, pickup contents, new kinds of enemy behaviour.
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
- **Noticing** is checked at the end of a step, so an enemy that has just noticed the
  player first fights on the following step (8.6). Whether an alerted enemy still sees
  the player is checked when it acts.
- **"N tiles"** for vision and sight range is a straight-line (Euclidean) radius.
  Manhattan and Chebyshev are available as a switch.
- **Stun** does not stack: a new stun replaces a shorter remaining one.
- **Chaser** attacks only if it is adjacent after the player's move. At equal speed it
  therefore never hits a player who keeps moving away; it hits when the player moves
  alongside or toward it, or is cornered.
- **Shooter**: the projectile appears on the shooter's tile and already advances one tile in
  the step it is fired. While lined up but reloading, the shooter stands still.
- **Projectile and sidestep**: a player who steps into a projectile's tile is hit, from any
  side (section 4).
- **Boss**: on its 4th action it marks the 3x3 around itself instead of moving, and on its
  next action deals 2 damage there. Then the count starts again, so a slam comes every 5
  actions. A stun delays the slam, it does not cancel it.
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
- **Room 01** has six enemies: three chasers, a turret, a kiter and the boss below the
  exit.

## 15. Classes (2026-12-12)

- **[Default]** A class is a named set of move types (`data/classes`: Fighter steps, Mage
  steps and stands still, Ranger steps and steps diagonally). The player has the moves of
  all their classes, at most `max_classes` (2) classes, and starts as a Fighter.
- **[Default]** Moves limit the reward pools: an ability is only offered if the player's
  moves can walk its pattern. Rule switch `moves_limit_pools`.

## 16. Weapons (2026-12-12)

- **[Default]** A weapon is a named set of abilities (`data/weapons`: Spear, Sword, Staff,
  Bow). The player has the abilities of the weapons they carry, at most `max_weapons` (1),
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

## 17. Generated rooms (2026-12-29)

Replaces "every room of a run is `room_01`" from 3.1. Reasoning and the Python prototype
the rules were tuned in are kept outside the repo (developer notes of 2026-12-28).

- **[Decided]** Every room of a run is generated; there is no pool of hand-built rooms.
  `room_01` stays as the room the sandbox starts from and as the fallback.
- **[Decided]** The generator keeps, for every tile, the set of things it may still become,
  and rules remove possibilities (`PossibilityGrid`, `RoomRule`). Rooms are valid by
  construction as far as possible, not generated and thrown away.
- **[Decided]** Terrain is decided first, then enemies and pickups, in two passes over the
  same grid with the same kind of rules, so a rule can move between the passes in data
  (`data/rooms/generated.tres`). **[Default]** Start and exit are fixed before the
  terrain, not in the second pass: the route that guarantees a way out runs between them.
- **[Decided]** Solvable: exit, every enemy and every pickup can be reached, the exit
  without forced damage, and there are no enclosed spaces.
- **[Decided]** Start and exit sit on opposite walls. A corner start allows the exit on
  either wall opposite the corner's walls; never on an adjacent wall.
- **[Decided]** Enemies come from a budget that grows with the room number. At least 60%
  of them start 8 or more walking steps from the player. The others may be closer, never
  adjacent, and the player never takes damage at the start that they cannot prevent.
  Some enemies start in the fog.
- **[Decided]** The last room of a run is a boss room. (2027-01-02: every room has the
  boss the boss plan names, see 8.3.)
- **[Decided]** Works for any room size; a random size within a range later. **[Default]**
  12x12 for now (2027-01-02, was 16x16): on trial, as running to the exit was too easy.
  Size does not depend on the length of the run.
- **[Decided]** Tiles are drawn at a fixed 32 px (see 12.2), with pixel art in mind.
  **[Default]** A room too large for the board is drawn smaller.
- **[Default]** Closer enemies keep 4 walking steps; no shooter starts with a clear line
  onto the start tile; the tiles around the start are floor; the far 60% start out of
  sight.
- **[Default]** Threat: chaser 2, turret 3, kiter 4, boss 8, shooter 0
  (`EnemyDef.threat`, 0 = never generated). Budget 10, plus 4 per room after the first, at most 26 and at most 20 per
  100 tiles of the room.
- **[Default]** Boss rooms: the same generator, the planned boss near the exit, the rest
  of the budget in other enemies. Bosses are never drawn as regular enemies. An endless
  run follows the plan as far as it goes.
- **[Default]** 1 or 2 pickup tiles per room, 6 or more steps from the start. Hazard and
  slow terrain in small patches, 2 to 6 and up to 5 tiles, the same in every room.
- **[Default]** Walls grow from a few seeds into straight segments and mostly keep off
  the room edge. Gaps one tile wide and walls touching only at a corner are kept from
  forming; where two such rules contradict each other the tile stays open. A sealed
  pocket gets a door two tiles wide.
- **[Default]** A room is at least 9 tiles per side, so the far enemies fit.
- **[Default]** Every generated room is checked once more (`RoomValidator`). A room with
  a problem is generated again from the next attempt seed, then replaced by `room_01`;
  both leave a warning in the log, and neither happened in the prototype's test runs.
- **[Decided]** A run has a seed (`RunState.seed`, from `random_seed` or rolled); the same
  seed gives the same rooms. The side panel shows it.
- **[Default]** Sandbox: the Map tab plays generated rooms until the map is edited;
  "Generate" fills the map with a generated room to edit.

## 18. Decision log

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
| 19 | Enemies are unaware or alerted, with idle patterns and a sight range per type | The player can watch an enemy first and choose how to approach; losing an enemy is possible. |
| 20 | Turret and kiter replace the shooter; the boss guards the exit | Ranged enemies stay back, melee comes at the player, the boss makes leaving cost something. |
