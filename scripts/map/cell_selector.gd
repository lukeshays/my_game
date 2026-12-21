class_name CellSelector
extends Node2D
## Lets the player select one map cell by tapping it (or left-clicking on PC)
## and draws a highlight on it. It only tracks the selection and draws it.
## Tower placement (T16) and card targeting (T32) listen to its signals or read
## `selected_cell`.
##
## Put it as a child of the Map (it uses its parent when `map` is unset). It
## draws in the map's local space, on top of the tiles.
##
## Input
## -----
## Taps are read in _unhandled_input, so any GUI Control under the pointer
## (cards, buttons, HUD) gets the event first and swallows it when its
## mouse_filter is STOP (the default for most Controls) or PASS. Full-screen UI
## containers that sit over the map must use mouse_filter = IGNORE, or the map
## never sees taps. TapDetector decides what counts as a tap: a drag or swipe
## past `tap_threshold`, a cancelled touch or a multi-finger gesture selects
## nothing. When a tap lands on the grid it is marked handled, so nodes that
## get unhandled input after this one won't also act on it.
##
## Rules
## -----
## - Tap a cell: it becomes selected. Every cell can be selected, buildable or
##   not, because later targets (spells, towers) are not always buildable cells.
##   The highlight shows which kind it is: green outline = buildable, red
##   outline with a cross = not buildable (path or blocked).
## - Tap the selected cell again: deselect. That is the quickest way to undo a
##   mistap with the finger already there.
## - Tap another cell: the selection moves (cell_deselected for the old cell,
##   then cell_selected for the new one).
## - Tap outside the grid: deselect. That tap is not marked handled, so other
##   handlers can still use it.
##
## Each signal fires once per change; selecting the cell that is already
## selected, or deselecting with nothing selected, emits nothing.

## A cell became the selection.
signal cell_selected(cell: Vector2i)
## A cell stopped being the selection (deselected, or another cell was selected).
signal cell_deselected(cell: Vector2i)

## Highlight colours. Bright and saturated, unlike the pastel/earthy tiles.
const BUILDABLE_HIGHLIGHT := Color("3ddc84") ## mint green: can build here
const BLOCKED_HIGHLIGHT := Color("ff4530")   ## red-orange: can't build here
## Dark stroke around the highlight so it reads on light and dark tiles alike.
const HIGHLIGHT_EDGE := Color("1e1024")
const OUTLINE_WIDTH := 8.0
const EDGE_WIDTH := 4.0
const FILL_ALPHA := 0.3

## The map whose cells are selected. Defaults to the parent if that is a Map.
@export var map: Map

## Movement (viewport units) still counted as a tap. See TapDetector.
@export var tap_threshold := TapDetector.DEFAULT_THRESHOLD:
	set(value):
		tap_threshold = value
		_taps.threshold = value

## The selected cell. Only meaningful while has_selection is true.
var selected_cell := Vector2i.ZERO:
	get:
		return _selected
## True while a cell is selected.
var has_selection := false:
	get:
		return _has

var _taps := TapDetector.new()
var _selected := Vector2i.ZERO
var _has := false
var _drawn_buildable := false


func _ready() -> void:
	if map == null:
		map = get_parent() as Map
	set_process(false)


## Selects `cell`. Returns false and deselects if the cell is outside the grid.
## Does nothing (and emits nothing) if the cell is already selected.
func select(cell: Vector2i) -> bool:
	if map == null or map.grid == null or not map.grid.is_in_bounds(cell):
		deselect()
		return false
	if _has and _selected == cell:
		return true
	deselect()
	_selected = cell
	_has = true
	_redraw()
	_log("selected %s (%s)" % [cell, "buildable" if map.grid.is_buildable(cell) else "not buildable"])
	cell_selected.emit(cell)
	return true


## Clears the selection, if there is one.
func deselect() -> void:
	if not _has:
		return
	var old := _selected
	_has = false
	_redraw()
	_log("deselected %s" % old)
	cell_deselected.emit(old)


## Applies a tap at a viewport position (InputEvent.position units), following
## the rules above. Returns true if the tap landed on the grid.
func tap_at(viewport_pos: Vector2) -> bool:
	if map == null or map.grid == null:
		return false
	var cell := viewport_to_cell(viewport_pos)
	if not map.grid.is_in_bounds(cell):
		deselect()
		return false
	if _has and _selected == cell:
		deselect()
	else:
		select(cell)
	return true


## The cell under a viewport position, through the current camera. May be out
## of bounds; check with map.grid.is_in_bounds(). Same maths as
## MapCamera.viewport_to_map(), but works with any camera (or none).
func viewport_to_cell(viewport_pos: Vector2) -> Vector2i:
	var global_pos := get_viewport().get_canvas_transform().affine_inverse() * viewport_pos
	return map.grid.world_to_grid(map.to_local(global_pos))


## Highlight colour for a cell state: green for buildable, red otherwise.
static func get_highlight_color(state: GridModel.CellState) -> Color:
	return BUILDABLE_HIGHLIGHT if state == GridModel.CellState.BUILDABLE else BLOCKED_HIGHLIGHT


func _unhandled_input(event: InputEvent) -> void:
	if not _taps.process_event(event):
		return
	if tap_at(_taps.tap_position):
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# Releases can go missing when the app loses focus mid-touch.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_taps.reset()


## While something is selected: drop it if the grid no longer contains it, and
## redraw if its buildable state changed.
func _process(_delta: float) -> void:
	if map == null or map.grid == null or not map.grid.is_in_bounds(_selected):
		deselect()
	elif map.grid.is_buildable(_selected) != _drawn_buildable:
		_redraw()


func _redraw() -> void:
	set_process(_has)
	queue_redraw()


func _draw() -> void:
	if not _has or map == null or map.grid == null:
		return
	# Draw in the map's local space even if this node isn't at its origin.
	draw_set_transform_matrix(global_transform.affine_inverse() * map.global_transform)
	var state := map.grid.get_cell_state(_selected)
	_drawn_buildable = state == GridModel.CellState.BUILDABLE
	var color := get_highlight_color(state)
	var rect := map.grid.get_cell_rect(_selected)

	var fill := color
	fill.a = FILL_ALPHA
	draw_rect(rect, fill)
	# Coloured outline just inside the cell, with a dark edge on both sides.
	var inner := rect.grow(-OUTLINE_WIDTH * 0.5 - EDGE_WIDTH)
	draw_rect(inner, HIGHLIGHT_EDGE, false, OUTLINE_WIDTH + EDGE_WIDTH * 2.0)
	draw_rect(inner, color, false, OUTLINE_WIDTH)
	if not _drawn_buildable:
		# A cross, so "can't build" doesn't rely on colour alone.
		var x := rect.grow(-rect.size.x * 0.28)
		var cross := PackedVector2Array([x.position, x.end,
				Vector2(x.end.x, x.position.y), Vector2(x.position.x, x.end.y)])
		draw_multiline(cross, HIGHLIGHT_EDGE, OUTLINE_WIDTH + EDGE_WIDTH * 2.0)
		draw_multiline(cross, color, OUTLINE_WIDTH)


func _log(msg: String) -> void:
	if OS.is_debug_build():
		print("CellSelector: " + msg)
