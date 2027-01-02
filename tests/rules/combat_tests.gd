extends "res://tests/rules_test.gd"

func attack(tiles: Array[Vector2i], damage: int) -> UnitAction:
	return UnitActions.Attack.new(tiles, damage)


func ability_on_step_right(area: Array[Vector2i], effect: AbilityEffect) -> AbilityDef:
	var ability := AbilityDef.new()
	ability.id = &"test_ability"
	ability.sequence = [Vector2i.RIGHT] as Array[Vector2i]
	ability.rotatable = false
	ability.area = area
	ability.effects = [effect] as Array[AbilityEffect]
	return ability


## One move per turn, and a player whose weapon has only `ability`.
func armed(room: String, ability: AbilityDef, overrides: Dictionary = {}) -> Game:
	var rules := {"player_moves_per_turn": 1, "win_on_all_enemies_dead": false}
	rules.merge(overrides, true)
	var game := make(room, rules)
	var weapon := WeaponDef.new()
	weapon.id = &"test_weapon"
	weapon.abilities = [ability] as Array[AbilityDef]
	game.config.player = game.config.player.duplicate()
	game.config.player.weapons = [weapon] as Array[WeaponDef]
	game.restart()
	return game


# --- damage, shield and death ------------------------------------------------

func test_attack_costs_health_and_tells_who_struck() -> void:
	var game := quiet("Pc")
	var player := game.state.player
	var striker := scripted(game.state.enemies[0], [attack([Vector2i(0, 0)], 2)])
	player.hp = 5
	var hits := record_events(game, &"damaged")
	var blocked := record_events(game, &"shield_blocked")
	stand_still(game)
	eq([player.hp, blocked.size()], [3, 0], "two health lost, nothing blocked without a shield")
	eq(hits.map(func(hit: Dictionary) -> Array: return [hit.unit, hit.amount, hit.pos, hit.source]), [[player, 2, Vector2i(0, 0), striker]], "announced once")


func test_shield_takes_damage_before_health() -> void:
	var game := quiet("Pc")
	var player := game.state.player
	var here: Array[Vector2i] = [Vector2i(0, 0)]
	scripted(game.state.enemies[0], [attack(here, 1), attack(here, 3)])
	player.hp = 5
	player.shield = 2
	var blocked := record_events(game, &"shield_blocked")
	var hits := record_events(game, &"damaged")
	stand_still(game)
	eq([player.shield, player.hp, hits.size()], [1, 5, 0], "a fully blocked attack costs no health")
	eq(game.state.is_flawless(), true, "and the room is still flawless")
	stand_still(game)
	eq([player.shield, player.hp], [0, 3], "what the shield cannot block costs health")
	eq(blocked.map(func(block: Dictionary) -> int: return block.amount), [1, 1], "one point blocked each time")
	eq(hits.map(func(hit: Dictionary) -> int: return hit.amount), [2], "only lost health counts as damage")
	eq(game.state.is_flawless(), false, "no longer flawless")


func test_enemies_do_not_hurt_each_other() -> void:
	var game := quiet("Pcc")
	var everywhere: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
	var striker := scripted(game.state.enemy_at(Vector2i(1, 0)), [attack(everywhere, 1)], 3)
	var bystander := scripted(game.state.enemy_at(Vector2i(2, 0)), [], 3)
	game.state.player.hp = 5
	stand_still(game)
	eq([game.state.player.hp, striker.hp, bystander.hp], [4, 3, 3], "only the player is hit")


func test_own_ability_hurts_the_player_only_with_the_rule() -> void:
	var around_landing: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]
	var health_left := func(self_damage: bool) -> Array:
		var game := armed("P.c", ability_on_step_right(around_landing, damage(1)), {"self_damage": self_damage})
		var enemy := scripted(game.state.enemies[0], [], 3)
		game.state.player.hp = 5
		moves(game, "R")
		return [game.state.player.hp, enemy.hp]
	eq(health_left.call(false), [5, 2], "off: only the enemy")
	eq(health_left.call(true), [4, 2], "on: both")


