extends SceneTree
## Headless tests for RunSave and RunAutosave (T43), alone and in the hand demo.
## Run from the project root:
##   godot --headless --script res://tests/test_run_save.gd
## Exits with code 0 if all checks pass, 1 otherwise. The checks with bad saves print
## errors and warnings on purpose. Uses its own folder in user://, not the real saves.

const DemoScene := preload("res://scenes/debug/hand_demo.tscn")
const ScreenScene := preload("res://scenes/ui/reward_screen.tscn")
const Phase := RunController.Phase

const SEED := 4000000001 # Doesn't fit in 31 bits.
const CELL := Vector2i(2, 2)
const OTHER_CELL := Vector2i(3, 1)


## Changes everything a passive can: a resume must neither lose nor repeat it.
class BusyPassive extends CharacterPassive:
	func get_text() -> String:
		return "Busy."

	func get_starting_lives(base: int) -> int:
		return base + 5

	func get_sugar_per_round(base: int) -> int:
		return base + 1

	func on_build_started(context: CardContext) -> void:
		context.deck.draw(1)

	func on_tower_placed(tower: Tower, _context: CardContext) -> void:
		tower.damage *= 2.0


class FakeSpawner extends WaveSpawner:
	func start_wave(_wave: WaveData) -> bool:
		return true

	func stop_wave() -> Dictionary:
		return {}


## Everything of one run, linked in the documented order, as after a launch.
class Game:
	var map := Map.new()
	var camera := MapCamera.new()
	var placer := TowerPlacer.new()
	var spawner := FakeSpawner.new()
	var run := RunController.new()
	var sugar := Sugar.new()
	var deck := Deck.new()
	var layer := CanvasLayer.new()
	var screen: RewardScreen = ScreenScene.instantiate()
	var autosave: RunAutosave
	var character: CharacterData
	var context: CardContext
	var player: CardPlayer
	var hand: HandSelection

	## Without a path nothing is saved automatically.
	func _init(root: Node, p_character: CharacterData, path := "") -> void:
		character = p_character
		map.grid = GridModel.new(5, 4, 100.0)
		map.add_child(placer)
		root.add_child(map)
		camera.map = map
		root.add_child(camera)
		run.spawner = spawner
		SugarRunLink.link(sugar, run)
		DeckRunLink.link(deck, run)
		context = CardContext.new(run, placer, sugar, deck)
		player = CardPlayer.new(context)
		PassiveRunLink.link(character.passive, player)
		hand = HandSelection.new(deck, player)
		root.add_child(layer)
		layer.add_child(screen)
		screen.character = character
		screen.setup(run, deck, camera)
		if path != "":
			autosave = RunAutosave.new()
			autosave.setup(player, character, path)
			root.add_child(autosave)

	func start(cards: Array[CardData]) -> void:
		placer.clear()
		deck.setup(cards, SEED)
		run.start_run(SEED, PassiveRunLink.make_lives(character.passive))

	## Plays a card like the real hand does. Deals it first if it isn't in hand.
	func play(id: StringName, target: Variant) -> bool:
		var card: CardInstance = null
		for candidate in deck.hand:
			if candidate.data.id == id:
				card = candidate
		if card == null:
			var added := deck.add_card(CardRegistry.get_card(id))
			deck.discard_pile.erase(added)
			deck.hand.append(added)
			card = added
		sugar.gain(card.data.sugar_cost)
		return player.play(card.data, target) and deck.play(card)

	func to_reward() -> void:
		run.end_build_phase()
		run.skip_wave()

	## Everything that a resumed run must have in common with the saved one.
	func state() -> Dictionary:
		var towers := placer.get_towers().map(func(t: Tower) -> Array:
				return [t.data.id, t.cell, t.damage, t.fire_rate, t.attack_range, t.splash_radius,
						t.slow_amount, t.upgrades.duplicate()])
		return {
			"run": run.to_dict() if run.can_save() else {}, "phase": run.phase, "deck": deck.to_dict(),
			"sugar": sugar.to_dict(), "towers": towers,
			"offer": screen.offer.map(func(c: CardData) -> StringName: return c.id),
		}

	func free_all() -> void:
		if autosave != null:
			autosave.free()
		layer.free()
		run.free()
		spawner.free()
		camera.free()
		map.free()


