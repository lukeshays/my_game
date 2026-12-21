extends SceneTree
## Headless tests for GridModel. Run from the project root:
##   godot --headless --script res://tests/test_grid_model.gd
## Exits with code 0 if all checks pass, 1 otherwise.

# preload rather than the class_name, so this works even before the editor
# has built the global class cache.
const GridModelScript := preload("res://scripts/grid/grid_model.gd")
const S := GridModelScript.CellState

var _failures := 0
var _checks := 0


func _init() -> void:
	_test_defaults()
	_test_bounds()
	_test_cell_state()
	_test_signal()
	_test_conversion()
	_test_conversion_with_origin()
	_test_custom_size()

	if _failures == 0:
		print("GridModel tests: all %d checks passed" % _checks)
	else:
		printerr("GridModel tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _test_defaults() -> void:
	var g := GridModelScript.new()
	_check(g.width == 16 and g.height == 9, "default size 16x9")
	_check(g.cell_size == 120.0, "default cell size 120")
	_check(g.get_world_size() == Vector2(1920, 1080), "default grid fills 1920x1080")
	_check(g.get_cell_count() == 144, "cell count")
	_check(g.get_cells_with_state(S.BUILDABLE).size() == 144, "all cells start buildable")


func _test_bounds() -> void:
	var g := GridModelScript.new()
	_check(g.is_in_bounds(Vector2i(0, 0)), "0,0 in bounds")
	_check(g.is_in_bounds(Vector2i(15, 8)), "15,8 in bounds")
	_check(not g.is_in_bounds(Vector2i(16, 0)), "16,0 out of bounds")
	_check(not g.is_in_bounds(Vector2i(0, 9)), "0,9 out of bounds")
	_check(not g.is_in_bounds(Vector2i(-1, 0)), "-1,0 out of bounds")
	_check(g.get_cell_state(Vector2i(-1, -1)) == S.BLOCKED, "out of bounds reads as BLOCKED")
	_check(not g.is_buildable(Vector2i(99, 99)), "out of bounds not buildable")


func _test_cell_state() -> void:
	var g := GridModelScript.new()
	var c := Vector2i(3, 4)
	_check(g.set_cell_state(c, S.PATH), "set in bounds returns true")
	_check(g.get_cell_state(c) == S.PATH, "state reads back")
	_check(g.is_path(c) and not g.is_buildable(c), "path cell not buildable")
	g.set_cell_state(Vector2i(5, 5), S.BLOCKED)
	_check(not g.is_buildable(Vector2i(5, 5)), "blocked cell not buildable")
	_check(g.is_buildable(Vector2i(4, 4)), "neighbour still buildable")
	var paths := g.get_cells_with_state(S.PATH)
	_check(paths.size() == 1 and paths[0] == c, "get_cells_with_state finds path cell")
	g.fill(S.BLOCKED)
	_check(g.get_cells_with_state(S.BLOCKED).size() == 144, "fill sets every cell")


func _test_signal() -> void:
	var g := GridModelScript.new()
	var events: Array = []
	g.cell_state_changed.connect(func(cell, old_s, new_s): events.append([cell, old_s, new_s]))
	g.set_cell_state(Vector2i(1, 1), S.PATH)
	g.set_cell_state(Vector2i(1, 1), S.PATH)  # no change, no signal
	_check(events.size() == 1, "signal fires once, only on change")
	_check(events.size() == 1 and events[0] == [Vector2i(1, 1), S.BUILDABLE, S.PATH], "signal args")


func _test_conversion() -> void:
	var g := GridModelScript.new()
	_check(g.grid_to_world(Vector2i(0, 0)) == Vector2(60, 60), "center of 0,0")
	_check(g.grid_to_world(Vector2i(15, 8)) == Vector2(1860, 1020), "center of 15,8")
	_check(g.grid_to_world_corner(Vector2i(2, 1)) == Vector2(240, 120), "corner of 2,1")
	_check(g.world_to_grid(Vector2(0, 0)) == Vector2i(0, 0), "0,0 -> cell 0,0")
	_check(g.world_to_grid(Vector2(119.9, 119.9)) == Vector2i(0, 0), "just inside cell 0,0")
	_check(g.world_to_grid(Vector2(120, 120)) == Vector2i(1, 1), "edge belongs to next cell")
	_check(g.world_to_grid(Vector2(-1, -1)) == Vector2i(-1, -1), "negative floors correctly")
	_check(g.world_to_grid(Vector2(1920, 0)) == Vector2i(16, 0), "right edge is out of bounds")
	for y in g.height:
		for x in g.width:
			var cell := Vector2i(x, y)
			if g.world_to_grid(g.grid_to_world(cell)) != cell:
				_check(false, "round trip %s" % cell)
	_check(g.get_cell_rect(Vector2i(1, 2)) == Rect2(120, 240, 120, 120), "cell rect")


func _test_conversion_with_origin() -> void:
	var g := GridModelScript.new(16, 9, 100.0, Vector2(50, 25))
	_check(g.grid_to_world(Vector2i(0, 0)) == Vector2(100, 75), "center with origin")
	_check(g.world_to_grid(Vector2(49, 25)) == Vector2i(-1, 0), "left of origin")
	_check(g.world_to_grid(Vector2(150, 125)) == Vector2i(1, 1), "offset lookup")
	_check(g.get_world_rect() == Rect2(50, 25, 1600, 900), "world rect with origin")


func _test_custom_size() -> void:
	var g := GridModelScript.new(5, 3, 64.0, Vector2.ZERO, S.BLOCKED)
	_check(g.width == 5 and g.height == 3, "custom size")
	_check(g.get_cells_with_state(S.BLOCKED).size() == 15, "custom initial state")
	_check(g.is_in_bounds(Vector2i(4, 2)) and not g.is_in_bounds(Vector2i(5, 2)), "custom bounds")
