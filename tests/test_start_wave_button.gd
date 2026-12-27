extends SceneTree
## Headless tests for StartWaveButton (T27), alone and in the hand demo.
## Run from the project root:
##   godot --headless --script res://tests/test_start_wave_button.gd
## Exits with code 0 if all checks pass, 1 otherwise. The one RunController error
## it prints (the spawner refused wave 1) is expected.

const DemoScene := preload("res://scenes/debug/hand_demo.tscn")
const ButtonScene := preload("res://scenes/ui/start_wave_button.tscn")
const Phase := RunController.Phase


class FakeSpawner extends WaveSpawner:
	var starts := 0
	var refuse := false

	func start_wave(wave: WaveData) -> bool:
		if refuse:
			return false
		starts += 1
		wave_started.emit(wave)
		return true

	func stop_wave() -> Dictionary:
		return {}


class CountingRun extends RunController:
	var calls := 0

	func end_build_phase() -> bool:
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
var _layer: CanvasLayer # Without it, the camera would move the button.
var _spawner: FakeSpawner
var _ctl: CountingRun
var _button: StartWaveButton


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	for test: Callable in [_test_phases, _test_won, _test_lost, _test_one_press, _test_refused,
			_test_started_before_setup]:
		_set_up()
		test.call()
		_tear_down()
	for tap: Callable in [_touch_tap, _click]:
		_set_up()
		await _test_input(tap, "touch" if tap == _touch_tap else "mouse")
		_tear_down()
	await _test_layout()
	root.size = Vector2i(1920, 1080)
	for tap: Callable in [_touch_tap, _click]:
		await _test_demo(tap, "demo touch" if tap == _touch_tap else "demo mouse")
	if _failures == 0:
		print("Start wave button tests: all %d checks passed" % _checks)
	else:
		printerr("Start wave button tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _check_state(enabled: bool, text: String) -> void:
	_check(_button.disabled != enabled and _button.text == text,
			"expected %s '%s', got %s '%s'" % ["enabled" if enabled else "disabled", text.c_escape(),
			"disabled" if _button.disabled else "enabled", _button.text.c_escape()])


## A 16x9 map like the real one, with a run that has not started.
func _set_up(set_up_button := true) -> void:
	_map = Map.new()
	_map.grid = GridModel.new(16, 9, 120.0)
	root.add_child(_map)
	_camera = SafeCamera.new()
	_camera.map = _map
	root.add_child(_camera)
	_spawner = FakeSpawner.new()
	_ctl = CountingRun.new()
	_ctl.spawner = _spawner
	_layer = CanvasLayer.new()
	root.add_child(_layer)
	_button = ButtonScene.instantiate()
	_layer.add_child(_button)
	if set_up_button:
		_button.setup(_ctl, _camera)


func _tear_down() -> void:
	_layer.free()
	_ctl.free()
	_spawner.free()
	_camera.free()
	_map.free()


# --- States ---

func _test_phases() -> void:
	_check_state(false, "Start wave")
	_ctl.start_run(1)
	_check_state(true, "Start wave\n1 of 10")
	_ctl.end_build_phase()
	_check_state(false, "Wave 1\nin progress")
	_ctl.skip_wave()
	_check_state(false, "Wave 1\ncleared")
	_ctl.finish_reward()
	_check_state(true, "Start wave\n2 of 10")
	_ctl.start_run(2)
	_check_state(true, "Start wave\n1 of 10")


func _test_won() -> void:
	_ctl.total_waves = 1
	_ctl.start_run(1)
	_check_state(true, "Start wave\n1 of 1")
	_ctl.end_build_phase()
	_ctl.skip_wave()
	_check_state(false, "Run won")
	_button.pressed.emit()
	_check(_ctl.calls == 1, "a press after winning does nothing")


func _test_lost() -> void:
	_ctl.start_run(1, Lives.new(1))
	_ctl.end_build_phase()
	_ctl.lives.lose(1)
	_check_state(false, "Run lost")
	_button.pressed.emit()
	_check(_ctl.calls == 1, "a press after losing does nothing")
	_ctl.start_run(1)
	_check_state(true, "Start wave\n1 of 10")


func _test_one_press() -> void:
	_ctl.start_run(1)
	# This listener runs while the phase is still BUILD.
	_spawner.wave_started.connect(func(_wave: WaveData) -> void: _button.pressed.emit())
	_button.pressed.emit()
	_check(_ctl.calls == 1 and _spawner.starts == 1, "a press during the press is ignored")
	_button.pressed.emit()
	_check(_ctl.calls == 1 and _ctl.phase == Phase.WAVE, "a second press is ignored")


func _test_refused() -> void:
	_ctl.start_run(1)
	_spawner.refuse = true
	_button.pressed.emit()
	_check_state(true, "Start wave\n1 of 10")
	_spawner.refuse = false
	_button.pressed.emit()
	_check(_ctl.phase == Phase.WAVE, "a refused wave can be tried again")


func _test_started_before_setup() -> void:
	_button.free()
	_button = ButtonScene.instantiate()
	_layer.add_child(_button)
	_ctl.start_run(1)
	_button.setup(_ctl, _camera)
	_check_state(true, "Start wave\n1 of 10")


# --- Real input events ---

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


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func _test_input(tap: Callable, label: String) -> void:
	_ctl.start_run(1)
	await process_frame
	var presses := [0]
	_button.pressed.connect(func() -> void: presses[0] += 1)
	var center := _button.get_global_rect().get_center()
	tap.call(center)
	_check(presses[0] == 1 and _ctl.calls == 1, label + ": one tap is one press and one call")
	tap.call(center)
	await process_frame
	tap.call(center)
	_check(_ctl.calls == 1 and _ctl.phase == Phase.WAVE, label + ": more taps do nothing")
	_ctl.skip_wave()
	tap.call(center)
	_check(_ctl.calls == 1 and _ctl.phase == Phase.REWARD, label + ": nor in the reward phase")
	_ctl.finish_reward()
	tap.call(center)
	_check(_ctl.calls == 2 and _spawner.starts == 2, label + ": the next build phase takes one tap again")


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
		var safe: Rect2 = case[1]
		root.size = case[0]
		_set_up(false)
		_camera.safe = safe
		_camera.margin_left = 216.0 # As in the hand demo.
		_camera.margin_bottom = HandView.HEIGHT
		var zoom_before := _camera.current_fit.zoom
		_button.setup(_ctl, _camera)
		_ctl.start_run(1)
		_ctl.end_build_phase()
		await process_frame
		var rect := _button.get_global_rect()
		var hand_top := safe.end.y - HandView.HEIGHT
		var confirm_row := Rect2(safe.position.x, hand_top - HandView.GAP - HandView.CONFIRM_SIZE.y,
				safe.size.x, HandView.CONFIRM_SIZE.y)
		_check(rect.size == StartWaveButton.SIZE, "%s: the text fits: %s" % [case, rect])
		_check(safe.encloses(rect) and rect.end.y < hand_top, "%s: in the safe area, above the hand" % [case])
		_check(not rect.intersects(confirm_row), "%s: clear of the hand's confirm button" % [case])
		_check(not rect.intersects(_camera.current_fit.grid_screen_rect), "%s: clear of the map" % [case])
		if safe.size.x / safe.size.y > 1.7: # On 4:3 the width is the limit, so the map does shrink.
			_check(is_equal_approx(_camera.current_fit.zoom, zoom_before), "%s: the map stays as big" % [case])
		_tear_down()


# --- The hand demo ---

func _test_demo(tap: Callable, label: String) -> void:
	var demo: Node = DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	var run: RunController = demo.get_node("RunController")
	var start: StartWaveButton = demo.get_node("Hud/StartWaveButton")
	var next: Button = demo.get_node("Hud/Bar/NextButton")
	var hand: HandView = demo.get_node("Hud/HandView")
	var selector: CellSelector = demo.get_node("Map/CellSelector")
	var placer: TowerPlacer = demo.get_node("Map/TowerPlacer")
	var deck: Deck = demo.get("_deck")
	var sel: HandSelection = hand.get("_selection")
	var start_pos := start.get_global_rect().get_center()

	_check(next.disabled and not start.disabled, label + ": only Start wave is enabled in the build phase")
	deck.setup([CardRegistry.get_card(&"wilt")], 1)
	deck.start_turn()
	await process_frame
	var played := [0]
	sel.player.card_played.connect(func(_card: CardData, _target: Variant) -> void: played[0] += 1)
	sel.tap_card(deck.hand[0])
	_check(sel.selected != null and hand.get_node("Confirm").visible, label + ": a card is selected")
	tap.call(start_pos)
	tap.call(start_pos)
	await process_frame
	_check(run.phase == Phase.WAVE and run.wave_number == 1, label + ": a double tap starts one wave")
	_check(sel.selected == null and not hand.get_node("Confirm").visible,
			label + ": starting the wave cancels the selected card")
	_check(played[0] == 0, label + ": and doesn't play it")
	_check(not selector.has_selection and placer.get_towers().is_empty(), label + ": no tap reached the map")

	_key(KEY_K)
	_check(run.phase == Phase.REWARD and not next.disabled and start.disabled, label + ": K ends the wave")
	await process_frame
	tap.call(next.get_global_rect().get_center())
	_check(run.phase == Phase.BUILD and run.wave_number == 2, label + ": Continue skips the pause")
	_key(KEY_SPACE)
	_check(run.phase == Phase.WAVE and run.wave_number == 2, label + ": Space starts the wave")
	_key(KEY_F)
	_check(Engine.time_scale == 2.0, label + ": F still changes the speed")
	_key(KEY_F)
	run.lives.lose(run.lives.current)
	_check(run.phase == Phase.LOST and not next.disabled and next.text.begins_with("New run"),
			label + ": New run after losing")
	tap.call(next.get_global_rect().get_center())
	_check(run.phase == Phase.BUILD and run.wave_number == 1 and not start.disabled, label + ": and it works")
	demo.free()
	Engine.time_scale = 1.0
