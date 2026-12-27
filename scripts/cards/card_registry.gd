class_name CardRegistry
extends RefCounted
## The fixed list of cards in the game, and the way to turn a card id from a deck
## or a save back into its CardData. All functions are static; don't instance this.
##
## Add a line to PATHS for every new .tres under res://data/cards/. The list is
## written out by hand because scanning a folder isn't reliable in Android exports.

## Card id -> resource path. Each key must equal the id inside that .tres.
## These three are examples that prove the format; T36 writes the real cards.
const PATHS: Dictionary[StringName, String] = {
	&"jellybean_shooter": "res://data/cards/jellybean_shooter.tres",
	&"sour_coating": "res://data/cards/sour_coating.tres",
	&"wilt": "res://data/cards/wilt.tres",
}


static func has_id(id: StringName) -> bool:
	return PATHS.has(id)


## The shared CardData with this id, or null if there is no such card.
## Never modify the result.
static func get_card(id: StringName) -> CardData:
	if not PATHS.has(id):
		return null
	return load(PATHS[id]) as CardData


## Every card, in the order listed in PATHS.
static func get_all() -> Array[CardData]:
	var all: Array[CardData] = []
	for id in PATHS:
		all.append(get_card(id))
	return all
