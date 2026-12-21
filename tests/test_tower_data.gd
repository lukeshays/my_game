extends SceneTree
## Headless tests for TowerData. Run from the project root:
##   godot --headless --script res://tests/test_tower_data.gd
## Exits with code 0 if all checks pass, 1 otherwise.

# preload rather than the class_name, so this works even before the editor
# has built the global class cache.
const TowerDataScript := preload("res://scripts/towers/tower_data.gd")

const TMP_PATH := "user://test_tower_data.tres"

var _failures := 0
var _checks := 0


func _init() -> void:
	_test_defaults()
	_test_conversions()
	_test_validate()
	_test_save_and_load()

	if _failures == 0:
		print("TowerData tests: all %d checks passed" % _checks)
	else:
		printerr("TowerData tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _make() -> Resource:
	var t := TowerDataScript.new()
	t.id = &"test_candy"
	t.display_name = "Test Candy"
	t.attack_range = 3.0
	t.damage = 12.0
	t.fire_rate = 0.5
	t.projectile_type = TowerDataScript.ProjectileType.SPLASH
	t.projectile_speed = 6.0
	t.splash_radius = 0.75
	t.slow_amount = 0.25
	t.color = Color(0.9, 0.5, 0.1)
	t.size = 0.6
	return t


func _test_defaults() -> void:
	var t := TowerDataScript.new()
	_check(t is Resource, "is a Resource")
	_check(t.projectile_type == TowerDataScript.ProjectileType.SINGLE, "default is single target")
	_check(is_equal_approx(t.get_dps(), 8.0), "default dps 8, the scale T13 assumed")
	_check(t.slow_amount == 0.0, "default does not slow")
	# Defaults only lack an id and name; the stats themselves are valid.
	var problems: PackedStringArray = t.validate()
	_check(problems.size() == 2, "defaults only miss id and name (got %s)" % [problems])


func _test_conversions() -> void:
	var t := _make()
	_check(is_equal_approx(t.get_range_px(), 360.0), "3 cells = 360 px at 120 px")
	_check(is_equal_approx(t.get_range_px(64.0), 192.0), "range scales with cell size")
	_check(is_equal_approx(t.get_splash_radius_px(), 90.0), "0.75 cell = 90 px")
	_check(is_equal_approx(t.get_projectile_speed_px(), 720.0), "6 cells/s = 720 px/s")
	_check(is_equal_approx(t.get_size_px(), 72.0), "0.6 cell = 72 px")
	_check(is_equal_approx(t.get_fire_interval(), 2.0), "0.5 attacks/s = every 2 s")
	_check(is_equal_approx(t.get_dps(), 6.0), "12 damage x 0.5/s = 6 dps")


func _test_validate() -> void:
	var t := _make()
	_check(t.validate().is_empty(), "filled-in tower is valid (got %s)" % [t.validate()])

	var bad := _make()
	bad.attack_range = 0.0
	bad.fire_rate = 0.0
	bad.damage = -1.0
	var problems: PackedStringArray = bad.validate()
	# Negative damage also trips "a tower with a projectile must deal damage".
	_check(problems.size() == 4, "bad range, fire rate and damage reported (got %s)" % [problems])

	var no_splash := _make()
	no_splash.splash_radius = 0.0
	_check(no_splash.validate().size() == 1, "SPLASH without radius reported")

	var single := _make()
	single.projectile_type = TowerDataScript.ProjectileType.SINGLE
	single.splash_radius = 0.0
	_check(single.validate().is_empty(), "SINGLE ignores splash radius")

	var harmless := _make()
	harmless.projectile_type = TowerDataScript.ProjectileType.SINGLE
	harmless.damage = 0.0
	_check(harmless.validate().size() == 1, "projectile tower with 0 damage reported")

	var no_shot_speed := _make()
	no_shot_speed.projectile_speed = 0.0
	_check(no_shot_speed.validate().size() == 1, "projectile tower with 0 speed reported")

	var cloud := _make()
	cloud.projectile_type = TowerDataScript.ProjectileType.NONE
	cloud.damage = 0.0
	cloud.projectile_speed = 0.0
	cloud.splash_radius = 0.0
	cloud.slow_amount = 0.4
	_check(cloud.validate().is_empty(), "slow-only aura with no damage is valid")
	cloud.slow_amount = 0.0
	_check(cloud.validate().size() == 1, "aura that neither damages nor slows reported")

	var over_slow := _make()
	over_slow.slow_amount = 1.0
	_check(over_slow.validate().size() == 1, "slow_amount 1 (full stop) reported")

	var weird := _make()
	weird.projectile_type = 99
	_check(weird.validate().size() == 1, "unknown projectile type reported")


func _test_save_and_load() -> void:
	var t := _make()
	var err := ResourceSaver.save(t, TMP_PATH)
	_check(err == OK, "save to %s (error %d)" % [TMP_PATH, err])
	var loaded := ResourceLoader.load(TMP_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(loaded != null and loaded.get_script() == TowerDataScript, "loads back as TowerData")
	if loaded != null:
		_check(loaded.id == &"test_candy", "id round trip")
		_check(loaded.display_name == "Test Candy", "name round trip")
		_check(loaded.attack_range == 3.0, "range round trip")
		_check(loaded.damage == 12.0, "damage round trip")
		_check(loaded.fire_rate == 0.5, "fire rate round trip")
		_check(loaded.projectile_type == TowerDataScript.ProjectileType.SPLASH, "projectile type round trip")
		_check(loaded.projectile_speed == 6.0, "projectile speed round trip")
		_check(loaded.splash_radius == 0.75, "splash radius round trip")
		_check(loaded.slow_amount == 0.25, "slow round trip")
		_check(loaded.color.is_equal_approx(Color(0.9, 0.5, 0.1)), "color round trip")
		_check(is_equal_approx(loaded.size, 0.6), "size round trip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PATH))
