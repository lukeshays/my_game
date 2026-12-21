extends SceneTree
## Headless tests for MapData, EnemyPath and the first map. Run from the project root:
##   godot --headless --script res://tests/test_map_path.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const GridModelScript := preload("res://scripts/grid/grid_model.gd")
const MapDataScript := preload("res://scripts/map/map_data.gd")
const MainScene := preload("res://scenes/main.tscn")
const MEADOW_PATH := "res://data/maps/meadow.tres"
const S := GridModelScript.CellState

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_expansion()
	_test_validation()
	_test_apply_to_grid()
	_test_waypoints_and_length()
	_test_position_at()
	_test_cell_index()
	_test_invalid_map_gives_no_path()
	_test_meadow()
	_test_main_shows_path()

	if _failures == 0:
		print("Map path tests: all %d checks passed" % _checks)
	else:
		printerr("Map path tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## A 5x4 map whose path enters on the left at row 1, turns down, then exits at
## the bottom:  (0,1) -> (2,1) -> (2,3)
func _small_map(points: Array[Vector2i] = [Vector2i(0, 1), Vector2i(2, 1), Vector2i(2, 3)]) -> MapData:
	var m: MapData = MapDataScript.new()
	m.width = 5
	m.height = 4
	m.path_points = points
	return m


func _test_expansion() -> void:
	var cells := _small_map().get_path_cells()
	var expected: Array[Vector2i] = [
		Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3)]
	_check(cells == expected, "corners expand to every cell in order (got %s)" % [cells])

	var backwards: Array[Vector2i] = [Vector2i(4, 2), Vector2i(1, 2), Vector2i(1, 0)]
	var b := MapDataScript.expand_points(backwards)
	var b_expected: Array[Vector2i] = [
		Vector2i(4, 2), Vector2i(3, 2), Vector2i(2, 2), Vector2i(1, 2), Vector2i(1, 1), Vector2i(1, 0)]
	_check(b == b_expected, "expands leftward and upward too")

	var diagonal: Array[Vector2i] = [Vector2i(0, 0), Vector2i(2, 2)]
	_check(MapDataScript.expand_points(diagonal).is_empty(), "diagonal step expands to nothing")
	var collinear: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 1), Vector2i(3, 1)]
	_check(MapDataScript.expand_points(collinear).size() == 4, "extra straight points are fine")


func _test_validation() -> void:
	_check(_small_map().is_valid(), "small map is valid: %s" % [_small_map().validate()])

	var cases := {
		"too few points": [Vector2i(0, 1)],
		"out of bounds": [Vector2i(0, 1), Vector2i(5, 1)],
		"diagonal": [Vector2i(0, 1), Vector2i(2, 3)],
		"repeated point": [Vector2i(0, 1), Vector2i(2, 1), Vector2i(2, 1), Vector2i(2, 3)],
		"crosses itself": [Vector2i(0, 1), Vector2i(3, 1), Vector2i(3, 2), Vector2i(1, 2),
				Vector2i(1, 0)],
		"starts inside": [Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 3)],
		"starts on edge heading along it": [Vector2i(0, 1), Vector2i(0, 2), Vector2i(4, 2)],
		"ends inside": [Vector2i(0, 1), Vector2i(2, 1), Vector2i(2, 2)],
		"turns back on itself": [Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 1)],
	}
	for name: String in cases:
		var pts: Array[Vector2i] = []
		pts.assign(cases[name])
		var problems := _small_map(pts).validate()
		_check(not problems.is_empty(), "invalid path rejected: " + name)

	var bad_size := _small_map()
	bad_size.width = 0
	_check(not bad_size.is_valid(), "zero-width grid rejected")

	# Corner start cell is fine as long as the first step heads inward.
	var corner_start: Array[Vector2i] = [Vector2i(0, 0), Vector2i(0, 3)]
	_check(_small_map(corner_start).is_valid(), "path down the left column (top to bottom edge)")


func _test_apply_to_grid() -> void:
	var m := _small_map()
	var g := m.create_grid(50.0)
	_check(g.width == 5 and g.height == 4 and g.cell_size == 50.0, "create_grid uses map size")
	var path_cells := g.get_cells_with_state(S.PATH)
	_check(path_cells.size() == 5, "5 path cells marked")
	for cell in m.get_path_cells():
		_check(g.is_path(cell) and not g.is_buildable(cell), "path cell %s not buildable" % cell)
	_check(g.get_cells_with_state(S.BUILDABLE).size() == 20 - 5, "other cells stay buildable")
	_check(g.is_buildable(Vector2i(1, 2)), "cell next to the path is buildable")


