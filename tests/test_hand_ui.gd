extends SceneTree
## Headless tests for HandSelection, HandView and CardTargetOverlay (T32, T48, T49).
## Run from the project root:
##   godot --headless --script res://tests/test_hand_ui.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const HudScene := preload("res://scenes/ui/hud.tscn")
const HandScene := preload("res://scenes/ui/hand_view.tscn")
const StartScene := preload("res://scenes/ui/start_wave_button.tscn")
const DemoScene := preload("res://scenes/debug/hand_demo.tscn")

const FREE := Vector2i(2, 2)
const FREE_2 := Vector2i(3, 2)
const PATH := Vector2i(1, 0)
const OUTSIDE := Vector2i(-1, 0)


class NoTargetEffect extends CardEffect:
	var applied := 0

	func get_target_kind() -> TargetKind:
		return TargetKind.NONE

	func get_target_problem(_target: Variant, _context: CardContext) -> String:
		return ""

	func apply(_target: Variant, _context: CardContext) -> void:
		applied += 1

	func get_text_values() -> Dictionary[String, String]:
		return {}

	func validate() -> PackedStringArray:
		return []


class FakeSpawner extends WaveSpawner:
	func start_wave(_wave: WaveData) -> bool:
		return true

	func stop_wave() -> Dictionary:
		return {}


class SafeCamera extends MapCamera:
	# The test phone: 2410x1080 units with a 172 px cutout on the left.
	var safe := Rect2(172, 0, 2238, 1080)

	func get_safe_rect() -> Rect2:
		return safe


