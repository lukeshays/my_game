class_name WaveSpawner
extends Node
## Runs one wave at a time: spawns its enemies on the map's path and reports when
## every one of them is dead or has escaped.
##
## Put it as a child of the Map (it uses its parent when `map` is unset). Enemies
## become children of the Map, so they share its local space with the towers.
##
## Timing is a countdown driven by _process() -> advance(delta), not Timer nodes:
## it follows Engine.time_scale and pausing, leftover time carries over so spawns
## never drift, there is nothing to clean up when a wave is stopped, and tests
## can simulate a wave by calling advance() themselves.
##
## Usage:
##   spawner.lives = lives                       # optional
##   spawner.wave_finished.connect(_on_wave_finished)
##   spawner.start_wave(wave)
##
## Enemies that split: the children belong to the wave like any other enemy. They
## are tracked from the moment their parent dies, so the wave can't finish between
## the two, and they cost lives if they escape. They also count in the stats, each
## as one spawned and one killed or escaped, so that spawned = killed + escaped
## still holds at the end of every wave. A killed onion with both sprouts killed
## is 3 spawned, 3 killed; WaveData.get_enemy_count() counts it as 1.

## Emitted by start_wave(), before anything spawns. `wave` is the spawner's own
## copy of the wave.
signal wave_started(wave: WaveData)
## Emitted for each enemy once it is set up, tracked and in the tree. Includes the
## children of an enemy that split.
signal enemy_spawned(enemy: Enemy)
## Emitted once per wave, when everything has spawned and no enemy is left.
## `stats` is what get_stats() returns. Always comes from advance(), never from
## inside start_wave() or an enemy's signal: listeners connected just after
## start_wave() still get it (even for an empty wave), and everyone listening to
## the last enemy (lives, rewards) has been told about it first. The spawner is
## already idle, so a listener may start the next wave. Not emitted for a wave
## ended by stop_wave().
signal wave_finished(stats: Dictionary)

const EnemyScene := preload("res://scenes/enemies/enemy.tscn")

## Countdowns this close to 0 are due. Keeps rounding errors from pushing a spawn
## one frame late.
const TIME_EPSILON := 0.000001

## The map whose path enemies walk. Defaults to the parent if that is a Map.
@export var map: Map

## If set, every spawned enemy is handed to it, so escapes cost lives. Set it
## before start_wave().
var lives: Lives

## The running wave (a copy), or null when idle.
var _wave: WaveData
var _group_index := 0
## Enemies of the current group spawned so far.
var _group_spawned := 0
## Seconds until the next spawn.
var _time_to_next := 0.0
var _alive: Array[Enemy] = []
var _spawned := 0
var _killed := 0
var _escaped := 0


func _ready() -> void:
	if map == null:
		map = get_parent() as Map


func _process(delta: float) -> void:
	advance(delta)


## Starts a copy of `wave`, so changing the original afterwards has no effect.
## Returns false, with an error and without changing anything, if a wave is
## already running, there is no map path, or the wave is invalid. A wave with no
## groups is accepted (removing its only enemy type leaves it like that) and
## finishes on the next frame.
func start_wave(wave: WaveData) -> bool:
	if is_running():
		push_error("WaveSpawner.start_wave: a wave is already running")
		return false
	if map == null or map.path == null:
		push_error("WaveSpawner.start_wave: no map with a path")
		return false
	if wave == null:
		push_error("WaveSpawner.start_wave: wave is null")
		return false
	if not wave.groups.is_empty():
		var problems := wave.validate()
		if not problems.is_empty():
			push_error("WaveSpawner.start_wave: invalid wave: %s" % ", ".join(problems))
			return false
	_wave = wave.copy()
	_group_index = 0
	_group_spawned = 0
	_time_to_next = 0.0 if _wave.groups.is_empty() else _wave.groups[0].start_delay
	_spawned = 0
	_killed = 0
	_escaped = 0
	wave_started.emit(_wave)
	return true


