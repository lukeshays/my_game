class_name CharacterRegistry
extends RefCounted
## The fixed list of playable characters, and the way to turn a saved character id
## back into its CharacterData. All functions are static; don't instance this.
##
## Add a line to PATHS for every new .tres under res://data/characters/. The list is
## written out by hand because scanning a folder isn't reliable in Android exports.

## Character id -> resource path. Each key must equal the id inside that .tres.
const PATHS: Dictionary[StringName, String] = {
	# Temporary: T39 replaces it with the first real character.
	&"placeholder": "res://data/characters/placeholder.tres",
}


static func has_id(id: StringName) -> bool:
	return PATHS.has(id)


## The shared CharacterData with this id, or null if there is no such character.
## Never modify the result.
static func get_character(id: StringName) -> CharacterData:
	if not PATHS.has(id):
		return null
	return load(PATHS[id]) as CharacterData


## Every character, in the order listed in PATHS.
static func get_all() -> Array[CharacterData]:
	var all: Array[CharacterData] = []
	for id in PATHS:
		all.append(get_character(id))
	return all
