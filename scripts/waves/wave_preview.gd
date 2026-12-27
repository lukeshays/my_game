class_name WavePreview
extends RefCounted
## What the player may know about a coming wave, ready for the HUD (T41): which
## enemies and how many, how dangerous they are together, and any sabotage.
##
## A snapshot: it doesn't follow the wave. Make a new one when the wave changes,
## which is cheap. During a run, RunController.get_wave_preview() makes them:
##   run.phase_changed.connect(...)     # refresh; also comes after loading a save
##   run.upcoming_wave.changed.connect(...)   # refresh; new wave each build phase
## Connect to `changed` again in every BUILD, as each has its own WaveData.
##
## Enemies that only appear when another one splits (onion sprouts) have no entry
## of their own: the wave doesn't send them, sabotage can't remove them and they
## never come if the onion escapes. The entry of the enemy that splits says so in
## get_split_note(), and their health is included in the totals.


## One enemy type in the wave.
class Entry extends RefCounted:
	## Name, colour and stats before the wave's multipliers. Shared: never change it.
	var enemy: EnemyData
	## How many the wave sends, over all its groups.
	var count := 0
	## True if no earlier wave of this run sent this type.
	var is_new := false

	## What killing one leaves behind, such as "splits into 2 Onion Sprouts".
	## Empty for enemies that don't split.
	func get_split_note() -> String:
		var chain := enemy.get_split_chain()
		var note := ""
		for i in range(1, chain.size()):
			var amount := chain[i - 1].split_count
			note += "splits into " if i == 1 else ", then each into "
			# Good enough for the names that exist; a name with another plural
			# needs a field in EnemyData.
			note += "%d %s%s" % [amount, chain[i].display_name, "" if amount == 1 else "s"]
		return note


## One per enemy type, in order of first appearance. Empty for an empty wave.
var entries: Array[Entry] = []
## Enemies the wave sends, not counting those that appear from splitting.
var enemy_count := 0
## Damage needed to kill everything, including what enemies split into and the
## health multiplier. Not rounded.
var total_health := 0.0
## Lives lost if every enemy walks to the exit unharmed.
var lives_at_risk := 0
## The wave's multipliers: 1.0 is normal, 0.8 means 20% less.
var health_multiplier := 1.0
var speed_multiplier := 1.0
## True if slowing sabotage can't slow the wave any further.
var is_at_speed_floor := false


## `seen_enemies` are the ids of the types that earlier waves of the run sent.
func _init(wave: WaveData, seen_enemies: Array[StringName] = []) -> void:
	health_multiplier = wave.health_multiplier
	speed_multiplier = wave.speed_multiplier
	is_at_speed_floor = not wave.can_slow_down()
	for enemy in wave.get_enemy_types():
		var entry := Entry.new()
		entry.enemy = enemy
		entry.is_new = not seen_enemies.has(enemy.id)
		for g in wave.groups:
			if g.enemy == enemy:
				entry.count += g.count
		entries.append(entry)
		enemy_count += entry.count
		total_health += enemy.get_total_health() * entry.count * health_multiplier
		lives_at_risk += enemy.lives_cost * entry.count
