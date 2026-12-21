extends Node2D
## Debug demo for the Enemy scene (T10): sends Pea Pods, Carrots and Potatoes
## down the meadow path in a loop. Click or tap an enemy to deal CLICK_DAMAGE.
## Event messages go to the output/console.
##
## Run: open scenes/debug/enemy_demo.tscn in the editor and press F6 (Run
## Current Scene), or from the command line:
##   godot --path <project> res://scenes/debug/enemy_demo.tscn
## Not part of the game; safe to delete once real waves exist (T23).

const EnemyScene := preload("res://scenes/enemies/enemy.tscn")
const TYPES: Array[EnemyData] = [
	preload("res://data/enemies/pea_pod.tres"),
	preload("res://data/enemies/carrot.tres"),
	preload("res://data/enemies/potato.tres"),
]
const SPAWN_INTERVAL := 1.5
const CLICK_DAMAGE := 5.0

@onready var _map: Map = $Map

var _timer := 0.0
var _next_type := 0
## Lives (T12). Spawning carries on after game over so the demo stays usable.
var _lives := Lives.new()


func _ready() -> void:
	_lives.lives_changed.connect(func(cur: int, prev: int) -> void: print("Lives: %d -> %d" % [prev, cur]))
	_lives.game_over.connect(func() -> void: print("GAME OVER"))
	_spawn()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= SPAWN_INTERVAL:
		_timer -= SPAWN_INTERVAL
		_spawn()


func _unhandled_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	var pressed: bool = (mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT) \
			or (touch != null and touch.pressed)
	if not pressed:
		return
	var click := _map.get_local_mouse_position()
	for enemy: Enemy in _map.get_children().filter(func(n: Node) -> bool: return n is Enemy):
		if enemy.is_alive() and enemy.position.distance_to(click) <= enemy.data.get_size_px(_map.grid.cell_size) * 0.5:
			enemy.take_damage(CLICK_DAMAGE)
			print("%s hit: %s / %s" % [enemy.data.display_name, enemy.health, enemy.max_health])
			return


func _spawn() -> void:
	var enemy: Enemy = EnemyScene.instantiate()
	enemy.setup(TYPES[_next_type], _map.path, _map.grid.cell_size)
	_next_type = (_next_type + 1) % TYPES.size()
	enemy.died.connect(func(e: Enemy) -> void: print("%s died" % e.data.display_name))
	enemy.reached_exit.connect(
			func(e: Enemy) -> void: print("%s escaped (costs %d %s)" % [e.data.display_name,
					e.data.lives_cost, "life" if e.data.lives_cost == 1 else "lives"]))
	_lives.track_enemy(enemy)
	_map.add_child(enemy)
