extends SceneTree
## Headless tests for enemies that split (T14): Enemy.create_split_children(), how
## WaveSpawner tracks the children, and taps in the enemy demo. Run from the
## project root:
##   godot --headless --script res://tests/test_enemy_split.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const DemoScene := preload("res://scenes/debug/enemy_demo.tscn")
const EnemyScene := preload("res://scenes/enemies/enemy.tscn")
const ProjectileScene := preload("res://scenes/towers/projectile.tscn")
const ONION := preload("res://data/enemies/onion.tres")
const SPROUT := preload("res://data/enemies/onion_sprout.tres")
const PEA_POD := preload("res://data/enemies/pea_pod.tres")

const CELL := 100.0
const STEP := 0.1

var _failures := 0
var _checks := 0
var _map: Map
var _spawner: WaveSpawner
var _spawned: Array[Enemy] = []
var _finishes: Array = [] # stats per wave_finished


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# These don't await a frame, so only _step() moves time.
	for test: Callable in [_test_children, _test_children_keep_multipliers_not_slows, _test_children_at_entry,
			_test_no_split_unless_killed, _test_wave_waits_for_children, _test_exit_does_not_split,
			_test_children_cost_lives, _test_splash_spares_children, _test_chain,
			_test_stop_wave_removes_children, _test_stop_from_listeners]:
		_set_up()
		test.call()
		_map.free()
	await _test_demo()
	if _failures == 0:
		print("Enemy split tests: all %d checks passed" % _checks)
	else:
		printerr("Enemy split tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## A straight path along row 1, 100 px cells: 7 cells long with the off-grid ends.
func _set_up() -> void:
	var data := MapData.new()
	data.width = 6
	data.height = 3
	data.path_points = [Vector2i(0, 1), Vector2i(5, 1)] as Array[Vector2i]
	_map = Map.new()
	_map.grid = data.create_grid(CELL)
	_map.path = data.create_path(_map.grid)
	_spawner = WaveSpawner.new()
	_map.add_child(_spawner)
	root.add_child(_map)
	_spawned = []
	_finishes = []
	_spawner.enemy_spawned.connect(func(e: Enemy) -> void: _spawned.append(e))
	_spawner.wave_finished.connect(func(stats: Dictionary) -> void: _finishes.append(stats))


func _enemy(data: EnemyData, distance: float) -> Enemy:
	var e: Enemy = EnemyScene.instantiate()
	e.setup(data, _map.path, CELL)
	_map.add_child(e)
	e.distance = distance
	e.position = _map.path.position_at(distance)
	return e


## Starts a wave of `count` enemies that all spawn on the first step.
func _start(data: EnemyData, count := 1, health_multiplier := 1.0, speed_multiplier := 1.0) -> void:
	var g := WaveGroup.new()
	g.enemy = data
	g.count = count
	g.spawn_interval = 0.0
	g.start_delay = 0.0
	var w := WaveData.new()
	w.groups = [g] as Array[WaveGroup]
	w.health_multiplier = health_multiplier
	w.speed_multiplier = speed_multiplier
	_check(_spawner.start_wave(w), "wave starts")
	_spawner.advance(0.0)


func _step(count := 1, walk := false) -> void:
	for i in count:
		_spawner.advance(STEP)
		if walk:
			for e in _spawner.get_alive_enemies():
				if e.is_inside_tree():
					e.advance(STEP)


func _stats(spawned: int, killed: int, escaped: int) -> Dictionary:
	return {"spawned": spawned, "killed": killed, "escaped": escaped}


func _free_all(enemies: Array[Enemy]) -> void:
	for e in enemies:
		e.free()


func _test_children() -> void:
	var onion := _enemy(ONION, 300.0)
	onion.take_damage(1e9)
	var children := onion.create_split_children()
	_check(children.size() == 2, "an onion gives 2 children (got %d)" % children.size())
	var gap := SPROUT.get_size_px(CELL) * Enemy.SPLIT_SPACING
	for i in children.size():
		var c := children[i]
		_check(c.data == SPROUT and c.is_alive() and c.health == SPROUT.max_health, "child %d is a healthy sprout" % i)
		_check(is_equal_approx(c.distance, 300.0 - i * gap), "child %d is in a row from the onion back (got %s)" % [i, c.distance])
		_check(c.position.is_equal_approx(_map.path.position_at(c.distance)), "child %d is placed on the path" % i)
		_check(c.get_parent() == null, "child %d is left for the caller to add" % i)
	_check(children[0].position == onion.position, "the first child is where the onion died")
	_check(gap > 0.0 and gap < CELL * 0.5, "children are apart, but close (%s px)" % gap)
	_free_all(children)


func _test_children_keep_multipliers_not_slows() -> void:
	_start(ONION, 1, 0.5, 1.5)
	var onion := _spawner.get_alive_enemies()[0]
	onion.apply_slow(0.4, 10.0)
	onion.take_damage(1e9)
	var children := _spawner.get_alive_enemies()
	_check(children.size() == 2, "2 children in a sabotaged wave")
	for c in children:
		_check(is_equal_approx(c.speed, SPROUT.speed * 1.5), "child keeps the speed multiplier (got %s)" % c.speed)
		_check(not c.is_slowed() and c.get_current_speed() == c.speed, "child isn't slowed")
		_check(is_equal_approx(c.max_health, SPROUT.max_health * 0.5) and c.health == c.max_health,
				"child keeps the health multiplier (got %s)" % c.max_health)
	_check(SPROUT.speed == 1.3 and SPROUT.max_health == 10.0, "EnemyData untouched")


## Killed right at the entry, the second child waits behind it instead of walking
## on top of the first for the whole path.
func _test_children_at_entry() -> void:
	var onion := _enemy(ONION, 0.0)
	onion.take_damage(1e9)
	var children := onion.create_split_children()
	for c in children:
		_map.add_child(c)
		_check(c.position == _map.path.entry_point, "child starts at the entry")
		_check(c.get_progress() == 0.0, "progress doesn't go below 0")
		c.advance(1.0)
	_check(children[0].position.distance_to(children[1].position) > 10.0, "children come apart when they walk")
	_free_all(children)


func _test_no_split_unless_killed() -> void:
	var onion := _enemy(ONION, 300.0)
	onion.take_damage(1.0)
	_check(onion.create_split_children().is_empty(), "a hurt onion has no children")
	onion.advance(1000.0)
	_check(not onion.is_alive() and onion.create_split_children().is_empty(), "an escaped onion has no children")
	var pea := _enemy(PEA_POD, 300.0)
	pea.take_damage(1e9)
	_check(pea.create_split_children().is_empty(), "a dead pea pod has no children")


func _test_wave_waits_for_children() -> void:
	_start(ONION)
	_step(10, true)
	var onion := _spawner.get_alive_enemies()[0]
	var died_at := onion.distance
	onion.take_damage(1e9)
	# Before any other step: nothing may be missing even for a moment.
	var children := _spawner.get_alive_enemies()
	_check(children.size() == 2 and _spawner.is_running(), "children are tracked at once")
	_check(_spawner.get_stats() == _stats(3, 1, 0), "children count as spawned (got %s)" % _spawner.get_stats())
	_check(_spawned == ([onion] as Array[Enemy]) + children, "enemy_spawned for the onion and each child")
	for c in children:
		_check(c.get_parent() == _map and c.is_in_group(Enemy.GROUP), "child is on the map")
	_check(children[0].distance == died_at, "child continues where the onion died")
	_step(5)
	_check(_finishes.is_empty(), "the last enemy splitting doesn't finish the wave")
	children[0].take_damage(1e9)
	_step(5)
	_check(_finishes.is_empty(), "not finished with one child left")
	children[1].take_damage(1e9)
	_check(_finishes.is_empty(), "finish is not emitted from inside died")
	_step(5)
	_check(_finishes == [_stats(3, 3, 0)], "finished once, after the children (got %s)" % [_finishes])


func _test_exit_does_not_split() -> void:
	var lives := Lives.new()
	_spawner.lives = lives
	_start(ONION)
	_step(100, true)
	_check(_finishes == [_stats(1, 0, 1)], "an onion that escapes doesn't split (got %s)" % [_finishes])
	_check(lives.current == 20 - ONION.lives_cost, "it costs its own lives only (%d left)" % lives.current)


func _test_children_cost_lives() -> void:
	var lives := Lives.new()
	_spawner.lives = lives
	_start(ONION)
	_step(10, true)
	_spawner.get_alive_enemies()[0].take_damage(1e9)
	_step(100, true)
	_check(_finishes == [_stats(3, 1, 2)], "children that escape are counted (got %s)" % [_finishes])
	_check(lives.current == 20 - 2 * SPROUT.lives_cost, "and cost lives (%d left)" % lives.current)


## The blast that kills an onion doesn't also hit the children it reveals.
func _test_splash_spares_children() -> void:
	_start(ONION, 2)
	for e in _spawner.get_alive_enemies():
		e.advance(3.0)
	var shot: Projectile = ProjectileScene.instantiate()
	shot.setup(Vector2.ZERO, _spawner.get_alive_enemies()[0], 1000.0, 600.0, 200.0, Color.WHITE)
	_map.add_child(shot)
	for i in 100:
		if shot.is_in_group(Projectile.GROUP):
			shot.advance(STEP)
	var left := _spawner.get_alive_enemies()
	_check(left.size() == 4, "both onions split (got %d enemies)" % left.size())
	for c in left:
		_check(c.data == SPROUT and c.health == c.max_health, "%s is unhurt" % c.name)


## Any enemy can split, more than once.
func _test_chain() -> void:
	var big: EnemyData = ONION.duplicate()
	big.id = &"big_onion"
	big.split_into = ONION
	big.split_count = 3
	_start(big)
	for i in 3:
		for e in _spawner.get_alive_enemies():
			e.take_damage(1e9)
		_step()
	_check(_finishes == [_stats(10, 10, 0)], "1 + 3 + 6 enemies (got %s)" % [_finishes])


func _test_stop_wave_removes_children() -> void:
	_start(ONION)
	_spawner.get_alive_enemies()[0].take_damage(1e9)
	var children := _spawner.get_alive_enemies()
	_check(_spawner.stop_wave() == _stats(3, 1, 0), "stop returns the counts")
	for c in children:
		_check(not c.is_inside_tree() and c.is_queued_for_deletion(), "child removed at once")
	_step(5)
	_check(_finishes.is_empty(), "no wave_finished after stop")


## Stopping the wave while an onion is dying leaves no child behind.
func _test_stop_from_listeners() -> void:
	var stop := func(_e: Enemy) -> void: _spawner.stop_wave()
	_start(ONION)
	_spawner.get_alive_enemies()[0].died.connect(stop)
	_spawner.get_alive_enemies()[0].take_damage(1e9)
	_check(not _spawner.is_running() and _living_on_map() == 0, "stopped from died: no enemies left")

	_start(ONION)
	_spawned = []
	_spawner.enemy_spawned.connect(stop)
	_spawner.get_alive_enemies()[0].take_damage(1e9)
	_check(not _spawner.is_running() and _living_on_map() == 0, "stopped from enemy_spawned: no enemies left")
	_check(_spawned.size() == 1, "the removed child isn't announced (got %d)" % _spawned.size())
	_check(_spawner.get_stats() == _stats(3, 1, 0), "counts are right (got %s)" % _spawner.get_stats())


func _living_on_map() -> int:
	return _map.get_children().filter(func(n: Node) -> bool: return n is Enemy and n.is_alive()).size()


## Real input events: Godot adds the emulated mouse event to a touch by itself.
func _test_demo() -> void:
	var demo := DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	demo.set_process(false) # No more spawns.
	_map = demo.get_node("Map")
	for e in _demo_enemies():
		e.free()
	var onion: Enemy = EnemyScene.instantiate()
	onion.setup(ONION, _map.path, _map.grid.cell_size)
	onion.advance(3.0)
	onion.set_process(false)
	demo.call("_add", onion)

	_check(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch"),
			"touches are emulated as mouse events, as on Android")
	var emulated: Array[InputEvent] = []
	root.window_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
				emulated.append(event))
	var damage: float = demo.get("CLICK_DAMAGE")
	await _press(onion, true)
	_check(not emulated.is_empty(), "test setup: the touch was also sent as a mouse event")
	_check(onion.health == onion.max_health - damage, "one tap hits once (lost %s)" % (onion.max_health - onion.health))
	await _press(onion, false)
	_check(onion.health == onion.max_health - 2.0 * damage, "one click hits once (lost %s)" % (onion.max_health - onion.health))

	onion.health = 1.0
	await _press(onion, true)
	var left := _demo_enemies().filter(func(e: Enemy) -> bool: return e.is_alive())
	_check(left.size() == 2 and left.all(func(e: Enemy) -> bool: return e.data == SPROUT and e.health == e.max_health),
			"a killed onion splits in the demo (got %s)" % [left])
	demo.free()


func _demo_enemies() -> Array:
	return _map.get_children().filter(func(n: Node) -> bool: return n is Enemy)


## Presses and releases on `enemy`, by touch or mouse, in window coordinates.
func _press(enemy: Enemy, use_touch: bool) -> void:
	var pos := root.get_final_transform() * enemy.get_global_transform_with_canvas().origin
	for pressed: bool in [true, false]:
		if use_touch:
			var touch := InputEventScreenTouch.new()
			touch.position = pos
			touch.pressed = pressed
			Input.parse_input_event(touch)
		else:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = pos
			click.global_position = pos
			click.pressed = pressed
			Input.parse_input_event(click)
		Input.flush_buffered_events()
		await process_frame
