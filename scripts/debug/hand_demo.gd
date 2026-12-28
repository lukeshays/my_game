extends Node2D
## Debug demo for the hand UI (T32) and the HUD (T41): a whole run played with cards.
##
##   Tap / click a card        select it; again, or empty space, to cancel
##   Tap a highlighted target  play the selected card there; just beside it works too
##   "Play on the next wave"   play the selected sabotage card
##   "Play"                    play the selected economy card
##   Tap / click a tower       without a selected card: show its range, stats and upgrades
##   Tap / click any cell      without a selected card: fold the hand; tap it again to raise it
##   "Start wave" (right)      start the wave
##   After a wave              tap one of the 3 cards and take it, or skip
##   "New run" (top right)     once the run is won or lost
##   Space                     Start wave or New run, whichever is enabled
##   K                         skip the running wave
##   F                         toggle 2x speed
##   N                         new run at any time, giving up the current one
##
## The run is saved in user://hand_demo_run.json and resumed at the next launch. If the
## demo was closed during a wave, it resumes in the build phase before that wave.
##
## The deck is one of every card, plus 2 more Jellybean Shooter and 1 more Cotton
## Candy Cloud, so that every upgrade soon has a tower to go on.
##
## Run: open scenes/debug/hand_demo.tscn in the editor and press F6 (Run Current
## Scene), or from the command line:
##   godot --path <project> res://scenes/debug/hand_demo.tscn
## Not part of the game; safe to delete once the real run screen exists.

const TOWER_INFO_FONT_SIZE := 28
## Not RunSave.PATH: the real game must not resume a run with the demo's deck.
const SAVE_PATH := "user://hand_demo_run.json"
const CHARACTER_ID := &"placeholder"

## Where to save. Change it before adding the demo to the tree; "" never saves.
var save_path := SAVE_PATH

@onready var _run: RunController = $RunController
@onready var _placer: TowerPlacer = $Map/TowerPlacer
@onready var _selector: CellSelector = $Map/CellSelector
@onready var _ranges: TargetingOverlay = $Map/TargetingOverlay
@onready var _targets: CardTargetOverlay = $Map/CardTargetOverlay
@onready var _camera: MapCamera = $MapCamera
@onready var _hand: HandView = $Hud/HandView
@onready var _hud: Hud = $Hud/RunHud
@onready var _bar: Control = $Hud/Bar
@onready var _next_button: Button = $Hud/Bar/NextButton
@onready var _start_wave: StartWaveButton = $Hud/StartWaveButton
@onready var _reward: RewardScreen = $Hud/RewardScreen
@onready var _status: Label = $Hud/Bar/Status

var _deck := Deck.new()
var _sugar := Sugar.new()
var _character: CharacterData
## Stats and upgrades of the selected tower, next to it on the map.
var _tower_info := Label.new()


func _ready() -> void:
	# A headless test (--script) must not touch the save of whoever runs it.
	if save_path == SAVE_PATH and get_tree().get_script() != null:
		save_path = ""
	var saved := RunSave.read(save_path) if save_path != "" else {}
	_character = RunSave.get_character(saved)
	if _character == null:
		_character = CharacterRegistry.get_character(CHARACTER_ID)
	SugarRunLink.link(_sugar, _run)
	DeckRunLink.link(_deck, _run)
	var player := CardPlayer.new(CardContext.new(_run, _placer, _sugar, _deck))
	PassiveRunLink.link(_character.passive, player) # After the other links.
	var selection := HandSelection.new(_deck, player)
	_targets.setup(selection)
	_hand.setup(selection, _camera, _selector)
	_start_wave.setup(_run, _camera)
	_hud.setup(_run, _sugar, _camera)
	_reward.character = _character
	_reward.setup(_run, _deck, _camera)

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
	if save_path != "":
		var autosave := RunAutosave.new()
		autosave.setup(player, _character, save_path)
		add_child(autosave)
	if not saved.is_empty() and RunSave.restore(saved, player.context, _character):
		print("Hand demo: resumed wave %d of %d (%s phase) from %s" % [_run.wave_number,
				_run.total_waves, "reward" if _run.phase == RunController.Phase.REWARD else "build", save_path])
	else:
		print("Hand demo: no usable save, starting a new run")
		_start_run()


func _process(_delta: float) -> void:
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
		KEY_N:
			_start_run()


func _next() -> void:
	match _run.phase:
		RunController.Phase.BUILD:
			_run.end_build_phase()
		RunController.Phase.WON, RunController.Phase.LOST:
			_start_run()


## Discards the current run and its save.
func _start_run() -> void:
	if save_path != "":
		RunSave.delete(save_path)
	_selector.deselect()
	_placer.clear()
	var run_seed := WaveGenerator.new_run_seed()
	_deck.setup(_make_cards(), run_seed)
	_run.start_run(run_seed, PassiveRunLink.make_lives(_character.passive))


func _make_cards() -> Array[CardData]:
	var cards := CardRegistry.get_all()
	for id: StringName in [&"jellybean_shooter", &"jellybean_shooter", &"cotton_candy_cloud"]:
		cards.append(CardRegistry.get_card(id))
	return cards


func _on_phase_changed(phase: RunController.Phase, _previous: RunController.Phase) -> void:
	_next_button.disabled = phase not in [RunController.Phase.WON, RunController.Phase.LOST]


## Debug-only controls, above the Start wave button in the column it reserves.
func _place_bar() -> void:
	var safe := _camera.get_safe_rect()
	_bar.position = Vector2(safe.end.x - StartWaveButton.GAP - StartWaveButton.SIZE.x,
			safe.position.y + StartWaveButton.GAP)


func _get_status() -> String:
	return "DEBUG\nDraw %d\nDiscard %d\nExhaust %d" % [
			_deck.draw_pile.size(), _deck.discard_pile.size(), _deck.exhaust_pile.size()]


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
	if tower.splash_radius > 0.0:
		lines.append("Splash radius %s" % CardEffect.format_number(tower.splash_radius))
	if tower.slow_amount > 0.0:
		lines.append("Slows by %d%%" % roundi(tower.slow_amount * 100.0))
	var counts: Dictionary[StringName, int] = {}
	for id in tower.upgrades:
		counts[id] = counts.get(id, 0) + 1
	for id in counts:
		var card := CardRegistry.get_card(id)
		lines.append("+ %s x%d" % [card.display_name if card != null else String(id), counts[id]])
	if counts.is_empty():
		lines.append("No upgrades")
	return "\n".join(lines)
