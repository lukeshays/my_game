extends SceneTree
## Headless tests for TowerPlacer, Tower and the placement demo (T16). Run from
## the project root:
##   godot --headless --script res://tests/test_tower_placement.gd
## Exits with code 0 if all checks pass, 1 otherwise.
## The "invalid tower data" warnings and "restore_placements" errors it prints are
## expected.

const DemoScene := preload("res://scenes/debug/placement_demo.tscn")
const R := TowerPlacer.Reason

const FREE := Vector2i(2, 2)
const PATH := Vector2i(1, 0)
const BLOCKED := Vector2i(0, 1)

var _failures := 0
var _checks := 0
var _map: Map
var _placer: TowerPlacer
var _placed: Array = [] # [tower, cell] per tower_placed


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for test: Callable in [_test_place, _test_rejections, _test_invalid_data, _test_own_stats,
			_test_listing, _test_restore, _test_restore_old_entries, _test_restore_bad, _test_clear]:
		_set_up()
		test.call()
		_map.free()
	_test_reason_texts()
	await _test_demo()
	if _failures == 0:
		print("Tower placement tests: all %d checks passed" % _checks)
	else:
		printerr("Tower placement tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## A 5x4 map with 100 px cells and an offset origin, one path and one blocked cell.
func _set_up() -> void:
	_map = Map.new()
	_map.grid = GridModel.new(5, 4, 100.0, Vector2(30, 40))
	_map.grid.set_cell_state(PATH, GridModel.CellState.PATH)
	_map.grid.set_cell_state(BLOCKED, GridModel.CellState.BLOCKED)
	_placer = TowerPlacer.new()
	_map.add_child(_placer)
	root.add_child(_map)
	_placed = []
	_placer.tower_placed.connect(func(tower: Tower, cell: Vector2i) -> void:
			_check(_placer.get_tower_at(cell) == tower and tower.is_inside_tree(),
					"tower is registered and in the tree when tower_placed fires")
			_placed.append([tower, cell]))


func _data(id := &"test_tower") -> TowerData:
	var data := TowerData.new()
	data.id = id
	data.display_name = "Test Tower"
	data.attack_range = 3.0
	data.damage = 12.0
	data.fire_rate = 2.0
	data.projectile_type = TowerData.ProjectileType.SPLASH
	data.projectile_speed = 9.0
	data.splash_radius = 1.5
	data.slow_amount = 0.25
	return data


func _test_place() -> void:
	var data := _data()
	_check(_placer.map == _map, "map defaults to the parent")
	_check(_placer.get_tower_at(FREE) == null, "no tower before placing")
	_check(_placer.can_place(FREE, data) and _placer.check(FREE, data) == R.OK, "buildable cell accepted")
	_check(_placed.is_empty() and _placer.get_towers().is_empty(), "checking places nothing")
	var tower := _placer.place(FREE, data)
	_check(tower != null, "place returns the tower")
	_check(_placer.get_tower_at(FREE) == tower, "get_tower_at finds it")
	_check(_placed == [[tower, FREE]], "tower_placed fired once with tower and cell")
	_check(tower.position == Vector2(280, 290), "tower stands on the cell centre")
	_check(tower.data == data and tower.cell == FREE and tower.cell_size == 100.0, "tower knows its data and cell")
	_check(_map.grid.is_buildable(FREE), "the grid model is not changed")
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(4, 3)]:
		_check(_placer.place(corner, data) != null, "corner cell %s accepted" % corner)


func _test_rejections() -> void:
	var data := _data()
	var first := _placer.place(FREE, data)
	_placed.clear()
	var cases := {
		PATH: R.PATH,
		BLOCKED: R.BLOCKED,
		FREE: R.OCCUPIED,
		Vector2i(-1, 0): R.OUT_OF_BOUNDS,
		Vector2i(0, -1): R.OUT_OF_BOUNDS,
		Vector2i(5, 0): R.OUT_OF_BOUNDS,
		Vector2i(0, 4): R.OUT_OF_BOUNDS,
	}
	for cell: Vector2i in cases:
		_check(_placer.check(cell, data) == cases[cell], "%s rejected as %s" % [cell, R.find_key(cases[cell])])
		_check(not _placer.can_place(cell, data), "can_place false at %s" % cell)
		_check(_placer.place(cell, data) == null, "place returns null at %s" % cell)
	_check(_placer.get_tower_at(FREE) == first, "the first tower keeps its cell")
	_check(_placer.get_tower_at(PATH) == null, "no tower on the path")
	_check(_placer.get_towers().size() == 1 and _placer.get_child_count() == 1, "rejections add no towers")
	_check(_placed.is_empty(), "rejections don't emit tower_placed")


