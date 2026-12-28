extends SceneTree
## Headless tests for RewardOffer (T37).
## Run from the project root:
##   godot --headless --script res://tests/test_reward_offer.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const Rarity := CardData.Rarity
const SEEDS := 1000
const WAVES := 9

var _failures := 0
var _checks := 0
## Held so that the cards stay cached: otherwise every offer loads all files again.
var _cards := CardRegistry.get_all()
var _characters := CharacterRegistry.get_all()


func _initialize() -> void:
	_test_offers()
	_test_seed_and_wave()
	_test_exclusives()
	_test_exclusive_offers()
	_test_small_pools()
	if _failures == 0:
		print("Reward offer tests: all %d checks passed" % _checks)
	else:
		printerr("Reward offer tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _ids(cards: Array[CardData]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for card in cards:
		ids.append(card.id)
	return ids


func _character(exclusive: Array[StringName]) -> CharacterData:
	var character := CharacterData.new()
	character.exclusive_cards = exclusive
	return character


## Many offers: always 3 different cards, and every card and rarity as often as
## the weights say.
func _test_offers() -> void:
	var bad := 0
	var first: Dictionary[Rarity, int] = {Rarity.COMMON: 0, Rarity.UNCOMMON: 0, Rarity.RARE: 0}
	var seen: Dictionary[StringName, int] = {}
	for run_seed in SEEDS:
		for wave in range(1, WAVES + 1):
			var offer := RewardOffer.make(run_seed, wave)
			if offer.size() != 3 or offer[0] == offer[1] or offer[0] == offer[2] or offer[1] == offer[2]:
				bad += 1
				continue
			first[offer[0].rarity] += 1
			for card in offer:
				seen[card.id] = seen.get(card.id, 0) + 1
	_check(bad == 0, "%d offers without 3 different cards" % bad)
	# Only the first card has exactly these odds: later ones have fewer cards left.
	for rarity in first:
		var share := first[rarity] * 100.0 / (SEEDS * WAVES)
		_check(absf(share - RewardOffer.RARITY_WEIGHTS[rarity]) < 2.0,
				"%s: %.1f%% of first cards" % [Rarity.find_key(rarity), share])
	for card in CardRegistry.get_all():
		_check(seen.get(card.id, 0) > 0, "%s is offered at some point" % card.id)
	for rarity: Rarity in Rarity.values():
		_check(RewardOffer.RARITY_WEIGHTS.get(rarity, 0.0) > 0.0, "%s has a weight" % Rarity.find_key(rarity))


func _test_seed_and_wave() -> void:
	var same := 0
	var other_wave := 0
	var other_seed := 0
	for run_seed in 200:
		var offer := _ids(RewardOffer.make(run_seed, 3))
		randi() # The global generator must not matter.
		same += int(_ids(RewardOffer.make(run_seed, 3)) == offer)
		other_wave += int(_ids(RewardOffer.make(run_seed, 4)) == offer)
		other_seed += int(_ids(RewardOffer.make(run_seed + 1, 3)) == offer)
	_check(same == 200, "the same seed and wave give the same offer")
	_check(other_wave < 10, "another wave gives another offer (%d equal)" % other_wave)
	_check(other_seed < 10, "another seed gives another offer (%d equal)" % other_seed)


func _test_exclusives() -> void:
	var cards := CardRegistry.get_all()
	var a := _character([&"wilt", &"sugar_rush"])
	var b := _character([&"family_pack", &"sugar_rush"]) # One card is in both pools.
	var characters: Array[CharacterData] = [a, b]
	var pool_a := _ids(RewardOffer.get_pool(a, cards, characters))
	_check(pool_a.has(&"wilt") and pool_a.has(&"sugar_rush"), "a character's own exclusives are in")
	_check(not pool_a.has(&"family_pack") and pool_a.size() == cards.size() - 1, "only the other's are out")
	var pool_none := _ids(RewardOffer.get_pool(null, cards, characters))
	_check(pool_none.size() == cards.size() - 3, "no character: no exclusives at all")
	_check(cards.size() == CardRegistry.PATHS.size(), "the card list isn't changed")
	_check(RewardOffer.get_pool(null, cards, []).size() == cards.size(), "no characters: every card")


func _test_exclusive_offers() -> void:
	var a := _character([&"wilt"])
	var b := _character([&"family_pack"])
	var pool := RewardOffer.get_pool(a, CardRegistry.get_all(), [a, b])
	var own := 0
	var others := 0
	for run_seed in SEEDS:
		var ids := _ids(RewardOffer.pick(pool, run_seed, 1))
		own += int(ids.has(&"wilt"))
		others += int(ids.has(&"family_pack"))
	_check(own > 0 and others == 0, "offers have own exclusives (%d), never another's (%d)" % [own, others])
	_check(RewardOffer.make(1, 1, CharacterRegistry.get_character(&"placeholder")).size() == 3,
			"a registered character works")


func _test_small_pools() -> void:
	var one_rarity: Array[CardData] = []
	for id: StringName in [&"family_pack", &"brain_freeze", &"wilt"]:
		one_rarity.append(CardRegistry.get_card(id))
	for run_seed in 50:
		var ids := _ids(RewardOffer.pick(one_rarity, run_seed, 1))
		ids.sort()
		if ids.size() != 3 or ids[0] == ids[1] or ids[1] == ids[2]:
			_check(false, "seed %d: a rarity that runs out is replaced by another: %s" % [run_seed, ids])
	_check(one_rarity.size() == 3, "the pool isn't changed")
	_check(RewardOffer.pick(one_rarity.slice(0, 2), 1, 1).size() == 2, "a pool of 2 gives 2")
	_check(RewardOffer.pick([], 1, 1).is_empty(), "an empty pool gives none")
