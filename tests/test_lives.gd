extends SceneTree
## Headless tests for the Lives component (T12). Run from the project root:
##   godot --headless --script res://tests/test_lives.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const LivesScript := preload("res://scripts/game/lives.gd")
const EnemyScene := preload("res://scenes/enemies/enemy.tscn")
const MapDataScript := preload("res://scripts/map/map_data.gd")
const DemoScene := preload("res://scenes/debug/enemy_demo.tscn")
const PEA_POD := preload("res://data/enemies/pea_pod.tres")
const CARROT := preload("res://data/enemies/carrot.tres")
const POTATO := preload("res://data/enemies/potato.tres")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_defaults()
	_test_enemy_types_cost_lives()
	_test_died_enemy_costs_nothing()
	_test_track_twice_charges_once()
	_test_clamp_and_game_over_once()
	_test_invalid_amounts()
	_test_gain()
	_test_save_restore()
	await _test_demo_scene()

	if _failures == 0:
		print("Lives tests: all %d checks passed" % _checks)
	else:
		printerr("Lives tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _small_path(cell_size := 100.0) -> EnemyPath:
	var m: MapData = MapDataScript.new()
	m.width = 5
	m.height = 4
	m.path_points = [Vector2i(0, 1), Vector2i(2, 1), Vector2i(2, 3)] as Array[Vector2i]
	return m.create_path(m.create_grid(cell_size))


## Records every signal a Lives emits, in order.
class Recorder:
	var changes: Array = []  # [current, previous] pairs
	var game_overs := 0

	func watch(lives: Lives) -> void:
		lives.lives_changed.connect(func(c: int, p: int) -> void: changes.append([c, p]))
		lives.game_over.connect(func() -> void: game_overs += 1)


## Walks a real enemy of type `data` to the exit, with `lives` tracking it.
func _escape(lives: Lives, data: EnemyData) -> void:
	var e: Enemy = EnemyScene.instantiate()
	e.setup(data, _small_path(), 100.0)
	lives.track_enemy(e)
	root.add_child(e)
	while e.is_alive():
		e.advance(1.0)
	_check(not e.is_alive(), "%s escaped" % data.display_name)


func _test_defaults() -> void:
	var l: Lives = LivesScript.new()
	_check(l.current == 20 and l.max_lives == 20, "default 20 lives, cap 20")
	_check(not l.is_game_over(), "not over at start")
	var l2: Lives = LivesScript.new(25)
	_check(l2.current == 25 and l2.max_lives == 25, "custom starting lives")


func _test_enemy_types_cost_lives() -> void:
	var l: Lives = LivesScript.new()
	var r := Recorder.new()
	r.watch(l)
	_escape(l, PEA_POD)
	_check(l.current == 19, "pea pod costs 1 (got %d)" % l.current)
	_escape(l, CARROT)
	_check(l.current == 17, "carrot costs 2 (got %d)" % l.current)
	_escape(l, POTATO)
	_check(l.current == 14, "potato costs 3 (got %d)" % l.current)
	_check(r.changes == [[19, 20], [17, 19], [14, 17]], "lives_changed(current, previous) per escape: %s" % [r.changes])
	_check(r.game_overs == 0, "no game over yet")


func _test_died_enemy_costs_nothing() -> void:
	var l: Lives = LivesScript.new()
	var r := Recorder.new()
	r.watch(l)
	var e: Enemy = EnemyScene.instantiate()
	e.setup(POTATO, _small_path(), 100.0)
	l.track_enemy(e)
	root.add_child(e)
	e.advance(0.1)
	e.take_damage(1e9)
	e.advance(100.0)  # ignored: already dead
	_check(l.current == 20, "killed enemy costs nothing")
	_check(r.changes.is_empty(), "no lives_changed for a killed enemy")


func _test_track_twice_charges_once() -> void:
	var l: Lives = LivesScript.new()
	var e: Enemy = EnemyScene.instantiate()
	e.setup(CARROT, _small_path(), 100.0)
	l.track_enemy(e)
	l.track_enemy(e)
	root.add_child(e)
	while e.is_alive():
		e.advance(1.0)
	_check(l.current == 18, "tracking twice still charges once (got %d)" % l.current)


func _test_clamp_and_game_over_once() -> void:
	var l: Lives = LivesScript.new(4)
	var r := Recorder.new()
	r.watch(l)
	l.lose(3)
	_check(r.game_overs == 0, "no game over at 1")
	_escape(l, POTATO)  # costs 3 with 1 left
	_check(l.current == 0, "clamped at 0, never negative (got %d)" % l.current)
	_check(l.is_game_over(), "is_game_over at 0")
	_check(r.game_overs == 1, "game_over emitted once")
	_check(r.changes.back() == [0, 1], "last change 1 -> 0")
	var n := r.changes.size()
	l.lose(5)
	_escape(l, PEA_POD)
	l.gain(5)
	_check(l.current == 0, "no change after game over")
	_check(r.game_overs == 1, "game_over still emitted only once")
	_check(r.changes.size() == n, "no lives_changed after game over")

	var exact: Lives = LivesScript.new(2)
	var r2 := Recorder.new()
	r2.watch(exact)
	exact.lose(2)
	_check(exact.current == 0 and r2.game_overs == 1, "exact loss to 0 is game over")


func _test_invalid_amounts() -> void:
	var l: Lives = LivesScript.new()
	var r := Recorder.new()
	r.watch(l)
	l.lose(0)
	l.lose(-3)
	l.gain(0)
	l.gain(-3)
	_check(l.current == 20 and r.changes.is_empty(), "zero/negative amounts ignored")


func _test_gain() -> void:
	var l: Lives = LivesScript.new()
	var r := Recorder.new()
	r.watch(l)
	l.lose(5)
	l.gain(2)
	_check(l.current == 17, "gain adds (got %d)" % l.current)
	l.gain(10)
	_check(l.current == 20, "gain capped at max_lives (got %d)" % l.current)
	var n := r.changes.size()
	l.gain(1)
	_check(r.changes.size() == n, "gain at full emits nothing")
	_check(r.changes == [[15, 20], [17, 15], [20, 17]], "gain signals: %s" % [r.changes])


func _test_save_restore() -> void:
	var l: Lives = LivesScript.new(25)
	l.lose(7)
	var d := l.to_dict()
	_check(d == {"current": 18, "max_lives": 25}, "to_dict: %s" % d)
	# Through JSON, as a save file would (numbers come back as floats).
	var restored := Lives.from_dict(JSON.parse_string(JSON.stringify(d)))
	_check(restored.current == 18 and restored.max_lives == 25, "round trip via JSON")
	_check(restored.to_dict() == d, "restored to_dict matches")
	var r := Recorder.new()
	r.watch(restored)
	restored.lose(1)
	_check(restored.current == 17 and r.changes == [[17, 18]], "restored instance works")

	var over := Lives.from_dict({"current": 0, "max_lives": 20})
	var r2 := Recorder.new()
	r2.watch(over)
	_check(over.is_game_over(), "restored at 0 is over")
	over.lose(1)
	_check(r2.game_overs == 0, "restored-at-0 does not emit game_over again")

	var bad := Lives.from_dict({"current": 99, "max_lives": 10})
	_check(bad.current == 10, "restore clamps current to max")
	var neg := Lives.from_dict({"current": -4})
	_check(neg.current == 0 and neg.max_lives == 20, "restore clamps negative, defaults max")
	var empty := Lives.from_dict({})
	_check(empty.current == 20 and empty.max_lives == 20, "empty dict gives defaults")


func _test_demo_scene() -> void:
	var demo := DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	var lives: Lives = demo.get("_lives")
	_check(lives != null and lives.current == Lives.DEFAULT_STARTING, "demo has full lives")
	var enemies := demo.get_node("Map").get_children().filter(func(n: Node) -> bool: return n is Enemy)
	_check(enemies.size() == 1, "demo spawned an enemy")
	if enemies.size() == 1 and lives != null:
		var e: Enemy = enemies[0]
		var cost := e.data.lives_cost
		while e.is_alive():
			e.advance(1.0)
		_check(lives.current == Lives.DEFAULT_STARTING - cost, "demo enemy escaping costs lives")
	demo.free()
