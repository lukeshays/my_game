extends SceneTree
## Headless tests for RunController and the run demo (T26). Run from the project
## root:
##   godot --headless --script res://tests/test_run_controller.gd
## Exits with code 0 if all checks pass, 1 otherwise. The RunController,
## WaveSpawner, WaveGenerator and WaveData/WaveGroup errors and warnings it
## prints are expected.

const DemoScene := preload("res://scenes/debug/run_demo.tscn")
const Phase := RunController.Phase
const SEED := 12345
const STEP := 0.1


## Records what it is given; the test decides when the wave ends.
class FakeSpawner extends WaveSpawner:
	var waves: Array[WaveData] = []
	var running := false
	var refuse := false
	var stops := 0

	func start_wave(wave: WaveData) -> bool:
		if refuse:
			return false
		waves.append(wave)
		running = true
		wave_started.emit(wave)
		return true

	func stop_wave() -> Dictionary:
		if running:
			stops += 1
		running = false
		return {"spawned": 3, "killed": 1, "escaped": 1}

	func finish() -> void:
		running = false
		wave_finished.emit({"spawned": 3, "killed": 3, "escaped": 0})


class CountingGenerator extends WaveGenerator:
	var calls: Array[int] = []
	var broken := false

	func generate(number: int, seed_value: int) -> WaveData:
		calls.append(number)
		return null if broken else super(number, seed_value)


