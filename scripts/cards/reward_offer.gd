class_name RewardOffer
extends RefCounted
## Picks the cards offered after a wave (T37). All functions are static; don't
## instance this.
##
##   var cards := RewardOffer.make(run.run_seed, run.wave_number, character)
##
## Rules:
## - The cards of one offer are all different. They may already be in the deck,
##   and starter cards are offered like any other: extra copies are a real choice.
## - Each card is picked in two steps: first a rarity, by RARITY_WEIGHTS, then any
##   card of that rarity with equal chance. So adding commons to the game doesn't
##   make rares rarer. The weights are the same for every wave.
## - A card in a character's exclusive pool is only offered to that character.
##
## An offer depends only on the run seed, the wave number, the character and the
## card list, so opening the screen again or resuming a save gives the same cards.
##
## For saving (T43): nothing of the offer itself needs saving, only the character's
## id next to RunController.to_dict() and Deck.to_dict(). An update of the game that
## adds cards or changes the weights can change the offer of a run saved in REWARD.

const CARD_COUNT := 3

## Relative chance of each rarity. A rarity with no cards left is skipped.
const RARITY_WEIGHTS: Dictionary[CardData.Rarity, float] = {
	CardData.Rarity.COMMON: 60.0,
	CardData.Rarity.UNCOMMON: 30.0,
	CardData.Rarity.RARE: 10.0,
}


## The offer after wave `wave_number`. Without a character, no exclusive card is
## offered.
static func make(run_seed: int, wave_number: int, character: CharacterData = null) -> Array[CardData]:
	var pool := get_pool(character, CardRegistry.get_all(), CharacterRegistry.get_all())
	return pick(pool, run_seed, wave_number)


## The cards out of `cards` that this character (or null) can be offered.
static func get_pool(character: CharacterData, cards: Array[CardData],
		characters: Array[CharacterData]) -> Array[CardData]:
	var excluded: Array[StringName] = []
	for other in characters:
		excluded.append_array(other.exclusive_cards)
	var pool: Array[CardData] = []
	for card in cards:
		var own := character != null and character.exclusive_cards.has(card.id)
		if own or not excluded.has(card.id):
			pool.append(card)
	return pool


## Up to `count` different cards from the pool; fewer only if the pool is smaller.
static func pick(pool: Array[CardData], run_seed: int, wave_number: int,
		count: int = CARD_COUNT) -> Array[CardData]:
	var by_rarity: Dictionary[CardData.Rarity, Array] = {}
	for card in pool:
		by_rarity.get_or_add(card.rarity, []).append(card)
	var rng := RandomNumberGenerator.new()
	# The text keeps offers unrelated to other systems that use the run seed.
	rng.seed = hash(["reward", run_seed, wave_number])
	var offer: Array[CardData] = []
	while offer.size() < count and not by_rarity.is_empty():
		var rarity := _pick_rarity(by_rarity.keys(), rng)
		var cards := by_rarity[rarity]
		offer.append(cards.pop_at(rng.randi_range(0, cards.size() - 1)))
		if cards.is_empty():
			by_rarity.erase(rarity)
	return offer


static func _pick_rarity(rarities: Array, rng: RandomNumberGenerator) -> CardData.Rarity:
	rarities.sort() # So that the order of the card list doesn't matter here.
	var total := 0.0
	for rarity: CardData.Rarity in rarities:
		total += RARITY_WEIGHTS[rarity]
	var roll := rng.randf() * total
	for rarity: CardData.Rarity in rarities:
		roll -= RARITY_WEIGHTS[rarity]
		if roll < 0.0:
			return rarity
	return rarities[-1]
