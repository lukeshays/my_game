class_name CardInstance
extends RefCounted
## One copy of a card in a Deck. Two copies of a card share one CardData, so this
## is what tells them apart: the UI knows which of two equal cards was tapped.
## Changes to a single copy (such as "upgraded") would go here, never in `data`.

## The shared definition. Never modify it.
var data: CardData

## Unique within its deck, for as long as the deck is in memory. Not saved.
var uid: int


func _init(p_data: CardData, p_uid: int) -> void:
	data = p_data
	uid = p_uid


func _to_string() -> String:
	return "%s#%d" % [data.id, uid]
