class_name WaveData
extends Resource
## One wave: groups of enemies, spawned one group after another.
##
## Groups run in sequence and never overlap: each starts `start_delay` seconds
## after the previous group's last spawn. That keeps the spawner and the timing
## simple, and when a group is removed the later ones simply move up. Enemy
## types still mix on the path, because fast ones catch up with slow ones. For
## interleaved spawns, use several small groups.
##
## Changing a wave (sabotage cards): a wave loaded from a .tres is shared,
## so take a copy() and change that. Weaken it with health_multiplier,
## slow_down() or remove_enemy_type(). Never edit the EnemyData: every wave shares it.
##
## Those three emit `changed` (from Resource), so the preview can be refreshed. One
## card can emit it more than once. Code that edits `groups` or a WaveGroup
## directly has to call emit_changed() itself.

## Sabotage can't bring speed_multiplier below this. The strongest tower slow
## (Enemy.MAX_SLOW) comes on top of it, and since both only scale the speed, an
## enemy never stops completely.
const MIN_SABOTAGED_SPEED := 0.5

@export var groups: Array[WaveGroup] = []

@export_group("Modifiers")
## Scales every enemy's health in this wave. The spawner (T23) applies it to the
## enemy instance's own max_health and health, after Enemy.setup().
@export_range(0.05, 10.0, 0.05, "or_greater") var health_multiplier: float = 1.0:
	set(value):
		if value != health_multiplier:
			health_multiplier = value
			emit_changed()

## Scales every enemy's speed in this wave, applied the same way.
@export_range(0.05, 10.0, 0.05, "or_greater") var speed_multiplier: float = 1.0:
	set(value):
		if value != speed_multiplier:
			speed_multiplier = value
			emit_changed()


## Number of enemies the wave sends. Doesn't include those that appear when one
## splits, so the spawner's stats can end up higher.
func get_enemy_count() -> int:
	var total := 0
	for g in groups:
		total += g.count
	return total


## The different enemy types in this wave, each once, in order of appearance
## (for the next-wave preview, T25).
func get_enemy_types() -> Array[EnemyData]:
	var types: Array[EnemyData] = []
	for g in groups:
		if g.enemy != null and g.count > 0 and not types.has(g.enemy):
			types.append(g.enemy)
	return types


## Difficulty budget this wave uses. Ignores the multipliers.
func get_budget_cost() -> int:
	var total := 0
	for g in groups:
		total += g.get_budget_cost()
	return total


## Seconds from the start of the wave to the last spawn.
func get_spawn_duration() -> float:
	var total := 0.0
	for g in groups:
		total += g.start_delay + g.get_spawn_duration()
	return total


## Estimated seconds from the start of the wave until every enemy would have
## walked off a path of `path_length` grid cells (EnemyPath.length / cell_size).
## This is the longest the wave can take unless enemies are slowed; killing them
## makes it shorter (children of a split enemy count as walking at its speed).
func get_estimated_duration(path_length: float) -> float:
	var last_spawn := 0.0
	var longest := 0.0
	for g in groups:
		last_spawn += g.start_delay + g.get_spawn_duration()
		var walk := 0.0
		if g.enemy != null and g.enemy.speed * speed_multiplier > 0.0:
			walk = path_length / (g.enemy.speed * speed_multiplier)
		longest = maxf(longest, last_spawn + walk)
	return longest


## Multiplies the speed by `multiplier` (at most 1), but not to below
## MIN_SABOTAGED_SPEED. A wave that is already slower than that stays as it is.
func slow_down(multiplier: float) -> void:
	speed_multiplier = minf(speed_multiplier, maxf(speed_multiplier * multiplier, MIN_SABOTAGED_SPEED))


## False once slow_down() can't make the wave any slower.
func can_slow_down() -> bool:
	return speed_multiplier > MIN_SABOTAGED_SPEED \
			and not is_equal_approx(speed_multiplier, MIN_SABOTAGED_SPEED)


## Removes every group of this enemy type and returns how many enemies that
## took out. Call it on a copy(). The wave can end up with no groups.
func remove_enemy_type(id: StringName) -> int:
	var removed := 0
	var kept: Array[WaveGroup] = []
	for g in groups:
		if g.enemy != null and g.enemy.id == id:
			removed += g.count
		else:
			kept.append(g)
	if kept.size() != groups.size():
		groups = kept
		emit_changed()
	return removed


## An independent copy that is safe to change: new groups, same shared EnemyData.
## Use this rather than duplicate(), which can share the groups or copy the
## EnemyData depending on its arguments.
func copy() -> WaveData:
	var w := WaveData.new()
	for g in groups:
		w.groups.append(g.copy())
	w.health_multiplier = health_multiplier
	w.speed_multiplier = speed_multiplier
	return w


## Problems with this wave, as human-readable strings. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if groups.is_empty():
		problems.append("wave has no groups")
	for i in groups.size():
		if groups[i] == null:
			problems.append("group %d is not set" % i)
			continue
		for p in groups[i].validate():
			problems.append("group %d: %s" % [i, p])
	if health_multiplier <= 0.0:
		problems.append("health_multiplier must be > 0 (got %s)" % health_multiplier)
	if speed_multiplier <= 0.0:
		problems.append("speed_multiplier must be > 0 (got %s)" % speed_multiplier)
	return problems


## Plain data for a save file (JSON-safe). Enemies are stored by id.
func to_dict() -> Dictionary:
	var group_dicts: Array[Dictionary] = []
	for g in groups:
		group_dicts.append(g.to_dict())
	return {
		"groups": group_dicts,
		"health_multiplier": health_multiplier,
		"speed_multiplier": speed_multiplier,
	}


## Rebuilds a wave from to_dict() output, including after a trip through JSON.
## Returns null, with a warning, if any part can't be read: a wave with groups
## silently missing would be easier than the one that was saved.
static func from_dict(d: Dictionary) -> WaveData:
	if not d.get("groups") is Array:
		push_warning("WaveData.from_dict: no groups list")
		return null
	var w := WaveData.new()
	for entry: Variant in d["groups"]:
		var g: WaveGroup = WaveGroup.from_dict(entry) if entry is Dictionary else null
		if g == null:
			push_warning("WaveData.from_dict: unreadable group %s" % [entry])
			return null
		w.groups.append(g)
	w.health_multiplier = float(d.get("health_multiplier", 1.0))
	w.speed_multiplier = float(d.get("speed_multiplier", 1.0))
	return w
