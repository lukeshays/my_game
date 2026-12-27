extends Node2D
## Debug demo for the run controller (T26): a whole run of 10 waves.
##
##   Tap / click a free cell   place a Jellybean Shooter (build phase only, no limit)
##   Tap / click a tower       show its range
##   Space, or the button      start the wave / skip the reward pause / new run
##   K                         skip the running wave
##   F                         toggle 2x speed
##
## The reward phase is a placeholder: it moves on by itself after a short pause.
## Phase changes are also printed to the console.
##
## Run: open scenes/debug/run_demo.tscn in the editor and press F6 (Run Current
## Scene), or from the command line:
##   godot --path <project> res://scenes/debug/run_demo.tscn
## Not part of the game; safe to delete once the real run screen exists.

const REWARD_PAUSE := 2.0

@onready var _run: RunController = $RunController
@onready var _placer: TowerPlacer = $Map/TowerPlacer
@onready var _selector: CellSelector = $Map/CellSelector
@onready var _overlay: TargetingOverlay = $Map/TargetingOverlay
@onready var _next_button: Button = $Hud/Bar/NextButton
@onready var _status: Label = $Hud/Bar/Status

var _tower := TowerRegistry.get_tower(&"jellybean_shooter")
var _reward_left := 0.0


func _ready() -> void:
	_selector.cell_selected.connect(_on_cell_selected)
	_selector.cell_deselected.connect(func(_cell: Vector2i) -> void: _overlay.selected_tower = null)
	_next_button.pressed.connect(_next)
	_run.phase_changed.connect(_on_phase_changed)
	_run.wave_finished.connect(func(number: int, stats: Dictionary) -> void:
			print("Run demo: wave %d finished %s" % [number, stats]))
	_run.start_run()


func _process(delta: float) -> void:
	if _run.phase == RunController.Phase.REWARD:
		_reward_left -= delta
		if _reward_left <= 0.0:
			_run.finish_reward()
	_status.text = _get_status()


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
			_selector.deselect()
			_placer.clear()
			_run.start_run()


func _on_cell_selected(cell: Vector2i) -> void:
	var tower := _placer.get_tower_at(cell)
	if tower == null and _run.phase == RunController.Phase.BUILD:
		tower = _placer.place(cell, _tower)
	_overlay.selected_tower = tower


func _on_phase_changed(phase: RunController.Phase, _previous: RunController.Phase) -> void:
	_reward_left = REWARD_PAUSE
	match phase:
		RunController.Phase.BUILD:
			_next_button.text = "Start wave (Space)"
		RunController.Phase.REWARD:
			_next_button.text = "Continue (Space)"
		RunController.Phase.WON, RunController.Phase.LOST:
			_next_button.text = "New run (Space)"
		_:
			_next_button.text = "Wave running"
	_next_button.disabled = phase == RunController.Phase.WAVE
	print("Run demo: %s (seed %d)" % [_get_status(), _run.run_seed])


func _get_status() -> String:
	return "%s    Wave %d/%d    Lives %d" % [RunController.Phase.find_key(_run.phase),
			_run.wave_number, _run.total_waves, _run.lives.current]