var _failures := 0
var _checks := 0
var _dir := "user://test_run_save_%d" % OS.get_process_id()
var _path := _dir + "/run.json"
var _temp := _path + ".tmp"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	DirAccess.make_dir_absolute(_dir)
	for test: Callable in [_test_build_round_trip, _test_reward_round_trip, _test_shuffles, _test_refused,
			_test_not_saveable, _test_write, _test_bad_files, _test_crash_during_write, _test_autosave_cards,
			_test_autosave_reward, _test_autosave_wave, _test_autosave_end, _test_pause, _test_demo]:
		RunSave.delete(_path)
		await test.call()
	RunSave.delete(_path)
	DirAccess.remove_absolute(_dir)
	_check(not DirAccess.dir_exists_absolute(_dir), "nothing is left behind in the test folder")
	if _failures == 0:
		print("Run save tests: all %d checks passed" % _checks)
	else:
		printerr("Run save tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _check_same(a: Dictionary, b: Dictionary, msg: String) -> void:
	for key: String in a:
		_check(a[key] == b[key], "%s: same %s (got %s, expected %s)" % [msg, key, b[key], a[key]])


## Has the id of a registered character, which a save needs.
func _character(passive: CharacterPassive = BusyPassive.new()) -> CharacterData:
	var c := CharacterData.new()
	c.id = &"placeholder"
	c.exclusive_cards = [&"wilt"]
	c.passive = passive
	return c


func _cards() -> Array[CardData]:
	return CharacterRegistry.get_character(&"placeholder").get_starter_cards()


## A game in its second build phase, in which everything that is saved has changed.
func _make_busy_game(path := "") -> Game:
	var g := Game.new(root, _character(), path)
	g.start(_cards())
	_check(g.play(&"jellybean_shooter", CELL), "setup: a tower")
	_check(g.play(&"cotton_candy_cloud", OTHER_CELL), "setup: another tower")
	g.to_reward()
	g.run.lives.lose(7)
	g.run.finish_reward()
	_check(g.play(&"sour_coating", g.placer.get_tower_at(CELL)), "setup: an upgrade")
	_check(g.play(&"fizzy_pop", g.placer.get_tower_at(CELL)), "setup: another upgrade")
	_check(g.play(&"extra_fluff", g.placer.get_tower_at(OTHER_CELL)), "setup: a slow upgrade")
	_check(g.play(&"wilt", g.run.upcoming_wave), "setup: sabotage")
	_check(g.play(&"brain_freeze", g.run.upcoming_wave), "setup: sabotage that exhausts")
	_check(g.play(&"sugar_rush", null), "setup: Sugar")
	return g


# --- The dictionary ---

func _test_build_round_trip() -> void:
	var g := _make_busy_game()
	var expected := g.state()
	_check(g.run.wave_number == 2 and g.deck.exhaust_pile.size() == 2 and g.deck.discard_pile.size() > 0
			and not g.deck.hand.is_empty() and not g.run.seen_enemies.is_empty()
			and g.run.upcoming_wave.health_multiplier < 0.6, "the run to save has something in every part")
	RunSave.write(RunSave.make(g.context, g.character), _path)
	var saved := RunSave.read(_path)
	_check(saved["character"] == "placeholder", "the character is saved")

	var h := Game.new(root, _character())
	_check(RunSave.restore(saved, h.context, h.character), "a new game takes the save")
	_check_same(expected, h.state(), "build phase")
	_check(h.placer.get_tower_at(CELL).damage == h.placer.get_tower_at(CELL).data.damage * 2.0 * 1.5,
			"the tower has the passive's bonus and its upgrade")
	_check(h.run.lives.current == 18 and h.run.lives.max_lives == 25, "the lives are right")

	# Both must also go on in the same way.
	for game: Game in [g, h]:
		game.to_reward()
		game.screen.select(game.screen.offer[0])
		game.screen.take_selected()
	_check_same(g.state(), h.state(), "a round later")

	# Restoring over a run in progress must leave nothing of it.
	h.play(&"jellybean_shooter", Vector2i(0, 0))
	_check(RunSave.restore(saved, h.context, h.character), "a game in progress takes the save")
	_check_same(expected, h.state(), "over a run in progress")
	g.free_all()
	h.free_all()


func _test_reward_round_trip() -> void:
	var g := _make_busy_game()
	g.to_reward()
	var expected := g.state()
	_check(expected["offer"].size() == 3, "there is an offer")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(RunSave.make(g.context, g.character)))
	var h := Game.new(root, _character())
	_check(RunSave.restore(saved, h.context, h.character), "a save from the reward phase loads")
	_check(h.run.phase == Phase.REWARD and h.screen.visible, "the reward screen is open")
	_check_same(expected, h.state(), "reward phase")
	g.free_all()
	h.free_all()