## Ends the running wave now and removes its remaining enemies, which emit
## neither died nor reached_exit, so they cost no lives and give no rewards.
## Doesn't emit wave_finished: the caller decides what comes next (skipping goes
## on to the reward, losing the run doesn't). Returns get_stats(); enemies removed
## here count as spawned but not as killed or escaped. Does nothing when idle.
func stop_wave() -> Dictionary:
	_wave = null
	var remaining := _alive
	_alive = []
	for i in remaining.size():
		if not is_instance_valid(remaining[i]):
			continue
		var enemy := remaining[i]
		enemy.died.disconnect(_on_enemy_died)
		enemy.reached_exit.disconnect(_on_enemy_reached_exit)
		# Out of the tree right away, so it can't reach the exit later this frame.
		if enemy.get_parent() != null:
			enemy.get_parent().remove_child(enemy)
		enemy.queue_free()
	return get_stats()


## True from start_wave() until wave_finished or stop_wave().
func is_running() -> bool:
	return _wave != null


## Enemies of this wave currently on the map. The array is a copy.
func get_alive_enemies() -> Array[Enemy]:
	return _alive.duplicate()


## Enemies the running wave still has to send plus those on the map. 0 when idle.
## Goes up when an enemy splits.
func get_enemies_left() -> int:
	if not is_running():
		return 0
	var left := _alive.size() - _group_spawned
	for i in range(_group_index, _wave.groups.size()):
		left += _wave.groups[i].count
	return left


## Counts for the current wave, or the last one when idle:
## {"spawned": int, "killed": int, "escaped": int}.
func get_stats() -> Dictionary:
	return {"spawned": _spawned, "killed": _killed, "escaped": _escaped}


## Moves the wave forward by `delta` seconds, spawning everything that is due.
## Called every frame from _process(); tests call it directly.
func advance(delta: float) -> void:
	if not is_running():
		return
	_time_to_next -= delta
	# Listeners may stop the wave, or even start another, so re-check each time.
	while is_running() and not _is_spawning_done() and _time_to_next <= TIME_EPSILON:
		_spawn_next()
	if not is_running() or not _is_spawning_done():
		return
	_drop_freed_enemies()
	if _alive.is_empty():
		_wave = null
		wave_finished.emit(get_stats())


func _is_spawning_done() -> bool:
	return _group_index >= _wave.groups.size()


func _spawn_next() -> void:
	var group := _wave.groups[_group_index]
	var enemy: Enemy = EnemyScene.instantiate()
	enemy.setup(group.enemy, map.path, map.grid.cell_size)
	enemy.max_health *= _wave.health_multiplier
	enemy.health = enemy.max_health
	enemy.speed *= _wave.speed_multiplier
	_track(enemy)

	# Schedule the next spawn before telling anyone about this one.
	_group_spawned += 1
	if _group_spawned < group.count:
		_time_to_next += group.spawn_interval
	else:
		_group_index += 1
		_group_spawned = 0
		if not _is_spawning_done():
			_time_to_next += _wave.groups[_group_index].start_delay

	map.add_child(enemy, true)
	enemy_spawned.emit(enemy)


func _track(enemy: Enemy) -> void:
	# Connected before anything else, so the counts are already right if losing
	# the last life makes a listener call stop_wave().
	enemy.died.connect(_on_enemy_died)
	enemy.reached_exit.connect(_on_enemy_reached_exit)
	if lives != null:
		lives.track_enemy(enemy)
	_alive.append(enemy)
	_spawned += 1


func _on_enemy_died(enemy: Enemy) -> void:
	_alive.erase(enemy)
	_killed += 1
	var children := enemy.create_split_children()
	# All tracked and on the map before anyone hears of the first, so a listener
	# that calls stop_wave() removes every one.
	for child in children:
		_track(child)
		map.add_child(child, true)
	for i in children.size():
		if is_instance_valid(children[i]) and _alive.has(children[i]):
			enemy_spawned.emit(children[i])


func _on_enemy_reached_exit(enemy: Enemy) -> void:
	_alive.erase(enemy)
	_escaped += 1


## Enemies should only ever free themselves, after a signal. If something else
## freed one, warn and carry on rather than leave the wave unable to finish.
func _drop_freed_enemies() -> void:
	for i in range(_alive.size() - 1, -1, -1):
		if not is_instance_valid(_alive[i]):
			push_warning("WaveSpawner: an enemy was freed without dying or escaping")
			_alive.remove_at(i)
