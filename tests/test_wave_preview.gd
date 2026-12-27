extends SceneTree
## Headless tests for WavePreview, WaveData's changed signal and the run's list of
## seen enemies (T25). Run from the project root:
##   godot --headless --script res://tests/test_wave_preview.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const SEED := 12345

var _failures := 0
var _checks := 0


## Accepts every wave; the test ends it with RunController.skip_wave().
class FakeSpawner extends WaveSpawner:
	func start_wave(_wave_data: WaveData) -> bool:
		return true

	func stop_wave() -> Dictionary:
		return {}


## Wave n sends the n-th list of enemies, two of each.
class ListGenerator extends WaveGenerator:
	var lists: Array = []

	static func make_group(id: StringName, count: int) -> WaveGroup:
		var g := WaveGroup.new()
		g.enemy = EnemyRegistry.get_enemy(id)
		g.count = count
		return g

	func generate(number: int, _seed_value: int) -> WaveData:
		var wave := WaveData.new()
		for id: StringName in lists[number - 1]:
			wave.groups.append(make_group(id, 2))
		return wave


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_entries()
	_test_totals()
	_test_split_note()
	_test_sabotage()
	_test_empty_wave()
	_test_changed_signal()
	_test_card_refreshes()
	_test_new_this_run()
	_test_removed_stays_new()
	_test_save()
	_test_generated_run()
	if _failures == 0:
		print("Wave preview tests: all %d checks passed" % _checks)
	else:
		printerr("Wave preview tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## 3 carrots, 2 onions, 5 pea pods, 1 more carrot.
func _wave() -> WaveData:
	var w := WaveData.new()
	for part: Array in [[&"carrot", 3], [&"onion", 2], [&"pea_pod", 5], [&"carrot", 1]]:
		w.groups.append(ListGenerator.make_group(part[0], part[1]))
	return w


## [[id, count], ...]
func _list(p: WavePreview) -> Array:
	return p.entries.map(func(e: WavePreview.Entry) -> Array: return [e.enemy.id, e.count])


func _new_ids(p: WavePreview) -> Array:
	return p.entries.filter(func(e: WavePreview.Entry) -> bool: return e.is_new) \
			.map(func(e: WavePreview.Entry) -> StringName: return e.enemy.id)


func _test_entries() -> void:
	var p := WavePreview.new(_wave())
	_check(_list(p) == [[&"carrot", 4], [&"onion", 2], [&"pea_pod", 5]],
			"one entry per type, counts added up, first appearance first (got %s)" % [_list(p)])
	_check(p.entries[0].enemy == EnemyRegistry.get_enemy(&"carrot"), "entries carry the EnemyData")
	_check(p.enemy_count == 11, "enemy count without sprouts")
	_check(_new_ids(p) == [&"carrot", &"onion", &"pea_pod"], "all new when nothing was seen")
	_check(_new_ids(WavePreview.new(_wave(), [&"carrot", &"pea_pod"])) == [&"onion"], "seen types are not new")


func _test_totals() -> void:
	var p := WavePreview.new(_wave())
	var carrot := EnemyRegistry.get_enemy(&"carrot")
	var onion := EnemyRegistry.get_enemy(&"onion")
	var pea := EnemyRegistry.get_enemy(&"pea_pod")
	var onion_hp := onion.max_health + onion.split_count * onion.split_into.max_health
	_check(is_equal_approx(p.total_health, 4 * carrot.max_health + 2 * onion_hp + 5 * pea.max_health),
			"HP includes the sprouts (got %s)" % p.total_health)
	_check(p.lives_at_risk == 4 * carrot.lives_cost + 2 * onion.lives_cost + 5 * pea.lives_cost,
			"lives if everything escapes (got %d)" % p.lives_at_risk)
	_check(p.health_multiplier == 1.0 and p.speed_multiplier == 1.0 and not p.is_at_speed_floor, "no sabotage")


func _test_split_note() -> void:
	var p := WavePreview.new(_wave())
	_check(p.entries[1].get_split_note() == "splits into 2 Onion Sprouts", "note on the onion")
	_check(p.entries[0].get_split_note() == "", "no note on enemies that don't split")
	var parent := EnemyData.new()
	parent.split_into = EnemyRegistry.get_enemy(&"onion")
	parent.split_count = 1
	var entry := WavePreview.Entry.new()
	entry.enemy = parent
	_check(entry.get_split_note() == "splits into 1 Onion, then each into 2 Onion Sprouts",
			"every step of a chain, singular for 1 (got %s)" % entry.get_split_note())


func _test_sabotage() -> void:
	var wave := _wave()
	var before := WavePreview.new(wave)
	wave.health_multiplier *= 0.8
	wave.slow_down(0.7)
	var p := WavePreview.new(wave)
	_check(is_equal_approx(p.total_health, before.total_health * 0.8), "health multiplier in the total")
	_check(is_equal_approx(p.health_multiplier, 0.8) and is_equal_approx(p.speed_multiplier, 0.7), "multipliers shown")
	_check(not p.is_at_speed_floor, "can still be slowed")
	_check(before.health_multiplier == 1.0, "an older preview doesn't change")
	wave.slow_down(0.7)
	p = WavePreview.new(wave)
	_check(p.speed_multiplier == WaveData.MIN_SABOTAGED_SPEED and p.is_at_speed_floor, "at the speed floor")
	wave.remove_enemy_type(&"onion")
	p = WavePreview.new(wave)
	_check(_list(p) == [[&"carrot", 4], [&"pea_pod", 5]] and p.enemy_count == 9, "onions gone")
	var onion := EnemyRegistry.get_enemy(&"onion")
	_check(is_equal_approx(p.total_health, (before.total_health - 2 * onion.get_total_health()) * 0.8),
			"their HP and that of their sprouts too")
	_check(p.lives_at_risk == before.lives_at_risk - 2 * onion.lives_cost, "and their lives")


func _test_empty_wave() -> void:
	var p := WavePreview.new(WaveData.new())
	_check(p.entries.is_empty() and p.enemy_count == 0 and p.total_health == 0.0 and p.lives_at_risk == 0,
			"an empty wave has an empty preview")


func _test_changed_signal() -> void:
	var wave := _wave()
	var count := [0]
	wave.changed.connect(func() -> void: count[0] += 1)
	wave.health_multiplier *= 0.8
	_check(count[0] == 1, "changed after health sabotage")
	wave.slow_down(0.5)
	_check(count[0] == 2, "changed after slow_down")
	wave.remove_enemy_type(&"onion")
	_check(count[0] == 3, "changed after remove_enemy_type")
	wave.health_multiplier *= 1.0
	wave.slow_down(0.5)
	wave.remove_enemy_type(&"onion")
	_check(count[0] == 3, "not when nothing changed")
	wave.copy().health_multiplier = 0.1
	_check(count[0] == 3, "a copy has its own signal")


func _make_run(lists: Array) -> RunController:
	var run := RunController.new()
	run.spawner = FakeSpawner.new()
	var generator := ListGenerator.new()
	generator.lists = lists
	run.generator = generator
	return run


func _free_run(run: RunController) -> void:
	run.spawner.free()
	run.free()


func _next_build(run: RunController) -> void:
	_check(run.end_build_phase() and run.skip_wave() and run.finish_reward(), "on to the next build phase")


## The way the HUD would do it, with the real sabotage effect.
func _test_card_refreshes() -> void:
	var run := _make_run([[&"carrot", &"onion"]])
	var shown: Array[WavePreview] = []
	run.phase_changed.connect(func(phase: RunController.Phase, _previous: RunController.Phase) -> void:
			if phase == RunController.Phase.BUILD:
				shown.append(run.get_wave_preview())
				run.upcoming_wave.changed.connect(func() -> void: shown.append(run.get_wave_preview())))
	run.start_run(SEED)
	_check(shown.size() == 1 and _list(shown[0]) == [[&"carrot", 2], [&"onion", 2]], "shown when building starts")
	var effect := SabotageWaveEffect.new()
	effect.health_multiplier = 0.8
	effect.speed_multiplier = 0.7
	effect.remove_enemy_id = &"onion"
	effect.apply(run.upcoming_wave, null)
	var last := shown[-1]
	_check(_list(last) == [[&"carrot", 2]] and is_equal_approx(last.health_multiplier, 0.8)
			and is_equal_approx(last.speed_multiplier, 0.7), "the last refresh shows the whole card")
	_free_run(run)


func _test_new_this_run() -> void:
	var run := _make_run([[&"pea_pod"], [&"pea_pod", &"carrot"], [&"carrot", &"pea_pod"]])
	_check(run.get_wave_preview() == null, "no preview before a run")
	run.start_run(SEED)
	_check(_new_ids(run.get_wave_preview()) == [&"pea_pod"], "wave 1 is all new")
	_check(_new_ids(run.get_wave_preview()) == [&"pea_pod"], "looking doesn't make it seen")
	run.end_build_phase()
	_check(run.get_wave_preview() == null, "no preview during a wave")
	run.skip_wave()
	_check(run.get_wave_preview() == null, "no preview during the reward")
	run.finish_reward()
	_check(_new_ids(run.get_wave_preview()) == [&"carrot"], "only the carrot is new in wave 2")
	_next_build(run)
	_check(_new_ids(run.get_wave_preview()).is_empty(), "nothing new in wave 3")
	run.start_run(SEED)
	_check(_new_ids(run.get_wave_preview()) == [&"pea_pod"], "a new run starts over")
	_free_run(run)


func _test_removed_stays_new() -> void:
	var run := _make_run([[&"pea_pod", &"onion"], [&"pea_pod", &"onion"]])
	run.start_run(SEED)
	run.upcoming_wave.remove_enemy_type(&"onion")
	_next_build(run)
	_check(_new_ids(run.get_wave_preview()) == [&"onion"], "a type removed before it came is still new")
	_free_run(run)


func _test_save() -> void:
	var lists := [[&"pea_pod"], [&"pea_pod", &"carrot"], [&"carrot", &"potato"]]
	var run := _make_run(lists)
	run.start_run(SEED)
	_next_build(run)
	run.upcoming_wave.health_multiplier = 0.8
	var saved := run.to_dict()
	var loaded := _make_run(lists)
	loaded.start_run(SEED)
	loaded.end_build_phase() # Whatever this run saw must not leak into the loaded one.
	loaded.seen_enemies.append(&"carrot")
	_check(loaded.from_dict(JSON.parse_string(JSON.stringify(saved))), "save loads")
	_check(loaded.to_dict() == saved and loaded.seen_enemies == run.seen_enemies, "round trip through JSON")
	_check(_new_ids(loaded.get_wave_preview()) == [&"carrot"], "the carrot is still new after loading")
	_check(is_equal_approx(loaded.get_wave_preview().health_multiplier, 0.8), "the sabotage still shows")
	_next_build(loaded)
	_check(_new_ids(loaded.get_wave_preview()) == [&"potato"], "and the run goes on from there")
	_free_run(run)
	_free_run(loaded)


## With the real generator, each type is new exactly once.
func _test_generated_run() -> void:
	var run := _make_run([])
	run.generator = WaveGenerator.new()
	run.start_run(SEED)
	var introduced: Array = []
	for n in range(1, 11):
		var p := run.get_wave_preview()
		_check(p.enemy_count == run.upcoming_wave.get_enemy_count(), "wave %d count matches" % n)
		introduced.append_array(_new_ids(p))
		if n < 10:
			_next_build(run)
	introduced.sort()
	var all: Array = EnemyRegistry.PATHS.keys()
	all.sort()
	_check(introduced == all, "every type introduced exactly once (got %s)" % [introduced])
	_free_run(run)
