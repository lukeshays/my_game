extends SceneTree
## Headless tests for EnemyData. Run from the project root:
##   godot --headless --script res://tests/test_enemy_data.gd
## Exits with code 0 if all checks pass, 1 otherwise.

# preload rather than the class_name, so this works even before the editor
# has built the global class cache.
const EnemyDataScript := preload("res://scripts/enemies/enemy_data.gd")

const TMP_PATH := "user://test_enemy_data.tres"

var _failures := 0
var _checks := 0


func _init() -> void:
	_test_defaults()
	_test_conversions()
	_test_validate()
	_test_split()
	_test_save_and_load()

	if _failures == 0:
		print("EnemyData tests: all %d checks passed" % _checks)
	else:
		printerr("EnemyData tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _make() -> Resource:
	var e := EnemyDataScript.new()
	e.id = &"test_veg"
	e.display_name = "Test Veg"
	e.max_health = 25.0
	e.speed = 1.5
	e.lives_cost = 3
	e.budget_cost = 4
	e.color = Color(0.9, 0.5, 0.1)
	e.size = 0.7
	return e


func _test_defaults() -> void:
	var e := EnemyDataScript.new()
	_check(e is Resource, "is a Resource")
	_check(e.max_health > 0.0, "default health positive")
	_check(e.speed > 0.0, "default speed positive")
	_check(e.lives_cost == 1, "default lives cost 1")
	_check(e.budget_cost == 1, "default budget cost 1")
	# Defaults only lack an id and name; the stats themselves are valid.
	var problems: PackedStringArray = e.validate()
	_check(problems.size() == 2, "defaults only miss id and name (got %s)" % [problems])


func _test_conversions() -> void:
	var e := _make()
	_check(is_equal_approx(e.get_speed_px(), 180.0), "1.5 cells/s = 180 px/s at 120 px")
	_check(is_equal_approx(e.get_speed_px(64.0), 96.0), "speed scales with cell size")
	_check(is_equal_approx(e.get_size_px(), 84.0), "0.7 cell = 84 px")


func _test_validate() -> void:
	var e := _make()
	_check(e.validate().is_empty(), "filled-in enemy is valid")
	e.max_health = 0.0
	e.speed = -1.0
	e.budget_cost = 0
	var problems: PackedStringArray = e.validate()
	_check(problems.size() == 3, "bad health, speed and budget reported (got %s)" % [problems])
	var free_escape := _make()
	free_escape.lives_cost = 0
	_check(free_escape.validate().is_empty(), "lives_cost 0 is allowed")


func _test_split() -> void:
	var e: EnemyData = _make()
	var child: EnemyData = _make()
	var grandchild: EnemyData = _make()
	_check(e.get_split_chain() == ([e] as Array[EnemyData]) and e.get_total_health() == 25.0, "no split by default")
	e.split_into = child
	e.split_count = 3
	child.split_into = grandchild
	child.split_count = 2
	_check(e.validate().is_empty(), "a chain of splits is valid (got %s)" % [e.validate()])
	_check(e.get_total_health() == 25.0 * (1 + 3 + 6), "total health covers the whole chain (got %s)" % e.get_total_health())
	grandchild.speed = 0.0
	_check(e.validate().size() == 1, "a bad child is reported (got %s)" % [e.validate()])
	grandchild.speed = 1.0
	e.split_count = 0
	_check(e.validate().size() == 1, "split_count 0 is reported")
	e.split_count = 3
	grandchild.split_into = e
	_check(e.validate().size() == 1, "an endless split is reported (got %s)" % [e.validate()])
	grandchild.split_into = null # Resources that refer to each other are never freed.


func _test_save_and_load() -> void:
	var e := _make()
	var err := ResourceSaver.save(e, TMP_PATH)
	_check(err == OK, "save to %s (error %d)" % [TMP_PATH, err])
	var loaded := ResourceLoader.load(TMP_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(loaded != null and loaded.get_script() == EnemyDataScript, "loads back as EnemyData")
	if loaded != null:
		_check(loaded.id == &"test_veg", "id round trip")
		_check(loaded.display_name == "Test Veg", "name round trip")
		_check(loaded.max_health == 25.0, "health round trip")
		_check(loaded.speed == 1.5, "speed round trip")
		_check(loaded.lives_cost == 3, "lives cost round trip")
		_check(loaded.budget_cost == 4, "budget cost round trip")
		_check(loaded.color.is_equal_approx(Color(0.9, 0.5, 0.1)), "color round trip")
		_check(is_equal_approx(loaded.size, 0.7), "size round trip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PATH))