func test_invulnerable_player_takes_no_damage() -> void:
	var game := quiet("Pc", {"player_invulnerable": true})
	scripted(game.state.enemies[0], [attack([Vector2i(0, 0)], 1)])
	game.state.player.shield = 1
	stand_still(game)
	eq([game.state.player.hp, game.state.player.shield], [game.state.player.max_hp, 1], "health and shield untouched")


func test_killed_enemy_leaves_the_board_before_it_acts() -> void:
	var ahead: Array[Vector2i] = [Vector2i(1, 0)]
	var game := armed("P.c.", ability_on_step_right(ahead, damage(3)))
	var enemy := scripted(game.state.enemies[0], [attack([Vector2i(1, 0)], 1)], 3)
	var died := record_events(game, &"died")
	moves(game, "R")
	eq(game.state.enemies.size(), 0, "gone")
	eq(died.map(func(death: Dictionary) -> Array: return [death.unit, death.pos]), [[enemy, Vector2i(2, 0)]], "announced with its tile")
	eq(game.state.player.hp, game.state.player.max_hp, "its attack never happened")
	eq(game.try_move(R), true, "its tile is free")


func test_abilities_reach_past_walls_unless_the_rule_says_no() -> void:
	var two_ahead: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0)]
	var struck := func(room: String, walls_block: bool) -> bool:
		var game := armed(room, ability_on_step_right(two_ahead, damage(1)), {"walls_block_effects": walls_block})
		var enemy := scripted(game.state.enemies[0], [], 3)
		moves(game, "R")
		return enemy.hp == 2
	eq(struck.call("P.#c", false), true, "a wall does not stop it")
	eq(struck.call("P.#c", true), false, "with the rule it does")
	eq(struck.call("P..c", true), true, "and a free line is still hit")


# --- stun --------------------------------------------------------------------

func area_stun(turns: int) -> ItemDef:
	var effect := AreaStunEffect.new()
	effect.turns = turns
	effect.radius = 2
	return usable(ItemDef.Kind.CONSUMABLE, effect, StringName("stun_%d" % turns))


func test_longer_stun_replaces_a_shorter_one() -> void:
	for order: Array in [[3, 1], [1, 3]]:
		var game := quiet("P.c.")
		var enemy := scripted(game.state.enemies[0], [walk(Vector2i(3, 0))])
		for turns: int in order:
			var horn := area_stun(turns)
			game.state.gain_item(horn)
			game.use_item(horn)
		stand_still(game, 3)
		eq(enemy.pos, Vector2i(2, 0), "stunned for %s: three actions skipped" % [order])
		stand_still(game)
		eq(enemy.pos, Vector2i(3, 0), "stunned for %s: acts on the fourth" % [order])


# --- combat ------------------------------------------------------------------

func test_loop_kills_chaser_and_wins() -> void:
	var game := classic("....\n....\n.Pc.\n....")
	game.state.enemies[0].stun = 99
	moves(game, "ULDR") # ends where it started, facing right at the chaser
	eq(game.state.enemies.size(), 0, "chaser removed")
	eq(game.state.status, GameState.Status.WON, "all enemies dead wins")


func test_lstrike_damages_and_stuns() -> void:
	var game := classic("...s.\n..s..\nP....\n.....")
	var beside := game.state.enemies[0] if game.state.enemies[0].pos == Vector2i(2, 1) else game.state.enemies[1]
	var far := game.state.enemies[0] if beside == game.state.enemies[1] else game.state.enemies[1]
	beside.stun = 1 # keep it from firing on the first step
	far.alerted = false
	moves(game, "UR") # ends on (1,1) facing right
	eq(beside.hp, 1, "directly in front: 1 damage")
	eq(beside.stun, 0, "and stunned (consumed by the skipped action)")
	eq(far.hp, 1, "tip of the cone: 1 damage")
	eq(game.state.projectiles.size(), 0, "stunned shooter did not fire")


func test_stunned_enemy_skips_one_action() -> void:
	var game := classic("P...\n....\n....\n...c")
	var chaser := game.state.enemies[0]
	game.state.alert(chaser)
	chaser.stun = 1
	moves(game, "R")
	eq(chaser.pos, Vector2i(3, 3), "skipped its action")
	moves(game, "L")
	check(chaser.pos != Vector2i(3, 3), "acts again afterwards")


