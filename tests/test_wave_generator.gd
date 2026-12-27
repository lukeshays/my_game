extends SceneTree
## Headless tests for WaveGenerator and WaveGeneratorConfig. Run from the project
## root (after --import, which builds the class cache):
##   godot --headless --script res://tests/test_wave_generator.gd
## Exits with code 0 if all checks pass, 1 otherwise. The two "WaveGenerator.generate"
## errors it prints are expected.

const WAVES := 10
const SEEDS := 200

var _failures := 0
var _checks := 0


func _init() -> void:
	_test_budget_curve()
	_test_many_waves()
	_test_determinism()
	_test_json()
	_test_result_is_independent()
	_test_new_enemy_type()
	_test_no_cheap_enemy()
	_test_bad_input()

	if _failures == 0:
		print("WaveGenerator tests: all %d checks passed" % _checks)
	else:
		printerr("WaveGenerator tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _count_of(wave: WaveData, id: StringName) -> int:
	var total := 0
	for g in wave.groups:
		if g.enemy.id == id:
			total += g.count
	return total


func _fake_enemy(id: StringName, cost: int) -> EnemyData:
	var e := EnemyData.new()
	e.id = id
	e.display_name = String(id)
	e.max_health = 40.0
	e.speed = 0.8
	e.budget_cost = cost
	return e


func _test_budget_curve() -> void:
	var config := WaveGeneratorConfig.new()
	for n in range(2, 31):
		_check(config.get_budget(n) > config.get_budget(n - 1), "budget grows at wave %d" % n)


func _test_many_waves() -> void:
	var gen := WaveGenerator.new()
	_check(not EnemyRegistry.has_id(&"onion_sprout"), "the sprout is not offered to the generator")
	var potato_waves := 0
	for s in SEEDS:
		for n in range(1, WAVES + 1):
			var at := "seed %d wave %d" % [s, n]
			var w := gen.generate(n, s)
			var budget := gen.config.get_budget(n)
			_check(w.validate().is_empty(), "%s valid (got %s)" % [at, w.validate()])
			# Pea pods cost 1, so nothing should ever be left over.
			_check(w.get_budget_cost() == budget, "%s spends its budget (%d of %d)" % [at, w.get_budget_cost(), budget])
			_check(w.health_multiplier == 1.0 and w.speed_multiplier == 1.0, at + " has no modifiers")
			_check(w.get_spawn_duration() < 90.0, "%s spawns within 90 s (got %s)" % [at, w.get_spawn_duration()])
			for g in w.groups:
				var rule := gen.config.get_rule(g.enemy)
				_check(g.enemy.id != &"onion_sprout", at + ": sprouts are never bought")
				_check(n >= rule.first_wave, "%s: %s is unlocked" % [at, g.enemy.id])
				if g.enemy.id != &"pea_pod":
					_check(g.count >= rule.min_group and g.count <= rule.max_group, "%s: %s group size %d" % [at, g.enemy.id, g.count])
				_check(g.spawn_interval > 0.0, at + ": enemies don't spawn on top of each other")
			for i in range(1, w.groups.size()):
				_check(w.groups[i].start_delay >= gen.config.min_delay - 0.05, at + ": pause between groups")
			for id: StringName in gen.config.enemy_rules:
				if gen.config.enemy_rules[id].first_wave == n:
					_check(_count_of(w, id) > 0, "%s introduces %s" % [at, id])
			if n > 5 and _count_of(w, &"potato") > 0:
				potato_waves += 1
	_check(potato_waves > 0 and potato_waves < SEEDS * 5, "later waves vary in whether they have potatoes")

	var first := gen.generate(1, 1)
	_check(first.get_enemy_types().size() == 1 and first.groups[0].enemy.id == &"pea_pod", "wave 1 is only pea pods")


func _test_determinism() -> void:
	var gen := WaveGenerator.new()
	var in_order: Array[Dictionary] = []
	for n in range(1, WAVES + 1):
		in_order.append(gen.generate(n, 42).to_dict())
	# Different generator, reverse order, global RNG disturbed.
	var other := WaveGenerator.new()
	for n in range(WAVES, 0, -1):
		seed(n * 7)
		_check(other.generate(n, 42).to_dict() == in_order[n - 1], "wave %d is the same on its own" % n)
	var different: Dictionary[String, bool] = {}
	for s in 100:
		different[JSON.stringify(gen.generate(8, s).to_dict())] = true
	_check(different.size() >= 95, "100 seeds give different waves (got %d)" % different.size())
	var run_seed := WaveGenerator.new_run_seed()
	_check(run_seed >= 0 and run_seed <= 0xFFFFFFFF, "run seed fits in 32 bits")


func _test_json() -> void:
	var gen := WaveGenerator.new()
	for s in 20:
		var d := gen.generate(10, s).to_dict()
		var back := WaveData.from_dict(JSON.parse_string(JSON.stringify(d)))
		_check(back != null and back.to_dict() == d, "seed %d survives JSON" % s)


func _test_result_is_independent() -> void:
	var gen := WaveGenerator.new()
	var w := gen.generate(6, 3)
	var before := w.to_dict()
	w.health_multiplier = 0.5
	w.groups[0].count = 99
	w.groups.remove_at(1)
	_check(gen.generate(6, 3).to_dict() == before, "changing a wave doesn't affect the generator")


func _test_new_enemy_type() -> void:
	var enemies := EnemyRegistry.get_all()
	enemies.append(_fake_enemy(&"test_veg", 4))
	var gen := WaveGenerator.new(null, enemies)
	var unlock := gen.config.default_first_wave
	var later := 0
	for s in 50:
		for n in range(1, WAVES + 1):
			var w := gen.generate(n, s)
			var new_ones := _count_of(w, &"test_veg")
			_check(w.validate().is_empty(), "wave with a new enemy is valid")
			_check(w.get_budget_cost() == gen.config.get_budget(n), "wave with a new enemy spends its budget")
			if n < unlock:
				_check(new_ones == 0, "new enemy waits for its default wave")
			elif n == unlock:
				_check(new_ones > 0, "new enemy is introduced")
			elif new_ones > 0:
				later += 1
	_check(later > 0, "new enemy keeps appearing")

	var config := WaveGeneratorConfig.new()
	config.enemy_rules[&"test_veg"] = WaveGeneratorConfig.EnemyRule.new(2, 1.0, 1, 2, 1.0)
	gen = WaveGenerator.new(config, enemies)
	_check(_count_of(gen.generate(2, 0), &"test_veg") > 0, "a rule changes the unlock wave")


## Without a cost-1 enemy, some budget can be left, but less than one enemy's worth.
func _test_no_cheap_enemy() -> void:
	var config := WaveGeneratorConfig.new()
	config.default_first_wave = 1
	var enemies: Array[EnemyData] = [_fake_enemy(&"a", 4), _fake_enemy(&"b", 7)]
	var gen := WaveGenerator.new(config, enemies)
	for s in 50:
		for n in range(1, WAVES + 1):
			var w := gen.generate(n, s)
			var left := config.get_budget(n) - w.get_budget_cost()
			_check(left >= 0 and left < 4, "seed %d wave %d leaves %d" % [s, n, left])
			_check(w.validate().is_empty(), "seed %d wave %d is valid" % [s, n])


func _test_bad_input() -> void:
	_check(WaveGenerator.new().generate(0, 1) == null, "wave 0 gives null")
	var pricey: Array[EnemyData] = [_fake_enemy(&"boss", 500)]
	var config := WaveGeneratorConfig.new()
	config.default_first_wave = 1
	_check(WaveGenerator.new(config, pricey).generate(1, 1) == null, "nothing affordable gives null")
