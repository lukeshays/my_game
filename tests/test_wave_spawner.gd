extends SceneTree
## Headless tests for WaveSpawner and the wave demo (T23). Run from the project
## root:
##   godot --headless --script res://tests/test_wave_spawner.gd
## Exits with code 0 if all checks pass, 1 otherwise. The WaveSpawner errors and
## the "freed without dying" warning it prints are expected.

const DemoScene := preload("res://scenes/debug/wave_demo.tscn")
const PEA_POD := preload("res://data/enemies/pea_pod.tres")
const CARROT := preload("res://data/enemies/carrot.tres")
const ONION := preload("res://data/enemies/onion.tres")
const POTATO := preload("res://data/enemies/potato.tres")

const STEP := 0.1

var _failures := 0
var _checks := 0
var _map: Map
var _spawner: WaveSpawner
var _time := 0.0
var _spawns: Array = [] # [enemy id, time] per enemy_spawned
var _finishes: Array = [] # stats per wave_finished


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# No test awaits a frame, so only _step() moves time.
	for test: Callable in [_test_spawn_timing, _test_zero_interval_and_big_step, _test_no_drift,
			_test_multipliers, _test_works_on_a_copy, _test_finish_after_kills,
			_test_all_dead_before_last_spawn, _test_empty_wave, _test_rejections,
			_test_lives, _test_finish_comes_after_other_listeners, _test_stop_wave,
			_test_stop_from_listeners, _test_restart_from_finished, _test_freed_enemy,
			_test_enemies_left]:
		_set_up()
		test.call()
		_map.free()
	await _test_time_scale()
	await _test_demo()
	if _failures == 0:
		print("Wave spawner tests: all %d checks passed" % _checks)
	else:
		printerr("Wave spawner tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## A short path on 100 px cells: 6 cells long including the off-grid ends.
func _set_up() -> void:
	var data := MapData.new()
	data.width = 5
	data.height = 4
	data.path_points = [Vector2i(0, 1), Vector2i(4, 1)] as Array[Vector2i]
	_map = Map.new()
	_map.grid = data.create_grid(100.0)
	_map.path = data.create_path(_map.grid)
	_spawner = WaveSpawner.new()
	_map.add_child(_spawner)
	root.add_child(_map)
	_time = 0.0
	_spawns = []
	_finishes = []
	_spawner.enemy_spawned.connect(func(e: Enemy) -> void: _spawns.append([e.data.id, _time]))
	_spawner.wave_finished.connect(func(stats: Dictionary) -> void: _finishes.append(stats))


func _group(enemy: EnemyData, count: int, interval: float, delay: float) -> WaveGroup:
	var g := WaveGroup.new()
	g.enemy = enemy
	g.count = count
	g.spawn_interval = interval
	g.start_delay = delay
	return g


func _wave(groups: Array[WaveGroup]) -> WaveData:
	var w := WaveData.new()
	w.groups = groups
	return w


## One simulated frame. Enemies walk only if `walk`.
func _step(delta := STEP, walk := false) -> void:
	_time += delta
	_spawner.advance(delta)
	if walk:
		for e in _spawner.get_alive_enemies():
			e.advance(delta)


func _steps(count: int, walk := false) -> void:
	for i in count:
		_step(STEP, walk)


func _kill_all() -> void:
	for e in _spawner.get_alive_enemies():
		e.take_damage(1e9)


func _stats(spawned: int, killed: int, escaped: int) -> Dictionary:
	return {"spawned": spawned, "killed": killed, "escaped": escaped}


func _enemies_on_map() -> int:
	return _map.get_children().filter(func(n: Node) -> bool: return n is Enemy).size()


func _test_spawn_timing() -> void:
	var started: Array[WaveData] = []
	_spawner.wave_started.connect(func(w: WaveData) -> void: started.append(w))
	var wave := _wave([_group(PEA_POD, 3, 0.5, 1.0), _group(CARROT, 2, 0.3, 2.0), _group(POTATO, 1, 9.0, 0.0)])
	_check(_spawner.start_wave(wave), "start_wave accepts a valid wave")
	_check(started.size() == 1 and started[0].to_dict() == wave.to_dict(), "wave_started once, with the wave")
	_check(_spawner.is_running() and _spawns.is_empty(), "running, nothing spawned yet")
	_steps(100)
	# Pea pods at 1.0, 1.5, 2.0; carrots 2 s after the last; potato with the last carrot.
	var expected := [[&"pea_pod", 1.0], [&"pea_pod", 1.5], [&"pea_pod", 2.0],
			[&"carrot", 4.0], [&"carrot", 4.3], [&"potato", 4.3]]
	_check(_spawns.size() == expected.size(), "6 spawns (got %s)" % [_spawns])
	for i in mini(_spawns.size(), expected.size()):
		_check(_spawns[i][0] == expected[i][0] and is_equal_approx(_spawns[i][1], expected[i][1]),
				"spawn %d is %s (got %s)" % [i, expected[i], _spawns[i]])
	for e in _spawner.get_alive_enemies():
		_check(e.get_parent() == _map and e.path == _map.path and e.cell_size == 100.0
				and e.position == _map.path.entry_point, "%s is on the map, at the entry" % e.name)
	_check(_spawner.get_alive_enemies().size() == 6 and _finishes.is_empty(), "not finished while enemies live")


func _test_zero_interval_and_big_step() -> void:
	_spawner.start_wave(_wave([_group(PEA_POD, 3, 0.0, 0.0), _group(CARROT, 4, 1.0, 1.0)]))
	_step(0.0)
	_check(_spawns.size() == 3, "interval 0 spawns the group at once (got %d)" % _spawns.size())
	_step(2.5)
	_check(_spawns.size() == 5, "one long frame spawns all that is due (got %d)" % _spawns.size())
	_step(0.5)
	_check(_spawns.size() == 6, "leftover time carries over (got %d)" % _spawns.size())


func _test_no_drift() -> void:
	_spawner.start_wave(_wave([_group(PEA_POD, 101, 0.25, 0.0)]))
	for i in 1000: # 25 s at 40 fps, with frames that don't line up with 0.25
		_step(0.024)
	_check(_spawns.size() == 97, "24 s of 0.25 s intervals is 97 spawns (got %d)" % _spawns.size())


func _test_multipliers() -> void:
	var before := [PEA_POD.max_health, PEA_POD.speed]
	var wave := _wave([_group(PEA_POD, 1, 1.0, 0.0)])
	wave.health_multiplier = 0.5
	wave.speed_multiplier = 1.5
	_spawner.start_wave(wave)
	_step()
	var e := _spawner.get_alive_enemies()[0]
	_check(is_equal_approx(e.max_health, before[0] * 0.5) and e.health == e.max_health, "health scaled, and full")
	_check(is_equal_approx(e.speed, before[1] * 1.5), "speed scaled")
	e.apply_slow(0.4, 1.0)
	_check(is_equal_approx(e.get_current_speed(), before[1] * 1.5 * 0.6), "slows come on top of the multiplier")
	_check([PEA_POD.max_health, PEA_POD.speed] == before and e.data == PEA_POD, "EnemyData untouched")


func _test_works_on_a_copy() -> void:
	var wave := _wave([_group(PEA_POD, 2, 1.0, 0.0)])
	_spawner.start_wave(wave)
	wave.groups[0].count = 50
	wave.groups.clear()
	_steps(30)
	_check(_spawns.size() == 2, "changing the wave after starting has no effect (got %d)" % _spawns.size())


func _test_finish_after_kills() -> void:
	_spawner.start_wave(_wave([_group(PEA_POD, 2, 1.0, 0.0), _group(CARROT, 1, 1.0, 0.0)]))
	_step()
	_spawner.get_alive_enemies()[0].take_damage(1e9)
	# The rest walk out: 6 cells at 1 and 2 cells/s.
	_steps(50, true)
	_check(_finishes.is_empty(), "not finished with a pea pod still walking")
	_check(_spawner.get_stats() == _stats(3, 1, 1), "carrot escaped first (got %s)" % _spawner.get_stats())
	_steps(50, true)
	_check(_finishes == [_stats(3, 1, 2)], "finished once, with stats (got %s)" % [_finishes])
	_check(not _spawner.is_running() and _spawner.get_alive_enemies().is_empty(), "idle afterwards")
	_steps(20)
	_check(_finishes.size() == 1, "never finishes twice")


func _test_all_dead_before_last_spawn() -> void:
	_spawner.start_wave(_wave([_group(PEA_POD, 1, 1.0, 0.0), _group(PEA_POD, 1, 1.0, 5.0)]))
	_step()
	_kill_all()
	_steps(20)
	_check(_finishes.is_empty() and _spawner.is_running(), "no finish while spawns are still to come")
	_steps(40)
	_kill_all()
	_check(_finishes.is_empty(), "finish is not emitted from inside died")
	_step()
	_check(_finishes == [_stats(2, 2, 0)], "finished after the last kill (got %s)" % [_finishes])


func _test_empty_wave() -> void:
	var wave := _wave([_group(PEA_POD, 3, 1.0, 1.0)])
	wave.remove_enemy_type(&"pea_pod")
	_check(_spawner.start_wave(wave), "empty wave accepted")
	_check(_finishes.is_empty() and _spawner.is_running(), "not finished inside start_wave")
	var late: Array = []
	_spawner.wave_finished.connect(func(stats: Dictionary) -> void: late.append(stats))
	_steps(3)
	_check(_finishes == [_stats(0, 0, 0)], "empty wave finishes once (got %s)" % [_finishes])
	_check(late.size() == 1, "a listener connected right after start_wave gets it")


func _test_rejections() -> void:
	_check(not _spawner.start_wave(null), "null wave rejected")
	_check(not _spawner.start_wave(_wave([_group(PEA_POD, 0, 1.0, 0.0)])), "invalid group rejected")
	_check(not _spawner.start_wave(_wave([null])), "null group rejected")
	_check(not _spawner.is_running(), "still idle after rejections")
	_spawner.start_wave(_wave([_group(PEA_POD, 2, 1.0, 0.0)]))
	_step()
	_check(not _spawner.start_wave(_wave([_group(CARROT, 9, 0.0, 0.0)])), "second wave rejected while running")
	_steps(20)
	_check(_spawns.size() == 2, "the running wave carries on")
	var lone := WaveSpawner.new()
	_check(not lone.start_wave(_wave([_group(PEA_POD, 1, 1.0, 0.0)])), "rejected without a map")
	lone.free()


func _test_lives() -> void:
	var lives := Lives.new()
	_spawner.lives = lives
	_spawner.start_wave(_wave([_group(CARROT, 2, 0.5, 0.0), _group(POTATO, 1, 1.0, 0.0)]))
	_step()
	_kill_all()
	_steps(150, true)
	_check(lives.current == 20 - CARROT.lives_cost - POTATO.lives_cost,
			"escapes cost lives, kills don't (got %d)" % lives.current)
	_check(_finishes == [_stats(3, 1, 2)], "finished (got %s)" % [_finishes])


func _test_finish_comes_after_other_listeners() -> void:
	var order: Array[String] = []
	_spawner.enemy_spawned.connect(func(e: Enemy) -> void:
			e.died.connect(func(_e: Enemy) -> void: order.append("died")))
	_spawner.wave_finished.connect(func(_s: Dictionary) -> void: order.append("finished"))
	_spawner.start_wave(_wave([_group(PEA_POD, 1, 1.0, 0.0)]))
	_step()
	_kill_all()
	_step()
	_check(order == (["died", "finished"] as Array[String]), "died listeners run before wave_finished (got %s)" % [order])


func _test_stop_wave() -> void:
	_check(_spawner.stop_wave() == _stats(0, 0, 0), "stopping when idle does nothing")
	var lives := Lives.new()
	_spawner.lives = lives
	_spawner.start_wave(_wave([_group(PEA_POD, 5, 1.0, 0.0)]))
	_step()
	_kill_all()
	_steps(20)
	var enemies := _spawner.get_alive_enemies()
	_check(enemies.size() == 2, "test setup: 2 alive")
	var signals: Array[Enemy] = []
	for e in enemies:
		e.died.connect(func(x: Enemy) -> void: signals.append(x))
		e.reached_exit.connect(func(x: Enemy) -> void: signals.append(x))
	_check(_spawner.stop_wave() == _stats(3, 1, 0), "stop returns the counts (got %s)" % _spawner.get_stats())
	_check(not _spawner.is_running() and _spawner.get_alive_enemies().is_empty(), "idle after stop")
	for e in enemies:
		_check(not e.is_inside_tree() and e.is_queued_for_deletion(), "enemy removed at once")
	_steps(100)
	_check(_spawns.size() == 3 and _finishes.is_empty(), "no spawns and no wave_finished after stop")
	_check(signals.is_empty() and lives.current == 20, "removed enemies emit nothing and cost nothing")

	_check(_spawner.start_wave(_wave([_group(CARROT, 1, 1.0, 0.0)])), "can start again after stop")
	_step()
	_kill_all()
	_step()
	_check(_finishes == [_stats(1, 1, 0)], "new wave has fresh counts (got %s)" % [_finishes])


func _test_stop_from_listeners() -> void:
	# Losing the last life stops the wave from inside reached_exit.
	var lives := Lives.new(1)
	_spawner.lives = lives
	lives.game_over.connect(func() -> void: _spawner.stop_wave())
	_spawner.start_wave(_wave([_group(PEA_POD, 5, 1.0, 0.0)]))
	_steps(100, true)
	_check(lives.is_game_over() and not _spawner.is_running(), "game over stopped the wave")
	_check(_spawner.get_stats()["escaped"] == 1, "the last escape is counted (got %s)" % _spawner.get_stats())
	_check(_finishes.is_empty(), "no wave_finished after game over")

	# Stopping from enemy_spawned, in the middle of a burst.
	_spawns = []
	_spawner.lives = null
	var stop := func(_e: Enemy) -> void: _spawner.stop_wave()
	_spawner.enemy_spawned.connect(stop)
	_spawner.start_wave(_wave([_group(PEA_POD, 5, 0.0, 0.0)]))
	_steps(5)
	_check(_spawns.size() == 1 and _finishes.is_empty(), "burst ends when stopped (got %d)" % _spawns.size())


func _test_restart_from_finished() -> void:
	var wave := _wave([_group(PEA_POD, 1, 1.0, 0.0)])
	var restart := func(_s: Dictionary) -> void:
		if _finishes.size() == 1:
			_check(_spawner.start_wave(wave), "next wave can start from wave_finished")
	_spawner.wave_finished.connect(restart)
	_spawner.start_wave(wave)
	for i in 4:
		_step()
		_kill_all()
	_check(_finishes == [_stats(1, 1, 0), _stats(1, 1, 0)], "both waves finish (got %s)" % [_finishes])


func _test_freed_enemy() -> void:
	_spawner.start_wave(_wave([_group(PEA_POD, 2, 0.0, 0.0)]))
	_step()
	_spawner.get_alive_enemies()[0].free()
	_kill_all_valid()
	_step()
	_check(_finishes == [_stats(2, 1, 0)], "a freed enemy doesn't block the finish (got %s)" % [_finishes])

	_spawner.start_wave(_wave([_group(PEA_POD, 2, 0.0, 0.0)]))
	_step()
	_spawner.get_alive_enemies()[0].free()
	_spawner.stop_wave()
	_check(not _spawner.is_running(), "stop copes with a freed enemy")


func _test_enemies_left() -> void:
	_check(_spawner.get_enemies_left() == 0, "none left when idle")
	_spawner.start_wave(_wave([_group(PEA_POD, 2, 1.0, 0.0), _group(ONION, 1, 1.0, 1.0)]))
	_check(_spawner.get_enemies_left() == 3, "all left before the first spawn")
	_step()
	_check(_spawner.get_enemies_left() == 3, "spawning doesn't change it")
	_kill_all()
	_check(_spawner.get_enemies_left() == 2, "a kill does")
	_steps(10)
	_kill_all()
	_check(_spawner.get_enemies_left() == 1, "right between two groups")
	_steps(10)
	_kill_all()
	_check(_spawner.get_enemies_left() == 2, "an onion becomes two sprouts")
	_spawner.stop_wave()
	_check(_spawner.get_enemies_left() == 0, "none left after stopping")


func _kill_all_valid() -> void:
	for node in _map.get_children():
		if node is Enemy:
			(node as Enemy).take_damage(1e9)


## The real frame loop, at normal and at 4x speed. Frame deltas already include
## time_scale, so the wave should take the same game time but fewer real seconds.
func _test_time_scale() -> void:
	var real: Array[float] = []
	for scale: float in [1.0, 4.0]:
		_set_up()
		Engine.time_scale = scale
		_spawner.start_wave(_wave([_group(PEA_POD, 3, 0.5, 0.2)]))
		var start := Time.get_ticks_msec()
		while _spawns.size() < 3 and Time.get_ticks_msec() - start < 5000:
			await process_frame
		real.append((Time.get_ticks_msec() - start) / 1000.0)
		_check(_spawns.size() == 3, "_process spawns the wave at %sx" % scale)
		_map.free()
	Engine.time_scale = 1.0
	_check(real[1] < real[0] * 0.6, "4x speed spawns faster (%s s)" % [real])


func _test_demo() -> void:
	var demo := DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	var spawner: WaveSpawner = demo.get_node("Map/WaveSpawner")
	_check(spawner.is_running() and spawner.get_alive_enemies().size() == 1, "demo starts a wave by itself")
	# Finish it quickly: everyone escapes.
	var stats: Array = []
	spawner.wave_finished.connect(func(s: Dictionary) -> void: stats.append(s))
	for i in 1000:
		spawner.advance(0.1)
		for e in spawner.get_alive_enemies():
			e.advance(0.1)
	_check(stats == [_stats(13, 0, 13)], "demo wave finishes (got %s)" % [stats])
	_check((demo.get("_lives") as Lives).current == 1, "demo escapes cost 19 lives")
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	demo.call("_unhandled_input", key)
	_check(spawner.is_running(), "Space starts the next wave")
	demo.free()
