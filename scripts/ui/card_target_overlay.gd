class_name CardTargetOverlay
extends Node2D
## Highlights what the selected card can be played on, and passes taps on the map
## to HandSelection (T32).
##
## Put it as a child of the Map (it uses its parent when `map` is unset), at
## position zero and after the CellSelector. Unhandled input goes to later nodes
## first, so while a card is selected this node takes every tap and the
## CellSelector gets none. Without a selected card it leaves all input alone.

const COLOR := CellSelector.BUILDABLE_HIGHLIGHT
const EDGE_COLOR := CellSelector.HIGHLIGHT_EDGE
const FILL_ALPHA := 0.35
const OUTLINE_WIDTH := 5.0
const EDGE_WIDTH := 1.5
const INSET := 5.0

## Defaults to the parent if that is a Map.
@export var map: Map
## Optional. Its selection is cleared when a card is selected, so that the map
## never shows two kinds of highlight.
@export var selector: CellSelector

var _selection: HandSelection
var _taps := TapDetector.new()


func _ready() -> void:
	z_index = 1 # Above the towers.
	if map == null:
		map = get_parent() as Map


func setup(selection: HandSelection) -> void:
	assert(_selection == null, "CardTargetOverlay.setup: already set up")
	_selection = selection
	_selection.changed.connect(_on_selection_changed)


func _on_selection_changed() -> void:
	if _selection.selected == null:
		_taps.reset()
	elif selector != null:
		selector.deselect()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _selection == null or _selection.selected == null:
		return
	if not (event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	# Everything, not only finished taps: a CellSelector that saw a press but not
	# its release would think that finger is still down.
	get_viewport().set_input_as_handled()
	if _taps.process_event(event):
		var global_pos := get_viewport().get_canvas_transform().affine_inverse() * _taps.tap_position
		_selection.tap_cell(map.grid.world_to_grid(map.to_local(global_pos)))


func _notification(what: int) -> void:
	# Releases can go missing when the app loses focus mid-touch.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_taps.reset()


func _draw() -> void:
	if _selection == null:
		return
	for target: Variant in _selection.get_valid_targets():
		if target is Vector2i:
			_draw_cell(target)
		elif target is Tower:
			_draw_cell(target.cell)


func _draw_cell(cell: Vector2i) -> void:
	var rect := map.grid.get_cell_rect(cell).grow(-INSET - OUTLINE_WIDTH * 0.5)
	draw_rect(rect, Color(COLOR, FILL_ALPHA))
	draw_rect(rect, EDGE_COLOR, false, OUTLINE_WIDTH + EDGE_WIDTH * 2.0)
	draw_rect(rect, COLOR, false, OUTLINE_WIDTH)
