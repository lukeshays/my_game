class_name EnemyPath
extends RefCounted
## The route enemies walk, in world space (the map node's local space, like
## GridModel). Built from a MapData by MapData.create_path(grid).
##
## The route starts one cell outside the grid (so enemies walk in from off
## screen), passes through the centre of every path cell and ends one cell
## outside the grid on the far side. `waypoints` holds only the points where it
## changes direction (plus the two ends), so it is a short polyline.
##
## Progress along the path is a distance in world pixels from the entry point,
## 0..length. An enemy moves by adding speed * delta to its distance and asking
## position_at(distance); "furthest along" for targeting is the largest distance.

## Path cells in walking order (the cells only; not the off-grid ends).
var cells: Array[Vector2i]:
	get:
		return _cells.duplicate()

## Off-grid start point, entry/turn points, off-grid end point.
var waypoints: PackedVector2Array:
	get:
		return _waypoints

## Total walking distance from the entry point to the exit point, in pixels.
var length: float:
	get:
		return _length

var entry_point: Vector2:
	get:
		return _waypoints[0]

var exit_point: Vector2:
	get:
		return _waypoints[-1]

var _cells: Array[Vector2i] = []
var _waypoints := PackedVector2Array()
## Distance from the entry point to each waypoint. Same size as _waypoints.
var _distances := PackedFloat64Array()
var _length := 0.0
var _cell_index := {}


## `p_cells` must be a valid path (see MapData.validate): at least 2 cells,
## orthogonally contiguous, starting and ending on the grid edge.
func _init(p_cells: Array[Vector2i], grid: GridModel) -> void:
	assert(p_cells.size() >= 2, "EnemyPath needs at least 2 cells")
	_cells = p_cells.duplicate()
	for i in _cells.size():
		_cell_index[_cells[i]] = i

	# Off-grid cells just before the first and after the last cell.
	var route: Array[Vector2i] = [_cells[0] * 2 - _cells[1]]
	route.append_array(_cells)
	route.append(_cells[-1] * 2 - _cells[-2])

	# Keep the ends and every cell where the direction changes.
	var corners: Array[Vector2i] = [route[0]]
	for i in range(1, route.size() - 1):
		if route[i] - route[i - 1] != route[i + 1] - route[i]:
			corners.append(route[i])
	corners.append(route[-1])

	var total := 0.0
	for i in corners.size():
		var p := grid.grid_to_world(corners[i])
		if i > 0:
			total += _waypoints[i - 1].distance_to(p)
		_waypoints.append(p)
		_distances.append(total)
	_length = total


## World position at `distance` pixels along the path, clamped to the ends.
func position_at(distance: float) -> Vector2:
	if distance <= 0.0:
		return _waypoints[0]
	if distance >= _length:
		return _waypoints[-1]
	var i := _segment_at(distance)
	var seg_len := _distances[i + 1] - _distances[i]
	var t := (distance - _distances[i]) / seg_len
	return _waypoints[i].lerp(_waypoints[i + 1], t)


## Unit direction of travel at `distance` (for facing/rotating enemies).
func direction_at(distance: float) -> Vector2:
	var i := _segment_at(clampf(distance, 0.0, _length))
	return _waypoints[i].direction_to(_waypoints[i + 1])


## True once `distance` has reached the exit point (the enemy got through).
func is_finished(distance: float) -> bool:
	return distance >= _length


## Position of `cell` in walking order (0 = first path cell), or -1 if the cell
## is not on the path.
func get_cell_index(cell: Vector2i) -> int:
	return _cell_index.get(cell, -1)


func has_cell(cell: Vector2i) -> bool:
	return _cell_index.has(cell)


## Index of the segment (waypoint i to i+1) containing `distance`.
func _segment_at(distance: float) -> int:
	for i in range(_waypoints.size() - 2, -1, -1):
		if distance >= _distances[i]:
			return i
	return 0
