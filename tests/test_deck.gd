extends SceneTree
## Headless tests for Deck and DeckRunLink (T30). Run from the project root:
##   godot --headless --script res://tests/test_deck.gd
## Exits with code 0 if all checks pass, 1 otherwise. The Deck errors it prints
## are expected.

const SEED := 12345


## Accepts every wave and does nothing; the test decides when it ends.
class FakeSpawner extends WaveSpawner:
	func start_wave(_wave: WaveData) -> bool:
		return true

	func stop_wave() -> Dictionary:
		return {}


var _failures := 0
var _checks := 0
var _log: Array[String] = []
## Kept here so that the card files are read from disk only once.
## Without exhausting cards, so that any card in a test deck goes to the discard pile.
var _all_cards := CardRegistry.get_all().filter(func(c: CardData) -> bool: return not c.exhausts)


func _init() -> void:
	_test_setup()
	_test_draw()
	_test_reshuffle()
	_test_small_deck()
	_test_play()
	_test_end_turn()
	_test_add_card()
	_test_hand_cap()
	_test_signals()
	_test_determinism()
	_test_shuffle_is_fair()
	_test_save_round_trip()
	_test_bad_saves()
	_test_run_link()
	_test_run_link_restore()

	if _failures == 0:
		print("Deck tests: all %d checks passed" % _checks)
	else:
		printerr("Deck tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## `count` cards cycling through the registry, so with duplicates.
func _cards(count: int) -> Array[CardData]:
	var cards: Array[CardData] = []
	for i in count:
		cards.append(_all_cards[i % _all_cards.size()])
	return cards


func _deck(count: int, run_seed: int = SEED) -> Deck:
	var deck := Deck.new()
	_check(deck.setup(_cards(count), run_seed), "setup works")
	return deck


func _exhausting_card() -> CardData:
	var card: CardData = CardRegistry.get_card(&"wilt").duplicate()
	card.exhausts = true
	return card


func _check_sizes(deck: Deck, draw: int, hand: int, discard: int, exhaust: int, msg: String) -> void:
	var sizes := [deck.draw_pile.size(), deck.hand.size(), deck.discard_pile.size(), deck.exhaust_pile.size()]
	_check(sizes == [draw, hand, discard, exhaust],
			"%s: expected %s (got %s)" % [msg, [draw, hand, discard, exhaust], sizes])


## uid of every card, sorted: shows whether a card was lost or duplicated.
func _all_uids(deck: Deck) -> Array:
	var uids := (deck.draw_pile + deck.hand + deck.discard_pile + deck.exhaust_pile).map(
			func(c: CardInstance) -> int: return c.uid)
	uids.sort()
	return uids


func _names(cards: Array[CardInstance]) -> Array:
	return cards.map(func(c: CardInstance) -> String: return str(c))


func _ids(cards: Array[CardInstance]) -> Array:
	return cards.map(func(c: CardInstance) -> StringName: return c.data.id)


func _listen(deck: Deck) -> void:
	_log = []
	deck.hand_changed.connect(func() -> void: _log.append("hand"))
	deck.piles_changed.connect(func() -> void: _log.append("piles"))
	deck.card_drawn.connect(func(_c: CardInstance) -> void: _log.append("drawn"))
	deck.shuffled.connect(func() -> void: _log.append("shuffled"))


func _test_setup() -> void:
	var cards := _cards(10)
	var before := cards.duplicate()
	var deck := Deck.new()
	_check(deck.setup(cards, SEED), "setup works")
	_check_sizes(deck, 10, 0, 0, 0, "after setup")
	_check(cards == before, "setup leaves the given list alone")
	_check(_all_uids(deck) == range(1, 11), "every copy has its own uid")

	deck.start_turn()
	var names := _names(deck.hand)
	_check(not deck.setup([cards[0], null], SEED), "a null card is refused")
	_check(_names(deck.hand) == names, "a refused setup changes nothing")
	_check(deck.setup(_cards(4), SEED), "setup again")
	_check_sizes(deck, 4, 0, 0, 0, "a second setup drops the old run")


func _test_draw() -> void:
	var deck := _deck(10)
	var top := deck.draw_pile.slice(5)
	top.reverse()
	deck.start_turn()
	_check_sizes(deck, 5, 5, 0, 0, "5 drawn from 10")
	_check(deck.hand == top, "cards come off the end of the draw pile")
	_check(deck.draw(0).is_empty() and deck.draw(-1).is_empty(), "drawing no cards does nothing")
	_check(deck.draw(2) == deck.hand.slice(5), "draw returns the drawn cards")
	_check_sizes(deck, 3, 7, 0, 0, "2 more drawn")


func _test_reshuffle() -> void:
	var deck := _deck(7)
	deck.start_turn()
	var left := deck.draw_pile.duplicate()
	left.reverse()
	deck.end_turn()
	deck.start_turn()
	_check_sizes(deck, 2, 5, 0, 0, "discard pile shuffled in halfway through a draw")
	_check(deck.hand.slice(0, 2) == left, "the old draw pile is used up first")
	_check(_all_uids(deck) == range(1, 8), "no card lost or duplicated")

	deck = _deck(5)
	deck.start_turn()
	deck.end_turn()
	_check_sizes(deck, 0, 0, 5, 0, "an empty draw pile is only refilled by drawing")


func _test_small_deck() -> void:
	var deck := _deck(3)
	for i in 3:
		deck.start_turn()
		_check_sizes(deck, 0, 3, 0, 0, "3-card deck draws 3")
	deck = _deck(0)
	deck.start_turn()
	_check_sizes(deck, 0, 0, 0, 0, "an empty deck draws nothing")


func _test_play() -> void:
	var exhausting := _exhausting_card()
	var normal := CardRegistry.get_card(&"wilt")
	var deck := Deck.new()
	deck.setup([normal, normal, exhausting], SEED)
	deck.start_turn()
	var card: CardInstance = deck.hand.filter(func(c: CardInstance) -> bool: return not c.data.exhausts)[1]
	_check(deck.play(card), "play works")
	_check(deck.discard_pile == [card] and not deck.hand.has(card), "exactly that copy is discarded")
	_check(not deck.play(card), "a card can't be played twice")
	_check(not deck.play(null), "null can't be played")
	_check(not deck.play(CardInstance.new(normal, card.uid)), "a card of another deck can't be played")
	_check_sizes(deck, 0, 2, 1, 0, "refused plays change nothing")

	card = deck.hand.filter(func(c: CardInstance) -> bool: return c.data.exhausts)[0]
	_check(deck.play(card) and deck.exhaust_pile == [card], "an exhausting card goes to the exhaust pile")
	for i in 3:
		deck.start_turn()
		_check(deck.hand.size() == 2 and not deck.hand.has(card), "an exhausted card isn't drawn again")


func _test_end_turn() -> void:
	var deck := _deck(10)
	deck.start_turn()
	var hand := deck.hand.duplicate()
	deck.end_turn()
	_check_sizes(deck, 5, 0, 5, 0, "end_turn discards the hand")
	_check(deck.discard_pile == hand, "in hand order")
	deck.start_turn()
	deck.start_turn()
	_check(deck.hand.size() == 5 and _all_uids(deck) == range(1, 11), "start_turn replaces a leftover hand")


func _test_add_card() -> void:
	var deck := _deck(5)
	deck.start_turn()
	var added := deck.add_card(CardRegistry.get_card(&"wilt"))
	_check(added != null and added.data.id == &"wilt" and deck.discard_pile == [added], "a new card goes to the discard pile")
	_check(_all_uids(deck) == range(1, 7), "a new card has a new uid")
	deck.end_turn()
	deck.draw(6)
	_check(deck.hand.has(added), "a new card is drawn after the shuffle")
	_check(deck.add_card(null) == null, "null can't be added")
	_check_sizes(deck, 0, 6, 0, 0, "adding null changes nothing")


func _test_hand_cap() -> void:
	var deck := _deck(14)
	deck.start_turn(20)
	_check_sizes(deck, 4, 10, 0, 0, "the hand is capped at 10")
	_check(deck.draw(1).is_empty(), "a full hand draws nothing")
	deck.play(deck.hand[0])
	_check(deck.draw(3).size() == 1, "a full hand can draw again after a play")
	_check_sizes(deck, 3, 10, 1, 0, "the other cards stay in the draw pile")

	deck = _deck(12)
	deck.draw(2)
	deck.end_turn()
	deck.draw(10)
	deck.draw(1)
	_check_sizes(deck, 0, 10, 2, 0, "a full hand doesn't cause a shuffle")


func _test_signals() -> void:
	var deck := _deck(3)
	_listen(deck)
	deck.draw(2)
	_check(_log == ["drawn", "drawn", "hand", "piles"], "drawing (got %s)" % [_log])
	_log.clear()
	deck.play(deck.hand[0])
	_check(_log == ["hand", "piles"], "playing (got %s)" % [_log])
	_log.clear()
	deck.draw(2)
	_check(_log == ["drawn", "shuffled", "drawn", "hand", "piles"], "drawing past a shuffle (got %s)" % [_log])
	_log.clear()
	deck.draw(1)
	_check(_log.is_empty(), "drawing nothing is silent (got %s)" % [_log])
	deck.end_turn()
	_check(_log == ["hand", "piles"], "ending the turn (got %s)" % [_log])
	_log.clear()
	deck.end_turn()
	_check(_log.is_empty(), "discarding an empty hand is silent (got %s)" % [_log])
	deck.add_card(CardRegistry.get_card(&"wilt"))
	_check(_log == ["piles"], "adding a card (got %s)" % [_log])


## Plays `turns` build phases with some plays and rewards; returns every hand.
func _play_turns(deck: Deck, turns: int) -> Array:
	var hands := []
	for i in turns:
		deck.start_turn()
		hands.append(_ids(deck.hand))
		deck.play(deck.hand[i % deck.hand.size()])
		deck.end_turn()
		deck.add_card(_cards(3)[i % 3])
	return hands


func _test_determinism() -> void:
	var hands := _play_turns(_deck(10), 10)
	seed(1) # The global generator must not matter.
	_check(_play_turns(_deck(10), 10) == hands, "same seed and actions give the same draws")
	_check(_play_turns(_deck(10, SEED + 1), 10) != hands, "another seed gives other draws")
	var reused := _deck(10, 99)
	_play_turns(reused, 3)
	reused.setup(_cards(10), SEED)
	_check(_play_turns(reused, 10) == hands, "a reused deck gives the same draws as a new one")


## Every card should be on top about equally often.
func _test_shuffle_is_fair() -> void:
	var counts := {}
	for i in 2000:
		var deck := Deck.new()
		deck.setup(_cards(5), i)
		counts[deck.draw_pile[-1].uid] = counts.get(deck.draw_pile[-1].uid, 0) + 1
	for uid in range(1, 6):
		_check(absi(counts.get(uid, 0) - 400) < 100, "card %d is on top about 400 times (got %s)" % [uid, counts.get(uid, 0)])


func _test_save_round_trip() -> void:
	var deck := Deck.new()
	var cards := _cards(10)
	cards.append(_exhausting_card())
	deck.setup(cards, SEED)
	while deck.exhaust_pile.is_empty():
		deck.start_turn()
		for card in deck.hand.duplicate():
			if card.data.exhausts:
				deck.play(card)
	deck.play(deck.hand[0])
	_check(not deck.hand.is_empty() and not deck.discard_pile.is_empty(), "test setup: saving mid-turn")

	var saved: Dictionary = JSON.parse_string(JSON.stringify(deck.to_dict()))
	var copy := _deck(3, 1)
	_listen(copy)
	_check(copy.from_dict(saved), "a save loads")
	_check(_log == ["hand", "piles"], "loading updates the UI (got %s)" % [_log])
	_check(copy.to_dict() == deck.to_dict(), "every pile and the random state are restored in order")
	var uids := _all_uids(copy)
	_check(uids.size() == 11 and uids.all(func(uid: int) -> bool: return uids.count(uid) == 1), "loaded cards have unique uids")
	# Enough turns for several shuffles.
	_check(_play_turns(copy, 12) == _play_turns(deck, 12), "a resumed run draws the same cards")

	# States use all 64 bits, so also check negative ones.
	var states := {"negative": 0, "big": 0}
	for i in 20:
		deck = _deck(6, i)
		var state := int(deck.to_dict()["rng_state"])
		states["negative"] += int(state < 0)
		states["big"] += int(absi(state) > 1 << 53)
		copy.from_dict(JSON.parse_string(JSON.stringify(deck.to_dict())))
		_check(_play_turns(copy, 4) == _play_turns(deck, 4), "seed %d resumes the same" % i)
	_check(states["negative"] > 0 and states["big"] > 0, "test covers big and negative states")


func _test_bad_saves() -> void:
	var deck := _deck(10)
	deck.start_turn()
	deck.play(deck.hand[0])
	var good := deck.to_dict()
	var before := [good, _names(deck.hand), _names(deck.draw_pile)]
	_listen(deck)
	var bad_saves: Array[Dictionary] = [{}]
	for key: String in good:
		var missing := good.duplicate(true)
		missing.erase(key)
		bad_saves.append(missing)
		var wrong := good.duplicate(true)
		wrong[key] = 5
		bad_saves.append(wrong)
	for bad_id: Variant in ["no_such_card", 3, null]:
		var unknown := good.duplicate(true)
		unknown["exhaust_pile"] = [bad_id] # The last pile, after the others were read.
		bad_saves.append(unknown)
	var bad_state := good.duplicate(true)
	bad_state["rng_state"] = "abc"
	bad_saves.append(bad_state)
	for bad in bad_saves:
		_check(not deck.from_dict(bad), "refused: %s" % [bad])
	_check([deck.to_dict(), _names(deck.hand), _names(deck.draw_pile)] == before, "refused saves change nothing")
	_check(_log.is_empty(), "refused saves emit nothing")


func _make_run() -> RunController:
	var run := RunController.new()
	run.spawner = FakeSpawner.new()
	return run


func _free_run(run: RunController) -> void:
	run.spawner.free()
	run.free()


func _test_run_link() -> void:
	var deck := _deck(10)
	var run := _make_run()
	DeckRunLink.link(deck, run)
	run.start_run(SEED)
	_check_sizes(deck, 5, 5, 0, 0, "the first build phase draws 5")
	run.end_build_phase()
	_check_sizes(deck, 5, 0, 5, 0, "starting the wave discards the hand")
	run.spawner.wave_finished.emit({})
	_check(run.phase == RunController.Phase.REWARD and deck.hand.is_empty(), "no cards in hand during the reward")
	deck.add_card(CardRegistry.get_card(&"wilt"))
	run.finish_reward()
	_check_sizes(deck, 0, 5, 6, 0, "the next build phase draws 5")

	deck.setup(_cards(8), 7)
	run.start_run(7)
	_check_sizes(deck, 3, 5, 0, 0, "restarting during a build phase draws one new hand")
	run.lives.lose(999)
	_check_sizes(deck, 3, 0, 5, 0, "losing during a build phase discards the hand")
	_free_run(run)


## Loading a save must give back the saved hand, whatever is loaded first and
## even if a build phase was going on.
func _test_run_link_restore() -> void:
	for deck_first: bool in [true, false]:
		var deck := _deck(10)
		var run := _make_run()
		DeckRunLink.link(deck, run)
		run.start_run(SEED)
		deck.play(deck.hand[0])
		var deck_save := deck.to_dict()
		var run_save := run.to_dict()
		deck.setup(_cards(6), 1)
		run.start_run(1)
		if deck_first:
			deck.from_dict(deck_save)
		_check(run.from_dict(run_save), "the run loads")
		if not deck_first:
			deck.from_dict(deck_save)
		_check(deck.to_dict() == deck_save, "the saved hand survives loading (deck first: %s)" % deck_first)
		run.end_build_phase()
		_check_sizes(deck, 5, 0, 5, 0, "the resumed build phase ends normally")
		_free_run(run)
