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
## tower is it?" (upgrade cards), with no second flag to keep in sync.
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
	return _add_tower(cell, data, [])


## Adds a tower that check() has accepted. The upgrades come first, so listeners
## of tower_placed see the final stats.
func _add_tower(cell: Vector2i, data: TowerData, upgrades: Array[CardData]) -> Tower:
	var tower: Tower = TowerScene.instantiate()
	tower.setup(data, cell, map.grid.cell_size)
	for card in upgrades:
		(card.effect as UpgradeTowerEffect).apply_to(tower)
		tower.upgrades.append(card.id)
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


## What to save (T43): one {"x", "y", "id", "upgrades"} per tower, in placement
## order. Only ints, strings and lists of strings, so it survives JSON.
##
## "upgrades" lists the ids of the played upgrade cards, not the resulting stats.
## The stats follow from the cards, are exactly the same when the cards are applied
## again in the same order, and the cards can still be shown to the player. If an
## update changes a card or tower, saved runs get the new numbers, as decks do.
func get_placements() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for tower in get_towers():
		result.append({
			"x": tower.cell.x,
			"y": tower.cell.y,
			"id": String(tower.data.id),
			"upgrades": tower.upgrades.map(func(id: StringName) -> String: return String(id)),
		})
	return result


## Replaces all towers by those from get_placements(), including after a trip
## through JSON. Entries without "upgrades" (older saves) give plain towers.
## Emits tower_placed for each. Returns false, with an error and without changing
## anything, if any entry is unusable: a missing tower or upgrade would make the
## run harder than the one that was saved.
func restore_placements(placements: Array) -> bool:
	var cells: Array[Vector2i] = []
	var types: Array[TowerData] = []
	var upgrades: Array[Array] = []
	for entry: Variant in placements:
		var problem := _get_placement_problem(entry)
		if problem.is_empty():
			var cell := Vector2i(int(entry["x"]), int(entry["y"]))
			var data := TowerRegistry.get_tower(entry["id"])
			var reason := check(cell, data)
			# The towers there now are about to go.
			if cell in cells:
				problem = "two towers on one cell"
			elif reason != Reason.OK and reason != Reason.OCCUPIED:
				problem = get_reason_text(reason)
			cells.append(cell)
			types.append(data)
			var cards: Array[CardData] = []
			for id: String in entry.get("upgrades", []):
				cards.append(CardRegistry.get_card(id))
			upgrades.append(cards)
		if not problem.is_empty():
			push_error("TowerPlacer.restore_placements: %s in %s" % [problem, entry])
			return false
	clear()
	for i in cells.size():
		_add_tower(cells[i], types[i], upgrades[i])
	return true


static func _get_placement_problem(entry: Variant) -> String:
	if not entry is Dictionary:
		return "not a dictionary"
	for key: String in ["x", "y"]:
		if not (entry.get(key) is int or entry.get(key) is float):
			return "%s is missing" % key
	if not (entry.get("id") is String and TowerRegistry.has_id(entry["id"])):
		return "unknown tower"
	var ids: Variant = entry.get("upgrades", [])
	if not ids is Array:
		return "upgrades is not a list"
	for id: Variant in ids:
		var card: CardData = CardRegistry.get_card(id) if id is String else null
		if card == null or not card.effect is UpgradeTowerEffect:
			return "unknown upgrade '%s'" % [id]
	return ""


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
