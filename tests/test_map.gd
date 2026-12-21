extends SceneTree
## Headless tests for the Map scene. Run from the project root:
##   godot --headless --script res://tests/test_map.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const GridModelScript := preload("res://scripts/grid/grid_model.gd")
const MapScript := preload("res://scripts/map/map.gd")
const MapScene := preload("res://scenes/map/map.tscn")
const MainScene := preload("res://scenes/main.tscn")
const S := GridModelScript.CellState

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_default_grid()
	_test_given_grid()
	_test_swap_grid()
	_test_colors()
	_test_main_has_map()

	if _failures == 0:
		print("Map tests: all %d checks passed" % _checks)
	else:
		printerr("Map tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _test_default_grid() -> void:
	var map: Node2D = MapScene.instantiate()
	_check(map.get_script() == MapScript, "map scene uses map.gd")
	root.add_child(map)
	_check(map.grid != null, "map has a default grid")
	_check(map.grid.width == 16 and map.grid.height == 9, "default grid is 16x9")
	_check(map.grid.get_world_size() == Vector2(1920, 1080), "default grid fills 1920x1080")
	_check(map.position == Vector2.ZERO, "map sits at the origin")
	_check(map.grid.cell_state_changed.is_connected(map._on_cell_state_changed),
			"map listens for cell changes")
	map.free()


func _test_given_grid() -> void:
	var g := GridModelScript.new(4, 3, 50.0)
	var map: Node2D = MapScene.instantiate()
	map.grid = g
	root.add_child(map)
	_check(map.grid == g, "a grid set before entering the tree is kept")
	_check(g.cell_state_changed.is_connected(map._on_cell_state_changed), "given grid connected")
	map.free()


func _test_swap_grid() -> void:
	var map: Node2D = MapScene.instantiate()
	root.add_child(map)
	var old_grid = map.grid
	var new_grid := GridModelScript.new()
	map.grid = new_grid
	_check(not old_grid.cell_state_changed.is_connected(map._on_cell_state_changed),
			"old grid disconnected on swap")
	_check(new_grid.cell_state_changed.is_connected(map._on_cell_state_changed),
			"new grid connected on swap")
	map.grid = null
	_check(not new_grid.cell_state_changed.is_connected(map._on_cell_state_changed),
			"grid disconnected when cleared")
	map.free()


func _test_colors() -> void:
	var b: Color = MapScript.get_state_color(S.BUILDABLE)
	var k: Color = MapScript.get_state_color(S.BLOCKED)
	var p: Color = MapScript.get_state_color(S.PATH)
	_check(b != k and k != p and b != p, "each cell state has a distinct colour")


func _test_main_has_map() -> void:
	var main: Node = MainScene.instantiate()
	var map := main.get_node_or_null("Map")
	_check(map != null and map.get_script() == MapScript, "main scene instances the map")
	main.free()