## The generator's state is saved, so loading can't be used to get other cards.
func _test_shuffles() -> void:
	var g := Game.new(root, _character())
	g.start(_cards())
	var saved := RunSave.make(g.context, g.character)
	var hands: Array = []
	for i in 2:
		var h := Game.new(root, _character())
		RunSave.restore(saved, h.context, h.character)
		var drawn: Array = []
		for turn in 6: # Ten cards, so this shuffles several times.
			h.deck.start_turn()
			drawn.append(h.deck.to_dict()["hand"])
		hands.append(drawn)
		h.free_all()
	var original: Array = []
	for turn in 6:
		g.deck.start_turn()
		original.append(g.deck.to_dict()["hand"])
	_check(hands[0] == original and hands[1] == original, "later shuffles are the same after every load")
	g.free_all()


func _test_refused() -> void:
	var g := _make_busy_game()
	var good: Dictionary = JSON.parse_string(JSON.stringify(RunSave.make(g.context, g.character)))
	var h := Game.new(root, _character())
	h.start(_cards())
	h.play(&"jellybean_shooter", OTHER_CELL)
	var before := h.state()
	# Path in the save -> bad value. Null removes the key.
	var changes: Array[Array] = [
		[["version"], null], [["version"], 0], [["version"], 2], [["version"], "1"],
		[["character"], null], [["character"], "nobody"], [["character"], 5], [["map"], "elsewhere"], [["map"], null],
		[["run"], null], [["run"], []], [["deck"], null], [["sugar"], "3"], [["towers"], null], [["towers"], {}],
		[["run", "phase"], "wave"], [["run", "wave_number"], 11], [["run", "lives"], null],
		[["run", "upcoming_wave"], {}],
		[["deck", "hand"], ["no_such_card"]], [["deck", "rng_state"], null], [["sugar", "current"], -1],
		[["towers"], [{"x": 0, "y": 0, "id": "no_such_tower"}]],
		[["towers"], [{"x": 50, "y": 0, "id": "jellybean_shooter"}]],
		[["towers"], [{"x": 0, "y": 0, "id": "jellybean_shooter", "upgrades": ["wilt"]}]],
	]
	for change in changes:
		var bad := good.duplicate(true)
		var keys: Array = change[0]
		var parent: Dictionary = bad if keys.size() == 1 else bad[keys[0]]
		if change[1] == null:
			parent.erase(keys[-1])
		else:
			parent[keys[-1]] = change[1]
		_check(not RunSave.restore(bad, h.context, h.character), "refused: %s" % [change])
		_check(h.state() == before, "nothing changed: %s" % [change])
	_check(not RunSave.restore({}, h.context, h.character) and h.state() == before, "an empty save is refused")
	var other := _character()
	other.id = &"someone_else"
	_check(not RunSave.restore(good, h.context, other) and h.state() == before, "another character's save is refused")
	_check(RunSave.restore(good, h.context, h.character), "the unchanged save is fine")
	_check(RunSave.get_character({}) == null and RunSave.get_character({"character": 5}) == null,
			"no character in a bad save")
	_check(RunSave.get_character(good).id == &"placeholder", "the character is found")
	g.free_all()
	h.free_all()