func test_shooter_fires_stepping_projectile() -> void:
	var game := classic(".P.....s", {"win_on_all_enemies_dead": false, "enemy_sight_capped_by_vision": false})
	moves(game, "L")
	eq(game.state.projectiles.size(), 1, "fired when lined up")
	eq(game.state.projectiles[0].pos, Vector2i(6, 0), "projectile advanced one tile")
	moves(game, "R")
	eq(game.state.projectiles.size(), 1, "fire interval respected")
	moves(game, "R")
	eq(game.state.projectiles.size(), 1, "fire interval respected")
	eq(game.state.player.hp, 3, "not hit yet")
	moves(game, "R") # player (3,0), first projectile enters the tile
	eq(game.state.player.hp, 2, "projectile hit")
	eq(game.state.projectiles.size(), 1, "old projectile gone, new one fired after 3 steps")


func test_projectile_swap_hits_and_sidestep_dodges() -> void:
	var swap := classic(".P....", NO_KILL_WIN)
	swap.state.spawn_projectile(Vector2i(2, 0), L, 1, 1)
	moves(swap, "R")
	eq(swap.state.player.hp, 2, "swapping tiles is a hit")
	eq(swap.state.projectiles.size(), 0, "projectile destroyed")

	var dodge := classic(".P....\n......", NO_KILL_WIN)
	dodge.state.spawn_projectile(Vector2i(2, 0), L, 1, 1)
	moves(dodge, "D")
	eq(dodge.state.player.hp, 3, "stepping aside dodges")
	eq(dodge.state.projectiles[0].pos, Vector2i(1, 0), "projectile flew on")


func test_projectile_destroyed_by_wall() -> void:
	var game := classic("P..\n#..", NO_KILL_WIN)
	game.state.spawn_projectile(Vector2i(2, 1), L, 1, 1)
	moves(game, "R")
	eq(game.state.projectiles.size(), 1, "still flying")
	moves(game, "R")
	eq(game.state.projectiles.size(), 0, "destroyed by the wall")


func test_boss_telegraphs_then_slams() -> void:
	var game := quiet(".......\nP..B...\n.......")
	game.state.player.hp = 99
	var boss := game.state.enemies[0]
	var telegraphed := false
	var cleared_after := false
	for i in 8:
		stand_still(game)
		if not boss.telegraph.is_empty():
			telegraphed = true
		elif telegraphed:
			cleared_after = true
	check(telegraphed, "boss marked tiles")
	check(cleared_after, "telegraph resolved on a later step")


func test_telegraph_tells_the_damage_and_who_attacks() -> void:
	var game := quiet(".......\nP..B...\n.......")
	game.state.player.hp = 99
	var boss := game.state.enemies[0]
	for i in 8:
		stand_still(game)
		if not boss.telegraph.is_empty():
			break
	check(not boss.telegraph.is_empty(), "the boss telegraphs")
	if boss.telegraph.is_empty():
		return
	var marked := boss.telegraph[0]
	eq(boss.telegraph_damage, 2, "the telegraph carries the slam damage")
	eq(game.state.attackers_of(marked), [boss] as Array[Unit], "the boss attacks the marked tile")
	eq(game.state.threat_at(marked), 2, "two damage land there")
	eq(game.state.threat_at(Vector2i(0, 0)), 0, "nothing on unmarked tiles")
	var player := game.state.player
	player.pos = marked
	player.hp = 3
	eq(game.state.threatened_health(), 2, "standing there costs two health")
	player.shield = 1
	eq(game.state.threatened_health(), 1, "the shield takes one")
	player.shield = 0
	player.hp = 1
	eq(game.state.threatened_health(), 1, "never more than the health left")
	UnitActions.Attack.new(boss.telegraph.duplicate(), 2).execute(boss, game.state)
	eq([boss.telegraph.size(), boss.telegraph_damage], [0, 0], "the attack clears the telegraph and its damage")


