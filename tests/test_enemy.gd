extends SceneTree
## Headless tests for the Enemy scene (T10). Run from the project root:
##   godot --headless --script res://tests/test_enemy.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const EnemyScene := preload("res://scenes/enemies/enemy.tscn")
const EnemyScript := preload("res://scripts/enemies/enemy.gd")
const MapDataScript := preload("res://scripts/map/map_data.gd")
const EnemyDataScript := preload("res://scripts/enemies/enemy_data.gd")
const DemoScene := preload("res://scenes/debug/enemy_demo.tscn")
const ENEMY_PATHS := [
	"res://data/enemies/pea_pod.tres",
	"res://data/enemies/carrot.tres",
	"res://data/enemies/potato.tres",
	"res://data/enemies/onion.tres",
	"res://data/enemies/onion_sprout.tres",
]

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_scene()
	_test_setup()
	_test_movement()
	_test_speed_conversion()
	_test_damage_and_death()
	_test_reached_exit()
	_test_runtime_stats_are_per_instance()
	_test_slow()
	_test_slow_stacking()
	_test_slow_never_stops()
	_test_shared_data_unchanged()
	_test_shapes()
	_test_moves_in_tree()
	await _test_demo_scene()

	if _failures == 0:
		print("Enemy tests: all %d checks passed" % _checks)
	else:
		printerr("Enemy tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## Same 5x4 map as test_map_path: enters left on row 1, turns down at column 2,
## exits at the bottom. With 100 px cells: entry (-50,150), corner (250,150),
## exit (250,450), length 600.
func _small_path(cell_size := 100.0) -> EnemyPath:
	var m: MapData = MapDataScript.new()
	m.width = 5
	m.height = 4
	m.path_points = [Vector2i(0, 1), Vector2i(2, 1), Vector2i(2, 3)] as Array[Vector2i]
	return m.create_path(m.create_grid(cell_size))


func _data(health := 10.0, speed := 1.0) -> EnemyData:
	var d: EnemyData = EnemyDataScript.new()
	d.id = &"test_veg"
	d.display_name = "Test Veg"
	d.max_health = health
	d.speed = speed
	return d


func _enemy(data: EnemyData = null, path: EnemyPath = null, cell_size := 100.0) -> Enemy:
	var e: Enemy = EnemyScene.instantiate()
	e.setup(data if data else _data(), path if path else _small_path(cell_size), cell_size)
	return e


## Values of every stored property of an EnemyData, to spot changes.
func _snapshot(d: Resource) -> Dictionary:
	var out := {}
	for prop in d.get_property_list():
		if prop.usage & PROPERTY_USAGE_STORAGE:
			out[prop.name] = d.get(prop.name)
	return out


func _test_scene() -> void:
	var e := EnemyScene.instantiate()
	_check(e is Enemy and e.get_script() == EnemyScript, "enemy.tscn root is an Enemy")
	_check(not e.is_alive(), "not alive before setup")
	e.advance(1.0)  # must not crash without a path
	e.take_damage(1.0)
	e.free()


func _test_setup() -> void:
	var d := _data(15.0, 2.0)
	var e := _enemy(d)
	_check(e.data == d, "keeps its data")
	_check(e.max_health == 15.0 and e.health == 15.0, "health copied from data")
	_check(e.speed == 2.0, "speed copied from data")
	_check(e.distance == 0.0 and e.get_progress() == 0.0, "starts at distance 0")
	_check(e.position == Vector2(-50, 150), "starts at the entry point (got %s)" % e.position)
	_check(e.is_alive(), "alive after setup")
	e.free()


func _test_movement() -> void:
	var e := _enemy(_data(10.0, 1.0))  # 1 cell/s = 100 px/s
	e.advance(1.0)
	_check(is_equal_approx(e.distance, 100.0), "1 s at 1 cell/s walks 100 px (got %s)" % e.distance)
	_check(e.position.is_equal_approx(Vector2(50, 150)), "1 s in: centre of first cell (got %s)" % e.position)
	# Many small steps add up the same as one big one.
	for i in 100:
		e.advance(0.02)
	_check(is_equal_approx(e.distance, 300.0), "3 s total: at the corner (got %s)" % e.distance)
	_check(e.position.is_equal_approx(Vector2(250, 150)), "at the corner (got %s)" % e.position)
	e.advance(0.5)
	_check(e.position.is_equal_approx(Vector2(250, 200)), "turns down after the corner (got %s)" % e.position)
	_check(is_equal_approx(e.get_progress(), 350.0 / 600.0), "progress is distance / length")
	e.advance(0.0)
	e.advance(-1.0)
	_check(is_equal_approx(e.distance, 350.0), "zero/negative delta doesn't move")

	# A faster enemy is further along after the same time (targeting uses distance).
	var fast := _enemy(_data(10.0, 2.0))
	var slow := _enemy(_data(10.0, 1.0))
	fast.advance(1.0)
	slow.advance(1.0)
	_check(fast.distance > slow.distance, "faster enemy has greater distance")
	e.free()
	fast.free()
	slow.free()


func _test_speed_conversion() -> void:
	var d := _data(10.0, 1.5)
	var e := _enemy(d, _small_path(100.0), 100.0)
	_check(is_equal_approx(e.get_speed_px(), 150.0), "1.5 cells/s at 100 px cells = 150 px/s")
	e.free()
	var e2 := _enemy(d, _small_path(120.0), 120.0)
	_check(is_equal_approx(e2.get_speed_px(), 180.0), "1.5 cells/s at 120 px cells = 180 px/s")
	_check(is_equal_approx(e2.get_speed_px(), d.get_speed_px(120.0)), "matches EnemyData.get_speed_px")
	e2.advance(2.0)
	_check(is_equal_approx(e2.distance, 360.0), "2 s at 180 px/s walks 360 px")
	e2.free()


func _test_damage_and_death() -> void:
	var e := _enemy(_data(10.0))
	var deaths := []
	var exits := []
	var health_events := []
	e.died.connect(func(who: Enemy) -> void: deaths.append(who))
	e.reached_exit.connect(func(who: Enemy) -> void: exits.append(who))
	e.health_changed.connect(func(h: float, m: float) -> void: health_events.append([h, m]))

	e.take_damage(3.0)
	_check(e.health == 7.0 and e.is_alive(), "3 damage: 7 health left, alive")
	_check(health_events == [[7.0, 10.0]], "health_changed emitted (got %s)" % [health_events])
	e.take_damage(0.0)
	e.take_damage(-5.0)
	_check(e.health == 7.0, "zero/negative damage ignored")
	_check(health_events.size() == 1, "no health_changed for ignored damage")

	e.take_damage(7.0)
	_check(e.health == 0.0 and not e.is_alive(), "exactly 0 health: dead")
	_check(deaths.size() == 1 and deaths[0] == e, "died emitted once with the enemy")
	_check(e.is_queued_for_deletion(), "dead enemy frees itself")

	e.take_damage(5.0)
	_check(deaths.size() == 1, "damage after death doesn't emit died again")
	_check(e.health == 0.0, "health stays at 0")
	var before := e.distance
	e.advance(1.0)
	_check(e.distance == before, "dead enemy doesn't move")
	_check(exits.is_empty(), "dead enemy never reaches the exit")
	e.free()

	var over := _enemy(_data(10.0))
	var over_deaths := [0]
	over.died.connect(func(_w: Enemy) -> void: over_deaths[0] += 1)
	over.take_damage(25.0)
	_check(over.health == 0.0 and over_deaths[0] == 1, "overkill dies once, health clamps to 0")
	over.free()


func _test_reached_exit() -> void:
	var e := _enemy(_data(10.0, 1.0))  # 600 px path at 100 px/s = 6 s
	var exits := []
	var deaths := []
	e.reached_exit.connect(func(who: Enemy) -> void: exits.append(who))
	e.died.connect(func(who: Enemy) -> void: deaths.append(who))
	e.advance(5.9)
	_check(exits.is_empty() and e.is_alive(), "not out yet at 5.9 s")
	e.advance(1.0)  # overshoots the end
	_check(exits.size() == 1 and exits[0] == e, "reached_exit emitted once with the enemy")
	_check(e.distance == 600.0 and e.get_progress() == 1.0, "distance clamps to the path length")
	_check(e.position == Vector2(250, 450), "stops on the exit point (got %s)" % e.position)
	_check(not e.is_alive() and e.is_queued_for_deletion(), "escaped enemy frees itself")
	e.advance(1.0)
	_check(exits.size() == 1, "reached_exit not emitted again")
	e.take_damage(100.0)
	_check(deaths.is_empty(), "escaped enemy can't die")
	e.free()


func _test_runtime_stats_are_per_instance() -> void:
	var d := _data(10.0, 1.0)
	var a := _enemy(d)
	var b := _enemy(d)
	a.speed = 0.5  # e.g. a wave's speed multiplier
	a.take_damage(4.0)
	_check(b.speed == 1.0 and b.health == 10.0, "changing one enemy doesn't affect another")
	a.advance(1.0)
	b.advance(1.0)
	_check(is_equal_approx(a.distance, 50.0), "changed speed takes effect (got %s)" % a.distance)
	_check(is_equal_approx(b.distance, 100.0), "other enemy keeps its speed")
	a.free()
	b.free()


func _test_slow() -> void:
	var d := _data(10.0, 1.0)
	var before := _snapshot(d)
	var e := _enemy(d)
	_check(not e.is_slowed() and e.get_slow() == 0.0, "not slowed at first")
	e.apply_slow(0.4, 1.0)
	_check(e.is_slowed() and e.get_slow() == 0.4, "slowed by 40%")
	_check(is_equal_approx(e.get_speed_px(), 60.0) and e.speed == 1.0, "walks at 60%, base speed untouched")
	e.advance(0.5)
	_check(is_equal_approx(e.distance, 30.0), "0.5 s slowed walks 30 px (got %s)" % e.distance)
	# The slow ends halfway through this frame: 0.5 s at 60 px/s, 0.5 s at 100.
	e.advance(1.0)
	_check(is_equal_approx(e.distance, 110.0), "a slow ending mid-frame counts until then (got %s)" % e.distance)
	_check(not e.is_slowed() and is_equal_approx(e.get_speed_px(), 100.0), "full speed afterwards")

	# Refreshing restarts the time, and a shorter one doesn't cut it.
	e.apply_slow(0.4, 1.0)
	e.advance(0.8)
	e.apply_slow(0.4, 1.0)
	e.advance(0.8)
	_check(e.is_slowed(), "a refreshed slow lasts longer")
	e.apply_slow(0.4, 0.01)
	e.advance(0.1)
	_check(e.is_slowed(), "a shorter refresh doesn't cut it")
	e.advance(0.2)
	_check(not e.is_slowed(), "then it ends")
	_check(_snapshot(d) == before, "slows leave the EnemyData alone")

	# On top of a changed base speed, whichever comes first.
	var a := _enemy(d)
	a.speed *= 0.5
	a.apply_slow(0.4, 1.0)
	var b := _enemy(d)
	b.apply_slow(0.4, 1.0)
	b.speed *= 0.5
	for enemy: Enemy in [a, b]:
		_check(is_equal_approx(enemy.get_current_speed(), 0.3), "base x0.5 and 40% slow: 0.3 cells/s")
		enemy.advance(1.5)
		_check(is_equal_approx(enemy.get_current_speed(), 0.5), "the base speed remains after the slow")
		enemy.setup(d, _small_path(), 100.0)
		enemy.apply_slow(0.4, 1.0)
		enemy.setup(d, _small_path(), 100.0)
		_check(not enemy.is_slowed(), "setup() clears slows")
		enemy.free()
	e.take_damage(100.0)
	e.apply_slow(0.4, 1.0)
	_check(not e.is_slowed(), "dead enemies can't be slowed")
	e.free()


func _test_slow_stacking() -> void:
	for strong_first: bool in [true, false]:
		var e := _enemy()
		if strong_first:
			e.apply_slow(0.6, 1.0)
		e.apply_slow(0.3, 2.0)
		if not strong_first:
			e.apply_slow(0.6, 1.0)
		_check(e.get_slow() == 0.6, "the strongest slow wins (strong first: %s)" % strong_first)
		e.advance(1.5)
		_check(e.get_slow() == 0.3, "the weaker one takes over when it ends")
		_check(is_equal_approx(e.distance, 75.0), "1 s at 40%% + 0.5 s at 70%% (got %s)" % e.distance)
		e.advance(0.6)
		_check(not e.is_slowed(), "until that ends too")
		e.free()


func _test_slow_never_stops() -> void:
	var e := _enemy()
	for amount: float in [0.0, -0.5]:
		e.apply_slow(amount, 1.0)
	e.apply_slow(0.5, 0.0)
	e.apply_slow(0.5, -1.0)
	_check(not e.is_slowed(), "a slow without strength or time is ignored")
	for amount: float in [0.9, 1.0, 5.0]:
		e.apply_slow(amount, 1.0)
		_check(e.get_speed_px() > 0.0, "still walking with slow %s" % amount)
	_check(e.get_slow() == Enemy.MAX_SLOW, "slows are capped")
	e.advance(0.5)
	_check(e.distance > 0.0, "and it gets ahead")
	e.free()


func _test_shared_data_unchanged() -> void:
	for p: String in ENEMY_PATHS:
		var d: EnemyData = load(p)
		var before := _snapshot(d)
		var a := _enemy(d, _small_path(120.0), 120.0)
		var b := _enemy(d, _small_path(120.0), 120.0)
		a.speed *= 0.5
		a.max_health *= 0.8
		a.advance(1.0)
		a.take_damage(d.max_health * 0.5)
		a.take_damage(d.max_health * 2.0)
		for i in 60:
			b.advance(0.5)
		_check(_snapshot(d) == before, "%s unchanged after use" % p)
		_check(load(p) == d, "%s is still the shared cached resource" % p)
		a.free()
		b.free()


func _test_shapes() -> void:
	for p: String in ENEMY_PATHS:
		var d: EnemyData = load(p)
		var e := _enemy(d, _small_path(120.0), 120.0)
		var pts := e.get_shape_points()
		_check(pts.size() >= 3, "%s has a placeholder shape" % d.id)
		var r := d.get_size_px(120.0) * 0.5
		var fits := true
		for pt in pts:
			if pt.length() > r * 1.1:
				fits = false
		_check(fits, "%s shape fits its size" % d.id)
		e.free()


func _test_moves_in_tree() -> void:
	# _process drives advance(). (Real frames don't run inside _initialize.)
	var e := _enemy(_data(10.0, 1.0))
	root.add_child(e)
	e._process(0.25)
	_check(is_equal_approx(e.distance, 25.0), "_process moves the enemy")
	e.free()


func _test_demo_scene() -> void:
	var demo := DemoScene.instantiate()
	root.add_child(demo)
	await process_frame  # _ready runs once the tree starts processing
	var enemies := demo.get_node("Map").get_children().filter(func(n: Node) -> bool: return n is Enemy)
	_check(enemies.size() == 1, "demo spawns an enemy on start")
	if enemies.size() == 1:
		_check(enemies[0].position == demo.get_node("Map").path.entry_point, "demo enemy starts at the meadow entry")
	demo.free()
