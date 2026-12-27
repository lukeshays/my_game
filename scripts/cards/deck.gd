class_name Deck
extends RefCounted
## The cards of one run and where each copy is: draw pile, hand, discard pile or
## exhaust pile (T30).
##
## Usage:
##   deck.setup(starter_cards, run_seed)   # once per run
##   deck.start_turn()                     # build phase starts: draw 5
##   deck.play(card)                       # after its effect was applied
##   deck.end_turn()                       # build phase ends: discard the hand
##   deck.add_card(card_data)              # reward (T37)
## DeckRunLink makes the start_turn() and end_turn() calls for a RunController.
##
## Rules:
## - Piles carry over from one build phase to the next, for the whole run. An
##   exhausted card is therefore gone until the run ends.
## - When the draw pile runs out, the discard pile is shuffled into it. If both
##   are empty, fewer cards are drawn.
## - The same seed and the same calls always give the same draws.
## - The deck knows nothing about Sugar, targets or effects.
##
## Signals are emitted once a call has made all its changes, so listeners always
## see the final piles.

## The hand's contents changed. Once per call, after any card_drawn.
signal hand_changed
## The size of the draw, discard or exhaust pile changed. Once per call.
signal piles_changed
## One per drawn card, in order. For animations.
signal card_drawn(card: CardInstance)
## The discard pile was shuffled into the draw pile. Comes between the
## card_drawn signals of the cards drawn before and after it.
signal shuffled

const DEFAULT_DRAW_COUNT := 5
## Drawing stops when the hand is this full. The other cards stay where they are.
const MAX_HAND_SIZE := 10

const PILES: Array[String] = ["draw_pile", "hand", "discard_pile", "exhaust_pile"]

# Read only from outside; changes go through the methods below.
## The last card is the next one drawn. Don't show this order to the player.
var draw_pile: Array[CardInstance] = []
var hand: Array[CardInstance] = []
var discard_pile: Array[CardInstance] = []
var exhaust_pile: Array[CardInstance] = []

var _rng := RandomNumberGenerator.new()
var _next_uid := 1


## Starts a run: drops all current cards and shuffles `cards` into the draw pile.
## List a card twice to have two copies. Returns false, with an error and without
## changing anything, if a card is null.
func setup(cards: Array[CardData], run_seed: int) -> bool:
	if cards.has(null):
		push_error("Deck.setup: a card is null")
		return false
	# The text keeps draws unrelated to other systems that use the run seed.
	_rng.seed = hash(["deck", run_seed])
	draw_pile = _make_instances(cards)
	hand = []
	discard_pile = []
	exhaust_pile = []
	_shuffle(draw_pile)
	hand_changed.emit()
	piles_changed.emit()
	return true


## Draws a new hand. Cards still in hand are discarded first.
func start_turn(draw_count: int = DEFAULT_DRAW_COUNT) -> void:
	end_turn()
	draw(draw_count)


## Discards the hand.
func end_turn() -> void:
	if hand.is_empty():
		return
	discard_pile.append_array(hand)
	hand.clear()
	hand_changed.emit()
	piles_changed.emit()


## Draws up to `count` cards into the hand and returns the ones it drew. Also for
## cards that draw cards.
func draw(count: int) -> Array[CardInstance]:
	var drawn: Array[CardInstance] = []
	var shuffled_before := -1 # Index in `drawn` of the first card after a shuffle.
	while drawn.size() < count and hand.size() < MAX_HAND_SIZE:
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				break
			# At most once per call: nothing is discarded while drawing.
			shuffled_before = drawn.size()
			draw_pile.append_array(discard_pile)
			discard_pile.clear()
			_shuffle(draw_pile)
		var card: CardInstance = draw_pile.pop_back()
		hand.append(card)
		drawn.append(card)
	if drawn.is_empty():
		return drawn
	for i in drawn.size():
		if i == shuffled_before:
			shuffled.emit()
		card_drawn.emit(drawn[i])
	hand_changed.emit()
	piles_changed.emit()
	return drawn


## Moves a card from the hand to the discard pile, or to the exhaust pile if it
## exhausts. Call it after the card's effect was applied. Returns false, with an
## error, if the card isn't in hand.
func play(card: CardInstance) -> bool:
	var index := hand.find(card)
	if index == -1:
		push_error("Deck.play: %s is not in hand" % card)
		return false
	hand.remove_at(index)
	if card.data.exhausts:
		exhaust_pile.append(card)
	else:
		discard_pile.append(card)
	hand_changed.emit()
	piles_changed.emit()
	return true


## Adds a new copy of a card to the run. It goes to the discard pile, so it can
## be drawn after the next shuffle. Returns the copy, or null, with an error, if
## `card` is null.
func add_card(card: CardData) -> CardInstance:
	if card == null:
		push_error("Deck.add_card: card is null")
		return null
	var added := _make_instance(card)
	discard_pile.append(added)
	piles_changed.emit()
	return added


## State for saving (T43), JSON-safe: the card ids of each pile in order, and the
## state of the random generator.
func to_dict() -> Dictionary:
	# As text, because JSON numbers lose precision past 2^53.
	var d := {"rng_state": str(_rng.state)}
	for pile in PILES:
		var ids: Array[String] = []
		for card: CardInstance in get(pile):
			ids.append(String(card.data.id))
		d[pile] = ids
	return d


## Restores to_dict() output, including after a trip through JSON. The next draws
## are the same as they would have been without saving. Returns false, with an
## error and without changing anything, if the data is unusable, for example
## because a card no longer exists.
func from_dict(d: Dictionary) -> bool:
	var state: Variant = d.get("rng_state")
	if not (state is String and state.is_valid_int()):
		push_error("Deck.from_dict: rng_state is missing")
		return false
	var loaded: Dictionary[String, Array] = {}
	for pile in PILES:
		if not d.get(pile) is Array:
			push_error("Deck.from_dict: %s is missing" % pile)
			return false
		var cards: Array[CardData] = []
		for id: Variant in d[pile]:
			var card: CardData = null
			if id is String or id is StringName:
				card = CardRegistry.get_card(id)
			if card == null:
				push_error("Deck.from_dict: unknown card '%s' in %s" % [id, pile])
				return false
			cards.append(card)
		loaded[pile] = cards
	for pile in PILES:
		set(pile, _make_instances(loaded[pile]))
	_rng.state = state.to_int()
	hand_changed.emit()
	piles_changed.emit()
	return true


func _make_instance(card: CardData) -> CardInstance:
	var instance := CardInstance.new(card, _next_uid)
	_next_uid += 1
	return instance


func _make_instances(cards: Array[CardData]) -> Array[CardInstance]:
	var instances: Array[CardInstance] = []
	for card in cards:
		instances.append(_make_instance(card))
	return instances


## Fisher-Yates. Array.shuffle() uses the global generator, which isn't seeded.
func _shuffle(cards: Array[CardInstance]) -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var card := cards[i]
		cards[i] = cards[j]
		cards[j] = card
