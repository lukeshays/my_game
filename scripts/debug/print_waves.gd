extends SceneTree
## Prints waves 1-10 of a run, to read and tune WaveGeneratorConfig. From the
## project root, with an optional seed (random if left out):
##   godot --headless --script res://scripts/debug/print_waves.gd -- 1234
## The totals and the list below each wave are its WavePreview, as the player gets
## it without sabotage. HP includes what enemies split into; the enemy count doesn't.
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
	var seen: Array[StringName] = []
	for n in range(1, WAVES + 1):
		var wave := generator.generate(n, run_seed)
		var preview := WavePreview.new(wave, seen)
		var parts := PackedStringArray()
		for g in wave.groups:
			parts.append("%d %s (%.2fs)" % [g.count, g.enemy.display_name, g.spawn_interval])
		print("Wave %2d  budget %d/%d, %d enemies, %d HP, %d lives, %.0f / %.0f s" % [
				n, wave.get_budget_cost(), generator.config.get_budget(n), preview.enemy_count,
				preview.total_health, preview.lives_at_risk, wave.get_spawn_duration(), wave.get_estimated_duration(PATH_LENGTH)])
		print("         groups: " + ", ".join(parts))
		for entry in preview.entries:
			var note := entry.get_split_note()
			print("         %3d x %s%s%s" % [entry.count, entry.enemy.display_name,
					" (%s)" % note if note != "" else "", "  NEW" if entry.is_new else ""])
			if entry.is_new:
				seen.append(entry.enemy.id)
	quit()
