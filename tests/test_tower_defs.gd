extends SceneTree
## Headless tests for TowerRegistry and the tower definitions in
## res://data/towers/. Run from the project root:
##   godot --headless --script res://tests/test_tower_defs.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const Meadow: MapData = preload("res://data/maps/meadow.tres")

## Buildable cell in the middle of a 3-column strip of the Meadow.
const STRIP_CELL := Vector2i(5, 4)

var _failures := 0
var _checks := 0


func _init() -> void:
	_test_registry()
	_test_definitions()
	if TowerRegistry.get_tower(&"jellybean_shooter") != null:
		_test_jellybean_shooter(TowerRegistry.get_tower(&"jellybean_shooter"))

	if _failures == 0:
		print("Tower definition tests: all %d checks passed" % _checks)
	else:
		printerr("Tower definition tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _test_registry() -> void:
	_check(TowerRegistry.has_id(&"jellybean_shooter"), "registry has jellybean_shooter")
	_check(not TowerRegistry.has_id(&"no_such_tower"), "registry doesn't have an unknown id")
	_check(TowerRegistry.get_tower(&"no_such_tower") == null, "an unknown id gives null")
	var ids: Array = TowerRegistry.get_all().map(func(d: TowerData) -> StringName: return d.id if d else &"")
	_check(ids == TowerRegistry.PATHS.keys(), "get_all() gives every tower in order (got %s)" % [ids])
	# Folder scanning is fine here: tests run from the project, not an export.
	for file in DirAccess.get_files_at("res://data/towers"):
		if file.ends_with(".tres"):
			_check(TowerRegistry.PATHS.values().has("res://data/towers/" + file), "%s is in the registry" % file)


func _test_definitions() -> void:
	var seen := {}
	for id in TowerRegistry.PATHS:
		var path := TowerRegistry.PATHS[id]
		_check(ResourceLoader.exists(path), "%s exists" % path)
		var data := TowerRegistry.get_tower(id)
		_check(data != null, "%s loads as a TowerData" % path)
		if data == null:
			continue
		var problems := data.validate()
		_check(problems.is_empty(), "%s is valid (got %s)" % [path, problems])
		_check(data.id == id, "%s has id %s (got %s)" % [path, id, data.id])
		_check(not seen.has(data.id), "id %s is unique" % data.id)
		seen[data.id] = true


func _test_jellybean_shooter(data: TowerData) -> void:
	_check(data.display_name == "Jellybean Shooter", "jellybean: display name")
	_check(data.projectile_type == TowerData.ProjectileType.SINGLE, "jellybean: single target")
	_check(data.splash_radius == 0.0 and data.slow_amount == 0.0, "jellybean: no splash or slow")
	# Enemy health is tuned around a basic tower doing about 8 dps.
	_check(data.get_dps() >= 6.0 and data.get_dps() <= 10.0, "jellybean: about 8 dps (got %s)" % data.get_dps())

	# A shot lands before the next is fired, even at a target running straight
	# away from the edge of range, so one tower never wastes shots on a dead enemy.
	var fastest := 0.0
	for enemy in EnemyRegistry.get_all():
		fastest = maxf(fastest, enemy.speed)
	_check(data.projectile_speed > fastest, "jellybean: shots outrun every enemy")
	_check(data.attack_range / (data.projectile_speed - fastest) < data.get_fire_interval(),
			"jellybean: a shot lands before the next one is fired")

	var grid := Meadow.create_grid()
	_check(grid.is_buildable(STRIP_CELL), "strip cell is buildable")
	var passes := _count_passes(Meadow.create_path(grid), grid.grid_to_world(STRIP_CELL),
			data.get_range_px(grid.cell_size))
	_check(passes == 2, "jellybean: covers two path passes from mid-strip (got %d)" % passes)


## How many separate stretches of the path are within `range_px` of `from`.
func _count_passes(path: EnemyPath, from: Vector2, range_px: float) -> int:
	var passes := 0
	var was_inside := false
	for i in ceili(path.length):
		var inside := from.distance_to(path.position_at(i)) <= range_px
		if inside and not was_inside:
			passes += 1
		was_inside = inside
	return passes
