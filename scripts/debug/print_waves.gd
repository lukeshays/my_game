extends SceneTree
## Prints waves 1-10 of a run, to read and tune WaveGeneratorConfig. From the
## project root, with an optional seed (random if left out):
##   godot --headless --script res://scripts/debug/print_waves.gd -- 1234
## HP includes what enemies split into; the enemy count doesn't.
## Not part of the game.

const WAVES := 10
## Path length of the Candy Meadow map, in cells.
const PATH_LENGTH := 37.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	randomize()
	var run_seed := int(args[0]) if not args.is_empty() else WaveGenerator.new_run_seed()
	var generator := WaveGenerator.new()
	print("Run seed %d. Times: last spawn / longest possible wave." % run_seed)
	for n in range(1, WAVES + 1):
		var wave := generator.generate(n, run_seed)
		var health := 0.0
		var lives := 0
		var parts := PackedStringArray()
		for g in wave.groups:
			health += g.enemy.get_total_health() * g.count
			lives += g.enemy.lives_cost * g.count
			parts.append("%d %s (%.2fs)" % [g.count, g.enemy.display_name, g.spawn_interval])
		print("Wave %2d  budget %d/%d, %d enemies, %d HP, %d lives, %.0f / %.0f s" % [
				n, wave.get_budget_cost(), generator.config.get_budget(n), wave.get_enemy_count(),
				health, lives, wave.get_spawn_duration(), wave.get_estimated_duration(PATH_LENGTH)])
		print("         " + ", ".join(parts))
	quit()