func _test_not_saveable() -> void:
	var g := Game.new(root, _character())
	_check(RunSave.make(g.context, g.character).is_empty(), "nothing to save before a run")
	g.start(_cards())
	g.run.end_build_phase()
	_check(RunSave.make(g.context, g.character).is_empty(), "nothing to save in a wave")
	g.run.lives.lose(99)
	_check(RunSave.make(g.context, g.character).is_empty(), "nothing to save after the run")
	g.free_all()


# --- The file ---

func _put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _fake(mark: String) -> Dictionary:
	return {"version": RunSave.FORMAT_VERSION, "character": "placeholder", "map": mark,
			"run": {}, "deck": {}, "sugar": {}, "towers": []}


func _read_mark() -> String:
	return RunSave.read(_path).get("map", "none")


func _test_write() -> void:
	_check(RunSave.read(_path).is_empty(), "no file: no save")
	_check(RunSave.write(_fake("a"), _path) and _read_mark() == "a", "a save can be read back")
	_check(RunSave.write(_fake("b"), _path) and _read_mark() == "b", "a second one replaces it")
	_check(not FileAccess.file_exists(_temp), "no temporary file is left")
	var value := 0.8 * 0.8 * 0.7
	var precise := _fake("c")
	precise["run"] = {"x": value}
	RunSave.write(precise, _path)
	_check(RunSave.read(_path)["run"]["x"] == value, "numbers keep their full precision")
	RunSave.delete(_path)
	_check(not FileAccess.file_exists(_path) and RunSave.read(_path).is_empty(), "deleted")
	RunSave.delete(_path)
	_check(not RunSave.write(_fake("a"), _dir + "/missing/run.json"), "a failed write is reported")


func _test_bad_files() -> void:
	var good := JSON.stringify(_fake("a"))
	var old := _fake("a")
	old["version"] = 0
	for text: String in ["", "garbage", "[]", "5", "null", good.left(good.length() / 2), JSON.stringify(old)]:
		_put(_path, text)
		_check(RunSave.read(_path).is_empty(), "not used: '%s'" % text)
		_check(RunSave.write(_fake("b"), _path) and _read_mark() == "b", "and it can be replaced")


## What a crash can leave behind at each step of write() and delete().
func _test_crash_during_write() -> void:
	var new_text := JSON.stringify(_fake("new"))
	RunSave.write(_fake("old"), _path)
	_put(_temp, new_text.left(40))
	_check(_read_mark() == "old", "crash while writing: the old save counts")
	_put(_temp, new_text)
	_check(_read_mark() == "old", "crash before renaming: the old save counts")
	DirAccess.remove_absolute(_path)
	_check(_read_mark() == "new", "crash halfway through renaming: the new save is found")
	_check(RunSave.write(_fake("next"), _path) and _read_mark() == "next", "and saving goes on")
	_put(_temp, new_text)
	RunSave.delete(_path)
	_check(_read_mark() == "none" and not FileAccess.file_exists(_temp), "deleting takes both files")
	_put(_temp, new_text.left(40))
	_check(_read_mark() == "none", "crash during the first save: no save")

	# If the new file can't be written, the old one must stay.
	RunSave.delete(_path)
	RunSave.write(_fake("old"), _path)
	DirAccess.make_dir_absolute(_temp)
	_check(not RunSave.write(_fake("new"), _path) and _read_mark() == "old", "a failed write keeps the old save")
	DirAccess.remove_absolute(_temp)


# --- When it saves ---

## Loads the file into a new game, as a relaunch would, and returns that.
func _relaunch() -> Game:
	var g := Game.new(root, _character())
	_check(RunSave.restore(RunSave.read(_path), g.context, g.character), "relaunch: the save loads")
	return g


