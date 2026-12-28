extends SceneTree
## Headless tests for CharacterData, CharacterRegistry, the character definitions in
## res://data/characters/, and passives (CharacterPassive, PassiveRunLink).
## Run from the project root:
##   godot --headless --script res://tests/test_character_data.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const CELL := Vector2i(2, 2)

## The starter deck approved with T36.
const APPROVED_DECK: Dictionary[StringName, int] = {
	&"jellybean_shooter": 4,
	&"lollipop_catapult": 1,
	&"sour_coating": 2,
	&"fizzy_pop": 1,
	&"sticky_syrup": 1,
	&"candy_jar": 1,
}


## Uses every hook.
class BusyPassive extends CharacterPassive:
	var text := "Busy."
	var problem := ""
	var calls: Array = []

	func get_text() -> String:
		return text

	func get_starting_lives(base: int) -> int:
		return base + 5

	func get_sugar_per_round(base: int) -> int:
		return base + 1

	func on_build_started(context: CardContext) -> void:
		calls.append(["build", context.run.wave_number])
		context.sugar.gain(2)
		context.deck.draw(1)

	func on_card_played(card: CardData, target: Variant, _context: CardContext) -> void:
		calls.append(["card", card.id, target])

	func on_tower_placed(tower: Tower, _context: CardContext) -> void:
		calls.append(["tower", tower.cell])
		tower.damage *= 2.0

	func on_wave_finished(wave_number: int, stats: Dictionary, _context: CardContext) -> void:
		calls.append(["wave", wave_number, stats])

	func validate() -> PackedStringArray:
		return [] if problem.is_empty() else [problem]


class FakeSpawner extends WaveSpawner:
	func start_wave(_wave: WaveData) -> bool:
		return true

	func stop_wave() -> Dictionary:
		return {"killed": 3}


var _failures := 0
var _checks := 0

