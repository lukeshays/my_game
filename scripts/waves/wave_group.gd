class_name WaveGroup
extends Resource
## A run of identical enemies inside a wave: `count` of one enemy type, spawned
## `spawn_interval` seconds apart. See WaveData for how groups are ordered.

## The enemy type to spawn. Shared resource: never change its values.
@export var enemy: EnemyData

## How many to spawn.
@export_range(1, 1000, 1, "or_greater") var count: int = 1

## Seconds between one spawn and the next within this group. 0 spawns them all
## at once, on top of each other.
@export_range(0.0, 60.0, 0.05, "or_greater") var spawn_interval: float = 1.0

## Seconds to wait before this group's first enemy, counted from the previous
## group's last spawn (or from the start of the wave for the first group).
@export_range(0.0, 60.0, 0.05, "or_greater") var start_delay: float = 1.0


## Seconds from this group's first spawn to its last (excludes start_delay).
func get_spawn_duration() -> float:
	return maxi(count - 1, 0) * spawn_interval


## What the wave generator pays for the whole group.
func get_budget_cost() -> int:
	return enemy.budget_cost * count if enemy != null else 0


## An independent copy. The EnemyData is shared, not copied.
func copy() -> WaveGroup:
	var g := WaveGroup.new()
	g.enemy = enemy
	g.count = count
	g.spawn_interval = spawn_interval
	g.start_delay = start_delay
	return g


## Problems with this group, as human-readable strings. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if enemy == null:
		problems.append("enemy is not set")
	else:
		for p in enemy.validate():
			problems.append("enemy: " + p)
	if count < 1:
		problems.append("count must be >= 1 (got %d)" % count)
	if spawn_interval < 0.0:
		problems.append("spawn_interval must be >= 0 (got %s)" % spawn_interval)
	if start_delay < 0.0:
		problems.append("start_delay must be >= 0 (got %s)" % start_delay)
	return problems


## Plain data for a save file (JSON-safe). Stores the enemy's id, not its path.
func to_dict() -> Dictionary:
	return {
		"enemy": String(enemy.id) if enemy != null else "",
		"count": count,
		"spawn_interval": spawn_interval,
		"start_delay": start_delay,
	}


## Rebuilds a group from to_dict() output, including after a trip through JSON
## (which turns ints into floats). Returns null, with a warning, if a value is
## missing or the enemy id is not in EnemyRegistry.
static func from_dict(d: Dictionary) -> WaveGroup:
	if not d.has_all(["enemy", "count", "spawn_interval", "start_delay"]):
		push_warning("WaveGroup.from_dict: missing keys in %s" % d)
		return null
	var data := EnemyRegistry.get_enemy(StringName(str(d["enemy"])))
	if data == null:
		push_warning("WaveGroup.from_dict: unknown enemy id '%s'" % d["enemy"])
		return null
	var g := WaveGroup.new()
	g.enemy = data
	g.count = int(d["count"])
	g.spawn_interval = float(d["spawn_interval"])
	g.start_delay = float(d["start_delay"])
	return g
