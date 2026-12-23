class_name ParryEffect
extends ItemEffect
## A chance to parry an attack by an enemy next to the player (diagonals
## too): the player ignores it and the attacker takes its damage instead, as
## melee damage. Projectiles and terrain cannot be parried.

@export_range(0.0, 1.0, 0.01) var chance := 0.5


func on_player_attacked(state: GameState, item: ItemDef, hit: Hit) -> void:
	if hit.cancelled or hit.projectile or hit.source == null or hit.source.is_player:
		return
	if not Grid.within(state.player.pos, hit.source.pos, 1, Grid.Metric.CHEBYSHEV):
		return
	if state.rng.randf() >= chance:
		return
	hit.cancelled = true
	state.item_note(item, "you parry the %s" % hit.source.display_name())
	var back := Hit.new(hit.source, hit.total(), state.player)
	back.melee = true
	state.deal(back)


func describe() -> String:
	return "%d%% chance to parry attacks by enemies next to you: they take the damage instead (melee)" % roundi(chance * 100)
