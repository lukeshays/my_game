extends Node2D
## Debug demo for tower placement (T16): tap a cell to put a placeholder tower on
## it. Path, blocked (dark) and occupied cells flash red, and the reason goes to
## the output/console.
##
## One tap places, with no confirming second tap, because it stands in for the
## second half of "tap a card, then tap a target cell" (T33).
##
## Run: open scenes/debug/placement_demo.tscn in the editor and press F6 (Run
## Current Scene), or from the command line:
##   godot --path <project> res://scenes/debug/placement_demo.tscn
## Not part of the game; safe to delete once tower cards exist (T33).

const FLASH_COLOR := Color("ff4530")
const FLASH_SECONDS := 0.4
## The meadow has no blocked cells, so the demo adds a few to its own grid.
const BLOCKED_CELLS: Array[Vector2i] = [Vector2i(1, 4), Vector2i(5, 3), Vector2i(9, 4)]

@onready var _map: Map = $Map
@onready var _placer: TowerPlacer = $Map/TowerPlacer
@onready var _selector: CellSelector = $Map/CellSelector

var _tower_data := _make_tower_data()


func _ready() -> void:
	for cell in BLOCKED_CELLS:
		_map.grid.set_cell_state(cell, GridModel.CellState.BLOCKED)
	_placer.tower_placed.connect(func(tower: Tower, cell: Vector2i) -> void:
			var count := _placer.get_towers().size()
			print("Placed %s at %s (%d %s)" % [tower.data.display_name, cell, count,
					"tower" if count == 1 else "towers"]))
	_selector.cell_selected.connect(_on_cell_selected)


func _on_cell_selected(cell: Vector2i) -> void:
	# Drop the selection, so tapping the same cell again is a new attempt
	# instead of a deselect.
	_selector.deselect()
	var reason := _placer.check(cell, _tower_data)
	if reason == TowerPlacer.Reason.OK:
		_placer.place(cell, _tower_data)
	else:
		print("Can't place at %s: %s" % [cell, TowerPlacer.get_reason_text(reason)])
		_flash(cell)


func _flash(cell: Vector2i) -> void:
	var rect := _map.grid.get_cell_rect(cell)
	var flash := ColorRect.new()
	flash.color = FLASH_COLOR
	flash.position = rect.position
	flash.size = rect.size
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.add_child(flash)
	var tween := flash.create_tween()
	tween.tween_property(flash, "modulate:a", 0.0, FLASH_SECONDS)
	tween.tween_callback(flash.queue_free)


static func _make_tower_data() -> TowerData:
	var data := TowerData.new()
	data.id = &"demo_tower"
	data.display_name = "Demo Tower"
	return data