func _test_invalid_data() -> void:
	_check(_placer.check(FREE, null) == R.INVALID_TOWER, "null data rejected")
	_check(_placer.place(FREE, null) == null, "placing null data returns null")
	var no_id := _data(&"")
	_check(_placer.check(FREE, no_id) == R.INVALID_TOWER, "data without an id rejected")
	_check(_placer.place(FREE, no_id) == null, "placing invalid data returns null")
	_check(_placer.get_towers().is_empty(), "invalid data places nothing")


func _test_own_stats() -> void:
	var data := _data()
	var a := _placer.place(FREE, data)
	var b := _placer.place(Vector2i(3, 3), data)
	for stat in ["attack_range", "damage", "fire_rate", "projectile_type", "projectile_speed",
			"splash_radius", "slow_amount"]:
		_check(a.get(stat) == data.get(stat), "%s copied from the data" % stat)
	_check(is_equal_approx(a.get_range_px(), 300.0), "range in px uses the grid's cell size")
	a.damage = 99.0
	a.attack_range = 4.0
	_check(data.damage == 12.0 and data.attack_range == 3.0, "boosting one tower leaves the resource alone")
	_check(b.damage == 12.0 and b.attack_range == 3.0, "boosting one tower leaves the others alone")
	_check(is_equal_approx(a.get_range_px(), 400.0), "range in px follows the tower's own range")


func _test_listing() -> void:
	var a := _placer.place(Vector2i(3, 3), _data(&"b_tower"))
	var b := _placer.place(FREE, _data(&"a_tower"))
	_check(_placer.get_towers() == [a, b], "towers listed in placement order")
	_placer.get_towers().clear()
	_check(_placer.get_towers().size() == 2, "the returned list is a copy")
	var expected: Array[Dictionary] = [{"x": 3, "y": 3, "id": "b_tower", "upgrades": []},
			{"x": 2, "y": 2, "id": "a_tower", "upgrades": []}]
	_check(_placer.get_placements() == expected, "placements list cell, id and upgrades")


const STATS: Array[String] = ["attack_range", "damage", "fire_rate", "projectile_type",
		"projectile_speed", "splash_radius", "slow_amount"]


## Every tower's cell, type, upgrades and stats.
func _snapshot() -> Array:
	return _placer.get_towers().map(func(t: Tower) -> Array:
			return [t.cell, t.data.id, t.upgrades.duplicate(), STATS.map(func(s: String) -> Variant: return t.get(s))])


func _test_restore() -> void:
	var run := RunController.new()
	run.start_run(1)
	var player := CardPlayer.new(CardContext.new(run, _placer, Sugar.new(100)))
	var coating := CardRegistry.get_card(&"sour_coating")
	var jelly := _placer.place(Vector2i(3, 3), TowerRegistry.get_tower(&"jellybean_shooter"))
	var cloud := _placer.place(FREE, TowerRegistry.get_tower(&"cotton_candy_cloud"))
	var lolly := _placer.place(Vector2i(4, 0), TowerRegistry.get_tower(&"lollipop_catapult"))
	for tower: Tower in [jelly, lolly, jelly, jelly]:
		_check(player.play(coating, tower), "upgrade played")
	_check(player.play(CardRegistry.get_card(&"extra_fluff"), cloud), "slow upgrade played")
	_check(player.play(CardRegistry.get_card(&"family_pack"), jelly), "upgrade of a whole type played")
	run.free()
	var before := _snapshot()
	var placements := _placer.get_placements()
	_check(placements[0]["upgrades"] == ["sour_coating", "sour_coating", "sour_coating", "family_pack"]
			and placements[1]["upgrades"] == ["extra_fluff"], "upgrades are saved")
	var saved: Array = JSON.parse_string(JSON.stringify(placements))
	_placer.clear()
	_placed.clear()
	var seen_damage := []
	_placer.tower_placed.connect(func(t: Tower, _c: Vector2i) -> void: seen_damage.append(t.damage))
	_check(_placer.restore_placements(saved), "placements restored")
	_check(_snapshot() == before, "same towers, order, upgrades and exactly the same stats")
	_check(_placer.get_placements() == placements, "saving again gives the same placements")
	_check(_placed.size() == 3 and seen_damage == _placer.get_towers().map(func(t: Tower) -> float: return t.damage),
			"tower_placed fires once per tower, with the upgraded stats")
	var shared := TowerRegistry.get_tower(&"jellybean_shooter")
	_check(_placer.get_tower_at(Vector2i(3, 3)).damage > shared.damage * 3.0, "the shared data isn't upgraded")
	_check(_placer.restore_placements(saved) and _snapshot() == before and _placer.get_child_count() == 3,
			"restoring replaces the towers that are there")
	_check(_placer.restore_placements([]) and _placer.get_towers().is_empty(), "an empty list restores no towers")