func _test_waypoints_and_length() -> void:
	var m := _small_map()
	var g := m.create_grid(100.0)
	var p := m.create_path(g)
	_check(p != null, "valid map gives a path")
	var expected := PackedVector2Array([
		Vector2(-50, 150),  # off-grid cell (-1, 1)
		Vector2(250, 150),  # turn at (2, 1)
		Vector2(250, 450),  # off-grid cell (2, 4), below the bottom edge
	])
	_check(p.waypoints == expected, "waypoints are entry, turns, exit (got %s)" % p.waypoints)
	_check(p.entry_point == Vector2(-50, 150), "entry point is one cell left of the grid")
	_check(p.exit_point == Vector2(250, 450), "exit point is one cell below the grid")
	_check(not g.get_world_rect().has_point(p.entry_point), "entry point is off the grid")
	_check(not g.get_world_rect().has_point(p.exit_point), "exit point is off the grid")
	# 5 cells + half a cell at each end = 6 cells of walking.
	_check(is_equal_approx(p.length, 600.0), "length is 6 cells (got %s)" % p.length)
	_check(p.cells.size() == 5, "path keeps its cells")

	# Grid origin shifts the waypoints.
	var shifted := m.create_path(m.create_grid(100.0, Vector2(10, 20)))
	_check(shifted.entry_point == Vector2(-40, 170), "waypoints follow the grid origin")


func _test_position_at() -> void:
	var m := _small_map()
	var p := m.create_path(m.create_grid(100.0))
	_check(p.position_at(-5.0) == p.entry_point, "before start clamps to entry")
	_check(p.position_at(0.0) == Vector2(-50, 150), "distance 0 is the entry point")
	_check(p.position_at(100.0) == Vector2(50, 150), "100 px in: centre of first cell")
	_check(p.position_at(300.0) == Vector2(250, 150), "300 px in: the corner")
	_check(p.position_at(350.0) == Vector2(250, 200), "past the corner heads down")
	_check(p.position_at(600.0) == p.exit_point, "end is the exit point")
	_check(p.position_at(9999.0) == p.exit_point, "past the end clamps to exit")
	_check(p.direction_at(10.0) == Vector2.RIGHT, "walks right at first")
	_check(p.direction_at(400.0) == Vector2.DOWN, "then down")
	_check(p.direction_at(600.0) == Vector2.DOWN, "direction at the very end")
	_check(not p.is_finished(599.0) and p.is_finished(600.0), "finished at the exit")


func _test_cell_index() -> void:
	var m := _small_map()
	var p := m.create_path(m.create_grid())
	_check(p.get_cell_index(Vector2i(0, 1)) == 0, "first cell index 0")
	_check(p.get_cell_index(Vector2i(2, 2)) == 3, "cell index follows walking order")
	_check(p.get_cell_index(Vector2i(4, 0)) == -1, "non-path cell index -1")
	_check(p.has_cell(Vector2i(2, 3)) and not p.has_cell(Vector2i(3, 3)), "has_cell")


func _test_invalid_map_gives_no_path() -> void:
	var bad := _small_map([Vector2i(1, 1), Vector2i(2, 1)] as Array[Vector2i])
	# create_path pushes an error for invalid maps; that error is expected here.
	print("(the next 'MapData ... is invalid' error is expected)")
	_check(bad.create_path(bad.create_grid()) == null, "invalid map gives no path")


func _test_meadow() -> void:
	var m := load(MEADOW_PATH) as MapData
	_check(m != null, "meadow map loads as MapData")
	if m == null:
		return
	_check(m.is_valid(), "meadow map is valid: %s" % [m.validate()])
	_check(m.width == 16 and m.height == 9, "meadow is 16x9")
	var g := m.create_grid()
	var path_count := g.get_cells_with_state(S.PATH).size()
	var share := float(path_count) / g.get_cell_count()
	_check(share >= 0.25 and share <= 0.35, "meadow path is 25-35%% of cells (%d cells)" % path_count)
	var p := m.create_path(g)
	_check(is_equal_approx(p.length, (path_count + 1) * g.cell_size), "meadow length matches cells")
	_check(not g.get_world_rect().has_point(p.entry_point), "meadow entry off screen")
	_check(not g.get_world_rect().has_point(p.exit_point), "meadow exit off screen")
	# Every waypoint pair is axis-aligned (enemies only walk orthogonally).
	var wps := p.waypoints
	var aligned := true
	for i in range(1, wps.size()):
		if wps[i].x != wps[i - 1].x and wps[i].y != wps[i - 1].y:
			aligned = false
	_check(aligned, "meadow waypoints are axis-aligned")


func _test_main_shows_path() -> void:
	var main: Node = MainScene.instantiate()
	root.add_child(main)
	var map := main.get_node_or_null("Map")
	_check(map != null and map.map_data != null, "main scene's map has map data")
	if map and map.map_data:
		_check(map.map_data.resource_path == MEADOW_PATH, "main uses the meadow map")
		var path_cells: Array[Vector2i] = map.grid.get_cells_with_state(S.PATH)
		_check(path_cells.size() == map.map_data.get_path_cells().size(),
				"main map grid has the path marked")
		_check(map.path != null and map.path.length > 0.0, "main map exposes the enemy path")
		_check(map.grid.cell_state_changed.is_connected(map._on_cell_state_changed),
				"map still listens to its new grid")
	main.free()
