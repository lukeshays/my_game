extends SceneTree
## Headless tests for RewardScreen and RewardCard (T37), alone and in the hand demo.
## Run from the project root:
##   godot --headless --script res://tests/test_reward_screen.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const DemoScene := preload("res://scenes/debug/hand_demo.tscn")
const ScreenScene := preload("res://scenes/ui/reward_screen.tscn")
const CardScene := preload("res://scenes/ui/reward_card.tscn")
const Phase := RunController.Phase


class FakeSpawner extends WaveSpawner:
	func start_wave(_wave: WaveData) -> bool:
		return true

	func stop_wave() -> Dictionary:
		return {}


class CountingRun extends RunController:
	var calls := 0

	func finish_reward() -> bool:
		calls += 1
		return super()


class SafeCamera extends MapCamera:
	var safe := Rect2(0, 0, 1920, 1080)

	func get_safe_rect() -> Rect2:
		return safe


var _failures := 0
var _checks := 0
var _map: Map
var _camera: SafeCamera
var _layer: CanvasLayer
var _spawner: FakeSpawner
var _ctl: CountingRun
var _deck: Deck
var _screen: RewardScreen


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	for test: Callable in [_test_take, _test_skip, _test_repeats, _test_same_offer, _test_resume,
			_test_character, _test_lost, _test_last_wave]:
		_set_up()
		test.call()
		_tear_down()
	await _test_layout()
	await _test_card_texts()
	root.size = Vector2i(1920, 1080)
	for tap: Callable in [_touch_tap, _click]:
		await _test_demo(tap, "touch" if tap == _touch_tap else "mouse")
	if _failures == 0:
		print("Reward screen tests: all %d checks passed" % _checks)
	else:
		printerr("Reward screen tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## A run in its first build phase, with 10 cards in the deck.
func _set_up() -> void:
	_map = Map.new()
	_map.grid = GridModel.new(16, 9, 120.0)
	root.add_child(_map)
	_camera = SafeCamera.new()
	_camera.map = _map
	root.add_child(_camera)
	_spawner = FakeSpawner.new()
	_ctl = CountingRun.new()
	_ctl.spawner = _spawner
	_deck = Deck.new()
	DeckRunLink.link(_deck, _ctl)
	_layer = CanvasLayer.new()
	root.add_child(_layer)
	_screen = ScreenScene.instantiate()
	_layer.add_child(_screen)
	_screen.setup(_ctl, _deck, _camera)
	_deck.setup(CharacterRegistry.get_character(&"placeholder").get_starter_cards(), 7)
	_ctl.start_run(7)


func _tear_down() -> void:
	_layer.free()
	_ctl.free()
	_spawner.free()
	_camera.free()
	_map.free()


func _to_reward() -> void:
	_ctl.end_build_phase()
	_ctl.skip_wave()


func _deck_ids(deck: Deck) -> Array[StringName]:
	var ids: Array[StringName] = []
	for pile in Deck.PILES:
		for card: CardInstance in deck.get(pile):
			ids.append(card.data.id)
	ids.sort()
	return ids


func _views() -> Array[RewardCard]:
	return _screen.get("_views")


func _button(path: String) -> Button:
	return _screen.get_node(path)


# --- Behaviour ---

func _test_take() -> void:
	_check(not _screen.visible and not _screen.is_open(), "closed in BUILD")
	_ctl.end_build_phase()
	_check(not _screen.visible, "closed in WAVE")
	_ctl.skip_wave()
	_check(_screen.visible and _screen.offer.size() == 3 and _views().size() == 3, "3 cards in REWARD")
	_check(_button("Take").disabled and not _button("Skip").disabled, "nothing to take yet, but skipping works")
	_button("Take").pressed.emit()
	_check(_ctl.phase == Phase.REWARD and _ctl.calls == 0, "taking needs a selected card")

	_views()[0].pressed.emit()
	_views()[1].pressed.emit()
	var card := _screen.offer[1]
	_check(_screen.selected == card and _ctl.phase == Phase.REWARD, "tapping only selects, and can change")
	_check(_button("Take").text == "Take " + card.display_name and not _button("Take").disabled, "the button names it")
	_check(_views()[1].position.y == _views()[0].position.y - RewardScreen.LIFT, "it is lifted")
	_views()[1].pressed.emit()
	_check(_screen.selected == card, "a second tap keeps it selected")

	var expected := _deck_ids(_deck)
	expected.append(card.id)
	expected.sort()
	_button("Take").pressed.emit()
	_check(_deck_ids(_deck) == expected, "exactly the selected card is added")
	_check(_ctl.phase == Phase.BUILD and _ctl.wave_number == 2, "on to the next build phase")
	_check(_deck.hand.size() == Deck.DEFAULT_DRAW_COUNT, "with a new hand")
	_check(not _screen.is_open(), "closed")


func _test_skip() -> void:
	_to_reward()
	var before := _deck_ids(_deck)
	_views()[2].pressed.emit()
	_button("Skip").pressed.emit()
	_check(_deck_ids(_deck) == before, "skipping adds nothing, even with a card selected")
	_check(_ctl.phase == Phase.BUILD and _ctl.wave_number == 2, "skipping moves on")


func _test_repeats() -> void:
	_to_reward()
	var size := _deck_ids(_deck).size()
	_screen.select(_screen.offer[0])
	# This listener runs in the middle of taking the card.
	_deck.piles_changed.connect(func() -> void:
			_button("Take").pressed.emit()
			_button("Skip").pressed.emit())
	_button("Take").pressed.emit()
	_button("Take").pressed.emit()
	_button("Skip").pressed.emit()
	_views()[1].pressed.emit()
	_check(_ctl.calls == 1 and _ctl.wave_number == 2 and _deck_ids(_deck).size() == size + 1,
			"more presses do nothing")
	_check(_screen.selected == null, "nor select anything")
	_screen.select(CardRegistry.get_card(&"wilt"))
	_check(_screen.selected == null, "a card that isn't on offer can't be selected")


func _test_same_offer() -> void:
	_to_reward()
	var offer := _screen.offer.duplicate()
	_check(offer == RewardOffer.make(7, 1), "the offer comes from the run's seed and wave")
	_screen.skip()
	_to_reward()
	_check(_screen.offer == RewardOffer.make(7, 2) and _views().size() == 3, "the next wave has its own")
	_ctl.start_run(7)
	_check(not _screen.is_open(), "a new run closes the screen")
	_to_reward()
	_check(_screen.offer == offer, "the same seed again gives the same offer")


## A save made in REWARD, after a trip through JSON, into a new run and screen.
func _test_resume() -> void:
	_to_reward()
	var offer := _screen.offer.duplicate()
	var before := _deck_ids(_deck)
	var text := JSON.stringify([_ctl.to_dict(), _deck.to_dict()])
	_tear_down()
	_set_up()
	var saved: Array = JSON.parse_string(text)
	_check(_ctl.from_dict(saved[0]) and _deck.from_dict(saved[1]), "the save loads")
	_check(_screen.is_open() and _screen.offer == offer, "the same cards are offered again")
	_screen.select(offer[0])
	_screen.take_selected()
	_check(_ctl.wave_number == 2 and _deck_ids(_deck).size() == before.size() + 1, "and one can be taken")

	# A screen that is set up when the run is already in REWARD.
	_to_reward()
	_screen.free()
	_screen = ScreenScene.instantiate()
	_layer.add_child(_screen)
	_screen.setup(_ctl, _deck, _camera)
	_check(_screen.is_open() and _screen.visible, "it opens if the run is already in REWARD")


func _test_character() -> void:
	# Exclusive cards only matter through the registry, so this is just the wiring.
	_screen.character = CharacterRegistry.get_character(&"placeholder")
	_to_reward()
	_check(_screen.offer == RewardOffer.make(7, 1, _screen.character), "works with a character")


func _test_lost() -> void:
	_to_reward()
	_ctl.lives.lose(_ctl.lives.current)
	_check(_ctl.phase == Phase.LOST and not _screen.is_open(), "losing closes it")
	_screen.skip()
	_check(_ctl.calls == 0, "and skipping does nothing then")


func _test_last_wave() -> void:
	_ctl.total_waves = 1
	_to_reward()
	_check(_ctl.phase == Phase.WON and not _screen.is_open() and not _screen.visible, "no reward after the last wave")


# --- Layout ---

func _test_layout() -> void:
	# Desktop, the test phone (172 px cutout on the left), the phone turned around, 4:3.
	var cases: Array[Array] = [
		[Vector2i(1920, 1080), Rect2(0, 0, 1920, 1080)],
		[Vector2i(2410, 1080), Rect2(172, 0, 2238, 1080)],
		[Vector2i(2410, 1080), Rect2(0, 0, 2238, 1080)],
		[Vector2i(1920, 1440), Rect2(0, 0, 1920, 1440)],
	]
	for case in cases:
		root.size = case[0]
		_set_up()
		_camera.safe = case[1]
		_camera.refit()
		_to_reward()
		_screen.select(_screen.offer[0])
		await process_frame
		var controls: Array[Control] = [_screen.get_node("Title"), _button("Skip"), _button("Take")]
		controls.append_array(_views())
		for i in controls.size():
			var rect := controls[i].get_global_rect()
			_check(_camera.safe.encloses(rect), "%s: %s is in the safe area: %s" % [case, controls[i].name, rect])
			for j in i:
				_check(not rect.intersects(controls[j].get_global_rect()),
						"%s: %s and %s overlap" % [case, controls[i].name, controls[j].name])
		for path: String in ["Background", "Shield"]:
			_check(_screen.get_node(path).get_global_rect() == Rect2(Vector2.ZERO, Vector2(case[0])),
					"%s: %s covers the whole screen" % [case, path])
		_tear_down()


## Every card in the game shows its texts in full, and fits the take button.
func _test_card_texts() -> void:
	var take: Button = ScreenScene.instantiate().get_node("Take")
	var font := take.get_theme_font("font")
	var font_size := take.get_theme_font_size("font_size")
	for card in CardRegistry.get_all():
		var view: RewardCard = CardScene.instantiate()
		view.setup(card)
		root.add_child(view)
		await process_frame
		_check(view.size == RewardScreen.CARD_SIZE, "%s: card size %s" % [card.id, view.size])
		for label: Label in view.find_children("*", "Label", true, false):
			_check(label.get_minimum_size().x <= label.size.x and label.get_visible_line_count() == label.get_line_count(),
					"%s: %s is cut off" % [card.id, label.name])
			_check(Rect2(Vector2.ZERO, view.size).encloses(Rect2(label.position, label.size)),
					"%s: %s sticks out" % [card.id, label.name])
		_check(view.get_node("Rules").text == card.get_rules_text(), "%s: rules text" % card.id)
		_check(view.get_node("Cost").text == str(card.sugar_cost), "%s: cost" % card.id)
		_check(view.get_node("Rarity").text.to_upper() == CardData.Rarity.find_key(card.rarity), "%s: rarity" % card.id)
		_check(view.get_node("Exhausts").visible == card.exhausts, "%s: exhausts" % card.id)
		var width := font.get_string_size("Take " + card.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_check(width < RewardScreen.TAKE_WIDTH - 40.0, "%s: fits the take button (%d)" % [card.id, width])
		view.free()
	take.owner.free()


# --- The hand demo, with real input events ---

## One finger tap the way Android delivers it: Input also emits the emulated
## mouse events, because emulate_mouse_from_touch is on.
func _touch_tap(viewport_pos: Vector2) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = root.get_screen_transform() * viewport_pos
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func _click(viewport_pos: Vector2) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = root.get_screen_transform() * viewport_pos
		e.global_position = e.position
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func _wait_for_fade() -> void:
	await create_timer(RewardScreen.FADE_SECONDS + 0.2, true, false, true).timeout


## Folded or raised, the hand and its text (T48) are under the open screen.
func _test_covers_hand(demo: Node, tap: Callable, label: String) -> void:
	var screen: RewardScreen = demo.get_node("Hud/RewardScreen")
	var hand: HandView = demo.get_node("Hud/HandView")
	var layer: Node = demo.get_node("Hud")
	_check(layer.get_child(-1) == screen, label + ": the screen is drawn above the other UI")
	for control: Control in layer.find_children("*", "Control", true, false):
		if control.z_index != 0 or control.top_level:
			_check(false, "%s: %s could be drawn above the screen" % [label, control.name])
	var hand_presses := [0]
	var strip: Button = hand.get_node("Background")
	var on_press := func() -> void: hand_presses[0] += 1
	strip.pressed.connect(on_press)
	hand.call("_show_reason", "Not enough Sugar")
	var cover: Rect2 = screen.get_node("Background").get_global_rect()
	var selected := screen.selected
	for offset: float in [HandView.RAISED_HEIGHT - HandView.FOLDED_HEIGHT, 0.0]:
		hand.call("_set_fold_offset", offset)
		for path: String in ["Background", "Message"]:
			var rect := (hand.get_node(path) as Control).get_global_rect().intersection(root.get_visible_rect())
			_check(rect.has_area() and cover.encloses(rect), "%s: covers the hand's %s" % [label, path])
		# At the left edge, beside the reward buttons.
		tap.call(Vector2(60.0, strip.get_global_rect().position.y + 20.0))
	_check(hand_presses[0] == 0 and screen.selected == selected, label + ": taps on the covered hand do nothing")
	strip.pressed.disconnect(on_press)
	hand.call("_set_fold_offset", HandView.RAISED_HEIGHT - HandView.FOLDED_HEIGHT)


func _test_demo(tap: Callable, label: String) -> void:
	var demo: Node = DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	var run: RunController = demo.get_node("RunController")
	var screen: RewardScreen = demo.get_node("Hud/RewardScreen")
	var selector: CellSelector = demo.get_node("Map/CellSelector")
	var start: Button = demo.get_node("Hud/StartWaveButton")
	var deck: Deck = demo.get("_deck")
	var count := func() -> int: return _deck_ids(deck).size()
	var center := func(control: Control) -> Vector2: return control.get_global_rect().get_center()
	var before: int = count.call()

	run.end_build_phase()
	run.skip_wave()
	await process_frame
	_check(run.phase == Phase.REWARD and screen.visible, label + ": the screen opens after a wave")
	tap.call(center.call(screen.get_node("Skip")))
	tap.call(center.call(screen.get("_views")[0]))
	_check(run.phase == Phase.REWARD and screen.selected == null, label + ": taps while it fades in are ignored")
	await _wait_for_fade()

	tap.call(center.call(screen.get("_views")[1]))
	tap.call(center.call(screen.get("_views")[1]))
	_check(screen.selected == screen.offer[1], label + ": a double tap selects a card")
	tap.call(Vector2(20, 540))
	_check(run.phase == Phase.REWARD and not selector.has_selection, label + ": taps beside the cards do nothing")

	_test_covers_hand(demo, tap, label)

	var take: Vector2 = center.call(screen.get_node("Take"))
	tap.call(take)
	tap.call(take)
	await process_frame
	tap.call(take)
	_check(count.call() == before + 1, label + ": a triple tap takes one card")
	_check(run.phase == Phase.BUILD and run.wave_number == 2, label + ": and moves on once")
	tap.call(center.call(start))
	_check(run.phase == Phase.BUILD, label + ": Start wave can't be hit while it fades out")
	_check(not selector.has_selection and demo.get_node("Hud/HandView").get("_selection").selected == null,
			label + ": no tap reached the map or the hand")
	await _wait_for_fade()
	_check(not screen.visible, label + ": the screen is gone")

	tap.call(center.call(start))
	_check(run.phase == Phase.WAVE, label + ": Start wave works again")
	run.skip_wave()
	await _wait_for_fade()
	tap.call(center.call(screen.get_node("Skip")))
	_check(run.phase == Phase.BUILD and run.wave_number == 3 and count.call() == before + 1,
			label + ": skip moves on without a card")
	demo.free()
