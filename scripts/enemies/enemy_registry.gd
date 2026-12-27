class_name EnemyRegistry
extends RefCounted
## The fixed list of enemy types in the game, and the way to turn a saved enemy
## id back into its EnemyData. All functions are static; don't instance this.
##
## Add a line to PATHS for every new .tres under res://data/enemies/. The list is
## written out by hand because scanning a folder isn't reliable in Android exports.

## Enemy id -> resource path. Each key must equal the id inside that .tres.
const PATHS: Dictionary[StringName, String] = {
	&"pea_pod": "res://data/enemies/pea_pod.tres",
	&"carrot": "res://data/enemies/carrot.tres",
	&"potato": "res://data/enemies/potato.tres",
}


static func has_id(id: StringName) -> bool:
	return PATHS.has(id)


## The shared EnemyData with this id, or null if there is no such enemy.
## Never modify the result.
static func get_enemy(id: StringName) -> EnemyData:
	if not PATHS.has(id):
		return null
	return load(PATHS[id]) as EnemyData


## Every enemy type, in the order listed in PATHS.
static func get_all() -> Array[EnemyData]:
	var all: Array[EnemyData] = []
	for id in PATHS:
		all.append(get_enemy(id))
	return all
