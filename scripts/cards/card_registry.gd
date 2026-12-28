class_name CardRegistry
extends RefCounted
## The fixed list of cards in the game, and the way to turn a card id from a deck
## or a save back into its CardData. All functions are static; don't instance this.
##
## Add a line to PATHS for every new .tres under res://data/cards/. The list is
## written out by hand because scanning a folder isn't reliable in Android exports.

## Card id -> resource path. Each key must equal the id inside that .tres.
## Grouped by type: tower, upgrade, sabotage, economy.
const PATHS: Dictionary[StringName, String] = {
	&"jellybean_shooter": "res://data/cards/jellybean_shooter.tres",
	&"lollipop_catapult": "res://data/cards/lollipop_catapult.tres",
	&"cotton_candy_cloud": "res://data/cards/cotton_candy_cloud.tres",
	&"sour_coating": "res://data/cards/sour_coating.tres",
	&"fizzy_pop": "res://data/cards/fizzy_pop.tres",
	&"licorice_lasso": "res://data/cards/licorice_lasso.tres",
	&"giant_swirl": "res://data/cards/giant_swirl.tres",
	&"extra_fluff": "res://data/cards/extra_fluff.tres",
	&"family_pack": "res://data/cards/family_pack.tres",
	&"sticky_syrup": "res://data/cards/sticky_syrup.tres",
	&"wilt": "res://data/cards/wilt.tres",
	&"carrot_cake": "res://data/cards/carrot_cake.tres",
	&"brain_freeze": "res://data/cards/brain_freeze.tres",
	&"sugar_rush": "res://data/cards/sugar_rush.tres",
	&"candy_jar": "res://data/cards/candy_jar.tres",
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