func _test_autosave_cards() -> void:
	var g := Game.new(root, _character(), _path)
	g.start(_cards())
	await process_frame
	var h := _relaunch()
	_check_same(g.state(), h.state(), "start of the build phase")
	h.free_all()

	# Through HandSelection: it emits card_played while the card is still in the hand.
	var hand := g.deck.hand
	hand.append(g.deck.add_card(CardRegistry.get_card(&"jellybean_shooter")))
	g.deck.discard_pile.clear()
	var size := hand.size()
	g.hand.tap_card(hand[-1])
	g.hand.tap_cell(CELL)
	_check(hand.size() == size - 1 and g.placer.get_towers().size() == 1, "the card is played")
	await process_frame
	h = _relaunch()
	_check(h.deck.hand.size() == size - 1 and h.placer.get_towers().size() == 1 and h.sugar.current == g.sugar.current,
			"after a card: it is on the map, paid for and out of the hand")
	_check_same(g.state(), h.state(), "after a card")
	h.free_all()
	g.free_all()


func _test_autosave_reward() -> void:
	var g := Game.new(root, _character(), _path)
	g.start(_cards())
	g.to_reward()
	await process_frame
	var h := _relaunch()
	_check_same(g.state(), h.state(), "on entering the reward phase")
	h.free_all()

	# Look at the file at the moment the card is in the deck but the phase is still REWARD.
	var seen: Array = []
	var look := func() -> void:
		seen.append([g.run.phase, RunSave.read(_path)["deck"]["discard_pile"].size()])
	g.deck.piles_changed.connect(look)
	var discarded := g.deck.discard_pile.size()
	g.screen.select(g.screen.offer[0])
	g.screen.take_selected()
	g.deck.piles_changed.disconnect(look)
	_check(seen[0] == [Phase.REWARD, discarded], "the card isn't saved before the phase changes (got %s)" % [seen])
	await process_frame
	h = _relaunch()
	_check(h.run.phase == Phase.BUILD and h.run.wave_number == 2 and not h.screen.is_open(),
			"after taking a card there is no second offer")
	_check_same(g.state(), h.state(), "after taking a card")
	h.free_all()
	g.free_all()


func _test_autosave_wave() -> void:
	var g := _make_busy_game(_path)
	await process_frame
	var before := g.state()
	g.run.end_build_phase()
	g.run.lives.lose(3)
	await process_frame
	g.autosave.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var h := _relaunch()
	_check_same(before, h.state(), "closed during a wave: back to the build phase before it")
	h.free_all()
	g.free_all()


func _test_autosave_end() -> void:
	for last: Phase in [Phase.LOST, Phase.WON]:
		var label: String = Phase.find_key(last)
		var g := Game.new(root, _character(), _path)
		g.run.total_waves = 1
		g.start(_cards())
		await process_frame
		_check(FileAccess.file_exists(_path), label + ": saved during the run")
		g.run.end_build_phase()
		if last == Phase.LOST:
			g.run.lives.lose(99)
		else:
			g.run.skip_wave()
		_check(g.run.phase == last and not FileAccess.file_exists(_path), label + ": the save is gone at once")
		await process_frame
		g.autosave.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		_check(not FileAccess.file_exists(_path), label + ": and doesn't come back")
		g.free_all()

	# Lost in the same frame as a card was played, so a save is still waiting.
	var g := Game.new(root, _character(), _path)
	g.start(_cards())
	g.play(&"jellybean_shooter", CELL)
	g.run.lives.lose(99)
	await process_frame
	_check(not FileAccess.file_exists(_path), "a waiting save doesn't bring a lost run back")
	g.start(_cards())
	await process_frame
	var h := _relaunch()
	_check(h.run.wave_number == 1 and h.placer.get_towers().is_empty(), "a new run is saved instead")
	h.free_all()
	g.free_all()


func _test_pause() -> void:
	var g := Game.new(root, _character(), _path)
	g.start(_cards())
	await process_frame
	for what: int in [Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_FOCUS_OUT]:
		g.run.lives.lose(1) # Not from a card, so nothing else saves it.
		root.propagate_notification(what)
		_check(int(RunSave.read(_path)["run"]["lives"]["current"]) == g.run.lives.current,
				"notification %d saves at once" % what)
	g.free_all()
	var idle := RunAutosave.new()
	idle.notification(Node.NOTIFICATION_APPLICATION_PAUSED) # Not set up: must not fail.
	idle.free()


