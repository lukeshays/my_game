class_name GridModel
extends RefCounted
## Data-only model of the map grid. Not tied to any scene.
##
## Cells are addressed by Vector2i(x, y): x = column (0..width-1, left to right),
## y = row (0..height-1, top to bottom).
##
## "World" coordinates here mean the 2D space the map is drawn in (the map node's
## local space). The grid's top-left corner sits at `origin` and each cell is
## `cell_size` pixels square. Converting to and from the actual screen (camera
## zoom/pan, T7) is the caller's job, e.g. via get_global_mouse_position() or
## the canvas transform.
##
## Tower occupancy is intentionally not tracked here (see T16).

## What a cell allows. Stored as one byte per cell.
enum CellState {
	BUILDABLE, ## Towers can be placed here.
	BLOCKED,   ## Scenery/obstacle: no towers, no enemies.
	PATH,      ## Enemy path: no towers.
}

## Emitted whenever set_cell_state actually changes a cell.
signal cell_state_changed(cell: Vector2i, old_state: CellState, new_state: CellState)

const DEFAULT_WIDTH := 16
const DEFAULT_HEIGHT := 9
## 1920 / 16 = 1080 / 9 = 120, so the default grid exactly fills the base resolution.
const DEFAULT_CELL_SIZE := 120.0

var width: int:
	get:
		return _width
var height: int:
	get:
		return _height

## Size of one (square) cell in world pixels. Must be > 0.
var cell_size: float = DEFAULT_CELL_SIZE
## World position of the grid's top-left corner.
var origin: Vector2 = Vector2.ZERO

var _width: int
var _height: int
var _cells: PackedByteArray


func _init(
		p_width: int = DEFAULT_WIDTH,
		p_height: int = DEFAULT_HEIGHT,
		p_cell_size: float = DEFAULT_CELL_SIZE,
		p_origin: Vector2 = Vector2.ZERO,
		initial_state: CellState = CellState.BUILDABLE) -> void:
	assert(p_width > 0 and p_height > 0, "GridModel: width and height must be > 0")
	assert(p_cell_size > 0.0, "GridModel: cell_size must be > 0")
	_width = p_width
	_height = p_height
	cell_size = p_cell_size
	origin = p_origin
	_cells = PackedByteArray()
	_cells.resize(_width * _height)
	_cells.fill(initial_state)


# --- Bounds -----------------------------------------------------------------

func is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _width and cell.y < _height


func get_cell_count() -> int:
	return _width * _height


# --- Cell state -------------------------------------------------------------

## Returns the cell's state. Out-of-bounds cells report BLOCKED, so callers that
## only ask "can I build / walk here?" don't need a separate bounds check.
func get_cell_state(cell: Vector2i) -> CellState:
	if not is_in_bounds(cell):
		return CellState.BLOCKED
	return _cells[_index(cell)] as CellState


## Sets a cell's state. Returns false (and changes nothing) if out of bounds.
func set_cell_state(cell: Vector2i, state: CellState) -> bool:
	if not is_in_bounds(cell):
		push_warning("GridModel.set_cell_state: cell %s out of bounds" % cell)
		return false
	var i := _index(cell)
	var old_state := _cells[i] as CellState
	if old_state != state:
		_cells[i] = state
		cell_state_changed.emit(cell, old_state, state)
	return true


## True if the cell is in bounds and BUILDABLE. Ignores tower occupancy (T16).
func is_buildable(cell: Vector2i) -> bool:
	return get_cell_state(cell) == CellState.BUILDABLE


func is_path(cell: Vector2i) -> bool:
	return get_cell_state(cell) == CellState.PATH


## Sets every cell to `state`. Does not emit cell_state_changed per cell.
func fill(state: CellState) -> void:
	_cells.fill(state)


## All cells currently in `state`, in row-major order (top row first).
func get_cells_with_state(state: CellState) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for i in _cells.size():
		if _cells[i] == state:
			result.append(Vector2i(i % _width, i / _width))
	return result


# --- Coordinate conversion --------------------------------------------------

## World position of the cell's center. Works for out-of-bounds cells too.
func grid_to_world(cell: Vector2i) -> Vector2:
	return origin + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_size


## World position of the cell's top-left corner.
func grid_to_world_corner(cell: Vector2i) -> Vector2:
	return origin + Vector2(cell) * cell_size


## The cell containing world position `pos`. The result may be out of bounds;
## check with is_in_bounds(). Cell edges belong to the cell to the right/below.
func world_to_grid(pos: Vector2) -> Vector2i:
	var local := (pos - origin) / cell_size
	return Vector2i(floori(local.x), floori(local.y))


## World-space rectangle covered by the cell.
func get_cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(grid_to_world_corner(cell), Vector2(cell_size, cell_size))


## Total size of the grid in world pixels.
func get_world_size() -> Vector2:
	return Vector2(_width, _height) * cell_size


## World-space rectangle covered by the whole grid.
func get_world_rect() -> Rect2:
	return Rect2(origin, get_world_size())


# --- Internal ---------------------------------------------------------------

func _index(cell: Vector2i) -> int:
	return cell.y * _width + cell.x
