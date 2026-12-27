extends Node2D
## Debug demo for towers shooting (T18): waves walk the meadow, towers shoot them
## and escapes cost lives.
##
##   Tap / click a free cell   place a tower of the chosen type
##   Tap / click a tower       show or hide its range
##   T, or the first button    switch between the single-target and splash tower
##   Space, or the second      start the next wave, or stop the running one
##   F, or the third           toggle 2x speed
##
## The first wave starts by itself. After a game over, the next wave starts with
## full lives again and the towers stay. Stopping a wave removes its enemies while
## shots are in the air: the shots should fly on to where the enemies were.
##
## Run: open scenes/debug/combat_demo.tscn in the editor and press F6 (Run Current
## Scene), or from the command line:
##   godot --path <project> res://scenes/debug/combat_demo.tscn
## Not part of the game; safe to delete once the run controller exists (T26).

const WAVE: WaveData = preload("res://data/waves/wave_example.tres")
const SINGLE_CELL := Vector2i(2, 3)
const SPLASH_CELL := Vector2i(5, 6)

@onready var _placer: TowerPlacer = $Map/TowerPlacer
@onready var _selector: CellSelector = $Map/CellSelector
@onready var _overlay: TargetingOverlay = $Map/TargetingOverlay
@onready var _spawner: WaveSpawner = $Map/WaveSpawner
@onready var _tower_button: Button = $Hud/Bar/TowerButton
@onready var _wave_button: Button = $Hud/Bar/WaveButton
@onready var _speed_button: Button = $Hud/Bar/SpeedButton
@onready var _status: Label = $Hud/Bar/Status

var _single := _make_single()
var _splash := _make_splash()
var _chosen := _single
var _lives := Lives.new()
var _wave_number := 0


func _ready() -> void:
	_selector.cell_selected.connect(_on_cell_selected)
	_selector.cell_deselected.connect(func(_cell: Vector2i) -> void: _overlay.selected_tower = null)
	_spawner.wave_finished.connect(func(_stats: Dictionary) -> void: _update_hud())
	_tower_button.pressed.connect(_switch_tower)
	_wave_button.pressed.connect(_toggle_wave)
	_speed_button.pressed.connect(_toggle_speed)
	_placer.place(SINGLE_CELL, _single)
	_placer.place(SPLASH_CELL, _splash)
	_use_lives(_lives)
	_toggle_wave()


func _process(_delta: float) -> void:
	var stats := _spawner.get_stats()
	_status.text = "Wave %d    Lives %d    Killed %d    Escaped %d%s" % [_wave_number, _lives.current,
			stats["killed"], stats["escaped"], "    GAME OVER" if _lives.is_game_over() else ""]


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_T:
			_switch_tower()
		KEY_SPACE:
			_toggle_wave()
		KEY_F:
			_toggle_speed()


func _on_cell_selected(cell: Vector2i) -> void:
	var tower := _placer.get_tower_at(cell)
	if tower == null:
		tower = _placer.place(cell, _chosen)
	_overlay.selected_tower = tower


func _switch_tower() -> void:
	_chosen = _splash if _chosen == _single else _single
	_update_hud()


func _toggle_wave() -> void:
	if _spawner.is_running():
		_spawner.stop_wave()
	else:
		if _lives.is_game_over():
			_use_lives(Lives.new())
			_wave_number = 0
		_wave_number += 1
		_spawner.start_wave(WAVE)
	_update_hud()


func _toggle_speed() -> void:
	Engine.time_scale = 1.0 if Engine.time_scale > 1.0 else 2.0
	_update_hud()


func _use_lives(lives: Lives) -> void:
	_lives = lives
	_lives.game_over.connect(_on_game_over)
	_spawner.lives = _lives


func _on_game_over() -> void:
	_spawner.stop_wave()
	_update_hud()


func _update_hud() -> void:
	_tower_button.text = "Placing: %s (T)" % _chosen.display_name
	_wave_button.text = "%s wave (Space)" % ("Stop" if _spawner.is_running() else "Start")
	_speed_button.text = "Speed %dx (F)" % roundi(Engine.time_scale)


## Demo numbers only. The real towers are T19 and T20.
static func _make_single() -> TowerData:
	var data := TowerData.new()
	data.id = &"demo_single"
	data.display_name = "Single"
	return data


static func _make_splash() -> TowerData:
	var data := TowerData.new()
	data.id = &"demo_splash"
	data.display_name = "Splash"
	data.projectile_type = TowerData.ProjectileType.SPLASH
	data.damage = 6.0
	data.fire_rate = 0.6
	data.projectile_speed = 5.0
	data.splash_radius = 1.0
	data.color = Color(0.45, 0.35, 0.9)
	return data
