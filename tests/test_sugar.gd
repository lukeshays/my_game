extends SceneTree
## Headless tests for Sugar and SugarRunLink (T31). Paying for cards is tested in
## test_card_player.gd. Run from the project root:
##   godot --headless --script res://tests/test_sugar.gd
## Exits with code 0 if all checks pass, 1 otherwise.


class FakeSpawner extends WaveSpawner:
	func start_wave(_wave: WaveData) -> bool:
		return true

	func stop_wave() -> Dictionary:
		return {}


var _failures := 0
var _checks := 0
var _changes: Array = [] # [current, previous] per sugar_changed


func _initialize() -> void:
	_test_refill()
	_test_spend()
	_test_gain()
	_test_per_round()
	_test_save()
	_test_bad_saves()
	_test_run_link()
	_test_run_link_restore()
	if _failures == 0:
		print("Sugar tests: all %d checks passed" % _checks)
	else:
		printerr("Sugar tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _make(per_round := Sugar.DEFAULT_PER_ROUND) -> Sugar:
	var sugar := Sugar.new(per_round)
	_changes = []
	sugar.sugar_changed.connect(func(current: int, previous: int) -> void:
			_changes.append([current, previous]))
	return sugar


func _test_refill() -> void:
	var s := _make()
	_check(s.current == 3 and s.per_round == 3, "3 Sugar by default")
	s.refill()
	_check(s.current == 3 and _changes.is_empty(), "refilling full Sugar changes nothing")
	s.spend(1)
	s.refill()
	_check(s.current == 3, "unspent Sugar isn't carried over (got %d)" % s.current)
	_check(_changes == [[2, 3], [3, 2]], "signals: %s" % [_changes])


func _test_spend() -> void:
	var s := _make()
	_check(s.can_afford(0) and s.can_afford(3) and not s.can_afford(4), "can afford up to current")
	_check(not s.spend(4) and s.current == 3 and _changes.is_empty(), "too much: nothing spent")
	_check(not s.can_afford(-1) and not s.spend(-1) and s.current == 3, "a negative cost is refused")
	_check(s.spend(2) and s.current == 1, "spent")
	_check(s.spend(1) and s.current == 0, "spent to 0")
	_check(not s.spend(1) and s.current == 0, "never below 0")
	_check(s.spend(0), "0 can always be paid")
	_check(_changes == [[1, 3], [0, 1]], "one signal per change: %s" % [_changes])


func _test_gain() -> void:
	var s := _make()
	s.gain(2)
	_check(s.current == 5 and s.per_round == 3, "gain goes above per_round")
	_check(s.spend(4) and s.current == 1, "the extra can be spent")
	s.gain(4)
	s.gain(0)
	s.gain(-3)
	_check(s.current == 5, "zero and negative amounts are ignored")
	s.refill()
	_check(s.current == 3, "the extra is gone after a refill")
	_check(_changes == [[5, 3], [1, 5], [5, 1], [3, 5]], "signals: %s" % [_changes])


func _test_per_round() -> void:
	var s := _make(4)
	_check(s.current == 4, "custom amount")
	s.per_round = 5
	_check(s.current == 4 and _changes.is_empty(), "a new amount waits for the refill")
	s.refill()
	_check(s.current == 5, "refills to the new amount")
	s.per_round = -1
	_check(s.per_round == 0, "never negative")


func _test_save() -> void:
	var s := _make(4)
	s.gain(3)
	s.spend(1)
	var d := s.to_dict()
	_check(d == {"current": 6, "per_round": 4}, "to_dict: %s" % d)
	var restored := _make()
	_check(restored.from_dict(JSON.parse_string(JSON.stringify(d))), "loads from JSON")
	_check(restored.to_dict() == d, "round trip, with Sugar above per_round")
	_check(_changes == [[6, 3]], "loading emits the change")
	restored.refill()
	_check(restored.current == 4, "refills to the restored amount")


func _test_bad_saves() -> void:
	var s := _make()
	for bad: Dictionary in [{}, {"current": 1}, {"per_round": 1}, {"current": "2", "per_round": 3},
			{"current": -1, "per_round": 3}, {"current": 1, "per_round": -3}]:
		_check(not s.from_dict(bad), "refused: %s" % bad)
	_check(s.current == 3 and s.per_round == 3 and _changes.is_empty(), "refused saves change nothing")


func _make_run() -> RunController:
	var run := RunController.new()
	run.spawner = FakeSpawner.new()
	return run


func _free_run(run: RunController) -> void:
	run.spawner.free()
	run.free()


func _test_run_link() -> void:
	var s := _make()
	var run := _make_run()
	SugarRunLink.link(s, run)
	s.spend(3)
	run.start_run(1)
	_check(s.current == 3, "the first build phase refills")
	s.spend(2)
	run.end_build_phase()
	run.skip_wave()
	_check(run.phase == RunController.Phase.REWARD and s.current == 1, "no refill before the next build phase")
	run.finish_reward()
	_check(s.current == 3, "the next build phase refills, without carry-over")
	s.gain(5)
	run.start_run(2)
	_check(s.current == 3, "a new run starts with a normal refill")
	_free_run(run)


## Loading must give back the saved Sugar, whatever is loaded first.
func _test_run_link_restore() -> void:
	for sugar_first: bool in [true, false]:
		var s := _make()
		var run := _make_run()
		SugarRunLink.link(s, run)
		run.start_run(1)
		s.spend(2)
		var sugar_save := s.to_dict()
		var run_save := run.to_dict()
		run.start_run(2)
		if sugar_first:
			s.from_dict(sugar_save)
		_check(run.from_dict(run_save), "the run loads")
		if not sugar_first:
			s.from_dict(sugar_save)
		_check(s.current == 1, "loading doesn't refill (Sugar first: %s)" % sugar_first)
		run.end_build_phase()
		run.skip_wave()
		run.finish_reward()
		_check(s.current == 3, "the build phase after it refills")
		_free_run(run)
