extends SceneTree
## Headless tests for Hud (T41), alone, next to the other UI, and in the hand demo.
## Run from the project root:
##   godot --headless --script res://tests/test_hud.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const DemoScene := preload("res://scenes/debug/hand_demo.tscn")
const HudScene := preload("res://scenes/ui/hud.tscn")
const HandScene := preload("res://scenes/ui/hand_view.tscn")
const StartScene := preload("res://scenes/ui/start_wave_button.tscn")
const Phase := RunController.Phase


class SafeCamera extends MapCamera:
	var safe := Rect2(0, 0, 1920, 1080)

	func get_safe_rect() -> Rect2:
		return safe


var _failures := 0
var _checks := 0
var _map: Map
var _camera: SafeCamera
var _layer: CanvasLayer
var _spawner: WaveSpawner
var _ctl: RunController
var _sugar: Sugar
var _hud: Hud


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	for test: Callable in [_test_before_run, _test_lives, _test_lives_replaced, _test_sugar, _test_wave_number,
			_test_preview, _test_preview_follows_wave, _test_preview_phases, _test_enemies_left,
			_test_loaded_run, _test_started_before_setup, _test_texts, _test_ignores_input]:
		_set_up()
		test.call()
		_tear_down()
	_set_up()
	await _test_flash()
	_tear_down()
	await _test_layout()
	root.size = Vector2i(1920, 1080)
	await _test_demo()
	if _failures == 0:
		print("HUD tests: all %d checks passed" % _checks)
	else:
		printerr("HUD tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## The real map, a real spawner and a run that has not started.
func _set_up(set_up_hud := true) -> void:
	var data: MapData = load("res://data/maps/meadow.tres")
	_map = Map.new()
	_map.grid = data.create_grid()
	_map.path = data.create_path(_map.grid)
	root.add_child(_map)
	_spawner = WaveSpawner.new()
	_map.add_child(_spawner)
	_spawner.set_process(false) # Only advance() moves time.
	_camera = SafeCamera.new()
	_camera.map = _map
	root.add_child(_camera)
	_ctl = RunController.new()
	_ctl.spawner = _spawner
	_sugar = Sugar.new(3)
	_layer = CanvasLayer.new()
	root.add_child(_layer)
	_hud = HudScene.instantiate()
	_layer.add_child(_hud)
	if set_up_hud:
		_hud.setup(_ctl, _sugar, _camera)


func _tear_down() -> void:
	_layer.free()
	_ctl.free()
	_camera.free()
	_map.free()


func _text(path: String) -> String:
	return (_hud.get_node("Column/" + path) as Label).text


func _lives_text() -> String:
	return _text("Stats/Rows/Lives/Row/Value")


func _sugar_text() -> String:
	return _text("Stats/Rows/Sugar/Value")


func _wave_text() -> String:
	return _text("Stats/Rows/Wave/Value")


func _panel() -> WavePreviewPanel:
	return _hud.get_node("Column/WavePreviewPanel")


func _rows() -> Array[Node]:
	return _panel().get_node("Content/Rows").get_children()


func _flash_alpha() -> float:
	return (_hud.get_node("Column/Stats/Rows/Lives/Flash") as ColorRect).color.a


func _sabotage() -> String:
	return _text("WavePreviewPanel/Content/Sabotage")


func _enemy(id: String) -> EnemyData:
	return load("res://data/enemies/%s.tres" % id)


func _group(id: String, count: int) -> WaveGroup:
	var g := WaveGroup.new()
	g.enemy = _enemy(id)
	g.count = count
	g.spawn_interval = 1.0
	g.start_delay = 1.0
	return g


## Replaces what the upcoming wave sends, as a test's own wave.
func _set_groups(groups: Array[WaveGroup]) -> void:
	_ctl.upcoming_wave.groups = groups
	_ctl.upcoming_wave.emit_changed()


# --- Values ---

func _test_before_run() -> void:
	_check(_lives_text() == "-" and _wave_text() == "0 / 10" and not _panel().visible, "works before a run starts")


func _test_lives() -> void:
	_ctl.start_run(1)
	_check(_lives_text() == "20", "starting lives")
	_ctl.lives.lose(3)
	_check(_lives_text() == "17", "after losing 3")
	_ctl.lives.gain(1)
	_check(_lives_text() == "18", "after gaining 1")


func _test_lives_replaced() -> void:
	_ctl.start_run(1)
	var old := _ctl.lives
	old.lose(5)
	_check(_flash_alpha() == 1.0, "losing lives flashes")
	_ctl.start_run(2, Lives.new(25))
	_check(_lives_text() == "25" and _flash_alpha() == 0.0, "a new run shows its own lives, without a flash")
	old.lose(1)
	_check(_lives_text() == "25" and old.lives_changed.get_connections().is_empty(), "the old lives are let go")
	_ctl.lives.lose(1)
	_check(_lives_text() == "24", "the new ones are followed")


func _test_flash() -> void:
	_ctl.start_run(1)
	_ctl.lives.lose(1)
	_check(_flash_alpha() == 1.0, "flash starts")
	await create_timer(Hud.FLASH_SECONDS * 0.5).timeout
	_check(_flash_alpha() > 0.0 and _flash_alpha() < 1.0, "flash fades (alpha %s)" % _flash_alpha())
	_ctl.lives.lose(1)
	_check(_flash_alpha() == 1.0, "another loss starts it again")
	await create_timer(Hud.FLASH_SECONDS + 0.2).timeout
	_check(_flash_alpha() == 0.0, "flash ends")
	_ctl.lives.gain(1)
	_check(_flash_alpha() == 0.0, "gaining a life doesn't flash")


func _test_sugar() -> void:
	_check(_sugar_text() == "3 / 3", "full Sugar")
	_sugar.spend(2)
	_check(_sugar_text() == "1 / 3", "spent")
	_sugar.gain(4)
	_check(_sugar_text() == "5 / 3", "more than the refill")
	_sugar.per_round = 5
	_hud.refresh()
	_check(_sugar_text() == "5 / 5", "refresh() shows a new per_round")


func _test_wave_number() -> void:
	_ctl.start_run(1)
	_check(_wave_text() == "1 / 10", "wave 1")
	_ctl.end_build_phase()
	_ctl.skip_wave()
	_check(_wave_text() == "1 / 10", "still wave 1 in the reward phase")
	_ctl.finish_reward()
	_check(_wave_text() == "2 / 10", "wave 2")


# --- Preview ---

func _test_preview() -> void:
	_ctl.start_run(1)
	_ctl.seen_enemies = [&"pea_pod"]
	_set_groups([_group("pea_pod", 4), _group("onion", 1), _group("pea_pod", 2)])
	var rows := _rows()
	_check(rows.size() == 2, "one row per type")
	var pea := rows[0]
	var onion := rows[1]
	_check(pea.get_node("Main/Name").text == "Pea Pod" and pea.get_node("Main/Count").text == "x6", "name, count")
	_check(pea.get_node("Main/Swatch/Fill").color == _enemy("pea_pod").color, "colour")
	_check(not pea.get_node("Extra").visible, "nothing extra for a known type that doesn't split")
	_check(onion.get_node("Extra").visible and onion.get_node("Extra/NewBadge").visible, "NEW badge")
	_check(onion.get_node("Extra/SplitNote").text == "splits into 2 Onion Sprouts", "split note")
	var preview := _ctl.get_wave_preview()
	_check(_text("WavePreviewPanel/Content/Totals") == "7 enemies\n%d health\n8 lives at risk"
			% roundi(preview.total_health), "totals (got %s)" % _text("WavePreviewPanel/Content/Totals").c_escape())
	_check(not _panel().get_node("Content/Sabotage").visible, "no sabotage line")
	_ctl.upcoming_wave.remove_enemy_type(&"onion")
	_check(_rows().size() == 1, "a removed type is gone")
	_ctl.upcoming_wave.remove_enemy_type(&"pea_pod")
	_check(_rows().is_empty() and _text("WavePreviewPanel/Content/Totals") == "No enemies", "empty wave")


func _test_preview_follows_wave() -> void:
	_ctl.start_run(1)
	var first := _ctl.upcoming_wave
	first.health_multiplier = 0.8
	_check(_sabotage() == "-20% health" and _panel().get_node("Content/Sabotage").visible, "health sabotage")
	first.slow_down(0.7)
	_check(_sabotage() == "-20% health\n-30% speed", "and speed")
	first.slow_down(0.5)
	_check(_sabotage() == "-20% health\n-50% speed (min)", "at the floor")
	_ctl.end_build_phase()
	_check(first.changed.get_connections().is_empty(), "the wave is let go when it starts")
	_ctl.skip_wave()
	_ctl.finish_reward()
	var second := _ctl.upcoming_wave
	_check(second != first and _panel().visible and not _panel().get_node("Content/Sabotage").visible,
			"the next wave starts without sabotage")
	_check(second.changed.get_connections().size() == 1, "connected to the new wave once")
	second.slow_down(0.7)
	_check(_sabotage() == "-30% speed", "sabotage of the new wave shows")
	first.health_multiplier = 0.1
	_check(_sabotage() == "-30% speed", "the old wave no longer matters")


func _test_preview_phases() -> void:
	_ctl.total_waves = 2
	var title := _panel().get_node("Content/Title") as Label
	var rows := _panel().get_node("Content/Rows") as Control
	_ctl.start_run(1)
	_check(_panel().visible and title.text == "Next wave" and rows.visible, "BUILD: the preview")
	_ctl.end_build_phase()
	_check(_panel().visible and title.text == "Enemies left" and not rows.visible and _rows().is_empty()
			and not _panel().get_node("Content/Totals").visible, "WAVE: enemies left, no preview")
	_ctl.skip_wave()
	_check(_ctl.phase == Phase.REWARD and not _panel().visible, "REWARD: no panel")
	_ctl.finish_reward()
	_check(_panel().visible and title.text == "Next wave" and rows.visible and not _rows().is_empty()
			and not _panel().get_node("Content/Count").visible, "BUILD: the preview again")
	_ctl.end_build_phase()
	_ctl.skip_wave()
	_check(_ctl.phase == Phase.WON and not _panel().visible, "WON: no panel")
	_ctl.start_run(1)
	_ctl.lives.lose(20)
	_check(_ctl.phase == Phase.LOST and not _panel().visible and _lives_text() == "0", "LOST: no panel")


func _test_enemies_left() -> void:
	_ctl.start_run(1)
	_check(not _hud.is_processing(), "nothing to do each frame in BUILD")
	_set_groups([_group("onion", 1), _group("pea_pod", 2)])
	_ctl.end_build_phase()
	var shown := func() -> String:
		_hud._process(0.0)
		return _text("WavePreviewPanel/Content/Count")
	_check(_text("WavePreviewPanel/Content/Count") == "3" and _hud.is_processing(), "all still to come")
	_spawner.advance(1.0)
	_check(shown.call() == "3", "one on the map, two to come")
	_spawner.get_alive_enemies()[0].take_damage(1e9)
	_check(shown.call() == "4", "the onion became two")
	for sprout in _spawner.get_alive_enemies():
		sprout.take_damage(1e9)
	_check(shown.call() == "2", "both sprouts dead")
	_ctl.skip_wave()
	_check(not _hud.is_processing(), "stops after the wave")


func _test_loaded_run() -> void:
	_ctl.start_run(1)
	_ctl.lives.lose(4)
	_ctl.upcoming_wave.slow_down(0.8)
	var save: Dictionary = JSON.parse_string(JSON.stringify(_ctl.to_dict()))
	_ctl.start_run(5)
	_check(_lives_text() == "20" and _sabotage() == "", "test setup: another run")
	_check(_ctl.from_dict(save), "test setup: loaded")
	_check(_lives_text() == "16" and _sabotage() == "-20% speed" and _flash_alpha() == 0.0, "a loaded run is shown")
	_ctl.lives.lose(1)
	_ctl.upcoming_wave.health_multiplier = 0.8
	_check(_lives_text() == "15" and _sabotage() == "-20% health\n-20% speed", "and followed")


func _test_started_before_setup() -> void:
	_hud.free()
	_hud = HudScene.instantiate()
	_layer.add_child(_hud)
	_ctl.start_run(1)
	_hud.setup(_ctl, _sugar, _camera)
	_check(_lives_text() == "20" and _wave_text() == "1 / 10" and _rows().size() > 0, "shows a run already going")


func _test_texts() -> void:
	var wave := WaveData.new()
	wave.groups = [_group("pea_pod", 1)]
	wave.health_multiplier = 1.25
	var preview := WavePreview.new(wave)
	_check(WavePreviewPanel.get_totals_text(preview).begins_with("1 enemy\n")
			and WavePreviewPanel.get_totals_text(preview).ends_with("\n1 life at risk"), "singular")
	_check(WavePreviewPanel.get_sabotage_text(preview) == "+25% health", "a stronger wave")


func _test_ignores_input() -> void:
	_ctl.start_run(1)
	var nodes: Array[Node] = [_hud]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		_check((node as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s ignores taps" % node.name)
		nodes.append_array(node.get_children())


# --- Layout ---

## The fullest HUD: every enemy type, all new, with both kinds of sabotage.
func _make_worst_case() -> void:
	_ctl.wave_number = 10
	_sugar.gain(10)
	_set_groups([_group("pea_pod", 25), _group("carrot", 12), _group("onion", 10), _group("potato", 10)])
	_ctl.upcoming_wave.health_multiplier = 0.5
	_ctl.upcoming_wave.slow_down(0.5)
	_hud.refresh()


func _test_layout() -> void:
	# Desktop, the test phone (172 px cutout on the left), the phone turned around, 4:3,
	# and a screen wide enough for the large text. Then the units per map cell.
	var cases: Array[Array] = [
		[Vector2i(1920, 1080), Rect2(0, 0, 1920, 1080), 92.5],
		[Vector2i(2410, 1080), Rect2(172, 0, 2238, 1080), 112.375],
		[Vector2i(2410, 1080), Rect2(0, 0, 2238, 1080), 112.375],
		[Vector2i(1920, 1440), Rect2(0, 0, 1920, 1440), 92.5],
		[Vector2i(2600, 1080), Rect2(0, 0, 2600, 1080), 1012.0 / 9.0],
	]
	for case in cases:
		var safe: Rect2 = case[1]
		root.size = case[0]
		_set_up(false)
		_camera.safe = safe
		_ctl.start_run(1)
		var placer := TowerPlacer.new()
		_map.add_child(placer)
		var deck := Deck.new()
		var cards: Array[CardData] = []
		for i in Deck.MAX_HAND_SIZE:
			cards.append(CardRegistry.get_card(&"wilt"))
		deck.setup(cards, 1)
		deck.draw(Deck.MAX_HAND_SIZE)
		var sel := HandSelection.new(deck, CardPlayer.new(CardContext.new(_ctl, placer, _sugar, deck)))
		var hand: HandView = HandScene.instantiate()
		_layer.add_child(hand)
		hand.setup(sel, _camera)
		var start: StartWaveButton = StartScene.instantiate()
		_layer.add_child(start)
		start.setup(_ctl, _camera)
		_hud.setup(_ctl, _sugar, _camera)
		_make_worst_case()
		# The first card of a full hand puts the confirm button furthest left.
		sel.tap_card(deck.hand[0])
		for i in 4:
			await process_frame

		var column := Hud.get_column_rect(safe, _camera.current_fit)
		var confirm: Control = hand.get_node("Confirm")
		_check(confirm.visible, "%s: test setup: the confirm button shows" % [case])
		for panel: Control in [_hud.get_node("Column/Stats"), _panel()]:
			var rect := panel.get_global_rect()
			var label := "%s: %s %s" % [case, panel.name, rect]
			_check(panel.is_visible_in_tree() and safe.encloses(rect), label + " is in the safe area")
			_check(column.grow(0.5).encloses(rect), label + " is in its column %s" % column)
			_check(rect.end.y <= safe.end.y - HandView.RAISED_HEIGHT, label + " is above the hand")
			_check(not rect.intersects(confirm.get_global_rect()), label + " is clear of the confirm button")
			_check(not rect.intersects(start.get_global_rect()), label + " is clear of Start wave")
			_check(not rect.intersects(_camera.current_fit.grid_screen_rect), label + " is clear of the map")
			_check_contained(panel, str(case))
		var zoom := _camera.current_fit.zoom
		print("HUD layout %s: column %s, panel ends at %d of %d, %.1f units per cell" % [case[0], column,
				_panel().get_global_rect().end.y, column.end.y, zoom * _map.grid.cell_size])
		_check(absf(zoom * _map.grid.cell_size - case[2]) < 0.01, "%s: size of the map's cells" % [case])
		for row in _rows():
			_check(row.find_child("NewBadge", true, false).is_visible_in_tree(), "%s: every type has its badge" % [case])
		var font := (_hud.get_node("Column/WavePreviewPanel/Content/Title") as Label).get_theme_font_size("font_size")
		_check(font == (Hud.FONT_SIZES_LARGE if case[0].x > 2410 else Hud.FONT_SIZES)[0],
				"%s: text size %d" % [case, font])
		_tear_down()


## Every visible label is inside its panel and shows its whole text.
func _check_contained(panel: Control, label: String) -> void:
	for node in panel.find_children("*", "Label", true, false):
		var text := node as Label
		if not text.is_visible_in_tree():
			continue
		_check(panel.get_global_rect().encloses(text.get_global_rect()), "%s: '%s' is inside its panel" % [label, text.text])
		_check(text.get_visible_line_count() == text.get_line_count(), "%s: '%s' shows all lines" % [label, text.text])
		if text.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var needed := text.get_theme_font("font").get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
					text.get_theme_font_size("font_size")).x
			_check(needed <= text.size.x + 0.5, "%s: '%s' isn't cut off (%s > %s)" % [label, text.text, needed, text.size.x])


# --- The hand demo ---

func _test_demo() -> void:
	var demo: Node = DemoScene.instantiate()
	root.add_child(demo)
	for i in 3:
		await process_frame
	_hud = demo.get_node("Hud/RunHud")
	var run: RunController = demo.get_node("RunController")
	var hand: HandView = demo.get_node("Hud/HandView")
	var sel: HandSelection = hand.get("_selection")
	var deck: Deck = demo.get("_deck")
	_check(_lives_text() == "20" and _sugar_text() == "3 / 3" and _wave_text() == "1 / 10", "demo: the first values")
	_check(hand.get_node_or_null("Sugar") == null, "demo: Sugar is only shown once")
	deck.setup([CardRegistry.get_card(&"wilt")], 1)
	deck.start_turn()
	sel.tap_card(deck.hand[0])
	sel.confirm()
	_check(_sabotage() == "-20% health" and _sugar_text() == "1 / 3", "demo: playing Wilt shows in the HUD")
	run.end_build_phase()
	_check(_text("WavePreviewPanel/Content/Title") == "Enemies left", "demo: the wave")
	run.skip_wave()
	run.finish_reward()
	_check(_wave_text() == "2 / 10" and _sugar_text() == "3 / 3" and _sabotage() == "", "demo: the next build phase")
	demo.free()
