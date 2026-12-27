extends SceneTree
## Headless tests for towers firing, projectiles, area pulses (T21) and the combat demo (T18). Run
## from the project root:
##   godot --headless --script res://tests/test_projectile.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const DemoScene := preload("res://scenes/debug/combat_demo.tscn")
const TargetingDemoScene := preload("res://scenes/debug/targeting_demo.tscn")
const EnemyScene := preload("res://scenes/enemies/enemy.tscn")
const ProjectileScene := preload("res://scenes/towers/projectile.tscn")

## The map is a straight path along row 0 with 100 px cells, so an enemy at
## distance d stands at (d - 50, 50).
const CELL := 100.0
## Tower centre (450, 150).
const TOWER_CELL := Vector2i(4, 1)
const STEP := 1.0 / 60.0

var _failures := 0
var _checks := 0
var _map: Map
var _placer: TowerPlacer


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# These don't await a frame, so only _simulate() and direct calls move time.
	for test: Callable in [_test_fire_rate, _test_long_frames, _test_no_target, _test_no_saved_up_shots,
			_test_no_fire, _test_launch, _test_travel_time, _test_homing, _test_hits_once,
			_test_single_hits_only_target, _test_splash, _test_splash_kill_removes_others,
			_test_target_killed_in_flight, _test_target_removed_in_flight, _test_target_freed_in_flight,
			_test_target_escaped_in_flight, _test_stop_wave_in_flight, _test_stats_fixed_at_launch,
			_test_tower_removed_in_flight, _test_kill_through_tower,
			_test_pulse, _test_pulse_rate, _test_pulse_slow_lasts, _test_pulse_strongest_slow,
			_test_pulse_kill_removes_others]:
		_set_up()
		test.call()
		_map.free()
	await _test_real_frames()
	await _test_time_scale()
	await _test_demo()
	await _test_targeting_demo()
	if _failures == 0:
		print("Projectile tests: all %d checks passed" % _checks)
	else:
		printerr("Projectile tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _set_up() -> void:
	var map_data := MapData.new()
	map_data.width = 10
	map_data.height = 4
	map_data.path_points = [Vector2i(0, 0), Vector2i(9, 0)] as Array[Vector2i]
	_map = Map.new()
	_map.grid = map_data.create_grid(CELL)
	_map.path = map_data.create_path(_map.grid)
	_placer = TowerPlacer.new()
	_map.add_child(_placer)
	root.add_child(_map)


static func _enemy_data(speed: float) -> EnemyData:
	var data := EnemyData.new()
	data.id = &"test_enemy"
	data.display_name = "Test Enemy"
	data.max_health = 1000.0
	data.speed = speed
	return data


## A living enemy with 1000 health at `x` on the path, standing still by default.
func _enemy(x: float, speed: float = 0.0) -> Enemy:
	var enemy: Enemy = EnemyScene.instantiate()
	enemy.setup(_enemy_data(speed), _map.path, CELL)
	_map.add_child(enemy)
	enemy.distance = x + 50.0
	enemy.position = _map.path.position_at(enemy.distance)
	return enemy


func _tower(type := TowerData.ProjectileType.SINGLE, fire_rate: float = 1.0) -> Tower:
	var data := TowerData.new()
	data.id = &"test_tower"
	data.display_name = "Test Tower"
	data.projectile_type = type
	data.fire_rate = fire_rate
	data.damage = 10.0
	data.splash_radius = 1.0
	data.slow_amount = 0.5
	return _placer.place(TOWER_CELL, data)


## A shot from (100, 50) at 200 px/s with 10 damage.
func _shot(target: Enemy, splash_px: float = 0.0) -> Projectile:
	var shot: Projectile = ProjectileScene.instantiate()
	shot.setup(Vector2(100, 50), target, 10.0, 200.0, splash_px, Color.RED)
	_map.add_child(shot)
	return shot


func _shots() -> Array[Node]:
	return get_nodes_in_group(Projectile.GROUP)


## Runs only the tower, and returns how many shots it fired.
func _run_tower(tower: Tower, seconds: float, step: float) -> int:
	var before := _shots().size()
	for i in roundi(seconds / step):
		tower._process(step)
	return _shots().size() - before


## Flies `shot` until it lands. Returns the seconds it took, or INF.
func _fly(shot: Projectile, step: float = STEP) -> float:
	for i in 10000:
		if not shot.is_in_group(Projectile.GROUP):
			return i * step
		shot.advance(step)
	return INF


func _lost(enemy: Enemy) -> float:
	return enemy.max_health - enemy.health


# --- Firing ---

func _test_fire_rate() -> void:
	_enemy(450)
	var tower := _tower()
	tower.update_target()
	tower._process(STEP)
	_check(_shots().size() == 1, "a ready tower fires at once")
	_check(_run_tower(tower, 0.9, STEP) == 0, "no second shot before the interval is over")
	_check(_run_tower(tower, 0.2, STEP) == 1, "second shot once it is")
	# Rates that don't divide into frames must not drift.
	for rate: float in [0.7, 3.0, 7.0, 25.0]:
		tower.fire_rate = rate
		tower.set("_cooldown", 0.0)
		var fired := _run_tower(tower, 20.0, STEP)
		_check(absi(fired - roundi(rate * 20.0)) <= 1, "%s/s for 20 s: fired %d" % [rate, fired])


func _test_long_frames() -> void:
	_enemy(450)
	var tower := _tower(TowerData.ProjectileType.SINGLE, 10.0)
	tower.update_target()
	var fired := _run_tower(tower, 10.0, 0.25)
	_check(absi(fired - 100) <= 3, "10/s keeps its rate at 4 frames per second (fired %d)" % fired)


func _test_no_target() -> void:
	var tower := _tower()
	_check(_run_tower(tower, 3.0, STEP) == 0, "no enemies: no shots")
	var enemy := _enemy(900)
	_check(_run_tower(tower, 3.0, STEP) == 0, "enemy out of range: no shots")
	enemy.distance = 500.0
	enemy.position = _map.path.position_at(500.0)
	_check(_run_tower(tower, 0.2, STEP) == 1, "it enters range: fires")
	enemy.take_damage(5000.0)
	_check(_run_tower(tower, 3.0, STEP) == 0, "it died: stops firing")


func _test_no_saved_up_shots() -> void:
	var tower := _tower(TowerData.ProjectileType.SINGLE, 2.0)
	_run_tower(tower, 10.0, STEP)
	_enemy(450)
	_check(_run_tower(tower, 0.4, STEP) == 1, "one shot after a long wait, not a burst")


func _test_no_fire() -> void:
	_enemy(450)
	var tower := _tower(TowerData.ProjectileType.NONE)
	_check(_run_tower(tower, 3.0, STEP) == 0, "NONE towers launch nothing")
	tower.projectile_type = TowerData.ProjectileType.SINGLE
	tower.fire_rate = 0.0
	_check(_run_tower(tower, 3.0, STEP) == 0, "fire_rate 0 never fires")


func _test_launch() -> void:
	var enemy := _enemy(450)
	var tower := _tower()
	_run_tower(tower, 0.2, STEP)
	var shot: Projectile = _shots()[0]
	_check(shot.get_parent() == _map, "shots are children of the map")
	_check(shot.position == tower.position, "shots start at the tower")
	_fly(shot)
	_check(_lost(enemy) == 10.0, "the tower's damage is dealt")


# --- Flight and hits ---

func _test_travel_time() -> void:
	var enemy := _enemy(500)
	var shot := _shot(enemy)
	for i in 119:
		shot.advance(STEP)
	_check(_lost(enemy) == 0.0, "400 px at 200 px/s: nothing hit just before 2 s")
	_check(absf(shot.position.x - 496.67) < 0.1 and shot.position.y == 50.0, "it flies straight at a still target")
	shot.advance(STEP * 1.5)
	_check(_lost(enemy) == 10.0, "hit at 2 s")
	_check(shot.is_queued_for_deletion() and _shots().is_empty(), "a single shot frees itself on impact")


func _test_homing() -> void:
	var enemy := _enemy(300, 1.0) # Walks away at half the shot's speed.
	var shot := _shot(enemy)
	var time := 0.0
	while _lost(enemy) == 0.0 and time < 5.0:
		enemy.advance(STEP)
		shot.advance(STEP)
		time += STEP
	_check(absf(time - 2.0) < 0.05, "catches a walking enemy after 2 s (got %s)" % time)
	_check(shot.position == enemy.position, "and lands on it")


func _test_hits_once() -> void:
	for splash_px: float in [0.0, 100.0]:
		var enemy := _enemy(500)
		var shot := _shot(enemy, splash_px)
		shot.advance(10.0)
		for i in 10:
			shot.advance(0.1)
		_check(_lost(enemy) == 10.0, "damage is applied once (splash %s)" % splash_px)
		_check(shot.is_queued_for_deletion(), "the shot is gone afterwards (splash %s)" % splash_px)
		enemy.free()


func _test_single_hits_only_target() -> void:
	var on_the_way := _enemy(300)
	var beside := _enemy(500)
	var enemy := _enemy(500)
	_fly(_shot(enemy))
	_check(_lost(enemy) == 10.0, "single: target hit")
	_check(_lost(on_the_way) == 0.0 and _lost(beside) == 0.0, "single: nobody else hit")


func _test_splash() -> void:
	var target := _enemy(500)
	var near := _enemy(430)
	var edge := _enemy(600)
	var outside := _enemy(601)
	var far := _enemy(200)
	var shot := _shot(target, 100.0)
	_fly(shot)
	_check(_lost(target) == 10.0 and _lost(near) == 10.0, "splash: everyone in the radius is hit")
	_check(_lost(edge) == 10.0, "splash: exactly on the edge is hit")
	_check(_lost(outside) == 0.0 and _lost(far) == 0.0, "splash: nobody outside is hit")
	_check(not shot.is_queued_for_deletion(), "splash: the ring shows for a moment")
	shot.advance(Projectile.RING_SECONDS + 0.01)
	_check(shot.is_queued_for_deletion(), "splash: then the shot frees itself")


## One death makes a listener remove the others, like losing the run does.
func _test_splash_kill_removes_others() -> void:
	var enemies: Array[Enemy] = [_enemy(480), _enemy(500), _enemy(520)]
	var shot := _shot(enemies[1], 100.0)
	enemies[0].health = 1.0
	enemies[0].died.connect(func(_e: Enemy) -> void:
			enemies[1].free()
			_map.remove_child(enemies[2])
			enemies[2].queue_free())
	_fly(shot)
	_check(not enemies[0].is_alive() and not is_instance_valid(enemies[1]), "splash: the first enemy died")
	_check(_lost(enemies[2]) == 0.0, "splash: enemies removed by a listener are skipped")


# --- Losing the target mid-flight ---

## Loses the target with `lose` halfway, for a single and a splash shot, and
## checks that they still fly to its last position and only the splash hurts a
## bystander there.
func _check_lost_target(what: String, lose: Callable) -> void:
	for splash_px: float in [0.0, 100.0]:
		var label := "%s, splash %s: " % [what, splash_px]
		var target := _enemy(500)
		var bystander := _enemy(520)
		var shot := _shot(target, splash_px)
		shot.advance(1.0)
		lose.call(target)
		var health: float = target.health if is_instance_valid(target) else 0.0
		shot.advance(0.5)
		_check(shot.is_in_group(Projectile.GROUP) and shot.position.is_equal_approx(Vector2(400, 50)),
				label + "keeps flying")
		_fly(shot)
		_check(shot.position.is_equal_approx(Vector2(500, 50)), label + "lands where the target was")
		_check(not is_instance_valid(target) or target.health == health, label + "the lost target isn't damaged")
		_check(_lost(bystander) == (10.0 if splash_px > 0.0 else 0.0), label + "bystander")
		shot.advance(1.0)
		_check(shot.is_queued_for_deletion(), label + "frees itself")
		bystander.free()


func _test_target_killed_in_flight() -> void:
	_check_lost_target("killed", func(e: Enemy) -> void: e.take_damage(5000.0))


func _test_target_removed_in_flight() -> void:
	_check_lost_target("queue_freed", func(e: Enemy) -> void: e.queue_free())


func _test_target_freed_in_flight() -> void:
	_check_lost_target("freed", func(e: Enemy) -> void: e.free())


func _test_target_escaped_in_flight() -> void:
	var enemy := _enemy(900, 1.0)
	var shot := _shot(enemy)
	shot.advance(1.0)
	enemy.advance(10.0)
	_check(not enemy.is_alive(), "escape: enemy left")
	_check(_fly(shot) < INF and shot.is_queued_for_deletion(), "escape: the shot lands and is gone")
	_check(_lost(enemy) == 0.0, "escape: no damage after leaving")


func _test_stop_wave_in_flight() -> void:
	var spawner := WaveSpawner.new()
	_map.add_child(spawner)
	var group := WaveGroup.new()
	group.enemy = _enemy_data(1.0)
	group.count = 3
	group.spawn_interval = 0.1
	group.start_delay = 0.0
	var wave := WaveData.new()
	wave.groups = [group] as Array[WaveGroup]
	_check(spawner.start_wave(wave), "stop_wave: wave started")
	for i in 5:
		spawner.advance(0.1)
	var enemies := spawner.get_alive_enemies()
	_check(enemies.size() == 3, "stop_wave: three enemies walking")
	var shots: Array[Projectile] = [_shot(enemies[0]), _shot(enemies[1], 100.0)]
	for shot in shots:
		shot.advance(0.1)
	spawner.stop_wave()
	for shot in shots:
		_check(_fly(shot) < INF, "stop_wave: shot lands")
		shot.advance(1.0)
		_check(shot.is_queued_for_deletion(), "stop_wave: shot frees itself")
	for enemy in enemies:
		_check(_lost(enemy) == 0.0, "stop_wave: removed enemies aren't damaged")


func _test_stats_fixed_at_launch() -> void:
	var enemy := _enemy(450)
	var tower := _tower()
	_run_tower(tower, 0.2, STEP)
	tower.damage = 99.0
	_fly(_shots()[0])
	_check(_lost(enemy) == 10.0, "a shot in the air keeps the damage it was fired with")
	_check(tower.data.damage == 10.0, "the shared TowerData is untouched")


func _test_tower_removed_in_flight() -> void:
	var enemy := _enemy(450)
	_run_tower(_tower(), 0.2, STEP)
	_placer.clear()
	_check(_shots().size() == 1, "a shot outlives its tower")
	_fly(_shots()[0])
	_check(_lost(enemy) == 10.0, "and still hits")


## Several shots are in the air when the first ones kill the target.
func _test_kill_through_tower() -> void:
	var enemy := _enemy(450)
	enemy.health = 15.0
	var deaths: Array[Enemy] = []
	enemy.died.connect(func(e: Enemy) -> void: deaths.append(e))
	var tower := _tower(TowerData.ProjectileType.SINGLE, 30.0)
	tower.update_target()
	for i in 120:
		tower._process(STEP)
		for shot: Projectile in _shots():
			shot.advance(STEP)
	_check(deaths == [enemy], "killed exactly once")
	_check(_shots().is_empty(), "leftover shots have landed, and no more were fired")


# --- Area pulses (NONE towers) ---

## The tower reaches 250 px from (450, 150), so x 220..680 (and a bit) on the path.
func _test_pulse() -> void:
	var inside: Array[Enemy] = [_enemy(225), _enemy(450), _enemy(450), _enemy(675)]
	var outside: Array[Enemy] = [_enemy(215), _enemy(685), _enemy(900)]
	var tower := _tower(TowerData.ProjectileType.NONE)
	tower.update_target()
	tower._process(STEP)
	for enemy in inside:
		_check(_lost(enemy) == 10.0 and enemy.get_slow() == 0.5, "pulse: hurts and slows at %s" % enemy.position.x)
	for enemy in outside:
		_check(_lost(enemy) == 0.0 and not enemy.is_slowed(), "pulse: nothing at %s" % enemy.position.x)
	_check(_shots().is_empty(), "pulse: no projectile")
	tower.damage = 0.0
	_run_tower(tower, 1.1, STEP)
	_check(_lost(inside[0]) == 10.0 and inside[0].is_slowed(), "pulse: a tower without damage only slows")


func _test_pulse_rate() -> void:
	var tower := _tower(TowerData.ProjectileType.NONE, 2.0)
	_run_tower(tower, 3.0, STEP)
	var enemy := _enemy(450)
	_run_tower(tower, 9.9, STEP)
	_check(absf(_lost(enemy) - 200.0) <= 10.0, "pulse: 2/s for 10 s, 10 damage each (got %s)" % _lost(enemy))


## The slow holds between pulses, even slow ones, and ends after leaving.
func _test_pulse_slow_lasts() -> void:
	for rate: float in [0.4, 1.0, 1.5, 4.0]:
		var tower := _tower(TowerData.ProjectileType.NONE, rate)
		var enemy := _enemy(300, 0.1)
		_run_tower(tower, 0.2, STEP)
		var lapses := 0
		for i in 600:
			enemy.advance(STEP)
			tower._process(STEP)
			lapses += 0 if enemy.is_slowed() else 1
		_check(lapses == 0, "pulse: the slow never lapses in range at %s/s (%d frames did)" % [rate, lapses])
		_check(is_equal_approx(enemy.distance, 350.0 + 50.0), "pulse: 10 s at half of 10 px/s (got %s)" % enemy.distance)
		enemy.distance = 900.0
		enemy.position = _map.path.position_at(900.0)
		var time := 0.0
		while enemy.is_slowed() and time < 10.0:
			enemy.advance(STEP)
			tower._process(STEP)
			time += STEP
		_check(time > 0.0 and time <= tower.get_slow_seconds() + STEP, "pulse: it ends after leaving (%s s)" % time)
		_check(tower.get_slow_seconds() >= Tower.SLOW_SECONDS, "pulse: a faster pulse doesn't shorten the slow")
		enemy.free()
		_placer.clear()


func _test_pulse_strongest_slow() -> void:
	var enemy := _enemy(450)
	var strong := _tower(TowerData.ProjectileType.NONE)
	var weak := _placer.place(TOWER_CELL + Vector2i(1, 0), strong.data)
	weak.slow_amount = 0.2
	for tower: Tower in [strong, weak]:
		_run_tower(tower, 0.2, STEP)
	_check(_lost(enemy) == 20.0, "pulse: damage from two towers adds up")
	_check(enemy.get_slow() == 0.5, "pulse: slows don't, the strongest counts (got %s)" % enemy.get_slow())


func _test_pulse_kill_removes_others() -> void:
	var enemies: Array[Enemy] = [_enemy(440), _enemy(450), _enemy(460)]
	enemies[0].health = 1.0
	enemies[0].died.connect(func(_e: Enemy) -> void:
			enemies[1].free()
			_map.remove_child(enemies[2])
			enemies[2].queue_free())
	_run_tower(_tower(TowerData.ProjectileType.NONE), 0.2, STEP)
	_check(not enemies[0].is_alive() and not is_instance_valid(enemies[1]), "pulse: the first enemy died")
	_check(_lost(enemies[2]) == 0.0, "pulse: enemies removed by a listener are skipped")


# --- Real frames ---

func _test_real_frames() -> void:
	_set_up()
	var target := _enemy(450, 0.5)
	target.health = 25.0
	target.max_health = 25.0
	_tower(TowerData.ProjectileType.SINGLE, 10.0)
	var id := target.get_instance_id() # A lambda can't capture an object that gets freed.
	_check(await _wait_until(func() -> bool: return not is_instance_id_valid(id)), "real frames: the enemy is killed")
	_check(await _wait_until(func() -> bool: return _shots().is_empty()), "real frames: shots clean up")
	_check(_map.get_children() == [_placer], "real frames: nothing is left on the map")
	_map.free()


func _wait_until(done: Callable) -> bool:
	var start := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - start > 5000:
			return false
		await process_frame
	return true


## At 4x speed the same number of hits lands in much less real time.
func _test_time_scale() -> void:
	var real: Array[float] = []
	for scale: float in [1.0, 4.0]:
		_set_up()
		Engine.time_scale = scale
		var enemy := _enemy(450)
		_tower(TowerData.ProjectileType.SINGLE, 4.0)
		var start := Time.get_ticks_msec()
		_check(await _wait_until(func() -> bool: return _lost(enemy) >= 50.0), "time scale %s: five hits" % scale)
		real.append((Time.get_ticks_msec() - start) / 1000.0)
		_map.free()
	Engine.time_scale = 1.0
	_check(real[1] < real[0] * 0.6, "firing and flight follow Engine.time_scale (%s s)" % [real])


# --- Demos ---

func _test_demo() -> void:
	var demo := DemoScene.instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	var map: Map = demo.get_node("Map")
	var placer: TowerPlacer = map.get_node("TowerPlacer")
	var spawner: WaveSpawner = map.get_node("WaveSpawner")
	_check(spawner.is_running() and placer.get_towers().size() == 2, "demo: starts a wave with two towers")
	var wave_button: Button = demo.get_node("Hud/Bar/WaveButton")
	_check(wave_button.text.begins_with("Stop"), "demo: wave button offers to stop")

	_tap(map, Vector2i(2, 0))
	(demo.get_node("Hud/Bar/TowerButton") as Button).pressed.emit()
	_tap(map, Vector2i(1, 2))
	_tap(map, Vector2i(3, 3))
	var types: Array = placer.get_towers().map(func(t: Tower) -> int: return t.projectile_type)
	_check(types == [0, 1, 0, 1], "demo: taps place the chosen type, and not on the path (got %s)" % [types])

	var button: Button = demo.get_node("Hud/Bar/TowerButton")
	button.pressed.emit()
	_tap(map, Vector2i(5, 5))
	var cloud := placer.get_tower_at(Vector2i(5, 5))
	_check(cloud != null and cloud.data.id == &"cotton_candy_cloud", "demo: the third choice is the cloud")
	button.pressed.emit()
	_check(button.text.contains("Jellybean"), "demo: then back to the first")

	Engine.time_scale = 4.0
	_check(await _wait_until(func() -> bool: return spawner.get_stats()["killed"] >= 2), "demo: towers kill enemies")
	_check(await _wait_until(func() -> bool: return not _shots().is_empty()), "demo: shots in the air")
	wave_button.pressed.emit()
	_check(not spawner.is_running(), "demo: button stops the wave")
	_check(await _wait_until(func() -> bool: return _shots().is_empty()), "demo: shots land after stopping")
	_check((demo.get("_lives") as Lives).current == 20, "demo: stopping costs no lives")
	wave_button.pressed.emit()
	_check(spawner.is_running(), "demo: button starts the next wave")
	(demo.get("_lives") as Lives).lose(100)
	_check(not spawner.is_running(), "demo: game over stops the wave")
	wave_button.pressed.emit()
	_check(spawner.is_running() and (demo.get("_lives") as Lives).current == 20, "demo: restarts with full lives")
	demo.free()
	Engine.time_scale = 1.0


func _test_targeting_demo() -> void:
	var demo := TargetingDemoScene.instantiate()
	root.add_child(demo)
	Engine.time_scale = 4.0
	await create_timer(4.0).timeout
	var tower: Tower = (demo.get_node("Map/TowerPlacer") as TowerPlacer).get_towers()[0]
	_check(tower.target != null and _shots().is_empty(), "targeting demo: towers aim without shooting")
	demo.free()
	Engine.time_scale = 1.0


func _tap(map: Map, cell: Vector2i) -> void:
	var pos := map.get_global_transform_with_canvas() * map.grid.grid_to_world(cell)
	for pressed: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = pos
		e.pressed = pressed
		root.push_input(e, true)
