class_name TowerRegistry
extends RefCounted
## The fixed list of tower types in the game, and the way to turn a tower id from
## a card or a save back into its TowerData. All functions are static; don't
## instance this.
##
## Add a line to PATHS for every new .tres under res://data/towers/. The list is
## written out by hand because scanning a folder isn't reliable in Android exports.

## Tower id -> resource path. Each key must equal the id inside that .tres.
const PATHS: Dictionary[StringName, String] = {
	&"jellybean_shooter": "res://data/towers/jellybean_shooter.tres",
	&"lollipop_catapult": "res://data/towers/lollipop_catapult.tres",
	&"cotton_candy_cloud": "res://data/towers/cotton_candy_cloud.tres",
}


static func has_id(id: StringName) -> bool:
	return PATHS.has(id)


## The shared TowerData with this id, or null if there is no such tower.
## Never modify the result.
static func get_tower(id: StringName) -> TowerData:
	if not PATHS.has(id):
		return null
	return load(PATHS[id]) as TowerData


## Every tower type, in the order listed in PATHS.
static func get_all() -> Array[TowerData]:
	var all: Array[TowerData] = []
	for id in PATHS:
		all.append(get_tower(id))
	return all