var _failures := 0
var _checks := 0
var _run_ctl: RunController
var _spawner: FakeSpawner
var _generator: CountingGenerator
var _log: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for test: Callable in [_test_full_win, _test_loss_mid_wave, _test_loss_other_phases,
			_test_invalid_transitions, _test_failures_change_nothing, _test_one_wave_object,
			_test_determinism, _test_skip_wave, _test_restart, _test_signal_order,
			_test_loss_while_starting, _test_restart_while_starting, _test_save_build, _test_save_reward, _test_bad_saves,
			_test_spawner_swap]:
		_set_up()
		test.call()
		_run_ctl.free()
		if is_instance_valid(_spawner):
			_spawner.free()
	_test_real_spawner_win()
	_test_real_spawner_loss()
	await _test_demo()
	if _failures == 0:
		print("Run controller tests: all %d checks passed" % _checks)
	else:
		printerr("Run controller tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _set_up() -> void:
	_spawner = FakeSpawner.new()
	_generator = CountingGenerator.new()
	_run_ctl = _make_controller(_spawner)
	_run_ctl.generator = _generator


func _make_controller(spawner: WaveSpawner) -> RunController:
	var c := RunController.new()
	c.spawner = spawner
	_log = []
	c.phase_changed.connect(func(p: Phase, prev: Phase) -> void:
			_log.append("%s>%s" % [Phase.find_key(prev), Phase.find_key(p)]))
	c.build_started.connect(func(n: int, _w: WaveData) -> void: _log.append("build %d" % n))
	c.wave_started.connect(func(n: int) -> void: _log.append("wave %d" % n))
	c.wave_finished.connect(func(n: int, _s: Dictionary) -> void: _log.append("finished %d" % n))
	c.run_won.connect(func() -> void: _log.append("won"))
	c.run_lost.connect(func() -> void: _log.append("lost"))
	return c


func _check_log(expected: Array[String], msg: String) -> void:
	_check(_log == expected, "%s (got %s)" % [msg, _log])


## Everything a rejected call must leave alone.
func _snapshot() -> Array:
	return [_run_ctl.phase, _run_ctl.wave_number, _run_ctl.run_seed, _run_ctl.lives,
			_run_ctl.upcoming_wave, _log.duplicate(), _spawner.waves.size(), _spawner.stops]


## Goes to `target` in wave 1 of a fresh run.
func _go_to(target: Phase) -> void:
	_run_ctl.start_run(SEED)
	if target == Phase.BUILD:
		return
	_run_ctl.end_build_phase()
	match target:
		Phase.REWARD:
			_spawner.finish()
		Phase.LOST:
			_run_ctl.lives.lose(999)
		Phase.WON:
			while _run_ctl.phase != Phase.WON:
				_spawner.finish()
				if _run_ctl.phase == Phase.REWARD:
					_run_ctl.finish_reward()
					_run_ctl.end_build_phase()
	_check(_run_ctl.phase == target, "test setup: in %s" % Phase.find_key(target))


func _test_full_win() -> void:
	_check(_run_ctl.phase == Phase.NONE and _run_ctl.total_waves == 10, "starts idle, with 10 waves")
	var expected: Array[String] = ["NONE>BUILD"]
	_check(_run_ctl.start_run(SEED), "start_run works")
	for n in range(1, 11):
		_check(_run_ctl.phase == Phase.BUILD and _run_ctl.wave_number == n, "building for wave %d" % n)
		_check(_run_ctl.end_build_phase() and _run_ctl.phase == Phase.WAVE, "wave %d runs" % n)
		_check(_spawner.lives == _run_ctl.lives, "spawner charges the run's lives")
		_spawner.finish()
		expected.append_array(["build %d" % n, "BUILD>WAVE", "wave %d" % n, "finished %d" % n])
		if n < 10:
			_check(_run_ctl.phase == Phase.REWARD and _run_ctl.finish_reward(), "reward after wave %d" % n)
			expected.append_array(["WAVE>REWARD", "REWARD>BUILD"])
	expected.append_array(["WAVE>WON", "won"])
	_check(_run_ctl.phase == Phase.WON and _run_ctl.wave_number == 10, "won after wave 10")
	_check_log(expected, "all signals once, in order")
	_run_ctl.lives.lose(999)
	_check(_run_ctl.phase == Phase.WON and _log == expected, "a won run can't be lost")


func _test_loss_mid_wave() -> void:
	_go_to(Phase.WAVE)
	_run_ctl.lives.lose(19)
	_check(_run_ctl.phase == Phase.WAVE, "still running at 1 life")
	_run_ctl.lives.lose(5)
	_check(_run_ctl.phase == Phase.LOST and _spawner.stops == 1, "lost at once, wave stopped")
	_spawner.finish()
	_run_ctl.lives.lose(5)
	_check_log(["NONE>BUILD", "build 1", "BUILD>WAVE", "wave 1", "WAVE>LOST", "lost"], "exactly one run_lost")


func _test_loss_other_phases() -> void:
	for p: Phase in [Phase.BUILD, Phase.REWARD]:
		_go_to(p)
		_log = []
		_run_ctl.lives.lose(999)
		_check(_run_ctl.phase == Phase.LOST and _run_ctl.upcoming_wave == null, "lost from %s" % Phase.find_key(p))
		_check(_log.count("lost") == 1, "one run_lost from %s" % Phase.find_key(p))


func _test_invalid_transitions() -> void:
	var valid_in := {"end_build_phase": Phase.BUILD, "finish_reward": Phase.REWARD, "skip_wave": Phase.WAVE}
	for method: String in valid_in:
		var before := _snapshot()
		_check(not _run_ctl.call(method) and _snapshot() == before, "%s rejected before a run" % method)
	for p: Phase in [Phase.BUILD, Phase.WAVE, Phase.REWARD, Phase.WON, Phase.LOST]:
		for method: String in valid_in:
			if valid_in[method] == p:
				continue
			_go_to(p)
			var before := _snapshot()
			_check(not _run_ctl.call(method) and _snapshot() == before,
					"%s rejected in %s" % [method, Phase.find_key(p)])
		if p != Phase.WAVE:
			_go_to(p)
			var before := _snapshot()
			_spawner.finish()
			_check(_snapshot() == before, "stray wave_finished ignored in %s" % Phase.find_key(p))


func _test_failures_change_nothing() -> void:
	_go_to(Phase.BUILD)
	var before := _snapshot()
	_spawner.refuse = true
	_check(not _run_ctl.end_build_phase() and _snapshot() == before, "stays in BUILD if the spawner refuses")
	_spawner.refuse = false
	_run_ctl.spawner = null
	_check(not _run_ctl.end_build_phase() and _snapshot() == before, "stays in BUILD without a spawner")
	_run_ctl.spawner = _spawner
	_go_to(Phase.REWARD)
	before = _snapshot()
	_generator.broken = true
	_check(not _run_ctl.finish_reward() and _snapshot() == before, "stays in REWARD if there is no wave")
	_check(not _run_ctl.start_run(1) and _snapshot() == before, "start_run without a wave changes nothing")
	_generator.broken = false
	var dead := Lives.new(1)
	dead.lose(1)
	_check(not _run_ctl.start_run(1, dead) and _snapshot() == before, "start_run with no lives rejected")
	_check(_run_ctl.finish_reward() and _run_ctl.end_build_phase(), "the run can go on afterwards")


func _test_one_wave_object() -> void:
	var announced: Array[WaveData] = []
	_run_ctl.build_started.connect(func(_n: int, w: WaveData) -> void: announced.append(w))
	_run_ctl.start_run(SEED)
	for n in range(1, 4):
		var wave := _run_ctl.upcoming_wave
		wave.health_multiplier = 0.5 # Sabotage must reach the spawner.
		_check(_generator.calls.size() == n and _generator.calls[-1] == n, "wave %d generated once" % n)
		_run_ctl.end_build_phase()
		_check(is_same(_spawner.waves[-1], wave) and is_same(announced[-1], wave), "same object everywhere")
		_check(_run_ctl.upcoming_wave == null, "no upcoming wave during a wave")
		_spawner.finish()
		_run_ctl.finish_reward()


func _get_run_waves(run_seed: int) -> Array[Dictionary]:
	_spawner.waves.clear()
	_run_ctl.start_run(run_seed)
	while _run_ctl.phase == Phase.BUILD:
		_run_ctl.end_build_phase()
		_spawner.finish()
		if _run_ctl.phase == Phase.REWARD:
			_run_ctl.finish_reward()
	var result: Array[Dictionary] = []
	for w in _spawner.waves:
		result.append(w.to_dict())
	return result


func _test_determinism() -> void:
	var first := _get_run_waves(SEED)
	_check(first.size() == 10 and _get_run_waves(SEED) == first, "same seed, same 10 waves")
	_check(_get_run_waves(SEED + 1) != first, "another seed, other waves")
	var seeds := {}
	for i in 5:
		_run_ctl.start_run()
		seeds[_run_ctl.run_seed] = true
	_check(seeds.size() > 1, "start_run() picks random seeds")


func _test_skip_wave() -> void:
	var stats: Array[Dictionary] = []
	_run_ctl.wave_finished.connect(func(_n: int, s: Dictionary) -> void: stats.append(s))
	_go_to(Phase.WAVE)
	_check(_run_ctl.skip_wave() and _run_ctl.phase == Phase.REWARD, "skipping goes to the reward")
	_check(_spawner.stops == 1 and _run_ctl.lives.current == 20, "wave stopped, no lives lost")
	_check(stats == ([{"spawned": 3, "killed": 1, "escaped": 1}] as Array[Dictionary]), "wave_finished once, with stats")
	_run_ctl.total_waves = 1
	_go_to(Phase.WAVE)
	_check(_run_ctl.skip_wave() and _run_ctl.phase == Phase.WON, "skipping the last wave wins")


func _test_restart() -> void:
	_go_to(Phase.WAVE)
	var old := _run_ctl.lives
	var custom := Lives.new(5)
	_check(_run_ctl.start_run(7, custom) and _spawner.stops == 1, "restart stops the running wave")
	_check(_run_ctl.lives == custom and _run_ctl.wave_number == 1 and _run_ctl.run_seed == 7, "fresh state")
	old.lose(999)
	_check(_run_ctl.phase == Phase.BUILD, "the old run's lives no longer matter")
	_check(_run_ctl.start_run(8, custom), "the same Lives can be passed again")
	custom.lose(5)
	_check(_run_ctl.phase == Phase.LOST and _log.count("lost") == 1, "new lives are watched")


func _test_signal_order() -> void:
	# A listener that moves the run on must not scramble the others' signals.
	_run_ctl.free()
	_run_ctl = RunController.new()
	_run_ctl.spawner = _spawner
	_run_ctl.phase_changed.connect(func(p: Phase, _prev: Phase) -> void:
			if p == Phase.BUILD:
				_run_ctl.end_build_phase())
	var seen: Array[String] = []
	_run_ctl.phase_changed.connect(func(p: Phase, _prev: Phase) -> void: seen.append(Phase.find_key(p)))
	_run_ctl.build_started.connect(func(n: int, w: WaveData) -> void: seen.append("build %d %s" % [n, w != null]))
	_run_ctl.wave_started.connect(func(n: int) -> void: seen.append("wave %d" % n))
	_run_ctl.start_run(SEED)
	_check(seen == (["BUILD", "build 1 true", "WAVE", "wave 1"] as Array[String]), "signals in order (got %s)" % [seen])


func _test_loss_while_starting() -> void:
	_run_ctl.start_run(SEED)
	_spawner.wave_started.connect(func(_w: WaveData) -> void: _run_ctl.lives.lose(999))
	_check(not _run_ctl.end_build_phase(), "end_build_phase reports the loss")
	_check(_run_ctl.phase == Phase.LOST and not _spawner.running, "lost, and the wave is stopped")
	_check(_log.count("lost") == 1 and not _log.has("wave 1"), "no wave_started after the loss")


func _test_restart_while_starting() -> void:
	_run_ctl.start_run(SEED)
	_spawner.wave_started.connect(func(_w: WaveData) -> void: _run_ctl.start_run(7), CONNECT_ONE_SHOT)
	_check(not _run_ctl.end_build_phase(), "end_build_phase reports the restart")
	_check(_run_ctl.phase == Phase.BUILD and _run_ctl.run_seed == 7 and _run_ctl.upcoming_wave != null
			and not _spawner.running, "the new run is building, the old wave is stopped")
	_check(_run_ctl.end_build_phase() and _run_ctl.phase == Phase.WAVE, "and can go on")


func _through_json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


## A second controller on its own fake spawner. Resets _log.
func _load(saved: Dictionary) -> RunController:
	var c := _make_controller(FakeSpawner.new())
	_check(c.from_dict(saved), "save loads")
	return c


func _free_loaded(c: RunController) -> void:
	c.spawner.free()
	c.free()


func _test_save_build() -> void:
	_go_to(Phase.REWARD)
	_run_ctl.lives.lose(7)
	_run_ctl.finish_reward()
	_run_ctl.upcoming_wave.speed_multiplier = 0.7 # Sabotage has to survive.
	var saved := _run_ctl.to_dict()
	var c := _load(_through_json(saved))
	_check(c.to_dict() == saved, "round trip through JSON gives the same state")
	_check(c.phase == Phase.BUILD and c.wave_number == 2 and c.run_seed == SEED, "state restored")
	_check(c.lives.current == 13 and c.lives.max_lives == 20, "lives restored")
	_check_log(["NONE>BUILD"], "loading emits phase_changed only")
	_check(c.end_build_phase(), "the restored run plays on")
	_check((c.spawner as FakeSpawner).waves[0].speed_multiplier == 0.7, "with the sabotaged wave")
	c.lives.lose(13)
	_check(c.phase == Phase.LOST, "restored lives are watched")
	_free_loaded(c)
	_run_ctl.upcoming_wave.groups.clear()
	c = _load(_through_json(_run_ctl.to_dict()))
	_check(c.upcoming_wave.groups.is_empty(), "a wave emptied by sabotage can be saved")
	_free_loaded(c)


func _test_save_reward() -> void:
	_go_to(Phase.REWARD)
	var saved := _run_ctl.to_dict()
	var c := _load(_through_json(saved))
	_check(c.phase == Phase.REWARD and c.to_dict() == saved, "reward phase restored")
	c.finish_reward()
	_run_ctl.finish_reward()
	_check(c.to_dict() == _run_ctl.to_dict(), "both go on to the same wave 2")
	_free_loaded(c)


func _test_bad_saves() -> void:
	_check(not _run_ctl.can_save() and _run_ctl.to_dict().is_empty(), "nothing to save before a run")
	for p: Phase in [Phase.WAVE, Phase.WON, Phase.LOST]:
		_go_to(p)
		_check(not _run_ctl.can_save() and _run_ctl.to_dict().is_empty(), "no save in %s" % Phase.find_key(p))
	_go_to(Phase.BUILD)
	var good := _run_ctl.to_dict()
	var bad: Array[Dictionary] = [{}]
	for key: String in good:
		var missing := good.duplicate(true)
		missing.erase(key)
		bad.append(missing)
	for change: Array in [["phase", "wave"], ["phase", 1], ["wave_number", 0], ["wave_number", 11],
			["wave_number", "2"], ["run_seed", null], ["lives", {}], ["lives", {"current": 0, "max_lives": 20}],
			["seen_enemies", "carrot"], ["seen_enemies", [1]],
			["upcoming_wave", {}], ["upcoming_wave", {"groups": [{"enemy": "cake"}]}],
			["upcoming_wave", {"groups": [], "extra": 1, "health_multiplier": 1.0}]]:
		var d := good.duplicate(true)
		d[change[0]] = change[1]
		bad.append(d)
	# The last change is harmless and must load.
	var harmless: Dictionary = bad.pop_back()
	var reward_after_last := good.duplicate(true)
	reward_after_last["phase"] = "reward"
	reward_after_last["wave_number"] = 10
	bad.append(reward_after_last)
	var before := _snapshot()
	for d in bad:
		_check(not _run_ctl.from_dict(d) and _snapshot() == before, "rejected, nothing changed: %s" % d)
	_check(_run_ctl.from_dict(harmless), "unknown keys are ignored")


func _test_spawner_swap() -> void:
	_go_to(Phase.BUILD)
	var old := _spawner
	_spawner = FakeSpawner.new()
	_run_ctl.spawner = _spawner
	_run_ctl.end_build_phase()
	old.finish()
	_check(_run_ctl.phase == Phase.WAVE, "the old spawner is disconnected")
	_spawner.finish()
	_check(_run_ctl.phase == Phase.REWARD, "the new one is connected")
	old.free()


## A real spawner on a short path (6 cells of 100 px).
func _make_map() -> Map:
	var data := MapData.new()
	data.width = 5
	data.height = 4
	data.path_points = [Vector2i(0, 1), Vector2i(4, 1)] as Array[Vector2i]
	var map := Map.new()
	map.grid = data.create_grid(100.0)
	map.path = data.create_path(map.grid)
	var spawner := WaveSpawner.new()
	spawner.name = "WaveSpawner"
	map.add_child(spawner)
	root.add_child(map)
	return map


## Simulates until the wave phase ends. Enemies die at once, or walk out.
func _play_wave(c: RunController, kill: bool) -> void:
	for i in 5000:
		if c.phase != Phase.WAVE:
			return
		c.spawner.advance(STEP)
		for e in c.spawner.get_alive_enemies():
			if kill:
				e.take_damage(1e9)
			elif e.is_inside_tree(): # Removed ones no longer get frames.
				e.advance(STEP)
	_check(false, "wave %d never ended" % c.wave_number)


func _test_real_spawner_win() -> void:
	var map := _make_map()
	var c := _make_controller(map.get_node("WaveSpawner"))
	c.start_run(SEED)
	for n in range(1, 11):
		var count := 0
		for g in c.upcoming_wave.groups: # Children of an enemy that splits count too.
			count += g.count * (1 + (g.enemy.split_count if g.enemy.split_into != null else 0))
		c.end_build_phase()
		_play_wave(c, true)
		_check(c.spawner.get_stats() == {"spawned": count, "killed": count, "escaped": 0}, "wave %d all killed" % n)
		if n < 10:
			c.finish_reward()
	_check(c.phase == Phase.WON and c.lives.current == 20 and _log.count("won") == 1, "won with the real spawner")
	c.free()
	map.free()


func _test_real_spawner_loss() -> void:
	var map := _make_map()
	var c := _make_controller(map.get_node("WaveSpawner"))
	c.start_run(SEED, Lives.new(2))
	c.end_build_phase()
	_play_wave(c, false)
	_check(c.phase == Phase.LOST and c.lives.current == 0, "escapes lose the run")
	_check(_log.count("lost") == 1 and not _log.has("finished 1"), "one run_lost, no wave_finished (got %s)" % [_log])
	_check(not c.spawner.is_running() and c.spawner.get_alive_enemies().is_empty(), "wave stopped, enemies gone")
	c.spawner.advance(100.0)
	_check(c.phase == Phase.LOST and _log.count("lost") == 1, "stays lost")
	_check(c.start_run(SEED) and c.end_build_phase(), "a new run can start")
	_check(c.skip_wave() and c.phase == Phase.REWARD and c.lives.current == 20, "real wave skipped for free")
	c.free()
	map.free()


func _press(demo: Node, keycode: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.pressed = true
	demo.call("_unhandled_key_input", key)


func _test_demo() -> void:
	var demo := DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	var c: RunController = demo.get_node("RunController")
	var placer: TowerPlacer = demo.get_node("Map/TowerPlacer")
	var selector: CellSelector = demo.get_node("Map/CellSelector")
	_check(c.phase == Phase.BUILD, "demo starts building")
	selector.select(Vector2i(2, 3))
	_check(placer.get_towers().size() == 1, "tower placed in BUILD")
	_check(placer.get_towers()[0].data.id == &"jellybean_shooter", "it is a Jellybean Shooter")
	_press(demo, KEY_SPACE)
	_check(c.phase == Phase.WAVE and c.spawner.is_running(), "Space starts the wave")
	selector.select(Vector2i(5, 6))
	_check(placer.get_towers().size() == 1, "no tower placed in WAVE")
	_press(demo, KEY_K)
	_check(c.phase == Phase.REWARD, "K skips the wave")
	demo.call("_process", 0.5)
	_check(c.phase == Phase.REWARD, "reward pauses")
	demo.call("_process", 2.0)
	_check(c.phase == Phase.BUILD and c.wave_number == 2, "then goes on by itself")
	_press(demo, KEY_SPACE)
	_press(demo, KEY_K)
	_press(demo, KEY_SPACE)
	_check(c.phase == Phase.BUILD and c.wave_number == 3, "Space ends the reward early")
	c.lives.lose(999)
	await process_frame
	_check((demo.get_node("Hud/Bar/Status") as Label).text.begins_with("LOST"), "label shows LOST")
	_press(demo, KEY_SPACE)
	_check(c.phase == Phase.BUILD and c.wave_number == 1 and placer.get_towers().is_empty(), "Space starts over")
	demo.free()
