extends SceneTree
## Headless tests for TapDetector and CellSelector (T8). Run from the project root:
##   godot --headless --script res://tests/test_cell_selector.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const TapDetectorScript := preload("res://scripts/input/tap_detector.gd")
const CellSelectorScript := preload("res://scripts/map/cell_selector.gd")
const MainScene := preload("res://scenes/main.tscn")
const DemoScene := preload("res://scenes/debug/enemy_demo.tscn")
const S := GridModel.CellState

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_tap_basic()
	_test_tap_threshold()
	_test_tap_multitouch()
	_test_tap_mouse()
	_test_tap_lost_release()
	_test_highlight_colors()
	_run_scene_tests.call_deferred()


func _run_scene_tests() -> void:
	await _test_main_scene()
	await _test_demo_has_no_selector()
	if _failures == 0:
		print("Cell selector tests: all %d checks passed" % _checks)
	else:
		printerr("Cell selector tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


# --- Event helpers ----------------------------------------------------------

func _touch(pos: Vector2, pressed: bool, index := 0, canceled := false) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.position = pos
	e.pressed = pressed
	e.index = index
	e.canceled = canceled
	return e


func _drag(pos: Vector2, index := 0) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.position = pos
	e.index = index
	return e


func _mouse(pos: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT, emulated := false) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.pressed = pressed
	e.button_index = button
	if pressed and button == MOUSE_BUTTON_LEFT:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	if emulated:
		e.device = InputEvent.DEVICE_ID_EMULATION
	return e


func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	return e


## Feeds events; returns how many of them completed a tap.
func _feed(taps, events: Array) -> int:
	var n := 0
	for e: InputEvent in events:
		if taps.process_event(e):
			n += 1
	return n


# --- TapDetector ------------------------------------------------------------

func _test_tap_basic() -> void:
	var taps = TapDetectorScript.new()
	var p := Vector2(100, 200)
	_check(not taps.process_event(_touch(p, true)), "press alone is not a tap")
	_check(taps.is_pending(), "press makes a pending tap")
	_check(taps.process_event(_touch(p, false)), "press + release in place is a tap")
	_check(taps.tap_position == p, "tap position is where it went down")
	_check(not taps.is_pending(), "nothing pending after the tap")
	_check(_feed(taps, [_touch(p, false)]) == 0, "release without a press is not a tap")
	_check(_feed(taps, [_touch(p, true), _touch(p, false, 0, true)]) == 0, "cancelled touch is not a tap")
	_check(_feed(taps, [_touch(p, true), _touch(p, false)]) == 1, "next tap after a cancel works")


func _test_tap_threshold() -> void:
	var taps = TapDetectorScript.new(30.0)
	var p := Vector2(500, 500)
	_check(_feed(taps, [_touch(p, true), _drag(p + Vector2(20, 0)), _touch(p + Vector2(20, 0), false)]) == 1,
			"small wobble (20 < 30) still a tap")
	_check(_feed(taps, [_touch(p, true), _drag(p + Vector2(30, 0)), _touch(p + Vector2(30, 0), false)]) == 1,
			"movement exactly at the threshold still a tap")
	_check(_feed(taps, [_touch(p, true), _drag(p + Vector2(31, 0)), _touch(p + Vector2(31, 0), false)]) == 0,
			"movement past the threshold is a drag")
	_check(_feed(taps, [_touch(p, true), _drag(p + Vector2(0, 200)), _drag(p), _touch(p, false)]) == 0,
			"swipe away and back is still a drag")
	_check(_feed(taps, [_touch(p, true), _touch(p + Vector2(40, 0), false)]) == 0,
			"release far away with no drag events is not a tap")
	_check(_feed(taps, [_touch(p, true), _touch(p, false)]) == 1, "tap works again after a drag")
	var default_taps = TapDetectorScript.new()
	_check(default_taps.threshold == TapDetectorScript.DEFAULT_THRESHOLD, "default threshold")


func _test_tap_multitouch() -> void:
	var taps = TapDetectorScript.new()
	var a := Vector2(100, 100)
	var b := Vector2(800, 400)
	_check(_feed(taps, [_touch(a, true, 0), _touch(b, true, 1), _touch(b, false, 1), _touch(a, false, 0)]) == 0,
			"two-finger tap selects nothing")
	_check(_feed(taps, [_touch(a, true, 0), _touch(b, true, 1), _touch(a, false, 0), _touch(b, false, 1)]) == 0,
			"two fingers released in either order: no tap")
	_check(_feed(taps, [_touch(a, true, 0), _touch(b, true, 1), _touch(a, false, 0),
			_touch(b, true, 0), _touch(b, false, 0), _touch(b, false, 1)]) == 0,
			"no tap while another finger is still down")
	_check(_feed(taps, [_touch(a, true, 0), _touch(a, false, 0)]) == 1, "single tap works after multi-touch")
	_check(_feed(taps, [_touch(a, true, 0), _drag(b, 1), _touch(a, false, 0)]) == 1,
			"drag of an unrelated finger index doesn't cancel")


func _test_tap_mouse() -> void:
	var taps = TapDetectorScript.new()
	var p := Vector2(300, 300)
	_check(_feed(taps, [_mouse(p, true), _mouse(p, false)]) == 1, "left click is a tap")
	_check(_feed(taps, [_mouse(p, true), _motion(p + Vector2(100, 0)), _mouse(p + Vector2(100, 0), false)]) == 0,
			"mouse drag is not a tap")
	_check(_feed(taps, [_mouse(p, true, MOUSE_BUTTON_RIGHT), _mouse(p, false, MOUSE_BUTTON_RIGHT)]) == 0,
			"right click is not a tap")
	_check(_feed(taps, [_mouse(p, true, MOUSE_BUTTON_LEFT, true), _mouse(p, false, MOUSE_BUTTON_LEFT, true)]) == 0,
			"mouse events emulated from touch are ignored")
	# What a phone sends for one finger tap: touch plus emulated mouse.
	_check(_feed(taps, [_touch(p, true), _mouse(p, true, MOUSE_BUTTON_LEFT, true),
			_touch(p, false), _mouse(p, false, MOUSE_BUTTON_LEFT, true)]) == 1,
			"touch + emulated mouse counts once")


func _test_tap_lost_release() -> void:
	var taps = TapDetectorScript.new()
	var p := Vector2(10, 10)
	# Finger 0's release never arrives; the next press reuses index 0.
	_feed(taps, [_touch(p, true, 0)])
	_check(_feed(taps, [_touch(p, true, 0), _touch(p, false, 0)]) == 1,
			"same index pressed again recovers from a lost release")
	_feed(taps, [_mouse(p, true)])
	_check(_feed(taps, [_mouse(p, true), _mouse(p, false)]) == 1, "repeated mouse press recovers")
	_feed(taps, [_touch(p, true, 3)])
	taps.reset()
	_check(_feed(taps, [_touch(p, true, 2), _touch(p, false, 2)]) == 1, "reset() forgets stuck pointers")


func _test_highlight_colors() -> void:
	var b: Color = CellSelectorScript.get_highlight_color(S.BUILDABLE)
	var n: Color = CellSelectorScript.get_highlight_color(S.PATH)
	_check(b != n, "buildable and non-buildable highlights differ")
	_check(CellSelectorScript.get_highlight_color(S.BLOCKED) == n, "path and blocked share the 'no' look")
	for state: S in [S.BUILDABLE, S.BLOCKED, S.PATH]:
		var tile := Map.get_state_color(state)
		for h: Color in [b, n]:
			var diff := absf(h.r - tile.r) + absf(h.g - tile.g) + absf(h.b - tile.b)
			_check(diff > 0.4, "highlight %s distinct from tile colour %s" % [h, tile])


# --- CellSelector in the main scene ------------------------------------------

## Where cell `cell`'s centre is on screen, from the camera's own fit result
## (independent of the canvas-transform maths the selector uses).
func _cell_screen_pos(cam: MapCamera, grid: GridModel, cell: Vector2i, frac := Vector2(0.5, 0.5)) -> Vector2:
	var r: Rect2 = cam.current_fit.grid_screen_rect
	var px := r.size.x / grid.width
	return r.position + (Vector2(cell) + frac) * px


func _test_main_scene() -> void:
	var main: Node = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var map: Map = main.get_node("Map")
	var cam: MapCamera = main.get_node("MapCamera")
	var sel = main.get_node_or_null("Map/CellSelector")
	_check(sel != null and sel.get_script() == CellSelectorScript, "main: has a CellSelector under the Map")
	if sel == null:
		main.free()
		return
	_check(sel.map == map, "main: selector defaults to its parent Map")
	var grid := map.grid
	var corners: Array[Vector2i] = [Vector2i(0, 0), Vector2i(grid.width - 1, 0), Vector2i(5, 4),
			Vector2i(0, grid.height - 1), Vector2i(grid.width - 1, grid.height - 1)]

	# Screen -> cell at several zooms/offsets (margins change both).
	var setups := [Vector4.ZERO, Vector4(0, 0, 0, 216), Vector4(400, 100, 0, 0), Vector4(0, 300, 500, 50)]
	for m: Vector4 in setups:
		cam.margin_left = m.x
		cam.margin_top = m.y
		cam.margin_right = m.z
		cam.margin_bottom = m.w
		await process_frame
		var tag := "margins %s zoom %.3f" % [m, cam.zoom.x]
		for c in corners:
			_check(sel.viewport_to_cell(_cell_screen_pos(cam, grid, c)) == c, "%s: centre of %s" % [tag, c])
			_check(sel.viewport_to_cell(_cell_screen_pos(cam, grid, c, Vector2(0.02, 0.98))) == c,
					"%s: near bottom-left corner of %s" % [tag, c])
		var r: Rect2 = cam.current_fit.grid_screen_rect
		_check(not grid.is_in_bounds(sel.viewport_to_cell(r.position - Vector2(2, 2))), "%s: above-left is outside" % tag)
		_check(not grid.is_in_bounds(sel.viewport_to_cell(r.end + Vector2(2, 2))), "%s: below-right is outside" % tag)
	cam.margin_left = 0
	cam.margin_top = 0
	cam.margin_right = 0
	cam.margin_bottom = 0
	await process_frame

	await _test_selection_rules(sel, cam, grid)
	await _test_input_path(sel, cam, grid, main)
	main.free()


func _test_selection_rules(sel, cam: MapCamera, grid: GridModel) -> void:
	var selected: Array[Vector2i] = []
	var deselected: Array[Vector2i] = []
	sel.cell_selected.connect(func(c: Vector2i) -> void: selected.append(c))
	sel.cell_deselected.connect(func(c: Vector2i) -> void: deselected.append(c))
	var a := Vector2i(2, 2)
	var b := Vector2i(7, grid.height - 1) # bottom row
	var outside := cam.current_fit.grid_screen_rect.position - Vector2(5, 5)
	if cam.current_fit.grid_screen_rect.position.x < 5:
		outside = cam.current_fit.grid_screen_rect.end + Vector2(5, 5)

	_check(not sel.has_selection, "starts with nothing selected")
	_check(sel.tap_at(_cell_screen_pos(cam, grid, a)), "tap on grid reports on-grid")
	_check(sel.has_selection and sel.selected_cell == a, "tap selects the cell")
	_check(selected == [a] and deselected.is_empty(), "cell_selected fired once")

	sel.tap_at(_cell_screen_pos(cam, grid, a, Vector2(0.9, 0.1)))
	_check(not sel.has_selection, "tap the selected cell again: deselect")
	_check(selected == [a] and deselected == [a], "cell_deselected fired once")

	sel.tap_at(_cell_screen_pos(cam, grid, a))
	sel.tap_at(_cell_screen_pos(cam, grid, b))
	_check(sel.has_selection and sel.selected_cell == b, "tap another cell moves the selection")
	_check(selected == [a, a, b] and deselected == [a, a], "moving fires deselect(old) then select(new), once each")

	_check(not sel.tap_at(outside), "tap outside reports off-grid")
	_check(not sel.has_selection, "tap outside deselects")
	_check(deselected == [a, a, b], "outside tap fired one deselect")
	sel.tap_at(outside)
	sel.deselect()
	_check(selected.size() == 3 and deselected.size() == 3, "outside tap / deselect with nothing selected: no signals")

	_check(sel.select(a), "select() selects")
	_check(sel.select(a), "select() of the selected cell succeeds")
	_check(selected.size() == 4, "select() of the selected cell emits nothing")
	_check(not sel.select(Vector2i(-1, 0)) and not sel.has_selection, "select() out of bounds deselects")
	_check(deselected.size() == 4, "and emits one deselect")

	# Non-buildable cells are selectable too.
	var path_cells := grid.get_cells_with_state(S.PATH)
	if not path_cells.is_empty():
		_check(sel.select(path_cells[0]) and sel.has_selection, "path cell can be selected")
	# Grid change: highlight keeps up, and a vanished cell is dropped.
	sel.select(Vector2i(grid.width - 1, grid.height - 1))
	var map: Map = sel.map
	var old_grid := map.grid
	map.grid = GridModel.new(4, 4)
	await process_frame
	_check(not sel.has_selection, "selection dropped when the grid no longer has the cell")
	map.grid = old_grid
	await process_frame
	sel.deselect()
	for c in sel.cell_selected.get_connections():
		sel.cell_selected.disconnect(c.callable)
	for c in sel.cell_deselected.get_connections():
		sel.cell_deselected.disconnect(c.callable)


## Real input path: events pushed into the viewport reach _unhandled_input,
## and a GUI control on top swallows them first.
func _test_input_path(sel, cam: MapCamera, grid: GridModel, main: Node) -> void:
	var cell := Vector2i(4, 3)
	var p := _cell_screen_pos(cam, grid, cell)
	root.push_input(_touch(p, true), true)
	root.push_input(_mouse(p, true, MOUSE_BUTTON_LEFT, true), true)
	root.push_input(_touch(p, false), true)
	root.push_input(_mouse(p, false, MOUSE_BUTTON_LEFT, true), true)
	_check(sel.has_selection and sel.selected_cell == cell, "pushed touch tap selects (once, despite emulated mouse)")

	var q := _cell_screen_pos(cam, grid, Vector2i(9, 5))
	root.push_input(_mouse(q, true), true)
	root.push_input(_mouse(q, false), true)
	_check(sel.selected_cell == Vector2i(9, 5), "pushed mouse click selects")

	root.push_input(_touch(p, true), true)
	root.push_input(_drag(p + Vector2(0, 150)), true)
	root.push_input(_touch(p + Vector2(0, 150), false), true)
	_check(sel.selected_cell == Vector2i(9, 5), "pushed swipe selects nothing")

	# A button covering the screen (like a card) gets the tap instead.
	var layer := CanvasLayer.new()
	var button := Button.new()
	button.set_anchors_preset(Control.PRESET_FULL_RECT)
	var pressed_count := [0]
	button.pressed.connect(func() -> void: pressed_count[0] += 1)
	layer.add_child(button)
	main.add_child(layer)
	await process_frame
	root.push_input(_mouse(p, true), true)
	root.push_input(_mouse(p, false), true)
	_check(sel.selected_cell == Vector2i(9, 5), "click on a UI button doesn't reach the map")
	_check(pressed_count[0] == 1, "the button got the click")
	root.push_input(_touch(p, true), true)
	root.push_input(_touch(p, false), true)
	_check(sel.selected_cell == Vector2i(9, 5), "touch on a UI button doesn't reach the map")
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.push_input(_mouse(p, true), true)
	root.push_input(_mouse(p, false), true)
	_check(sel.selected_cell == cell, "UI with mouse_filter IGNORE lets the tap through")
	layer.free()
	sel.deselect()


func _test_demo_has_no_selector() -> void:
	var demo: Node = DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	_check(demo.find_children("*", "CellSelector", true, false).is_empty(),
			"enemy demo has no CellSelector (its taps stay click-to-damage)")
	demo.free()
