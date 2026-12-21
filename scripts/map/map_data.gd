class_name MapData
extends Resource
## Definition of one map: its grid size and the enemy path through it.
##
## One .tres per map, under res://data/maps/. This is pure data; the Map node
## builds a GridModel and an EnemyPath from it (see create_grid / create_path).
##
## The path is stored as an ordered list of cells: the first cell, every cell
## where the path turns, and the last cell. Consecutive points must share a row
## or a column; the cells between them are filled in by get_path_cells().
## The first and last cells must sit on the grid's edge, with the path heading
## straight in from (and out through) that edge: enemies spawn one cell outside
## the grid, walk in, follow the path and walk out the other side.

## Stable key for this map (for example &"meadow"). Don't rename it once used.
@export var id: StringName = &""

## Name shown to the player.
@export var display_name: String = ""

@export_group("Grid")
@export_range(1, 64, 1) var width: int = GridModel.DEFAULT_WIDTH
@export_range(1, 64, 1) var height: int = GridModel.DEFAULT_HEIGHT

@export_group("Path")
## Path corners in walking order: start cell, each turn cell, end cell.
@export var path_points: Array[Vector2i] = []


## Problems with this definition, as human-readable strings. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if width < 1 or height < 1:
		problems.append("grid size must be at least 1x1 (is %dx%d)" % [width, height])
		return problems
	if path_points.size() < 2:
		problems.append("path needs at least 2 points (has %d)" % path_points.size())
		return problems

	for i in path_points.size():
		var p := path_points[i]
		if not _in_bounds(p):
			problems.append("path point %d %s is outside the %dx%d grid" % [i, p, width, height])
	for i in range(1, path_points.size()):
		var a := path_points[i - 1]
		var b := path_points[i]
		if a == b:
			problems.append("path points %d and %d are the same cell %s" % [i - 1, i, a])
		elif a.x != b.x and a.y != b.y:
			problems.append("path points %d %s and %d %s are not in the same row or column"
					% [i - 1, a, i, b])
	if not problems.is_empty():
		return problems

	var cells := get_path_cells()
	var seen := {}
	for cell in cells:
		if seen.has(cell):
			problems.append("path visits cell %s more than once" % cell)
		seen[cell] = true

	# The cell before the first one (continuing the first step backwards) and the
	# cell after the last one must be off the grid, so enemies walk straight in
	# from an edge and straight out through one.
	var entry := cells[0] * 2 - cells[1]
	if _in_bounds(entry):
		problems.append("path must start on the grid edge, heading inward (start %s)" % cells[0])
	var exit := cells[-1] * 2 - cells[-2]
	if _in_bounds(exit):
		problems.append("path must end on the grid edge, heading outward (end %s)" % cells[-1])
	return problems


func is_valid() -> bool:
	return validate().is_empty()


## Every path cell in walking order, filled in between the corner points.
## Returns an empty array if two consecutive points aren't in a line.
func get_path_cells() -> Array[Vector2i]:
	return expand_points(path_points)


## Fills in the cells between consecutive points. Returns an empty array if any
## two consecutive points are identical or not in the same row or column.
static func expand_points(points: Array[Vector2i]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if points.is_empty():
		return cells
	cells.append(points[0])
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		if a == b or (a.x != b.x and a.y != b.y):
			return [] as Array[Vector2i]
		var step := (b - a).sign()
		var c := a
		while c != b:
			c += step
			cells.append(c)
	return cells


## Marks every path cell on `grid` as PATH. Doesn't touch other cells.
func apply_path(grid: GridModel) -> void:
	for cell in get_path_cells():
		grid.set_cell_state(cell, GridModel.CellState.PATH)


## A new all-buildable grid of this map's size with the path applied.
func create_grid(
		cell_size: float = GridModel.DEFAULT_CELL_SIZE,
		origin: Vector2 = Vector2.ZERO) -> GridModel:
	var grid := GridModel.new(width, height, cell_size, origin)
	apply_path(grid)
	return grid


## The world-space path for `grid` (which must match this map's size), or null
## if the definition is invalid.
func create_path(grid: GridModel) -> EnemyPath:
	var problems := validate()
	if not problems.is_empty():
		push_error("MapData '%s' is invalid: %s" % [id, "; ".join(problems)])
		return null
	return EnemyPath.new(get_path_cells(), grid)


func _in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height
