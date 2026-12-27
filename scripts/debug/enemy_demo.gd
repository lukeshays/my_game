extends Node2D
## Debug demo for the Enemy scene (T10): sends Pea Pods, Carrots, Potatoes and
## Onions down the meadow path in a loop. Click or tap an enemy to deal
## CLICK_DAMAGE; an Onion splits when it dies. Event messages go to the
## output/console.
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
	preload("res://data/enemies/onion.tres"),
]
const SPAWN_INTERVAL := 1.5
const CLICK_DAMAGE := 5.0
## Extra reach around an enemy, in px, so small ones can be hit with a finger.
const TAP_MARGIN := 30.0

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


## Hits on press rather than with a TapDetector, which waits for the release: by
## then a fast enemy has walked away from the finger.
func _unhandled_input(event: InputEvent) -> void:
	# Godot also sends every touch as a mouse event. Skip it, or one tap hits twice.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var mouse := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	var pressed: bool = (mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT) \
			or (touch != null and touch.pressed)
	if not pressed:
		return
	var viewport_pos: Vector2 = touch.position if touch != null else mouse.position
	var click := _map.to_local(get_viewport().get_canvas_transform().affine_inverse() * viewport_pos)
	# The closest one in reach, since split enemies walk close together.
	var closest: Enemy = null
	for enemy: Enemy in _map.get_children().filter(func(n: Node) -> bool: return n is Enemy):
		var reach := enemy.data.get_size_px(_map.grid.cell_size) * 0.5 + TAP_MARGIN
		if enemy.is_alive() and enemy.position.distance_to(click) <= reach and (closest == null
				or enemy.position.distance_to(click) < closest.position.distance_to(click)):
			closest = enemy
	if closest != null:
		closest.take_damage(CLICK_DAMAGE)
		print("%s hit: %s / %s" % [closest.data.display_name, closest.health, closest.max_health])


func _spawn() -> void:
	var enemy: Enemy = EnemyScene.instantiate()
	enemy.setup(TYPES[_next_type], _map.path, _map.grid.cell_size)
	_next_type = (_next_type + 1) % TYPES.size()
	_add(enemy)


func _add(enemy: Enemy) -> void:
	enemy.died.connect(_on_enemy_died)
	enemy.reached_exit.connect(
			func(e: Enemy) -> void: print("%s escaped (costs %d %s)" % [e.data.display_name,
					e.data.lives_cost, "life" if e.data.lives_cost == 1 else "lives"]))
	_lives.track_enemy(enemy)
	_map.add_child(enemy)


func _on_enemy_died(enemy: Enemy) -> void:
	print("%s died" % enemy.data.display_name)
	for child in enemy.create_split_children():
		_add(child)
