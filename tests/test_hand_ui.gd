extends SceneTree
## Headless tests for HandSelection, HandView and CardTargetOverlay (T32).
## Run from the project root:
##   godot --headless --script res://tests/test_hand_ui.gd
## Exits with code 0 if all checks pass, 1 otherwise.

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


## The test phone: 2410x1080 units with a 172 px cutout on the left.
class PhoneCamera extends MapCamera:
	func get_safe_rect() -> Rect2:
		return Rect2(172, 0, 2238, 1080)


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
			_test_selection_dropped, _test_listener_sees_no_selection]:
		_set_up()
		test.call()
		_run_ctl.free()
		_spawner.free()
		_map.free()
	_test_card_rects()
	await _test_safe_area()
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
						and rects[i].position.x >= safe.position.x + HandView.SUGAR_WIDTH \
						and (i == 0 or rects[i].position.x > rects[i - 1].end.x)
			_check(ok, "%d cards fit in %s" % [count, safe])


func _test_safe_area() -> void:
	_set_up()
	root.size = Vector2i(2410, 1080)
	var camera := PhoneCamera.new()
	camera.map = _map
	root.add_child(camera)
	var hand: HandView = preload("res://scenes/ui/hand_view.tscn").instantiate()
	root.add_child(hand)
	_deal([_wilt(), _shooter(), _coating(), _wilt(), _shooter()])
	hand.setup(_sel, camera)
	await process_frame
	_sel.tap_card(_in_hand(_deck, _wilt()))
	var safe := camera.get_safe_rect()
	var controls: Array[Control] = [hand.get_node("Sugar"), hand.get_node("Message"), hand.get_node("Confirm")]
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
	demo.free()


## The demo's texts about the next wave and the selected tower (T33).
func _test_demo_info(demo: Node) -> void:
	var placer: TowerPlacer = demo.get_node("Map/TowerPlacer")
	var map: Map = demo.get_node("Map")
	var selector: CellSelector = demo.get_node("Map/CellSelector")
	var run: RunController = demo.get_node("RunController")
	var status: Label = demo.get_node("Hud/Bar/Status")
	var info: Label = demo.get("_tower_info")
	placer.clear()
	run.start_run(1)
	run.upcoming_wave.slow_down(0.7)
	await process_frame
	_check(status.text.contains("70% speed") and not status.text.contains("min"), "demo: shows the slowed wave")
	_check(not info.visible, "demo: no tower text without a selected tower")
	run.upcoming_wave.slow_down(0.7)
	await process_frame
	await process_frame
	_check(status.text.contains("50% speed min"), "demo: shows the speed floor")
	_check(status.get_global_rect().end.y <= 1080.0 - HandView.HEIGHT, "demo: the status ends above the hand")
	_check(status.get_global_rect().end.x <= 216.0, "demo: the status stays left of the map (ends at %s)"
			% status.get_global_rect().end.x)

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
	await process_frame

	var view_center := func(card: CardInstance) -> Vector2:
		return hand.get_card_view(card).get_global_rect().get_center()
	var cell_center := func(cell: Vector2i) -> Vector2:
		return root.get_canvas_transform() * map.to_global(map.grid.grid_to_world(cell))

	_check(camera.current_fit.grid_screen_rect.end.y <= 1080.0 - HandView.HEIGHT + 0.5,
			label + ": the map stays above the hand")
	var shooter := _in_hand(deck, _shooter())
	var view := hand.get_card_view(shooter)
	var rest_y := view.position.y

	await tap.call(view_center.call(shooter))
	_check(sel.selected == shooter, label + ": one tap selects the card (not handled twice)")
	_check(view.position.y == rest_y - HandView.LIFT, label + ": the selected card is lifted")
	_check(not selector.has_selection and placer.get_towers().is_empty(),
			label + ": the tap didn't reach the map")
	await tap.call(view_center.call(shooter))
	_check(sel.selected == null and view.position.y == rest_y, label + ": a second tap cancels")

	await tap.call(view_center.call(shooter))
	await tap.call(Vector2(1900, 1070))
	_check(sel.selected == null, label + ": a tap beside the cards cancels")

	await tap.call(view_center.call(shooter))
	await tap.call(cell_center.call(Vector2i(0, 1)))
	_check(sel.selected == shooter and message.text == "Can't build on the path",
			label + ": a tap on the path shows why not")
	await tap.call(cell_center.call(FREE))
	_check(placer.get_towers().size() == 1 and placer.get_tower_at(FREE) != null,
			label + ": a tap on a free cell places one tower there")
	_check(sugar.current == 2 and hand.get_card_view(shooter) == null, label + ": paid, and gone from the hand")
	_check(not selector.has_selection, label + ": the CellSelector didn't get the target tap")

	await tap.call(cell_center.call(FREE_2))
	_check(selector.has_selection and selector.selected_cell == FREE_2,
			label + ": without a card, taps reach the CellSelector")

	var wilt := _in_hand(deck, _wilt())
	await tap.call(view_center.call(wilt))
	_check(confirm.visible and not selector.has_selection, label + ": the confirm button replaces cell selection")
	await tap.call(confirm.get_global_rect().get_center())
	_check(is_equal_approx(run.upcoming_wave.health_multiplier, 0.8) and not confirm.visible,
			label + ": the confirm button plays it")
	_check(sugar.current == 0 and placer.get_towers().size() == 1 and not selector.has_selection,
			label + ": and doesn't reach the map")

	var coating := _in_hand(deck, _coating())
	_check(hand.get_card_view(coating).modulate == CardView.DIMMED, label + ": unaffordable cards are dimmed")
	await tap.call(view_center.call(coating))
	_check(sel.selected == null and message.text == "Not enough Sugar", label + ": and say why when tapped")
	sugar.refill()
	_check(hand.get_card_view(coating).modulate == Color.WHITE, label + ": bright again with Sugar")
	selector.deselect()
