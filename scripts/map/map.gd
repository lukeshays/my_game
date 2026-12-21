class_name Map
extends Node2D
## Draws a GridModel as placeholder coloured tiles with grid lines.
##
## Drawn with _draw() rather than a TileMapLayer: the placeholder art is just
## flat colours, so there is no TileSet resource to keep in sync with the model's
## CellState enum, and the model stays the single source of truth (any cell
## change just triggers a redraw). Real art (T44) can revisit this.
##
## The map draws in its own local space, with the grid's top-left at the model's
## `origin`. Camera fitting and safe areas are T7's job.

## Placeholder colours per GridModel.CellState.
const BUILDABLE_COLOR := Color("f9cfe0") ## soft candy pink
const BLOCKED_COLOR := Color("5e4b66")   ## dark mauve
const PATH_COLOR := Color("b48a5a")      ## earthy brown
const GRID_LINE_COLOR := Color(0.25, 0.15, 0.25, 0.35)
const GRID_LINE_WIDTH := 2.0

## The grid this map shows. Assigning a new model reconnects the redraw signal.
## Starts as a default 16x9 GridModel; assign another to show that instead.
## Setting map_data replaces it with a grid built from that map.
var grid: GridModel:
	set(value):
		if grid == value:
			return
		if grid and grid.cell_state_changed.is_connected(_on_cell_state_changed):
			grid.cell_state_changed.disconnect(_on_cell_state_changed)
		grid = value
		if grid:
			grid.cell_state_changed.connect(_on_cell_state_changed)
		queue_redraw()


## The map to show. Setting it builds a new grid with the path marked and a
## matching `path`. Assigning `grid` afterwards does not update `path`.
@export var map_data: MapData:
	set(value):
		map_data = value
		if map_data:
			grid = map_data.create_grid()
			path = map_data.create_path(grid)
		else:
			path = null

## The enemy route for map_data, in this node's local space. Null without map_data.
var path: EnemyPath


func _init() -> void:
	grid = GridModel.new()


## Redraws the whole map. Call after GridModel.fill(), which doesn't emit
## cell_state_changed. set_cell_state() changes redraw automatically.
func refresh() -> void:
	queue_redraw()


## Placeholder colour for a cell state.
static func get_state_color(state: GridModel.CellState) -> Color:
	match state:
		GridModel.CellState.BLOCKED:
			return BLOCKED_COLOR
		GridModel.CellState.PATH:
			return PATH_COLOR
		_:
			return BUILDABLE_COLOR


func _draw() -> void:
	if grid == null:
		return
	for y in grid.height:
		for x in grid.width:
			var cell := Vector2i(x, y)
			draw_rect(grid.get_cell_rect(cell), get_state_color(grid.get_cell_state(cell)))

	var rect := grid.get_world_rect()
	var lines := PackedVector2Array()
	for x in grid.width + 1:
		var px := rect.position.x + x * grid.cell_size
		lines.append(Vector2(px, rect.position.y))
		lines.append(Vector2(px, rect.end.y))
	for y in grid.height + 1:
		var py := rect.position.y + y * grid.cell_size
		lines.append(Vector2(rect.position.x, py))
		lines.append(Vector2(rect.end.x, py))
	draw_multiline(lines, GRID_LINE_COLOR, GRID_LINE_WIDTH)


func _on_cell_state_changed(_cell: Vector2i, _old: GridModel.CellState, _new: GridModel.CellState) -> void:
	queue_redraw()