# --- projectiles -------------------------------------------------------------

func test_projectile_flies_its_speed_in_its_direction() -> void:
	var landing := {U: Vector2i(3, 1), R: Vector2i(5, 3), D: Vector2i(3, 5), L: Vector2i(1, 3)}
	for dir: int in landing:
		var game := quiet("P......\n.......\n.......\n.......\n.......\n.......\n.......")
		var projectile := game.state.spawn_projectile(Vector2i(3, 3), dir, 2, 1)
		stand_still(game)
		eq(projectile.pos, landing[dir], "two tiles %s" % Grid.NAMES[dir])


func test_fast_projectile_hits_on_the_way() -> void:
	var game := quiet("..P....")
	game.state.player.hp = 5
	var hits := record_events(game, &"projectile_hit")
	var projectile := game.state.spawn_projectile(Vector2i(0, 0), R, 4, 2)
	stand_still(game)
	eq([game.state.player.hp, game.state.projectiles.size()], [3, 0], "hit once, and the projectile is gone")
	eq(hits.map(func(hit: Dictionary) -> Array: return [hit.projectile, hit.unit]), [[projectile, game.state.player]], "announced")


func test_projectile_ends_at_the_room_edge() -> void:
	var game := quiet("P...")
	game.state.spawn_projectile(Vector2i(2, 0), R, 1, 1)
	stand_still(game)
	eq(game.state.projectiles.size(), 1, "on the last tile")
	stand_still(game)
	eq(game.state.projectiles.size(), 0, "gone past it")


func test_projectile_passes_through_enemies() -> void:
	var game := quiet(".c.P")
	var enemy := scripted(game.state.enemies[0], [], 3)
	game.state.player.hp = 5
	game.state.spawn_projectile(Vector2i(0, 0), R, 3, 1)
	stand_still(game)
	eq([enemy.hp, game.state.player.hp], [3, 4], "the enemy is unharmed, the player behind it is hit")


func test_projectile_hit_is_credited_to_the_shooter() -> void:
	var game := quiet("P..c")
	var shooter := scripted(game.state.enemies[0], [UnitActions.Shoot.new(L, 1, 2), UnitActions.Shoot.new(L, 1, 2)])
	game.state.player.hp = 9
	var spawned := record_events(game, &"projectile_spawned")
	var hits := record_events(game, &"damaged")
	var flown := record_events(game, &"projectile_hit")
	stand_still(game)
	eq(spawned.size(), 1, "the shot is announced")
	eq(game.state.projectiles[0].pos, Vector2i(2, 0), "and flies in the step it is fired")
	moves(game, "R")
	eq(hits.map(func(hit: Dictionary) -> Array: return [hit.unit, hit.amount, hit.source]), [[game.state.player, 2, shooter]], "flying into the player")
	moves(game, "R")
	eq([hits.size(), flown.size()], [2, 2], "walked into the second shot")
	eq(hits[-1].source, shooter, "which is the shooter's too")


func test_abilities_destroy_projectiles_only_with_the_rule() -> void:
	var ahead: Array[Vector2i] = [Vector2i(1, 0)]
	for rule: bool in [false, true]:
		var game := armed("P.....\n......", ability_on_step_right(ahead, damage(1)), {"abilities_destroy_projectiles": rule})
		var struck := game.state.spawn_projectile(Vector2i(2, 0), R, 1, 1)
		var missed := game.state.spawn_projectile(Vector2i(2, 1), R, 1, 1)
		moves(game, "R")
		eq([game.state.projectiles.has(struck), game.state.projectiles.has(missed)], [not rule, true], "rule %s: only a projectile on a struck tile" % rule)


# --- who can enter which tile ------------------------------------------------

func test_enemy_cannot_enter_walls_units_or_the_outside() -> void:
	var blocked := {Vector2i(1, 0): "wall", Vector2i(0, 1): "player", Vector2i(2, 1): "other enemy", Vector2i(1, 2): "outside"}
	for target: Vector2i in blocked:
		var game := quiet(".#.\nPcc")
		var enemy := scripted(game.state.enemy_at(Vector2i(1, 1)), [walk(target)])
		scripted(game.state.enemy_at(Vector2i(2, 1)), [])
		stand_still(game)
		eq(enemy.pos, Vector2i(1, 1), "stays put: %s" % blocked[target])


