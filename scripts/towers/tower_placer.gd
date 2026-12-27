class_name TowerPlacer
extends Node2D
## Places towers on the map's grid and knows which tower stands on which cell.
##
## Put it as a child of the Map (it uses its parent when `map` is unset), at
## position zero, and before the CellSelector so highlights draw on top. Placed
## towers become its children, so their positions are in the map's local space.
##
## Occupancy lives here, not in GridModel: the grid describes the terrain, which
## comes from the map data and stays the same all run, while towers are run
## state. One cell -> Tower dictionary answers both "is it occupied?" and "which
## tower is it?" (upgrade cards, T34), with no second flag to keep in sync.
##
## Rules: one tower per cell, only on BUILDABLE cells. Towers can't be moved or
## sold, so nothing here removes a single tower; don't free one from outside.
## Only the cell and tower type are checked. Whether it is the build phase and
## whether a card can be paid for is up to the caller (T33).
##
## Usage:
##   var tower := placer.place(cell, data)
##   if tower == null:
##       show_message(TowerPlacer.get_reason_text(placer.check(cell, data)))

## Emitted once per tower, after it is in the tree and get_tower_at() finds it.
signal tower_placed(tower: Tower, cell: Vector2i)

## Result of check(): OK, or why the tower can't go there.
enum Reason {
	OK,
	INVALID_TOWER, ## No TowerData, or one that fails TowerData.validate().
	OUT_OF_BOUNDS, ## Outside the grid.
	PATH,          ## Enemies walk here.
	BLOCKED,       ## Scenery.
	OCCUPIED,      ## Another tower is already here.
}

const TowerScene := preload("res://scenes/towers/tower.tscn")

## The map to place towers on. Defaults to the parent if that is a Map. If its
## grid is replaced (another map is loaded), call clear() first.
@export var map: Map

var _towers: Dictionary[Vector2i, Tower] = {}


func _ready() -> void:
	if map == null:
		map = get_parent() as Map


## Whether `data`'s tower can go on `cell`, as a Reason (OK if it can).
func check(cell: Vector2i, data: TowerData) -> Reason:
	if data == null or not data.validate().is_empty():
		return Reason.INVALID_TOWER
	if map == null or map.grid == null or not map.grid.is_in_bounds(cell):
		return Reason.OUT_OF_BOUNDS
	if _towers.has(cell):
		return Reason.OCCUPIED
	match map.grid.get_cell_state(cell):
		GridModel.CellState.BUILDABLE:
			return Reason.OK
		GridModel.CellState.PATH:
			return Reason.PATH
		_:
			return Reason.BLOCKED


## True if place() would succeed. Use check() to find out why not.
func can_place(cell: Vector2i, data: TowerData) -> bool:
	return check(cell, data) == Reason.OK


## Places a new tower on `cell` and returns it. Returns null and changes nothing
## if check() rejects it.
func place(cell: Vector2i, data: TowerData) -> Tower:
	var reason := check(cell, data)
	if reason != Reason.OK:
		if reason == Reason.INVALID_TOWER:
			# Broken data is a bug, unlike a tap on the wrong cell.
			push_warning("TowerPlacer.place: invalid tower data: %s" % (
					"null" if data == null else ", ".join(data.validate())))
		return null
	var tower: Tower = TowerScene.instantiate()
	tower.setup(data, cell, map.grid.cell_size)
	tower.position = map.grid.grid_to_world(cell)
	tower.projectile_parent = map
	_towers[cell] = tower
	add_child(tower, true)
	tower_placed.emit(tower, cell)
	return tower


## The tower on `cell`, or null if there is none.
func get_tower_at(cell: Vector2i) -> Tower:
	return _towers.get(cell)


## Every placed tower, in the order they were placed. The array is a copy.
func get_towers() -> Array[Tower]:
	return _towers.values()


## What to save (T43): one {"x", "y", "id"} per tower, in placement order. Only
## ints and strings, so it survives JSON. To restore, look up each id's TowerData
## and call place(). Per-tower upgrades (T34) are not included.
func get_placements() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for tower in get_towers():
		result.append({"x": tower.cell.x, "y": tower.cell.y, "id": String(tower.data.id)})
	return result


## Removes every tower, for a new run or before restoring a saved one.
func clear() -> void:
	var towers := get_towers()
	_towers.clear()
	for tower in towers:
		remove_child(tower)
		tower.queue_free()


## Short player-facing text for a rejection. Empty for OK.
static func get_reason_text(reason: Reason) -> String:
	match reason:
		Reason.OK:
			return ""
		Reason.OUT_OF_BOUNDS:
			return "Outside the map"
		Reason.PATH:
			return "Can't build on the path"
		Reason.BLOCKED:
			return "Something is in the way"
		Reason.OCCUPIED:
			return "There's already a tower here"
		_:
			return "This tower can't be built"
