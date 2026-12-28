class_name CharacterData
extends Resource
## Definition of one playable character (a candy hero): starter deck, passive
## ability, exclusive cards and how it looks.
##
## One .tres per character, under res://data/characters/, listed in
## CharacterRegistry. This is pure data, shared by every run, so never change it at
## runtime. Cards are named by their CardRegistry id, as in saved decks.

const STARTER_DECK_SIZE := 10

## Stable key used by saves to refer to this character. Keep it unique and don't
## rename it once used.
@export var id: StringName = &""

## Name shown to the player.
@export var display_name: String = ""

## One or two sentences about the playstyle, for the character select screen. The
## passive describes itself: see CharacterPassive.get_text().
@export_multiline var description: String = ""

@export_group("Cards")
## Card id -> number of copies. The copies must add up to STARTER_DECK_SIZE.
@export var starter_deck: Dictionary[StringName, int] = {}

## Ids of the cards that only this character is offered as a reward (T37), besides
## the shared cards. May be empty.
@export var exclusive_cards: Array[StringName] = []

@export_group("Passive")
## The ability. Use NoPassive for a character without one.
@export var passive: CharacterPassive

@export_group("Placeholder look")
## Colour of the placeholder shape until real art exists.
@export var color: Color = Color(0.9, 0.3, 0.6)


## The starter deck for Deck.setup(), one entry per copy, in the order listed. An
## unknown id gives null, which Deck.setup() refuses.
func get_starter_cards() -> Array[CardData]:
	var cards: Array[CardData] = []
	for card_id in starter_deck:
		for i in starter_deck[card_id]:
			cards.append(CardRegistry.get_card(card_id))
	return cards


## Problems with this definition, as human-readable strings. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("id is empty")
	if display_name.is_empty():
		problems.append("display_name is empty")
	if description.is_empty():
		problems.append("description is empty")

	var deck_size := 0
	for card_id in starter_deck:
		var count := starter_deck[card_id]
		if not CardRegistry.has_id(card_id):
			problems.append("starter_deck: unknown card '%s'" % card_id)
		if count < 1:
			problems.append("starter_deck: %s needs at least 1 copy (got %d)" % [card_id, count])
		deck_size += maxi(count, 0)
	if deck_size != STARTER_DECK_SIZE:
		problems.append("starter_deck must have %d cards (got %d)" % [STARTER_DECK_SIZE, deck_size])

	var seen: Array[StringName] = []
	for card_id in exclusive_cards:
		if not CardRegistry.has_id(card_id):
			problems.append("exclusive_cards: unknown card '%s'" % card_id)
		if seen.has(card_id):
			problems.append("exclusive_cards: %s is listed twice" % card_id)
		seen.append(card_id)

	if passive == null:
		problems.append("passive is not set (use NoPassive for none)")
		return problems
	if passive.get_text().is_empty():
		problems.append("passive: get_text() is empty")
	for p in passive.validate():
		problems.append("passive: %s" % p)
	return problems
