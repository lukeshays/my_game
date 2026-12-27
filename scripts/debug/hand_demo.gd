extends Node2D
## Debug demo for the hand UI (T32): a whole run played with cards.
##
##   Tap / click a card        select it; again, or empty space, to cancel
##   Tap a highlighted target  play the selected card there
##   "Play on the next wave"   play the selected sabotage card
##   Tap / click a tower       without a selected card: show its range, stats and upgrades
##   "Start wave" (right)      start the wave
##   "Continue" (top left)     skip the reward pause / new run
##   Space                     whichever of those two buttons is enabled
##   K                         skip the running wave
##   F                         toggle 2x speed
##
## The deck is 5 Jellybean Shooter, 3 Sour Coating, 1 Wilt, 1 copy of Wilt that
## exhausts and 3 Slow Syrup (-30% speed). The last two are made here because no
## real card does that yet. Two Slow Syrup bring a wave to the speed floor, and
## then a third is refused.
##
## Run: open scenes/debug/hand_demo.tscn in the editor and press F6 (Run Current
## Scene), or from the command line:
##   godot --path <project> res://scenes/debug/hand_demo.tscn
## Not part of the game; safe to delete once the real run screen exists.

const REWARD_PAUSE := 2.0
const BAR_MARGIN := 16.0
const TOWER_INFO_FONT_SIZE := 28

@onready var _run: RunController = $RunController
@onready var _placer: TowerPlacer = $Map/TowerPlacer
@onready var _selector: CellSelector = $Map/CellSelector
@onready var _ranges: TargetingOverlay = $Map/TargetingOverlay
@onready var _targets: CardTargetOverlay = $Map/CardTargetOverlay
@onready var _camera: MapCamera = $MapCamera
@onready var _hand: HandView = $Hud/HandView
@onready var _bar: Control = $Hud/Bar
@onready var _next_button: Button = $Hud/Bar/NextButton
@onready var _start_wave: StartWaveButton = $Hud/StartWaveButton
@onready var _status: Label = $Hud/Bar/Status

var _deck := Deck.new()
var _sugar := Sugar.new()
var _reward_left := 0.0
## Stats and upgrades of the selected tower, next to it on the map.
var _tower_info := Label.new()


func _ready() -> void:
	SugarRunLink.link(_sugar, _run)
	DeckRunLink.link(_deck, _run)
	var player := CardPlayer.new(CardContext.new(_run, _placer, _sugar))
	var selection := HandSelection.new(_deck, player)
	_targets.setup(selection)
	_hand.setup(selection, _camera)
	_start_wave.setup(_run, _camera)

	_camera.fitted.connect(func(_fit: MapCamera.Fit) -> void: _place_bar())
	_place_bar()
	_selector.cell_selected.connect(func(cell: Vector2i) -> void:
			_ranges.selected_tower = _placer.get_tower_at(cell))
	_selector.cell_deselected.connect(func(_cell: Vector2i) -> void: _ranges.selected_tower = null)
	_add_tower_info()
	_next_button.pressed.connect(_next)
	_run.phase_changed.connect(_on_phase_changed)
	player.card_played.connect(func(card: CardData, target: Variant) -> void:
			print("Hand demo: played %s on %s" % [card.id, target]))
	_start_run()


func _process(delta: float) -> void:
	if _run.phase == RunController.Phase.REWARD:
		_reward_left -= delta
		if _reward_left <= 0.0:
			_run.finish_reward()
	_status.text = _get_status()
	_update_tower_info()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_SPACE:
			_next()
		KEY_K:
			if _run.phase == RunController.Phase.WAVE:
				_run.skip_wave()
		KEY_F:
			Engine.time_scale = 1.0 if Engine.time_scale > 1.0 else 2.0


func _next() -> void:
	match _run.phase:
		RunController.Phase.BUILD:
			_run.end_build_phase()
		RunController.Phase.REWARD:
			_run.finish_reward()
		RunController.Phase.WON, RunController.Phase.LOST:
			_start_run()


func _start_run() -> void:
	_selector.deselect()
	_placer.clear()
	var run_seed := WaveGenerator.new_run_seed()
	_deck.setup(_make_cards(), run_seed)
	_run.start_run(run_seed)


