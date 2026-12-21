extends SceneTree
## Headless tests for the enemy health bar (T11). Run from the project root:
##   godot --headless --script res://tests/test_health_bar.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const EnemyScene := preload("res://scenes/enemies/enemy.tscn")
const HealthBarScript := preload("res://scripts/ui/health_bar.gd")
const MapDataScript := preload("res://scripts/map/map_data.gd")
const EnemyDataScript := preload("res://scripts/enemies/enemy_data.gd")
const DemoScene := preload("res://scenes/debug/enemy_demo.tscn")
const ENEMY_PATHS := [
	"res://data/enemies/pea_pod.tres",
	"res://data/enemies/carrot.tres",
	"res://data/enemies/potato.tres",
]

var _failures := 0
var _checks := 0


func _initialize() -> void:
	# Nodes added during _initialize don't get _ready until the tree starts
	# processing; after one frame, add_child runs _ready straight away, as in game.
	await process_frame
	_test_scene_has_bar()
	_test_fraction_after_damage()
	_test_visibility_rule()
	_test_always_show()
	_test_colors()
	_test_layout()
	_test_standalone()
	await _test_death()
	await _test_demo_scene()

	if _failures == 0:
		print("HealthBar tests: all %d checks passed" % _checks)
	else:
		printerr("HealthBar tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _small_path(cell_size := 120.0) -> EnemyPath:
	var m: MapData = MapDataScript.new()
	m.width = 5
	m.height = 4
	m.path_points = [Vector2i(0, 1), Vector2i(2, 1), Vector2i(2, 3)] as Array[Vector2i]
	return m.create_path(m.create_grid(cell_size))


func _data(health := 20.0) -> EnemyData:
	var d: EnemyData = EnemyDataScript.new()
	d.id = &"test_veg"
	d.display_name = "Test Veg"
	d.max_health = health
	return d


## An enemy set up and added to the tree, so its HealthBar's _ready has run.
func _enemy(data: EnemyData = null) -> Enemy:
	var e: Enemy = EnemyScene.instantiate()
	e.setup(data if data else _data(), _small_path(), 120.0)
	root.add_child(e)
	return e


func _bar(e: Enemy) -> HealthBar:
	return e.get_node("HealthBar") as HealthBar


func _test_scene_has_bar() -> void:
	var e := _enemy()
	var bar := _bar(e)
	_check(bar != null and bar.get_script() == HealthBarScript, "enemy.tscn has a HealthBar child")
	if bar:
		_check(bar.z_index > 0, "bar draws above neighbouring enemies")
	e.free()


func _test_fraction_after_damage() -> void:
	var e := _enemy(_data(20.0))
	var bar := _bar(e)
	_check(bar.fraction == 1.0, "full health: fraction 1")
	e.take_damage(5.0)
	_check(is_equal_approx(bar.fraction, 0.75), "5 of 20 damage: fraction 0.75 (got %s)" % bar.fraction)
	e.take_damage(10.0)
	_check(is_equal_approx(bar.fraction, 0.25), "15 of 20 damage: fraction 0.25 (got %s)" % bar.fraction)
	# Runtime max_health changes (weakening cards) are reflected on the next hit.
	e.max_health = 10.0
	e.take_damage(1.0)
	_check(is_equal_approx(bar.fraction, 0.4), "uses the enemy's current max_health (got %s)" % bar.fraction)
	e.free()


func _test_visibility_rule() -> void:
	_check(HealthBar.ALWAYS_SHOW_DEFAULT == false, "default rule: only damaged enemies show a bar")
	var e := _enemy(_data(20.0))
	var bar := _bar(e)
	_check(not bar.visible, "hidden at full health")
	e.take_damage(1.0)
	_check(bar.visible, "shown once damaged")
	e.take_damage(18.0)
	_check(bar.visible, "still shown at low health")
	e.free()


func _test_always_show() -> void:
	var e := _enemy(_data(20.0))
	var bar := _bar(e)
	bar.always_show = true
	_check(bar.visible, "always_show: shown at full health")
	e.take_damage(5.0)
	_check(bar.visible, "always_show: shown when damaged")
	bar.always_show = false
	_check(bar.visible, "toggling back keeps a damaged bar visible")
	bar.set_health(20.0, 20.0)
	_check(not bar.visible, "toggling back hides a full bar")
	e.free()


func _test_colors() -> void:
	_check(HealthBar.color_for(1.0).is_equal_approx(HealthBar.FULL_COLOR), "full health is green")
	_check(HealthBar.color_for(0.5).is_equal_approx(HealthBar.HALF_COLOR), "half health is yellow")
	_check(HealthBar.color_for(0.0).is_equal_approx(HealthBar.LOW_COLOR), "no health is red")
	var hi := HealthBar.color_for(0.9)
	var lo := HealthBar.color_for(0.1)
	_check(hi.g > hi.r and lo.r > lo.g, "high health greener, low health redder")


func _test_layout() -> void:
	var prev_width := 0.0
	for p: String in ENEMY_PATHS:
		var d: EnemyData = load(p)
		var e := _enemy(d)
		var bar := _bar(e)
		var r := d.get_size_px(120.0) * 0.5
		var bar_bottom := bar.position.y + HealthBar.HEIGHT * 0.5
		_check(bar.position.x == 0.0, "%s bar is centred" % d.id)
		_check(bar_bottom < -r * 1.1, "%s bar sits above the shape (bottom %s, top of shape %s)" % [d.id, bar_bottom, -r])
		_check(bar_bottom > -r * 1.1 - 20.0, "%s bar sits just above the shape" % d.id)
		_check(bar.bar_width >= HealthBar.MIN_WIDTH, "%s bar is at least MIN_WIDTH wide" % d.id)
		_check(bar.bar_width >= prev_width, "%s bar is no narrower than a smaller enemy's" % d.id)
		prev_width = bar.bar_width
		e.free()
	var potato: EnemyData = load("res://data/enemies/potato.tres")
	var big := _enemy(potato)
	_check(is_equal_approx(_bar(big).bar_width, potato.get_size_px(120.0)), "big enemies get a bar as wide as they are")
	big.free()


func _test_standalone() -> void:
	var bar: HealthBar = HealthBarScript.new()
	root.add_child(bar)  # no Enemy parent: must not error
	bar.set_health(3.0, 4.0)
	_check(is_equal_approx(bar.fraction, 0.75) and bar.visible, "standalone set_health works")
	bar.set_health(10.0, 4.0)
	_check(bar.fraction == 1.0, "fraction clamps to 1")
	bar.set_health(1.0, 0.0)
	_check(bar.fraction == 0.0 and not bar.visible, "zero max health doesn't divide by zero")
	bar.free()


func _test_death() -> void:
	var e := _enemy(_data(10.0))
	var bar := _bar(e)
	e.take_damage(4.0)
	e.take_damage(100.0)
	_check(bar.fraction == 0.0, "fraction 0 on death")
	_check(not bar.visible, "bar hidden on death")
	_check(e.is_queued_for_deletion(), "dead enemy still frees itself")
	await process_frame
	await process_frame
	_check(not is_instance_valid(e) and not is_instance_valid(bar), "enemy and bar freed together")

	var escaped := _enemy(_data(10.0))
	var escaped_bar := _bar(escaped)
	escaped.take_damage(3.0)
	escaped.advance(100.0)
	await process_frame
	await process_frame
	_check(not is_instance_valid(escaped_bar), "escaped enemy's bar freed with it")


func _test_demo_scene() -> void:
	var demo := DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	var map := demo.get_node("Map")
	var enemies := map.get_children().filter(func(n: Node) -> bool: return n is Enemy)
	_check(enemies.size() == 1, "demo spawns an enemy")
	if enemies.size() == 1:
		var e: Enemy = enemies[0]
		var bar := _bar(e)
		_check(not bar.visible, "demo enemy's bar hidden at full health")
		e.take_damage(5.0)
		_check(bar.visible and bar.fraction < 1.0, "demo enemy's bar shows after a hit")
	# Run a few frames with damaged, moving enemies to catch runtime errors.
	for i in 10:
		await process_frame
	demo.free()
