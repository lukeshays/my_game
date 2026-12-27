extends SceneTree
## Headless tests for WaveData, WaveGroup and EnemyRegistry. Run from the project
## root (after --import, which builds the class cache):
##   godot --headless --script res://tests/test_wave_data.gd
## Exits with code 0 if all checks pass, 1 otherwise. The from_dict warnings it
## prints are expected.

const WaveDataScript := preload("res://scripts/waves/wave_data.gd")
const WaveGroupScript := preload("res://scripts/waves/wave_group.gd")
const Registry := preload("res://scripts/enemies/enemy_registry.gd")

const EXAMPLE_PATH := "res://data/waves/wave_example.tres"

var _failures := 0
var _checks := 0


func _init() -> void:
	_test_registry()
	_test_validate()
	_test_totals()
	_test_duration()
	_test_copy()
	_test_slow_down()
	_test_remove_enemy_type()
	_test_dict_round_trip()
	_test_bad_dicts()
	_test_example_file()

	if _failures == 0:
		print("WaveData tests: all %d checks passed" % _checks)
	else:
		printerr("WaveData tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _group(id: StringName, count: int, interval: float, delay: float) -> WaveGroup:
	var g := WaveGroupScript.new()
	g.enemy = Registry.get_enemy(id)
	g.count = count
	g.spawn_interval = interval
	g.start_delay = delay
	return g


## 5 pea pods, 2 potatoes, 3 more pea pods.
func _make() -> WaveData:
	var w := WaveDataScript.new()
	w.groups.append(_group(&"pea_pod", 5, 0.5, 1.0))
	w.groups.append(_group(&"potato", 2, 2.0, 3.0))
	w.groups.append(_group(&"pea_pod", 3, 1.0, 0.0))
	return w


func _test_registry() -> void:
	for id in Registry.PATHS:
		var e := Registry.get_enemy(id)
		_check(e != null and e.id == id, "registry key %s matches the id in its file" % id)
	_check(Registry.get_all().size() == Registry.PATHS.size(), "get_all returns every type")
	_check(Registry.has_id(&"carrot"), "has carrot")
	_check(not Registry.has_id(&"broccoli"), "does not have broccoli")
	_check(Registry.get_enemy(&"broccoli") == null, "unknown id gives null")
	# Only the test scans the folder: it catches a .tres missing from PATHS. Enemies
	# that only appear when a registered one splits are left out on purpose.
	var known: Array = Registry.PATHS.values()
	for enemy in Registry.get_all():
		for child in enemy.get_split_chain():
			known.append(child.resource_path)
	for file in DirAccess.get_files_at("res://data/enemies"):
		if file.ends_with(".tres"):
			_check(known.has("res://data/enemies/" + file), file + " is in the registry, or split from one that is")


func _test_validate() -> void:
	_check(_make().validate().is_empty(), "good wave is valid (got %s)" % [_make().validate()])
	_check(WaveDataScript.new().validate().size() == 1, "empty wave reported")

	var w := _make()
	w.groups[0].count = 0
	_check(w.validate().size() == 1, "zero count reported")
	w = _make()
	w.groups[1].enemy = null
	_check(w.validate().size() == 1, "null enemy reported")
	_check(w.validate()[0].begins_with("group 1"), "problem names its group")
	w = _make()
	w.groups[0].spawn_interval = -0.5
	w.groups[2].start_delay = -1.0
	_check(w.validate().size() == 2, "negative interval and delay reported")
	w = _make()
	w.groups[0].spawn_interval = 0.0
	_check(w.validate().is_empty(), "zero interval allowed")
	w = _make()
	w.groups.append(null)
	_check(w.validate().size() == 1, "null group reported")
	w = _make()
	w.health_multiplier = 0.0
	w.speed_multiplier = -1.0
	_check(w.validate().size() == 2, "bad multipliers reported")


func _test_totals() -> void:
	var w := _make()
	_check(w.get_enemy_count() == 10, "10 enemies")
	var pea := Registry.get_enemy(&"pea_pod")
	var potato := Registry.get_enemy(&"potato")
	_check(w.get_budget_cost() == 8 * pea.budget_cost + 2 * potato.budget_cost, "budget total")
	var types: Array[EnemyData] = w.get_enemy_types()
	_check(types == [pea, potato], "types listed once, in order of appearance")

	var empty := WaveDataScript.new()
	_check(empty.get_enemy_count() == 0 and empty.get_budget_cost() == 0, "empty wave totals 0")
	_check(empty.get_enemy_types().is_empty(), "empty wave has no types")


func _test_duration() -> void:
	var w := _make()
	# (1 + 4*0.5) + (3 + 1*2) + (0 + 2*1) = 10
	_check(is_equal_approx(w.get_spawn_duration(), 10.0), "spawns take 10 s (got %s)" % w.get_spawn_duration())
	# The last potato spawns at 8 s and is slower than the last pea pod (10 s).
	var pea_end := 10.0 + 12.0 / Registry.get_enemy(&"pea_pod").speed
	var potato_end := 8.0 + 12.0 / Registry.get_enemy(&"potato").speed
	_check(potato_end > pea_end, "test setup: a potato finishes last")
	_check(is_equal_approx(w.get_estimated_duration(12.0), potato_end), "duration follows the last to finish")
	w.speed_multiplier = 0.5
	_check(is_equal_approx(w.get_estimated_duration(12.0), 2.0 * potato_end - 8.0), "half speed doubles the walk")
	_check(is_equal_approx(w.get_spawn_duration(), 10.0), "speed does not change spawn times")
	_check(WaveDataScript.new().get_estimated_duration(12.0) == 0.0, "empty wave takes no time")


func _test_copy() -> void:
	var w := _make()
	w.health_multiplier = 0.8
	w.speed_multiplier = 0.9
	var before := w.to_dict()
	var c := w.copy()
	_check(c.to_dict() == before, "copy has the same contents")
	_check(c.groups[0] != w.groups[0], "copy has its own groups")
	_check(c.groups[0].enemy == w.groups[0].enemy, "copy shares the EnemyData")
	c.groups[0].count = 99
	c.groups[1].enemy = Registry.get_enemy(&"carrot")
	c.groups.remove_at(2)
	c.health_multiplier = 0.1
	c.speed_multiplier = 0.1
	_check(w.to_dict() == before, "changing the copy leaves the original alone")


func _test_slow_down() -> void:
	var w := _make()
	w.slow_down(0.8)
	_check(is_equal_approx(w.speed_multiplier, 0.8) and w.can_slow_down(), "slowed in full above the floor")
	w.slow_down(0.1)
	_check(w.speed_multiplier == WaveDataScript.MIN_SABOTAGED_SPEED and not w.can_slow_down(), "stops at the floor")
	w.speed_multiplier = 0.3
	w.slow_down(0.9)
	_check(w.speed_multiplier == 0.3 and not w.can_slow_down(), "a wave made slower than the floor isn't sped up")
	w.speed_multiplier = 1.5
	w.slow_down(0.5)
	_check(is_equal_approx(w.speed_multiplier, 0.75), "a fast wave is slowed by the same factor")


func _test_remove_enemy_type() -> void:
	var w := _make()
	var c := w.copy()
	_check(c.remove_enemy_type(&"carrot") == 0 and c.groups.size() == 3, "removing an absent type does nothing")
	_check(c.remove_enemy_type(&"pea_pod") == 8, "removes both pea pod groups")
	_check(c.groups.size() == 1 and c.groups[0].enemy.id == &"potato", "potatoes stay")
	_check(is_equal_approx(c.get_spawn_duration(), 5.0), "remaining group moves up")
	_check(c.remove_enemy_type(&"potato") == 2 and c.groups.is_empty(), "wave can end up empty")
	_check(w.get_enemy_count() == 10, "original unchanged")


func _test_dict_round_trip() -> void:
	var w := _make()
	w.health_multiplier = 0.75
	w.speed_multiplier = 0.5
	var d := w.to_dict()
	_check(d["groups"][0]["enemy"] == "pea_pod", "enemy stored by id")
	var direct: WaveData = WaveDataScript.from_dict(d)
	_check(direct != null and direct.to_dict() == d, "dict round trip")

	var json := JSON.stringify(d)
	_check(not json.contains("res://"), "no resource paths in the save")
	var back: WaveData = WaveDataScript.from_dict(JSON.parse_string(json))
	_check(back != null and back.to_dict() == d, "round trip through JSON")
	if back != null:
		_check(back.groups[1].enemy == Registry.get_enemy(&"potato"), "id resolves to the shared EnemyData")
		_check(back.validate().is_empty(), "restored wave is valid")


func _test_bad_dicts() -> void:
	_check(WaveDataScript.from_dict({}) == null, "empty dict gives null")
	_check(WaveDataScript.from_dict({"groups": ["junk"]}) == null, "non-dict group gives null")
	var d := _make().to_dict()
	d["groups"][1]["enemy"] = "broccoli"
	_check(WaveDataScript.from_dict(d) == null, "unknown enemy gives null")
	d = _make().to_dict()
	d["groups"][0].erase("count")
	_check(WaveDataScript.from_dict(d) == null, "missing count gives null")


func _test_example_file() -> void:
	var w := load(EXAMPLE_PATH) as WaveData
	_check(w != null, "example wave loads")
	if w == null:
		return
	_check(w.validate().is_empty(), "example wave is valid (got %s)" % [w.validate()])
	_check(w.get_enemy_types().size() == 3, "example uses all three enemies")
	_check(w.get_enemy_count() == 13, "example has 13 enemies")