# --- The hand demo ---

func _open_demo(path: String) -> Node:
	var demo: Node = DemoScene.instantiate()
	if path != "":
		demo.set("save_path", path)
	root.add_child(demo)
	await process_frame
	await process_frame
	return demo


func _demo_state(demo: Node) -> Array:
	var placer: TowerPlacer = demo.get_node("Map/TowerPlacer")
	return [(demo.get_node("RunController") as RunController).to_dict(), demo.get("_deck").to_dict(),
			demo.get("_sugar").to_dict(), placer.get_placements()]


func _press_new_run(demo: Node) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_N
	key.pressed = true
	demo.call("_unhandled_key_input", key)


func _test_demo() -> void:
	var demo := await _open_demo("")
	_check(demo.get("save_path") == "", "demo: tests don't touch the player's save")
	demo.free()

	demo = await _open_demo(_path)
	var run: RunController = demo.get_node("RunController")
	var hand: HandSelection = demo.get_node("Hud/HandView").get("_selection")
	var deck: Deck = demo.get("_deck")
	var added := deck.add_card(CardRegistry.get_card(&"jellybean_shooter"))
	deck.discard_pile.erase(added)
	deck.hand.append(added)
	hand.tap_card(added)
	hand.tap_cell(hand.get_target_cells()[0])
	await process_frame
	var state := _demo_state(demo)
	_check(state[3].size() == 1, "demo: a tower is placed")
	demo.free()
	demo = await _open_demo(_path)
	_check(_demo_state(demo) == state, "demo: resumes the build phase, with nothing drawn or refilled")

	# Closed during a real wave, with enemies on the map.
	run = demo.get_node("RunController")
	run.end_build_phase()
	await create_timer(1.0).timeout
	demo.free()
	demo = await _open_demo(_path)
	_check(_demo_state(demo) == state, "demo: closed during a wave, resumes before it")

	run = demo.get_node("RunController")
	run.end_build_phase()
	run.skip_wave()
	await process_frame
	var screen: RewardScreen = demo.get_node("Hud/RewardScreen")
	var offer := screen.offer.duplicate()
	demo.free()
	demo = await _open_demo(_path)
	screen = demo.get_node("Hud/RewardScreen")
	_check(screen.visible and screen.offer == offer and offer.size() == 3, "demo: resumes with the same offer")

	# A new run, from the reward phase and from a running wave.
	for phase: String in ["reward", "wave"]:
		run = demo.get_node("RunController")
		var old_seed := run.run_seed
		_press_new_run(demo)
		await process_frame
		await process_frame
		_check(run.phase == Phase.BUILD and run.wave_number == 1 and run.run_seed != old_seed
				and _demo_state(demo)[3].is_empty(), "demo: N starts over in the %s phase" % phase)
		_check(int(RunSave.read(_path)["run"]["run_seed"]) == run.run_seed, "demo: and replaces the save")
		run.end_build_phase()
		await create_timer(0.5).timeout

	run.lives.lose(99)
	_check(run.phase == Phase.LOST and not FileAccess.file_exists(_path), "demo: a lost run has no save")
	(demo.get_node("Hud/Bar/NextButton") as Button).pressed.emit()
	await process_frame
	_check(run.phase == Phase.BUILD and FileAccess.file_exists(_path), "demo: the New run button starts a saved run")
	demo.free()

	_put(_path, "garbage")
	demo = await _open_demo(_path)
	run = demo.get_node("RunController")
	_check(run.phase == Phase.BUILD and run.wave_number == 1, "demo: a corrupt save gives a new run")
	# Good on the outside, so only restore() finds out.
	RunSave.write(_fake(""), _path)
	demo.free()
	demo = await _open_demo(_path)
	run = demo.get_node("RunController")
	_check(run.phase == Phase.BUILD and run.wave_number == 1 and not RunSave.read(_path)["run"].is_empty(),
			"demo: so does an unusable one, which is replaced")
	demo.free()