func test_contested_tile_goes_to_the_player() -> void:
	var game := quiet("P.c")
	var enemy := scripted(game.state.enemies[0], [walk(Vector2i(1, 0)), walk(Vector2i(1, 0))])
	moves(game, "R")
	eq([game.state.player.pos, enemy.pos], [Vector2i(1, 0), Vector2i(2, 0)], "the player gets it")
	moves(game, "L")
	eq(enemy.pos, Vector2i(1, 0), "a tile the player has just left is free")


func test_contested_tile_goes_to_one_enemy() -> void:
	var game := quiet("P..\nc.c")
	for enemy in game.state.enemies:
		scripted(enemy, [walk(Vector2i(1, 1))])
	stand_still(game)
	var on_tile := game.state.enemies.filter(func(enemy: Unit) -> bool: return enemy.pos == Vector2i(1, 1))
	eq(on_tile.size(), 1, "never two on one tile")


func test_moving_into_an_enemy_can_swap_places() -> void:
	var game := quiet("Pc.", {"move_into_enemy": GameRules.MoveIntoEnemy.SWAP})
	var enemy := scripted(game.state.enemies[0], [])
	eq(game.try_move(R), true, "a valid move with this rule")
	eq([game.state.player.pos, enemy.pos], [Vector2i(1, 0), Vector2i(0, 0)], "both changed places")
	eq(game.state.history.moves, hist([R]), "and it counts as a move")


# --- win and lose ------------------------------------------------------------

func test_exit_wins() -> void:
	var game := classic("PE.....c")
	moves(game, "R")
	eq(game.state.status, GameState.Status.WON, "exit wins")


func test_player_advantage_on_simultaneous_resolution() -> void:
	var game := classic("cPE")
	game.state.player.hp = 1
	moves(game, "R")
	eq(game.state.status, GameState.Status.WON, "win is checked before enemies act")
	eq(game.state.player.hp, 1, "the adjacent chaser never attacked")


func test_reaching_the_exit_wins_only_with_the_rule() -> void:
	var game := quiet("PE.", {"win_on_exit": false})
	moves(game, "R")
	eq(game.state.status, GameState.Status.PLAYING, "the room goes on")


func test_all_enemies_dead_wins_only_with_the_last_one() -> void:
	var game := classic("P.^c..c")
	var first := scripted(game.state.enemy_at(Vector2i(3, 0)), [walk(Vector2i(2, 0))])
	var last := scripted(game.state.enemy_at(Vector2i(6, 0)), [])
	moves(game, "R")
	eq([game.state.enemies, game.state.status], [[last] as Array[Unit], GameState.Status.PLAYING], "one is left")
	check(not first.is_alive(), "the hazard killed the other")


func test_won_room_is_over() -> void:
	var game := classic("PE.")
	game.config.rewards = null
	var won := record_events(game, &"won")
	moves(game, "R")
	eq([won.size(), game.try_move(R)], [1, false], "announced once, no more moves")
	check(game.state.end_reason != "" and game.state.end_reason == won[0].reason, "the reason stays readable")
	eq(game.state.player.pos, Vector2i(1, 0), "the player stays on the exit")


func test_player_at_zero_health_loses() -> void:
	var game := quiet("P.c")
	var here: Array[Vector2i] = [Vector2i(0, 0)]
	scripted(game.state.enemies[0], [attack(here, 1), attack(here, 1)])
	game.state.player.hp = 2
	var lost := record_events(game, &"lost")
	stand_still(game)
	eq([game.state.status, lost.size()], [GameState.Status.PLAYING, 0], "one health left is enough")
	stand_still(game)
	eq([game.state.status, lost.size()], [GameState.Status.LOST, 1], "lost at zero")
	check(game.state.end_reason != "" and game.state.end_reason == lost[0].reason, "the reason stays readable")
	eq(game.try_move(R), false, "no more moves")
