extends Node2D
## Debug demo for tower targeting (T17): enemies walk the meadow path in a loop
## and a red line joins each tower to its target. Towers here only aim; see
## combat_demo.tscn for shooting.
##
## - Tap a free cell to place a tower. Its range circle stays on while its cell
##   is selected; tap a tower to show its range, tap it again to hide it.
## - Tap a path cell to kill the enemies on it and see towers switch target.
## - Press R to show or hide every range circle.
##
## Run: open scenes/debug/targeting_demo.tscn in the editor and press F6 (Run
## Current Scene), or from the command line:
##   godot --path <project> res://scenes/debug/targeting_demo.tscn
## Not part of the game; safe to delete once towers shoot at real waves.

const EnemyScene := preload("res://scenes/enemies/enemy.tscn")
## Slowest first, so faster enemies overtake and towers change target.
const TYPES: Array[EnemyData] = [
	preload("res://data/enemies/potato.tres"),
	preload("res://data/enemies/pea_pod.tres"),
	preload("res://data/enemies/carrot.tres"),
]
const SPAWN_INTERVAL := 1.5
const START_CELLS: Array[Vector2i] = [Vector2i(2, 3), Vector2i(5, 5)]

@onready var _map: Map = $Map
@onready var _placer: TowerPlacer = $Map/TowerPlacer
@onready var _selector: CellSelector = $Map/CellSelector
@onready var _overlay: TargetingOverlay = $Map/TargetingOverlay

var _tower_data := _make_tower_data()
var _next_type := 0
var _timer := 0.0


func _ready() -> void:
	_selector.cell_selected.connect(_on_cell_selected)
	_selector.cell_deselected.connect(func(_cell: Vector2i) -> void: _overlay.selected_tower = null)
	_placer.tower_placed.connect(func(tower: Tower, _cell: Vector2i) -> void: tower.fire_rate = 0.0)
	for cell in START_CELLS:
		_placer.place(cell, _tower_data)
	_spawn()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= SPAWN_INTERVAL:
		_timer -= SPAWN_INTERVAL
		_spawn()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.keycode == KEY_R:
		_overlay.show_all_ranges = not _overlay.show_all_ranges


func _on_cell_selected(cell: Vector2i) -> void:
	if _map.grid.get_cell_state(cell) == GridModel.CellState.PATH:
		_selector.deselect()
		_kill_enemies_on(cell)
		return
	var tower := _placer.get_tower_at(cell)
	if tower == null:
		tower = _placer.place(cell, _tower_data)
	_overlay.selected_tower = tower


func _kill_enemies_on(cell: Vector2i) -> void:
	for enemy: Enemy in get_tree().get_nodes_in_group(Enemy.GROUP):
		if _map.grid.world_to_grid(enemy.position) == cell:
			enemy.take_damage(enemy.health)


func _spawn() -> void:
	var enemy: Enemy = EnemyScene.instantiate()
	enemy.setup(TYPES[_next_type], _map.path, _map.grid.cell_size)
	_next_type = (_next_type + 1) % TYPES.size()
	_map.add_child(enemy)


static func _make_tower_data() -> TowerData:
	var data := TowerData.new()
	data.id = &"demo_tower"
	data.display_name = "Demo Tower"
	return data