# One set of run objects, from _set_up().
var _map: Map
var _placer: TowerPlacer
var _run_ctl: RunController
var _spawner: FakeSpawner
var _sugar: Sugar
var _deck: Deck
var _player: CardPlayer


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_valid()
	_test_problems()
	_test_registry()
	_test_definitions()
	_test_placeholder()
	_test_starter_deck()
	_test_default_hooks()
	for test: Callable in [_test_no_passive_run, _test_passive_run, _test_passive_new_run, _test_passive_resume]:
		_set_up()
		test.call()
		_tear_down()

	if _failures == 0:
		print("Character data tests: all %d checks passed" % _checks)
	else:
		printerr("Character data tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## Checks that `character` has exactly one problem, and that it contains `text`.
func _check_problem(character: CharacterData, text: String) -> void:
	var problems := character.validate()
	_check(problems.size() == 1 and problems[0].contains(text),
			"expected one problem with '%s' (got %s)" % [text, problems])


func _character() -> CharacterData:
	var c := CharacterData.new()
	c.id = &"test"
	c.display_name = "Test"
	c.description = "Tests things."
	c.starter_deck = APPROVED_DECK.duplicate()
	c.passive = NoPassive.new()
	return c


# --- Data ---

func _test_valid() -> void:
	var c := _character()
	_check(c.validate().is_empty(), "a complete character is valid (got %s)" % c.validate())
	c.exclusive_cards = [&"brain_freeze", &"wilt"]
	_check(c.validate().is_empty(), "exclusive cards are allowed (got %s)" % c.validate())


func _test_problems() -> void:
	var c := _character()
	c.id = &""
	_check_problem(c, "id is empty")
	c = _character()
	c.display_name = ""
	_check_problem(c, "display_name is empty")
	c = _character()
	c.description = ""
	_check_problem(c, "description is empty")

	c = _character()
	c.starter_deck[&"candy_jar"] = 2
	_check_problem(c, "must have 10 cards (got 11)")
	c = _character()
	c.starter_deck.erase(&"candy_jar")
	_check_problem(c, "must have 10 cards (got 9)")
	c = _character()
	c.starter_deck = {}
	_check_problem(c, "must have 10 cards (got 0)")
	c = _character()
	c.starter_deck.erase(&"candy_jar")
	c.starter_deck[&"no_such_card"] = 1
	_check_problem(c, "starter_deck: unknown card 'no_such_card'")
	c = _character()
	c.starter_deck[&"wilt"] = 0
	_check_problem(c, "wilt needs at least 1 copy (got 0)")
	# A negative count must not hide that there are too many of another card.
	c = _character()
	c.starter_deck[&"candy_jar"] = 2
	c.starter_deck[&"wilt"] = -1
	_check(c.validate().size() == 2, "a negative count doesn't make up for extra cards (got %s)" % c.validate())

	c = _character()
	c.exclusive_cards = [&"no_such_card"]
	_check_problem(c, "exclusive_cards: unknown card 'no_such_card'")
	c = _character()
	c.exclusive_cards = [&"wilt", &"brain_freeze", &"wilt"]
	_check_problem(c, "exclusive_cards: wilt is listed twice")

	c = _character()
	c.passive = null
	_check_problem(c, "passive is not set")
	c = _character()
	var passive := BusyPassive.new()
	c.passive = passive
	passive.problem = "bad number"
	_check_problem(c, "passive: bad number")
	passive.problem = ""
	passive.text = ""
	_check_problem(c, "passive: get_text() is empty")


func _test_registry() -> void:
	_check(not CharacterRegistry.PATHS.is_empty(), "registry has characters")
	_check(not CharacterRegistry.has_id(&"no_such_character"), "registry doesn't have an unknown id")
	_check(CharacterRegistry.get_character(&"no_such_character") == null, "an unknown id gives null")
	var ids: Array = CharacterRegistry.get_all().map(
			func(c: CharacterData) -> StringName: return c.id if c else &"")
	_check(ids == CharacterRegistry.PATHS.keys(), "get_all() gives every character in order (got %s)" % [ids])
	# Folder scanning is fine here: tests run from the project, not an export.
	for file in DirAccess.get_files_at("res://data/characters"):
		if file.ends_with(".tres"):
			_check(CharacterRegistry.PATHS.values().has("res://data/characters/" + file),
					"%s is in the registry" % file)


func _test_definitions() -> void:
	for id in CharacterRegistry.PATHS:
		var character := CharacterRegistry.get_character(id)
		_check(character != null, "%s loads as a CharacterData" % id)
		if character == null:
			continue
		_check(character.validate().is_empty(), "%s is valid (got %s)" % [id, character.validate()])
		_check(character.id == id, "%s has its registry id (got %s)" % [id, character.id])


func _test_placeholder() -> void:
	var character := CharacterRegistry.get_character(&"placeholder")
	_check(character != null, "there is a placeholder character")
	if character == null:
		return
	_check(character.starter_deck == APPROVED_DECK, "it has the approved deck (got %s)" % character.starter_deck)
	_check(character.passive is NoPassive, "its passive does nothing")


func _test_starter_deck() -> void:
	var cards := _character().get_starter_cards()
	var deck := Deck.new()
	_check(deck.setup(cards, 1), "the starter cards are accepted by Deck.setup()")
	_check(deck.draw_pile.size() == 10, "the deck has 10 cards (got %d)" % deck.draw_pile.size())
	var counts: Dictionary[StringName, int] = {}
	for card in deck.draw_pile:
		counts[card.data.id] = counts.get(card.data.id, 0) + 1
	# Not the order: == on dictionaries ignores it.
	_check(counts == APPROVED_DECK, "the deck has the right cards (got %s)" % counts)

	var c := _character()
	cards.clear()
	_check(c.get_starter_cards().size() == 10, "each call gives a new array")
	c.starter_deck = {&"no_such_card": 2}
	_check(c.get_starter_cards() == [null, null], "unknown cards are null, not silently left out")


# --- Passives ---

func _test_default_hooks() -> void:
	var passive := NoPassive.new()
	_check(passive.get_starting_lives(20) == 20, "lives are unchanged by default")
	_check(passive.get_sugar_per_round(3) == 3, "Sugar per round is unchanged by default")
	_check(passive.validate().is_empty(), "a passive has no problems by default")
	_check(not passive.get_text().is_empty(), "NoPassive has a text")


## A 5x4 map and everything of a run, linked in the documented order.
func _set_up() -> void:
	_map = Map.new()
	_map.grid = GridModel.new(5, 4, 100.0)
	_placer = TowerPlacer.new()
	_map.add_child(_placer)
	root.add_child(_map)
	_spawner = FakeSpawner.new()
	_run_ctl = RunController.new()
	_run_ctl.spawner = _spawner
	_sugar = Sugar.new()
	_deck = Deck.new()
	SugarRunLink.link(_sugar, _run_ctl)
	DeckRunLink.link(_deck, _run_ctl)
	_player = CardPlayer.new(CardContext.new(_run_ctl, _placer, _sugar, _deck))


func _tear_down() -> void:
	_run_ctl.free()
	_spawner.free()
	_map.free()


func _start_run(passive: CharacterPassive) -> void:
	_deck.setup(_character().get_starter_cards(), 1)
	_run_ctl.start_run(1, PassiveRunLink.make_lives(passive))


func _test_no_passive_run() -> void:
	var passive := NoPassive.new()
	PassiveRunLink.link(passive, _player)
	_start_run(passive)
	_check(_run_ctl.lives.current == Lives.DEFAULT_STARTING, "no passive: default lives")
	_check(_sugar.current == Sugar.DEFAULT_PER_ROUND, "no passive: default Sugar")
	_check(_deck.hand.size() == Deck.DEFAULT_DRAW_COUNT, "no passive: default hand")
	var shooter := CardRegistry.get_card(&"jellybean_shooter")
	_check(_player.play(shooter, CELL), "no passive: a tower can be played")
	_check(_placer.get_tower_at(CELL).damage == TowerRegistry.get_tower(&"jellybean_shooter").damage,
			"no passive: the tower has its normal damage")
	_check(_sugar.current == Sugar.DEFAULT_PER_ROUND - shooter.sugar_cost, "no passive: only the card's cost is paid")
	_run_ctl.end_build_phase()
	_run_ctl.skip_wave()
	_check(_run_ctl.phase == RunController.Phase.REWARD, "no passive: the wave finishes")
	_check(_run_ctl.lives.current == Lives.DEFAULT_STARTING, "no passive: lives unchanged after the wave")


func _test_passive_run() -> void:
	var passive := BusyPassive.new()
	PassiveRunLink.link(passive, _player)
	_start_run(passive)
	_check(_run_ctl.lives.current == 25 and _run_ctl.lives.max_lives == 25, "passive: more starting lives")
	_check(_sugar.per_round == 4, "passive: more Sugar per round")
	_check(_sugar.current == 6, "passive: Sugar given at build start comes after the refill (got %d)" % _sugar.current)
	_check(_deck.hand.size() == 6, "passive: cards drawn at build start are added to the hand (got %d)" % _deck.hand.size())
	_check(passive.calls == [["build", 1]], "passive: build start is reported once (got %s)" % [passive.calls])

	passive.calls.clear()
	_check(_player.play(CardRegistry.get_card(&"jellybean_shooter"), CELL), "passive: a tower can be played")
	_check(passive.calls == [["tower", CELL], ["card", &"jellybean_shooter", CELL]],
			"passive: tower and card are reported (got %s)" % [passive.calls])
	passive.calls.clear()
	_check(not _player.play(CardRegistry.get_card(&"jellybean_shooter"), CELL), "passive: the cell is taken")
	_check(passive.calls.is_empty(), "passive: a refused card is not reported")

	_run_ctl.end_build_phase()
	_run_ctl.skip_wave()
	_check(passive.calls == [["wave", 1, {"killed": 3}]], "passive: the wave is reported (got %s)" % [passive.calls])
	passive.calls.clear()
	_run_ctl.finish_reward()
	_check(passive.calls == [["build", 2]], "passive: the next build phase is reported (got %s)" % [passive.calls])


## Restarting with the same objects must not add up the bonuses.
func _test_passive_new_run() -> void:
	var passive := BusyPassive.new()
	PassiveRunLink.link(passive, _player)
	_start_run(passive)
	_start_run(passive)
	_check(_run_ctl.lives.current == 25, "restart: lives don't add up")
	_check(_sugar.per_round == 4 and _sugar.current == 6, "restart: Sugar doesn't add up")
	_check(_deck.hand.size() == 6, "restart: one extra card")


func _test_passive_resume() -> void:
	var passive := BusyPassive.new()
	PassiveRunLink.link(passive, _player)
	_start_run(passive)
	_player.play(CardRegistry.get_card(&"jellybean_shooter"), CELL)
	_player.play(CardRegistry.get_card(&"sour_coating"), _placer.get_tower_at(CELL))
	var damage := _placer.get_tower_at(CELL).damage
	var sugar_left := _sugar.current
	var saved: Dictionary = JSON.parse_string(JSON.stringify({
		"run": _run_ctl.to_dict(), "deck": _deck.to_dict(), "sugar": _sugar.to_dict(),
		"towers": _placer.get_placements()}))

	_tear_down()
	_set_up()
	passive.calls.clear()
	PassiveRunLink.link(passive, _player)
	_check(_deck.from_dict(saved["deck"]) and _sugar.from_dict(saved["sugar"])
			and _placer.restore_placements(saved["towers"]) and _run_ctl.from_dict(saved["run"]),
			"resume: everything loads")
	_check(passive.calls == [["tower", CELL]], "resume: only the tower is reported (got %s)" % [passive.calls])
	_check(is_equal_approx(_placer.get_tower_at(CELL).damage, damage), "resume: the tower keeps its bonus and upgrade")
	_check(_sugar.current == sugar_left and _sugar.per_round == 4, "resume: Sugar comes from the save")
	_check(_deck.hand.size() == 6, "resume: no extra card is drawn")
	_check(_run_ctl.lives.current == 25, "resume: lives come from the save")