func _test_restore_old_entries() -> void:
	_check(_placer.restore_placements([{"x": 2, "y": 2, "id": "jellybean_shooter"}]), "entry without upgrades loads")
	var tower := _placer.get_tower_at(FREE)
	_check(tower.upgrades.is_empty() and tower.damage == tower.data.damage, "as a plain tower")


func _test_restore_bad() -> void:
	_placer.restore_placements([{"x": 2, "y": 2, "id": "jellybean_shooter", "upgrades": ["sour_coating"]}])
	var before := _snapshot()
	var good := {"x": 3, "y": 3, "id": "jellybean_shooter", "upgrades": []}
	var bad: Array = ["text", {}, good] # The second `good` is on the same cell.
	for change: Array in [["x", null], ["y", "3"], ["y", 99], ["id", "cake"], ["id", 1], ["upgrades", "sour_coating"],
			["upgrades", ["no_such_card"]], ["upgrades", [1]], ["upgrades", ["wilt"]]]:
		var entry := good.duplicate()
		entry[change[0]] = change[1]
		bad.append(entry)
	for cell: Vector2i in [PATH, BLOCKED]:
		bad.append({"x": cell.x, "y": cell.y, "id": "jellybean_shooter"})
	for entry: Variant in bad:
		_check(not _placer.restore_placements([good, entry]) and _snapshot() == before,
				"rejected, nothing changed: %s" % [entry])


func _test_clear() -> void:
	var data := _data()
	_placer.place(FREE, data)
	_placer.clear()
	_check(_placer.get_towers().is_empty() and _placer.get_child_count() == 0, "clear removes every tower")
	_check(_placer.get_tower_at(FREE) == null, "cleared cell has no tower")
	_check(_placer.place(FREE, data) != null, "cleared cell can be built on again")


func _test_reason_texts() -> void:
	for reason: TowerPlacer.Reason in R.values():
		_check(TowerPlacer.get_reason_text(reason).is_empty() == (reason == R.OK),
				"%s has text only if it is a rejection" % R.find_key(reason))


## Real taps through the demo scene.
func _test_demo() -> void:
	var demo := DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	var map: Map = demo.get_node("Map")
	var placer: TowerPlacer = map.get_node("TowerPlacer")
	var selector: CellSelector = map.get_node("CellSelector")
	var flashes := func() -> int: return map.find_children("*", "ColorRect", false, false).size()

	_tap(map, Vector2i(5, 5))
	_check(placer.get_tower_at(Vector2i(5, 5)) != null, "demo: one tap places a tower")
	_check(not selector.has_selection, "demo: selection cleared after placing")
	_check(flashes.call() == 0, "demo: no flash on success")
	_tap(map, Vector2i(5, 5))
	_check(flashes.call() == 1, "demo: tapping the occupied cell flashes")
	_tap(map, Vector2i(3, 1))
	_tap(map, Vector2i(1, 4))
	_check(flashes.call() == 3, "demo: path and blocked cells flash")
	_check(placer.get_towers().size() == 1, "demo: rejected taps place nothing")
	await create_timer(0.8).timeout
	_check(flashes.call() == 0, "demo: flashes clean themselves up")
	demo.free()


func _tap(map: Map, cell: Vector2i) -> void:
	var pos := map.get_global_transform_with_canvas() * map.grid.grid_to_world(cell)
	for pressed: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = pos
		e.pressed = pressed
		root.push_input(e, true)
