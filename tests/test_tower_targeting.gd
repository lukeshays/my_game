extends SceneTree
## Headless tests for tower targeting and the targeting demo (T17). Run from the
## project root:
##   godot --headless --script res://tests/test_tower_targeting.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const DemoScene := preload("res://scenes/debug/targeting_demo.tscn")
const EnemyScene := preload("res://scenes/enemies/enemy.tscn")

## The map is a straight path along row 0 with 100 px cells, so an enemy at
## distance d stands at (d - 50, 50).
const CELL := 100.0
## Tower centre (450, 150), range 250: reaches x from about 221 to 679 on the path.
const TOWER_CELL := Vector2i(4, 1)

var _failures := 0
var _checks := 0
var _map: Map
var _placer: TowerPlacer
var _changes: Array = [] # new target per target_changed


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for test: Callable in [_test_select, _test_select_skips_unusable, _test_select_ties, _test_group,
			_test_acquire_and_leave_range, _test_overtake, _test_death, _test_escape, _test_freed,
			_test_scan_interval, _test_tower_removed]:
		_set_up()
		test.call()
		_map.free()
	_set_up()
	await _test_freed_mid_frame()
	_map.free()
	await _test_demo()
	if _failures == 0:
		print("Tower targeting tests: all %d checks passed" % _checks)
	else:
		printerr("Tower targeting tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _set_up() -> void:
	var map_data := MapData.new()
	map_data.width = 10
	map_data.height = 4
	map_data.path_points = [Vector2i(0, 0), Vector2i(9, 0)] as Array[Vector2i]
	_map = Map.new()
	_map.grid = map_data.create_grid(CELL)
	_map.path = map_data.create_path(_map.grid)
	_placer = TowerPlacer.new()
	_map.add_child(_placer)
	root.add_child(_map)
	_changes = []


## A living enemy standing at `x` on the path.
func _enemy(x: float) -> Enemy:
	var data := EnemyData.new()
	data.id = &"test_enemy"
	data.max_health = 10.0
	data.speed = 1.0
	var enemy: Enemy = EnemyScene.instantiate()
	enemy.setup(data, _map.path, CELL)
	_map.add_child(enemy)
	_move(enemy, x)
	return enemy


func _move(enemy: Enemy, x: float) -> void:
	enemy.distance = x + 50.0
	enemy.position = _map.path.position_at(enemy.distance)


func _tower() -> Tower:
	var data := TowerData.new()
	data.id = &"test_tower"
	data.display_name = "Test Tower"
	data.attack_range = 2.5
	var tower := _placer.place(TOWER_CELL, data)
	tower.target_changed.connect(func(new_target: Enemy) -> void:
			_check(tower.target == new_target, "target is up to date when target_changed fires")
			_changes.append(new_target))
	return tower


func _test_select() -> void:
	var from := Vector2(450, 50)
	var back := _enemy(300)
	var front := _enemy(500)
	var beyond := _enemy(800)
	_check(Tower.select_target([], from, 200.0) == null, "no candidates: null")
	_check(Tower.select_target([back, front, beyond], from, 200.0) == front, "furthest along in range wins")
	_check(Tower.select_target([beyond, front, back], from, 200.0) == front, "list order doesn't matter")
	_check(Tower.select_target([back, front], from, 200.0, back) == front, "the leader beats the current target")
	_check(Tower.select_target([back, beyond], from, 100.0) == null, "nobody in range: null")
	_check(Tower.select_target([beyond], from, 350.0) == beyond, "exactly on the edge is in range")
	_check(Tower.select_target([beyond], from, 349.0) == null,
			"just outside is out of range, even if the body overlaps")


func _test_select_skips_unusable() -> void:
	var from := Vector2(450, 50)
	var back := _enemy(300)
	var dead := _enemy(400)
	dead.take_damage(100.0)
	var queued := _enemy(420)
	queued.queue_free()
	var freed := _enemy(440)
	var not_set_up: Enemy = EnemyScene.instantiate()
	var other := Node2D.new()
	var candidates: Array = [freed, dead, queued, not_set_up, other, null, back]
	freed.free()
	_check(Tower.select_target(candidates, from, 500.0) == back, "unusable candidates are skipped")
	candidates.pop_back()
	_check(Tower.select_target(candidates, from, 500.0) == null, "only unusable candidates: null")
	not_set_up.free()
	other.free()


func _test_select_ties() -> void:
	var from := Vector2(450, 50)
	var a := _enemy(400)
	var b := _enemy(400)
	_check(Tower.select_target([a, b], from, 200.0) == a, "tie: first in the list")
	_check(Tower.select_target([a, b], from, 200.0, b) == b, "tie: current target is kept (listed last)")
	_check(Tower.select_target([a, b], from, 200.0, a) == a, "tie: current target is kept (listed first)")


func _test_group() -> void:
	var enemy := _enemy(400)
	_check(Enemy.GROUP == &"enemies", "group is named enemies")
	_check(get_nodes_in_group(Enemy.GROUP) == [enemy], "a set-up enemy is in the group")


func _test_acquire_and_leave_range() -> void:
	var tower := _tower()
	tower.update_target()
	_check(tower.target == null and _changes.is_empty(), "no enemies: no target, no signal")
	var a := _enemy(100)
	tower.update_target()
	_check(_changes.is_empty(), "enemy out of range is ignored")
	_move(a, 400)
	tower.update_target()
	tower.update_target()
	_check(tower.target == a and _changes == [a], "enemy entering range: one signal")
	_move(a, 600)
	var b := _enemy(300)
	tower.update_target()
	_check(tower.target == a and _changes == [a], "an enemy behind the target changes nothing")
	_move(a, 700)
	tower._process(0.0)
	_check(tower.target == b and _changes == [a, b], "target left range: next one, without waiting for a scan")
	_move(b, 700)
	tower._process(0.0)
	tower._process(0.0)
	_check(tower.target == null and _changes == [a, b, null], "last target left range: null, once")


func _test_overtake() -> void:
	var tower := _tower()
	var slow := _enemy(400)
	var fast := _enemy(300)
	tower.update_target()
	_move(fast, 400)
	tower.update_target()
	_check(_changes == [slow], "drawing level doesn't switch target")
	_move(fast, 401)
	tower.update_target()
	_check(_changes == [slow, fast], "overtaking does")


func _test_death() -> void:
	var tower := _tower()
	var a := _enemy(500)
	var b := _enemy(400)
	tower.update_target()
	a.take_damage(1.0)
	_check(_changes == [a], "a hit that doesn't kill changes nothing")
	a.take_damage(100.0)
	_check(tower.target == b and _changes == [a, b], "target died: next one at once, one signal")
	b.take_damage(100.0)
	tower.update_target()
	_check(tower.target == null and _changes == [a, b, null], "last target died: null, once")


func _test_escape() -> void:
	var tower := _tower()
	tower.attack_range = 20.0
	var a := _enemy(900)
	var b := _enemy(400)
	tower.update_target()
	a.advance(100.0)
	_check(not a.is_alive() and _changes == [a, b], "target escaped: next one at once")


## Freed without died or reached_exit, for example when a map is torn down.
func _test_freed() -> void:
	var tower := _tower()
	var a := _enemy(500)
	var b := _enemy(400)
	tower.update_target()
	a.free()
	_check(tower.target == null, "a freed target reads as null")
	tower._process(0.0)
	_check(tower.target == b and _changes.size() == 2 and _changes[1] == b, "freed target replaced on the next frame")
	b.free()
	tower._process(0.0)
	tower._process(0.0)
	_check(_changes.size() == 3 and _changes[2] == null, "last target freed: null is still signalled, once")


func _test_scan_interval() -> void:
	var tower := _tower()
	tower.update_target()
	var a := _enemy(400)
	tower._process(Tower.SCAN_INTERVAL * 0.5)
	_check(tower.target == null, "no full scan before the interval is up")
	tower._process(Tower.SCAN_INTERVAL * 0.6)
	_check(tower.target == a, "new arrival found within the interval")


func _test_tower_removed() -> void:
	var tower := _tower()
	var a := _enemy(400)
	tower.update_target()
	_placer.clear()
	_check(_changes == [a, null], "a removed tower drops its target")
	a.take_damage(100.0)
	tower.update_target()
	_check(_changes.size() == 2, "a removed tower ignores later deaths")


## Real frames, with the target freed at the start of a frame, before towers run.
func _test_freed_mid_frame() -> void:
	var tower := _tower()
	var a := _enemy(400)
	var b := _enemy(300)
	tower.update_target()
	_check(tower.target == a, "mid-frame: starts on the leader")
	process_frame.connect(func() -> void: a.free(), CONNECT_ONE_SHOT)
	await process_frame
	await process_frame
	_check(tower.target == b, "mid-frame: moved on to the next enemy")
	b.queue_free()
	await process_frame
	await process_frame
	_check(tower.target == null, "mid-frame: queue_freed target dropped")


func _test_demo() -> void:
	var demo := DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	var map: Map = demo.get_node("Map")
	var placer: TowerPlacer = map.get_node("TowerPlacer")
	var overlay: TargetingOverlay = map.get_node("TargetingOverlay")
	_check(placer.get_towers().size() == 2, "demo: starts with two towers")
	_check(overlay.placer == placer, "demo: overlay knows the placer")

	_tap(map, Vector2i(0, 2))
	var tower := placer.get_tower_at(Vector2i(0, 2))
	_check(tower != null and overlay.selected_tower == tower, "demo: a tap places a tower and shows its range")
	_tap(map, Vector2i(0, 2))
	_check(overlay.selected_tower == null, "demo: tapping it again hides the range")
	_tap(map, Vector2i(2, 3))
	_check(overlay.selected_tower == placer.get_tower_at(Vector2i(2, 3)) and placer.get_towers().size() == 3,
			"demo: tapping another tower shows its range")

	var enemy: Enemy = get_first_node_in_group(Enemy.GROUP)
	enemy.advance(1.5 * map.grid.cell_size / enemy.get_speed_px())
	await create_timer(0.3).timeout
	_check(tower.target == enemy, "demo: tower tracks a walking enemy")
	var cell := map.grid.world_to_grid(enemy.position)
	_tap(map, cell)
	_check(not enemy.is_alive() and tower.target != enemy, "demo: tapping the path kills, and the tower lets go")
	_check(overlay.selected_tower == null and placer.get_tower_at(cell) == null, "demo: no tower on the path")
	demo.free()


func _tap(map: Map, cell: Vector2i) -> void:
	var pos := map.get_global_transform_with_canvas() * map.grid.grid_to_world(cell)
	for pressed: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = pos
		e.pressed = pressed
		root.push_input(e, true)
