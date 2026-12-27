extends Node2D
## Debug demo for the wave spawner (T23): runs wave_example.tres on the meadow
## with a Lives. Events go to the output/console.
##
##   Tap / click      hit the enemy under it; between waves, start the next wave
##   Space or Enter   start the next wave
##   S                stop the running wave
##   F                toggle 2x speed
##
## The first wave starts by itself. After a game over, the next wave starts with
## full lives again.
##
## Run: open scenes/debug/wave_demo.tscn in the editor and press F6 (Run Current
## Scene), or from the command line:
##   godot --path <project> res://scenes/debug/wave_demo.tscn
## Not part of the game; safe to delete once the run controller exists (T26).

const WAVE: WaveData = preload("res://data/waves/wave_example.tres")
const TAP_DAMAGE := 10.0
## Extra reach around an enemy, in px, so small ones can be hit with a finger.
const TAP_MARGIN := 30.0

@onready var _map: Map = $Map
@onready var _spawner: WaveSpawner = $Map/WaveSpawner

var _lives: Lives
var _wave_number := 0
var _taps := TapDetector.new()


func _ready() -> void:
	_spawner.enemy_spawned.connect(_on_enemy_spawned)
	_spawner.wave_finished.connect(_on_wave_finished)
	_start_next_wave()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if _taps.process_event(event):
		if _spawner.is_running():
			_hit_enemy_at(_map.get_local_mouse_position())
		else:
			_start_next_wave()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_SPACE, KEY_ENTER:
			if not _spawner.is_running():
				_start_next_wave()
		KEY_S:
			if _spawner.is_running():
				print("Wave %d stopped: %s" % [_wave_number, _spawner.stop_wave()])
				_print_prompt()
		KEY_F:
			Engine.time_scale = 1.0 if Engine.time_scale > 1.0 else 2.0
			print("Speed: %sx" % Engine.time_scale)


func _start_next_wave() -> void:
	if _lives == null or _lives.is_game_over():
		_lives = Lives.new()
		_lives.lives_changed.connect(func(cur: int, prev: int) -> void: print("Lives: %d -> %d" % [prev, cur]))
		_lives.game_over.connect(_on_game_over)
		_spawner.lives = _lives
		_wave_number = 0
	_wave_number += 1
	print("Wave %d started: %d enemies, %s" % [_wave_number, WAVE.get_enemy_count(), _lives_text()])
	_spawner.start_wave(WAVE)


func _on_enemy_spawned(enemy: Enemy) -> void:
	print("Spawned %s (%d/%d)" % [enemy.data.display_name, _spawner.get_stats()["spawned"],
			WAVE.get_enemy_count()])


func _on_wave_finished(stats: Dictionary) -> void:
	print("Wave %d finished: %s, %s left" % [_wave_number, stats, _lives_text()])
	_print_prompt()


func _on_game_over() -> void:
	print("GAME OVER in wave %d: %s" % [_wave_number, _spawner.stop_wave()])
	_print_prompt()


func _lives_text() -> String:
	return "%d %s" % [_lives.current, "life" if _lives.current == 1 else "lives"]


func _print_prompt() -> void:
	print("Tap or press Space for the next wave")


func _hit_enemy_at(point: Vector2) -> void:
	for enemy in _spawner.get_alive_enemies():
		var reach := enemy.data.get_size_px(_map.grid.cell_size) * 0.5 + TAP_MARGIN
		if enemy.position.distance_to(point) <= reach:
			enemy.take_damage(TAP_DAMAGE)
			print("%s hit: %s / %s" % [enemy.data.display_name, enemy.health, enemy.max_health])
			return