var _failures := 0
var _checks := 0
var _map: Map
var _placer: TowerPlacer
var _run_ctl: RunController
var _spawner: FakeSpawner
var _sugar: Sugar
var _deck: Deck
var _player: CardPlayer
var _sel: HandSelection
var _refusals: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for test: Callable in [_test_select, _test_play_cell, _test_refused_cell, _test_play_tower,
			_test_confirm_wave, _test_confirm_none, _test_exhaust, _test_equal_cards, _test_unplayable,
			_test_selection_dropped, _test_listener_sees_no_selection,
			_test_snap_cell, _test_snap_nearest, _test_snap_tower, _test_snap_not_across_path]:
		_set_up()
		test.call()
		_run_ctl.free()
		_spawner.free()
		_map.free()
	_test_card_rects()
	await _test_fold_rules()
	await _test_card_names()
	await _test_safe_area()
	await _test_fold_layout()
	await _test_demo()
	if _failures == 0:
		print("Hand UI tests: all %d checks passed" % _checks)
	else:
		printerr("Hand UI tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## A 5x4 map with one path cell, and a run in its first build phase.
func _set_up() -> void:
	_map = Map.new()
	_map.grid = GridModel.new(5, 4, 100.0)
	_map.grid.set_cell_state(PATH, GridModel.CellState.PATH)
	_placer = TowerPlacer.new()
	_map.add_child(_placer)
	root.add_child(_map)
	_spawner = FakeSpawner.new()
	_run_ctl = RunController.new()
	_run_ctl.spawner = _spawner
	_run_ctl.start_run(1)
	_sugar = Sugar.new(3)
	_deck = Deck.new()
	_player = CardPlayer.new(CardContext.new(_run_ctl, _placer, _sugar))
	_sel = HandSelection.new(_deck, _player)
	_refusals = []
	_sel.refused.connect(func(text: String) -> void: _refusals.append(text))


func _deal(cards: Array[CardData]) -> void:
	_deck.setup(cards, 1)
	_deck.start_turn()


func _shooter() -> CardData:
	return CardRegistry.get_card(&"jellybean_shooter")


func _coating() -> CardData:
	return CardRegistry.get_card(&"sour_coating")


func _wilt() -> CardData:
	return CardRegistry.get_card(&"wilt")


## The first card in hand with this data.
func _in_hand(deck: Deck, data: CardData) -> CardInstance:
	for card in deck.hand:
		if card.data == data:
			return card
	return null


# --- HandSelection ---

func _test_select() -> void:
	_deal([_shooter(), _shooter(), _wilt()])
	var a := _deck.hand[0]
	var b := _deck.hand[1]
	_check(_sel.get_valid_targets().is_empty(), "nothing to highlight without a selection")
	_sel.tap_card(a)
	_check(_sel.selected == a, "tap selects")
	_sel.tap_card(b)
	_check(_sel.selected == b, "tapping another card moves the selection")
	_sel.tap_card(b)
	_check(_sel.selected == null, "tapping it again cancels")
	_sel.tap_card(CardInstance.new(_shooter(), 99))
	_check(_sel.selected == null, "a card that isn't in hand can't be selected")
	_check(_deck.hand.size() == 3 and _sugar.current == 3, "selecting costs nothing")


func _test_play_cell() -> void:
	_deal([_shooter(), _shooter()])
	var card := _deck.hand[0]
	_sel.tap_cell(FREE)
	_check(_placer.get_towers().is_empty(), "no card selected: a tap plays nothing")
	_sel.tap_card(card)
	var targets := _sel.get_valid_targets()
	_check(targets.has(FREE) and not targets.has(PATH), "free cells are targets, the path isn't")
	_sel.tap_cell(FREE)
	_check(_placer.get_tower_at(FREE) != null, "the tower was placed")
	_check(_deck.discard_pile == [card] and _deck.hand.size() == 1, "the played card was discarded")
	_check(_sugar.current == 2, "it was paid for once")
	_check(_sel.selected == null, "nothing selected after playing")
	_sel.tap_cell(FREE_2)
	_check(_placer.get_towers().size() == 1, "another tap doesn't play it again")


func _test_refused_cell() -> void:
	_deal([_shooter()])
	var card := _deck.hand[0]
	_sel.tap_card(card)
	_sel.tap_cell(PATH)
	_check(_refusals == [_player.check(card.data, PATH).text], "refused with CardPlayer's reason")
	_check(_sel.selected == card, "a refused cell keeps the card selected")
	_sel.tap_cell(OUTSIDE)
	_check(_sel.selected == null and _refusals.size() == 1, "a tap outside the grid cancels silently")
	_check(_deck.hand == [card] and _sugar.current == 3, "nothing was played")


func _test_play_tower() -> void:
	_deal([_coating()])
	var card := _deck.hand[0]
	_sel.tap_card(card)
	_check(_sel.selected == null and _refusals == [_player.check_card(card.data).text],
			"an upgrade without towers is refused")
	var tower := _placer.place(FREE, TowerRegistry.get_tower(&"jellybean_shooter"))
	var damage := tower.damage
	_sel.tap_card(card)
	_check(_sel.get_valid_targets() == [tower], "the tower is the target")
	_sel.tap_cell(FREE_2)
	_check(_sel.selected == null, "a cell without a tower cancels")
	_sel.tap_card(card)
	_sel.tap_cell(FREE)
	_check(tower.damage > damage and _deck.discard_pile == [card], "the upgrade was played")


func _test_confirm_wave() -> void:
	_deal([_wilt()])
	var card := _deck.hand[0]
	var wave := _run_ctl.upcoming_wave
	_check(not _sel.needs_confirm(), "no confirm without a selection")
	_sel.tap_card(card)
	_check(_sel.needs_confirm(), "a wave card needs confirming")
	_sel.tap_card(card)
	_check(wave.health_multiplier == 1.0 and _sel.selected == null, "a second tap cancels")
	_sel.tap_card(card)
	_sel.tap_cell(FREE)
	_check(wave.health_multiplier == 1.0 and _sel.selected == null, "a tap on the map cancels")
	_sel.confirm()
	_check(wave.health_multiplier == 1.0, "confirm does nothing without a selection")
	_sel.tap_card(card)
	_sel.confirm()
	_check(is_equal_approx(wave.health_multiplier, 0.8), "confirm plays it")
	_check(_deck.discard_pile == [card] and _sugar.current == 1, "discarded and paid for")


func _test_confirm_none() -> void:
	var data := CardData.new()
	var effect := NoTargetEffect.new()
	data.effect = effect
	_deal([data, _shooter()])
	_sel.tap_card(_in_hand(_deck, _shooter()))
	_sel.confirm()
	_check(_sel.selected != null and _placer.get_towers().is_empty(), "confirm doesn't play a cell card")
	_sel.tap_card(_in_hand(_deck, data))
	_check(_sel.needs_confirm(), "a card without a target needs confirming")
	_sel.confirm()
	_check(effect.applied == 1 and _deck.discard_pile.size() == 1, "played once")


func _test_exhaust() -> void:
	var data: CardData = _wilt().duplicate()
	data.exhausts = true
	_deal([data])
	var card := _deck.hand[0]
	_sel.tap_card(card)
	_sel.confirm()
	_check(_deck.exhaust_pile == [card] and _deck.discard_pile.is_empty(), "exhausted, not discarded")


func _test_equal_cards() -> void:
	_deal([_shooter(), _shooter(), _shooter()])
	var middle := _deck.hand[1]
	_sel.tap_card(middle)
	_sel.tap_cell(FREE)
	_check(_deck.discard_pile == [middle], "of equal cards, the tapped one is played")


func _test_unplayable() -> void:
	_deal([_shooter(), _wilt()])
	var shooter := _in_hand(_deck, _shooter())
	var wilt := _in_hand(_deck, _wilt())
	_sugar.spend(2)
	_sel.tap_card(shooter)
	_sel.tap_card(wilt)
	_check(_refusals == ["Not enough Sugar"], "too expensive: the reason is shown")
	_check(_sel.selected == null, "the previous selection is gone")
	_run_ctl.end_build_phase()
	_sel.tap_card(shooter)
	_check(_refusals.size() == 2 and _refusals[1] == _player.check_card(shooter.data).text
			and _sel.selected == null, "wrong phase: refused")


func _test_selection_dropped() -> void:
	_deal([_shooter()])
	var card := _deck.hand[0]
	_sel.tap_card(card)
	_sugar.spend(3)
	_check(_sel.selected == null, "dropped when it can't be paid for any more")
	_sugar.refill()
	_sel.tap_card(card)
	_deck.end_turn()
	_check(_sel.selected == null, "dropped when it leaves the hand")
	_deck.start_turn()
	_sel.tap_card(card)
	_check(_sel.selected == card, "selectable again")
	_run_ctl.end_build_phase()
	_check(_sel.selected == null, "dropped when the build phase ends")
	_check(_refusals.is_empty(), "dropping it shows no reason")


func _test_listener_sees_no_selection() -> void:
	_deal([_shooter()])
	var seen: Array = []
	_placer.tower_placed.connect(func(_tower: Tower, _cell: Vector2i) -> void:
			seen.append(_sel.selected)
			_sel.tap_cell(FREE_2))
	_sel.tap_card(_deck.hand[0])
	_sel.tap_cell(FREE)
	_check(seen == [null] and _placer.get_towers().size() == 1, "a tap while playing can't play it twice")


# --- Snapping (T48). Cells are 100 units, so SNAP_RADIUS is 35. ---

func _test_snap_cell() -> void:
	_deal([_shooter(), _shooter(), _shooter(), _wilt()])
	_sel.tap_map(Vector2(250, 250))
	_check(_placer.get_towers().is_empty(), "snap: nothing without a card")
	# The path cell PATH covers (100, 0) to (200, 100).
	var card := _in_hand(_deck, _shooter())
	_sel.tap_card(card)
	_sel.tap_map(Vector2(150, 50))
	_check(_sel.selected == card and _refusals.size() == 1, "snap: the middle of the path is refused as before")
	_sel.tap_map(Vector2(150, 64))
	_check(_sel.selected == card and _refusals.size() == 2, "snap: just outside the radius too")
	_sel.tap_map(Vector2(150, 66))
	_check(_placer.get_tower_at(Vector2i(1, 1)) != null and _refusals.size() == 2, "snap: inside it, the cell below")
	_check(_deck.discard_pile == [card] and _sugar.current == 2, "snap: played and paid for once")
	_sel.tap_card(_in_hand(_deck, _shooter()))
	_sel.tap_map(Vector2(-34, 250))
	_check(_placer.get_tower_at(Vector2i(0, 2)) != null, "snap: just outside the grid")
	_sugar.refill()
	_sel.tap_card(_in_hand(_deck, _shooter()))
	_sel.tap_map(Vector2(-36, 250))
	_check(_sel.selected == null and _placer.get_towers().size() == 2, "snap: further outside cancels")
	_sel.tap_card(_in_hand(_deck, _wilt()))
	_sel.tap_map(Vector2(150, 66))
	_check(_sel.selected == null and _deck.hand.size() == 2, "snap: not for a card without map targets")


func _test_snap_nearest() -> void:
	_deal([_shooter(), _shooter(), _shooter()])
	# A valid cell is never left for another, however near.
	_sel.tap_card(_deck.hand[0])
	_sel.tap_map(Vector2(299, 299))
	_check(_placer.get_tower_at(FREE) != null, "snap: a tap on a valid cell stays there")
	# In the corner of the path cell, 20 from the left neighbour and 10 from the one below.
	_sel.tap_card(_deck.hand[0])
	_sel.tap_map(Vector2(120, 90))
	_check(_placer.get_tower_at(Vector2i(1, 1)) != null, "snap: the nearest of two")
	_sel.tap_card(_deck.hand[0])
	_sel.tap_map(Vector2(120, 90))
	_check(_placer.get_tower_at(Vector2i(0, 0)) != null, "snap: then the next, now that one is taken")


func _test_snap_tower() -> void:
	_deal([_coating(), _coating()])
	var tower := _placer.place(FREE, TowerRegistry.get_tower(&"jellybean_shooter"))
	_sel.tap_card(_deck.hand[0])
	_sel.tap_map(Vector2(334, 250))
	_check(tower.upgrades.size() == 1, "snap: a tap beside the tower upgrades it")
	_sel.tap_card(_deck.hand[0])
	_sel.tap_map(Vector2(336, 250))
	_check(tower.upgrades.size() == 1 and _sel.selected == null, "snap: further away cancels as before")
	_sel.tap_card(_deck.hand[0])
	_sel.tap_map(Vector2(330, 330))
	_check(tower.upgrades.size() == 1 and _sel.selected == null, "snap: the radius is round")


func _test_snap_not_across_path() -> void:
	# A path column at x = 2, and the whole of the right side taken away.
	for y in 4:
		_map.grid.set_cell_state(Vector2i(2, y), GridModel.CellState.PATH)
		for x: int in [3, 4]:
			_map.grid.set_cell_state(Vector2i(x, y), GridModel.CellState.BLOCKED)
	_deal([_shooter()])
	_sel.tap_card(_deck.hand[0])
	var wrong := 0
	for x in range(236, 500, 4):
		_sel.tap_map(Vector2(x, 150))
		if _sel.selected == null or not _placer.get_towers().is_empty():
			wrong += 1
	_check(wrong == 0, "snap: a tap on the far side of the path, or beyond, never crosses it")
	_sel.tap_map(Vector2(230, 150))
	_check(_placer.get_tower_at(Vector2i(1, 1)) != null, "snap: the near side works")


# --- Layout ---

func _test_card_rects() -> void:
	_check(HandView.get_card_rects(Rect2(0, 0, 1920, 1080), 0).is_empty(), "no cards, no rects")
	# The test phone: 172 px cutout on the left.
	for safe: Rect2 in [Rect2(172, 0, 2238, 1080), Rect2(172, 0, 1748, 1080)]:
		for count: int in [1, 5, Deck.MAX_HAND_SIZE]:
			var rects := HandView.get_card_rects(safe, count)
			var ok := rects.size() == count
			for i in count:
				ok = ok and safe.encloses(rects[i]) and rects[i].size.x >= 140.0 \
						and (i == 0 or rects[i].position.x > rects[i - 1].end.x)
			_check(ok, "%d cards fit in %s" % [count, safe])


## The whole name shows in a folded hand, at the card widths for 5 cards, and for 10
## on the phone and on 16:9 and 4:3.
func _test_card_names() -> void:
	for data in CardRegistry.get_all():
		var view: CardView = preload("res://scenes/ui/card_view.tscn").instantiate()
		view.setup(CardInstance.new(data, 0))
		root.add_child(view)
		var label: Label = view.get_node("Name")
		for width: float in [240.0, 210.0, 178.0]:
			view.size = Vector2(width, HandView.CARD_SIZE.y)
			await process_frame
			var lines := label.get_line_count()
			var word_width := 0.0
			for word in data.display_name.split(" "):
				word_width = maxf(word_width, label.get_theme_font("font").get_string_size(word,
						HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x)
			_check(label.get_visible_line_count() == lines and word_width <= label.size.x,
					"'%s' shows whole on a card %d wide (%d of %d lines)" % [
					data.display_name, width, label.get_visible_line_count(), lines])
			_check(view.size.x == width and label.position.y + label.size.y
					<= HandView.FOLDED_HEIGHT - HandView.LIFT, "'%s' is in the folded strip" % data.display_name)
		view.free()


func _test_safe_area() -> void:
	_set_up()
	root.size = Vector2i(2410, 1080)
	var camera := SafeCamera.new()
	camera.map = _map
	root.add_child(camera)
	var hand: HandView = preload("res://scenes/ui/hand_view.tscn").instantiate()
	root.add_child(hand)
	_deal([_wilt(), _shooter(), _coating(), _wilt(), _shooter()])
	hand.setup(_sel, camera)
	await process_frame
	_sel.tap_card(_in_hand(_deck, _wilt()))
	await _wait_for_fold()
	var safe := camera.get_safe_rect()
	var controls: Array[Control] = [hand.get_node("Message"), hand.get_node("Confirm")]
	for card in _deck.hand:
		controls.append(hand.get_card_view(card))
	for control in controls:
		_check(control.visible and safe.encloses(control.get_global_rect()),
				"%s is inside the safe area: %s" % [control.name, control.get_global_rect()])
	var background: Control = hand.get_node("Background")
	_check(background.get_global_rect().position.x == 0.0 and background.size.x == 2410.0,
			"the strip blocks taps across the whole width")
	hand.free()
	camera.free()
	_run_ctl.free()
	_spawner.free()
	_map.free()


func _wait_for_fold() -> void:
	await create_timer(maxf(HandView.FOLD_SECONDS, HandView.SHIELD_SECONDS) + 0.1).timeout


## When the hand is raised (T49), without waiting for the movement.
func _test_fold_rules() -> void:
	_set_up()
	var camera := SafeCamera.new()
	camera.map = _map
	root.add_child(camera)
	var selector := CellSelector.new()
	_map.add_child(selector)
	var hand: HandView = HandScene.instantiate()
	root.add_child(hand)
	DeckRunLink.link(_deck, _run_ctl)
	var no_target := CardData.new()
	no_target.effect = NoTargetEffect.new()
	_deal([_shooter(), _wilt(), _coating(), no_target])
	hand.setup(_sel, camera, selector)
	var fit := camera.current_fit
	_check(hand.raised, "rules: raised by default")

	_sel.tap_card(_in_hand(_deck, _shooter()))
	_check(_sel.selected != null and not hand.raised, "rules: folds for a cell card")
	_sel.tap_cell(PATH)
	_check(_sel.selected != null and not hand.raised, "rules: stays folded after a refused target")
	_sel.tap_card(_in_hand(_deck, _wilt()))
	_check(_sel.selected != null and hand.raised, "rules: rises on switching to a next-wave card")
	_sel.confirm()
	_check(hand.raised, "rules: still raised after playing it")
	_sel.tap_card(_deck.hand.filter(func(c: CardInstance) -> bool: return c.data == no_target)[0])
	_check(_sel.selected != null and hand.raised, "rules: raised for a card without a target")
	_sel.cancel()
	_check(hand.raised, "rules: and after cancelling it")
	_sugar.refill()
	_sel.tap_card(_in_hand(_deck, _shooter()))
	_sel.tap_cell(FREE)
	_check(_placer.get_tower_at(FREE) != null and hand.raised, "rules: rises after playing a tower")
	_sel.tap_card(_in_hand(_deck, _coating()))
	_check(_sel.selected != null and not hand.raised, "rules: folds for a tower card")
	_sel.tap_cell(FREE)
	_check(hand.raised, "rules: rises after playing an upgrade")

	# Inspecting. A tap on the hand ends it, whatever it hits.
	selector.select(FREE)
	_check(not hand.raised, "rules: folds while inspecting")
	await _wait_for_fold()
	selector.select(FREE_2)
	await process_frame
	_check(not hand.raised and not hand.get_node("Shield").visible,
			"rules: inspecting another cell doesn't move it, or block the next tap")
	(hand.get_node("Background") as Button).pressed.emit()
	_check(hand.raised and not selector.has_selection, "rules: a tap beside the cards ends that")
	selector.select(FREE)
	_sugar.spend(_sugar.current)
	var expensive := CardInstance.new(_shooter(), 99)
	_deck.hand.append(expensive)
	_deck.hand_changed.emit()
	_check(not hand.raised, "rules: a changed hand doesn't end it")
	hand.get_card_view(expensive).pressed.emit()
	_check(_sel.selected == null and hand.raised and not selector.has_selection,
			"rules: a tap on an unaffordable card does")

	# The wave, the reward, and the next build phase.
	_run_ctl.end_build_phase()
	_check(_run_ctl.phase == RunController.Phase.WAVE and not hand.raised, "rules: folded during a wave")
	selector.select(FREE)
	selector.deselect()
	await process_frame
	_check(not hand.raised, "rules: also after inspecting then")
	selector.select(FREE)
	_run_ctl.skip_wave()
	_check(_run_ctl.phase == RunController.Phase.REWARD and not hand.raised, "rules: folded during the reward")
	_run_ctl.finish_reward()
	_check(not _deck.hand.is_empty() and hand.raised and not selector.has_selection,
			"rules: the next hand comes up raised, even if a tower was being inspected")

	_deck.hand.clear()
	_deck.hand_changed.emit()
	_check(not hand.raised, "rules: an empty hand folds")
	_check(camera.current_fit == fit, "rules: the map never moved")
	hand.free()
	camera.free()
	_run_ctl.free()
	_spawner.free()
	_map.free()


## The whole UI on the real map: what shows, what is covered, and that folding
## and raising moves nothing else. Raised by default (T49).
func _test_fold_layout() -> void:
	# Desktop, the test phone, the phone turned around, 4:3. Then the units per cell,
	# and whether the raised hand is clear of the map.
	var cases: Array[Array] = [
		[Vector2i(1920, 1080), Rect2(0, 0, 1920, 1080), 92.5, false],
		[Vector2i(2410, 1080), Rect2(172, 0, 2238, 1080), 112.375, false],
		[Vector2i(2410, 1080), Rect2(0, 0, 2238, 1080), 112.375, false],
		[Vector2i(1920, 1440), Rect2(0, 0, 1920, 1440), 92.5, true],
	]
	for case in cases:
		var label := "fold %s" % [case.slice(0, 2)]
		var safe: Rect2 = case[1]
		root.size = case[0]
		_set_up()
		var data: MapData = load("res://data/maps/meadow.tres")
		_map.grid = data.create_grid()
		var camera := SafeCamera.new()
		camera.safe = safe
		camera.map = _map
		root.add_child(camera)
		var layer := CanvasLayer.new()
		root.add_child(layer)
		var hand: HandView = HandScene.instantiate()
		var start: StartWaveButton = StartScene.instantiate()
		var hud: Hud = HudScene.instantiate()
		for control: Control in [hud, start, hand]:
			layer.add_child(control)
		var cards := CardRegistry.get_all().filter(
				func(data_: CardData) -> bool: return data_.id not in [&"wilt", &"sour_coating", &"jellybean_shooter"])
		cards.resize(Deck.MAX_HAND_SIZE - 3)
		cards.append_array([_wilt(), _coating(), _shooter()])
		_deck.setup(cards, 1)
		_deck.draw(Deck.MAX_HAND_SIZE)
		var selector := CellSelector.new()
		_map.add_child(selector)
		hand.setup(_sel, camera, selector)
		start.setup(_run_ctl, camera)
		hud.setup(_run_ctl, _sugar, camera)
		await _wait_for_fold()

		var fit := camera.current_fit
		var grid_rect := fit.grid_screen_rect
		var refits := [0]
		camera.fitted.connect(func(_fit: MapCamera.Fit) -> void: refits[0] += 1)
		_check(absf(grid_rect.size.x / 16.0 - case[2]) < 0.01, "%s: %.2f units per cell" % [label, grid_rect.size.x / 16.0])
		var strip := Rect2(safe.position.x, safe.end.y - HandView.FOLDED_HEIGHT, safe.size.x, HandView.FOLDED_HEIGHT)
		_check(hand.raised, label + ": starts raised")
		for card in _deck.hand:
			_check(safe.encloses(hand.get_card_view(card).get_global_rect()), "%s: all of %s shows" % [label, card.data.id])
		_check(not strip.intersects(grid_rect), label + ": the folded strip is clear of the map")
		selector.select(FREE)
		_check(not hand.raised, label + ": folds while a cell is inspected")
		await _wait_for_fold()
		for card in _deck.hand:
			var view := hand.get_card_view(card)
			_check(strip.encloses(view.get_global_rect().intersection(safe)), label + ": only a strip of the card shows")
			for part: String in ["Cost", "Name"]:
				var text: Label = view.get_node(part)
				_check(strip.encloses(text.get_global_rect()), "%s: %s of %s shows" % [label, part, card.data.id])
				_check(text.get_visible_line_count() == text.get_line_count(),
						"%s: %s of %s fits" % [label, part, card.data.id])

		# Every rules text has room, and never covers anything.
		var message: Label = hand.get_node("Message")
		var message_rect := message.get_global_rect()
		_check(safe.encloses(message_rect) and not message_rect.intersects(grid_rect)
				and not message_rect.intersects(start.get_global_rect()), "%s: the text is clear: %s" % [label, message_rect])
		for data_ in CardRegistry.get_all():
			message.text = "%s\n%s" % [data_.get_rules_text(), HandView.HINTS[data_.get_target_kind()]]
			var lines := message.get_line_count() # First, because it is what updates the lines.
			_check(message.get_visible_line_count() == lines, "%s: all of %s's text shows (%d of %d lines)" % [
					label, data_.id, message.get_visible_line_count(), lines])

		var start_rect := start.get_global_rect()
		selector.deselect()
		await process_frame
		_check(hand.raised, label + ": and rises after that")
		_sel.tap_card(_in_hand(_deck, _wilt()))
		_check(_sel.selected != null and hand.raised, label + ": stays raised for a card without map targets")
		await _wait_for_fold()
		var raised_rect := Rect2(0.0, safe.end.y - HandView.RAISED_HEIGHT, case[0].x, HandView.RAISED_HEIGHT)
		_check(hand.get_card_view(_sel.selected).get_global_rect().end.y <= safe.end.y, label + ": the whole card shows")
		for control: Control in [start, hud.get_node("Column/Stats"), hud.get_node("Column/WavePreviewPanel")]:
			var rect := control.get_global_rect()
			_check(not rect.intersects(raised_rect) and not rect.intersects(hand.get_node("Confirm").get_global_rect()),
					"%s: %s is clear of the raised hand" % [label, control.name])
		_check(raised_rect.intersects(grid_rect) != case[3], label + ": the raised hand over the map")

		_sel.tap_card(_in_hand(_deck, _shooter()))
		_check(_sel.selected != null and not hand.raised, label + ": folds for a cell card")
		await _wait_for_fold()
		var top := hand.get_card_view(_sel.selected).get_global_rect().position.y
		_check(top >= grid_rect.end.y - 0.5, label + ": and even the lifted card is clear of the map")
		_sel.cancel()
		_check(hand.raised, label + ": cancelling raises it")

		# Wherever the tower is, the whole map is uncovered.
		_placer.place(Vector2i(8, 0), TowerRegistry.get_tower(&"jellybean_shooter"))
		_sel.tap_card(_in_hand(_deck, _coating()))
		_check(_sel.selected != null and not hand.raised, label + ": folds for a tower card")
		_sel.cancel()
		await _wait_for_fold()
		_check(refits[0] == 0 and camera.current_fit == fit, label + ": the map never moved")
		_check(start.get_global_rect() == start_rect, label + ": nor did Start wave")
		layer.free()
		camera.free()
		_run_ctl.free()
		_spawner.free()
		_map.free()


# --- The demo scene, with real input events ---

## One finger tap the way Android delivers it: Input also emits the emulated
## mouse events, because emulate_mouse_from_touch is on.
func _touch_tap(viewport_pos: Vector2) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = root.get_screen_transform() * viewport_pos
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame


func _click(viewport_pos: Vector2) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = root.get_screen_transform() * viewport_pos
		e.global_position = e.position
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame


func _test_demo() -> void:
	root.size = Vector2i(1920, 1080)
	var demo: Node = DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	for tap: Callable in [_touch_tap, _click]:
		await _test_demo_with(demo, tap, "touch" if tap == _touch_tap else "mouse")
	await _test_demo_info(demo)
	# The test phone's shape, where the raised hand covers a whole row of cells.
	root.size = Vector2i(2410, 1080)
	await process_frame
	await _test_demo_with(demo, _touch_tap, "phone")
	demo.free()


## The demo's debug texts: the piles and the selected tower (T33).
func _test_demo_info(demo: Node) -> void:
	var placer: TowerPlacer = demo.get_node("Map/TowerPlacer")
	var map: Map = demo.get_node("Map")
	var selector: CellSelector = demo.get_node("Map/CellSelector")
	var run: RunController = demo.get_node("RunController")
	var status: Label = demo.get_node("Hud/Bar/Status")
	var info: Label = demo.get("_tower_info")
	placer.clear()
	run.start_run(1)
	await process_frame
	await process_frame
	_check(status.text.begins_with("DEBUG") and status.text.contains("Draw "), "demo: the piles, marked as debug info")
	_check(not info.visible, "demo: no tower text without a selected tower")
	var start: Control = demo.get_node("Hud/StartWaveButton")
	var camera: MapCamera = demo.get_node("MapCamera")
	_check(status.get_global_rect().end.y <= start.get_global_rect().position.y, "demo: they end above Start wave")
	_check(status.get_global_rect().position.x >= camera.current_fit.grid_screen_rect.end.x,
			"demo: and stay right of the map")

	# Corners and centre, so that the text is moved to stay inside the map.
	var placed := 0
	var grid := map.grid
	var half := Vector2.ONE * grid.cell_size * 0.5
	var area := Rect2(grid.grid_to_world(Vector2i.ZERO) - half, Vector2(grid.width, grid.height) * grid.cell_size)
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(grid.width - 1, 0), Vector2i(0, grid.height - 1),
			Vector2i(grid.width - 1, grid.height - 1), Vector2i(5, 5)]:
		var tower := placer.place(cell, TowerRegistry.get_tower(&"jellybean_shooter"))
		if tower == null:
			continue
		placed += 1
		selector.select(cell)
		await process_frame
		await process_frame
		_check(info.visible and info.text.contains("No upgrades"), "demo: a plain tower at %s" % cell)
		var player := CardPlayer.new(CardContext.new(run, placer, Sugar.new(10)))
		player.play(_coating(), tower)
		player.play(_coating(), tower)
		await process_frame
		await process_frame
		_check(info.text.contains("+ Sour Coating x2") and info.text.contains(CardEffect.format_number(tower.damage)),
				"demo: its upgrades and damage")
		var rect := Rect2(info.position, info.size)
		_check(area.grow(0.5).encloses(rect) and not rect.has_point(tower.position),
				"demo: text at %s is on the map, beside the tower (%s)" % [cell, rect])
	_check(placed >= 3, "demo: several positions tried")
	selector.deselect()
	await process_frame
	var message: Control = demo.get_node("Hud/HandView/Message")
	_check(not message.get_global_rect().intersects(status.get_global_rect()), "demo: the piles are clear of the rules text")
	_check(not info.visible, "demo: the text goes with the selection")


func _test_demo_with(demo: Node, tap: Callable, label: String) -> void:
	var hand: HandView = demo.get_node("Hud/HandView")
	var camera: MapCamera = demo.get_node("MapCamera")
	var map: Map = demo.get_node("Map")
	var placer: TowerPlacer = demo.get_node("Map/TowerPlacer")
	var selector: CellSelector = demo.get_node("Map/CellSelector")
	var run: RunController = demo.get_node("RunController")
	var deck: Deck = demo.get("_deck")
	var sugar: Sugar = demo.get("_sugar")
	var sel: HandSelection = hand.get("_selection")
	var message: Label = hand.get_node("Message")
	var confirm: Button = hand.get_node("Confirm")

	placer.clear()
	deck.setup([_shooter(), _shooter(), _coating(), _wilt()], 1)
	run.start_run(1)
	await _wait_for_fold()

	# The middle of what shows of the card, folded or not.
	var view_center := func(card: CardInstance) -> Vector2:
		return hand.get_card_view(card).get_global_rect().intersection(root.get_visible_rect()).get_center()
	var cell_center := func(cell: Vector2i) -> Vector2:
		return root.get_canvas_transform() * map.to_global(map.grid.grid_to_world(cell))

	_check(camera.current_fit.grid_screen_rect.end.y <= 1080.0 - HandView.FOLDED_HEIGHT + 0.5,
			label + ": the map stays above the folded hand")
	_check(hand.raised, label + ": raised at first")
	var fit := camera.current_fit
	var shooter := _in_hand(deck, _shooter())
	var view := hand.get_card_view(shooter)
	var rest_y := view.position.y

	await tap.call(view_center.call(shooter))
	_check(sel.selected == shooter, label + ": one tap selects the card (not handled twice)")
	_check(view.position.y == rest_y - HandView.LIFT, label + ": the selected card is lifted")
	_check(not hand.raised, label + ": the hand folds for a cell card")
	_check(not selector.has_selection and placer.get_towers().is_empty(),
			label + ": the tap didn't reach the map")
	await _wait_for_fold()
	await tap.call(view_center.call(shooter))
	_check(sel.selected == null and view.position.y == rest_y, label + ": a second tap cancels")
	_check(hand.raised, label + ": and raises the hand")
	await _wait_for_fold()

	# A double tap high on the card: the second one is where the map is uncovered.
	var high: Vector2 = view.get_global_rect().position + Vector2(view.size.x * 0.5, 16.0)
	_check(camera.current_fit.grid_screen_rect.has_point(high), label + ": test setup: the card is over the map")
	await tap.call(high)
	await tap.call(high)
	_check(sel.selected == shooter and placer.get_towers().is_empty() and message.text != "",
			label + ": a double tap on a card doesn't build under it")
	await _wait_for_fold()
	await tap.call(Vector2(1900, 1070))
	_check(sel.selected == null, label + ": a tap beside the cards cancels")
	await _wait_for_fold()

	await tap.call(view_center.call(shooter))
	await _wait_for_fold()
	await tap.call(cell_center.call(Vector2i(0, 1)))
	_check(sel.selected == shooter and message.text == "Can't build on the path",
			label + ": a tap on the path shows why not")
	await tap.call(cell_center.call(FREE))
	_check(placer.get_towers().size() == 1 and placer.get_tower_at(FREE) != null,
			label + ": a tap on a free cell places one tower there")
	_check(sugar.current == 2 and hand.get_card_view(shooter) == null, label + ": paid, and gone from the hand")
	_check(not selector.has_selection, label + ": the CellSelector didn't get the target tap")

	_check(hand.raised, label + ": the hand rises after playing it")
	await _wait_for_fold()

	await tap.call(cell_center.call(FREE_2))
	_check(selector.has_selection and selector.selected_cell == FREE_2,
			label + ": without a card, taps reach the CellSelector")
	_check(not hand.raised, label + ": and fold the hand")
	await _wait_for_fold()
	var bottom := Vector2i(1, map.grid.height - 1)
	await tap.call(cell_center.call(bottom))
	_check(selector.has_selection and selector.selected_cell == bottom and not hand.raised,
			label + ": then the cells that were under it can be tapped")
	await tap.call(cell_center.call(bottom))
	_check(not selector.has_selection and hand.raised, label + ": tapping the cell again raises it")
	await _wait_for_fold()
	# The lowest part of that cell, which the raised hand covers at every size.
	var covered: Vector2 = cell_center.call(bottom) + Vector2(0.0, 0.4 * camera.current_fit.zoom * map.grid.cell_size)
	_check(camera.current_fit.grid_screen_rect.has_point(covered)
			and hand.get_node("Background").get_global_rect().has_point(covered), label + ": test setup: a covered point")
	await tap.call(covered)
	_check(not selector.has_selection and hand.raised, label + ": a tap on the raised hand never reaches the map")
	await _wait_for_fold()

	var wilt := _in_hand(deck, _wilt())
	await tap.call(view_center.call(wilt))
	_check(hand.raised, label + ": a wave card keeps the hand raised")
	await tap.call(view_center.call(wilt))
	_check(sel.selected == null and hand.raised, label + ": a second tap cancels, and it stays raised")
	await _wait_for_fold()
	await tap.call(view_center.call(wilt))
	await _wait_for_fold()
	_check(confirm.visible and not selector.has_selection, label + ": the confirm button replaces cell selection")
	await tap.call(confirm.get_global_rect().get_center())
	_check(is_equal_approx(run.upcoming_wave.health_multiplier, 0.8) and not confirm.visible,
			label + ": the confirm button plays it")
	_check(hand.raised and camera.current_fit == fit, label + ": it stays raised, and the map never moved")
	await _wait_for_fold()
	_check(sugar.current == 0 and placer.get_towers().size() == 1 and not selector.has_selection,
			label + ": and doesn't reach the map")

	var coating := _in_hand(deck, _coating())
	_check(hand.get_card_view(coating).modulate == CardView.DIMMED, label + ": unaffordable cards are dimmed")
	await tap.call(view_center.call(coating))
	_check(sel.selected == null and message.text == "Not enough Sugar", label + ": and say why when tapped")
	sugar.refill()
	_check(hand.get_card_view(coating).modulate == Color.WHITE, label + ": bright again with Sugar")
	selector.deselect()

	# A slightly missed tap: on the path, a fifth of a cell from the free cell beside it.
	if _in_hand(deck, _shooter()) != null:
		var from := Vector2i(-1, -1)
		for cell in map.grid.get_cells_with_state(GridModel.CellState.PATH):
			if placer.can_place(cell + Vector2i.DOWN, TowerRegistry.get_tower(&"jellybean_shooter")):
				from = cell
				break
		await _wait_for_fold()
		await tap.call(view_center.call(_in_hand(deck, _shooter())))
		await _wait_for_fold()
		await tap.call(cell_center.call(from) + Vector2(0.0, 0.3 * camera.current_fit.zoom * map.grid.cell_size))
		_check(placer.get_towers().size() == 2 and placer.get_tower_at(from + Vector2i.DOWN) != null,
				label + ": a near miss places one tower in the nearest cell")
		_check(sugar.current == sugar.per_round - 1, label + ": paid once")
	else:
		_check(false, label + ": test setup: a second shooter")