func _make_cards() -> Array[CardData]:
	var shooter := CardRegistry.get_card(&"jellybean_shooter")
	var coating := CardRegistry.get_card(&"sour_coating")
	var wilt := CardRegistry.get_card(&"wilt")
	var wilt_once: CardData = wilt.duplicate()
	wilt_once.exhausts = true
	var syrup := _make_slow_syrup()
	return [shooter, shooter, shooter, shooter, shooter, coating, coating, coating, wilt, wilt_once,
			syrup, syrup, syrup]


## Not in CardRegistry, so a deck with it can't be saved.
func _make_slow_syrup() -> CardData:
	var effect := SabotageWaveEffect.new()
	effect.speed_multiplier = 0.7
	var card := CardData.new()
	card.id = &"demo_slow_syrup"
	card.display_name = "Slow Syrup"
	card.description = "Enemies in the next wave have {speed} speed."
	card.type = CardData.Type.SABOTAGE
	card.effect = effect
	return card


func _on_phase_changed(phase: RunController.Phase, _previous: RunController.Phase) -> void:
	_reward_left = REWARD_PAUSE
	var run_over := phase in [RunController.Phase.WON, RunController.Phase.LOST]
	_next_button.text = "New run\n(Space)" if run_over else "Continue\n(Space)"
	_next_button.disabled = not run_over and phase != RunController.Phase.REWARD


## The bar is in the column that the camera's left margin keeps free.
func _place_bar() -> void:
	_bar.position = _camera.get_safe_rect().position + Vector2(BAR_MARGIN, BAR_MARGIN)


func _get_status() -> String:
	var lines := PackedStringArray([
		RunController.Phase.find_key(_run.phase),
		"Wave %d/%d" % [_run.wave_number, _run.total_waves],
		"Lives %d" % _run.lives.current,
		"",
		"Draw %d" % _deck.draw_pile.size(),
		"Discard %d" % _deck.discard_pile.size(),
		"Exhaust %d" % _deck.exhaust_pile.size(),
	])
	if _run.upcoming_wave != null:
		lines.append("")
		lines.append("Next wave:")
		lines.append("%d enemies" % _run.upcoming_wave.get_enemy_count())
		lines.append("%d%% health" % roundi(_run.upcoming_wave.health_multiplier * 100.0))
		lines.append("%d%% speed%s" % [roundi(_run.upcoming_wave.speed_multiplier * 100.0),
				"" if _run.upcoming_wave.can_slow_down() else " min"])
	return "\n".join(lines)


func _add_tower_info() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.12, 0.08, 0.06, 0.85)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(10)
	_tower_info.add_theme_stylebox_override("normal", box)
	_tower_info.add_theme_font_size_override("font_size", TOWER_INFO_FONT_SIZE)
	_tower_info.z_index = 3 # Above the range circle.
	_tower_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Map.add_child(_tower_info)


## Right of the selected tower, or left of it near the map's right edge.
func _update_tower_info() -> void:
	var tower := _ranges.selected_tower
	_tower_info.visible = tower != null
	if tower == null:
		return
	_tower_info.text = _get_tower_text(tower)
	_tower_info.size = _tower_info.get_combined_minimum_size()
	var grid: GridModel = $Map.grid
	var cell := Vector2.ONE * grid.cell_size
	var area := Rect2(grid.grid_to_world(Vector2i.ZERO) - cell * 0.5, cell * Vector2(grid.width, grid.height))
	var pos := tower.position + Vector2(cell.x, -cell.y) * 0.5
	if pos.x + _tower_info.size.x > area.end.x:
		pos.x = tower.position.x - cell.x * 0.5 - _tower_info.size.x
	pos.y = clampf(pos.y, area.position.y, maxf(area.position.y, area.end.y - _tower_info.size.y))
	_tower_info.position = pos


## The tower's current stats, and each upgrade card with how often it was played.
func _get_tower_text(tower: Tower) -> String:
	var lines := PackedStringArray([
		tower.data.display_name,
		"Damage %s (base %s)" % [CardEffect.format_number(tower.damage),
				CardEffect.format_number(tower.data.damage)],
		"%s attacks per second" % CardEffect.format_number(tower.fire_rate),
		"Range %s" % CardEffect.format_number(tower.attack_range),
	])
	var counts: Dictionary[StringName, int] = {}
	for id in tower.upgrades:
		counts[id] = counts.get(id, 0) + 1
	for id in counts:
		var card := CardRegistry.get_card(id)
		lines.append("+ %s x%d" % [card.display_name if card != null else String(id), counts[id]])
	if counts.is_empty():
		lines.append("No upgrades")
	return "\n".join(lines)
