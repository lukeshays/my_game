extends SceneTree
## Headless tests for CardPlayer, CardContext and applying card effects (T29).
## Run from the project root:
##   godot --headless --script res://tests/test_card_player.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const R := CardPlayer.Reason

const FREE := Vector2i(2, 2)
const FREE_2 := Vector2i(3, 2)
const PATH := Vector2i(1, 0)
const BLOCKED := Vector2i(0, 1)


## An effect without a target that counts how often it was applied.
class NoTargetEffect extends CardEffect:
	var applied := 0
	var problem := ""

	func get_target_kind() -> TargetKind:
		return TargetKind.NONE

	func get_target_problem(_target: Variant, _context: CardContext) -> String:
		return problem

	func apply(_target: Variant, _context: CardContext) -> void:
		applied += 1

	func get_text_values() -> Dictionary[String, String]:
		return {}

	func validate() -> PackedStringArray:
		return []


class FakeSpawner extends WaveSpawner:
	var waves: Array[WaveData] = []

	func start_wave(wave: WaveData) -> bool:
		waves.append(wave)
		return true

	func stop_wave() -> Dictionary:
		return {}


var _failures := 0
var _checks := 0
var _map: Map
var _placer: TowerPlacer
var _run_ctl: RunController
var _spawner: FakeSpawner
var _player: CardPlayer
var _sugar: Sugar
var _deck: Deck
var _played: Array = [] # [card, target] per card_played


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for test: Callable in [_test_target_kinds, _test_invalid_card, _test_phases, _test_none,
			_test_sugar, _test_sugar_free_card, _test_place, _test_place_full_map, _test_upgrade,
			_test_upgrade_stacks, _test_upgrade_irrelevant_stat, _test_upgrade_gone_tower,
			_test_sabotage, _test_sabotage_remove, _test_sabotage_empties_wave,
			_test_sabotage_other_wave, _test_speed_floor, _test_speed_floor_mixed_cards,
			_test_speed_floor_with_tower_slow, _test_sabotage_is_saved, _test_upgrades_recorded,
			_test_upgrade_slow, _test_upgrade_slow_limits, _test_upgrade_all_of_type,
			_test_gain_sugar, _test_draw_cards, _test_draw_cards_limits,
			_test_play_from_listener, _test_shared_resources]:
		_set_up()
		test.call()
		_run_ctl.free()
		_spawner.free()
		_map.free()
	if _failures == 0:
		print("Card player tests: all %d checks passed" % _checks)
	else:
		printerr("Card player tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## A 5x4 map with one path and one blocked cell, and a run in its first build
## phase whose wave is 4 carrots and 2 potatoes.
func _set_up() -> void:
	_map = Map.new()
	_map.grid = GridModel.new(5, 4, 100.0)
	_map.grid.set_cell_state(PATH, GridModel.CellState.PATH)
	_map.grid.set_cell_state(BLOCKED, GridModel.CellState.BLOCKED)
	_placer = TowerPlacer.new()
	_map.add_child(_placer)
	root.add_child(_map)
	_spawner = FakeSpawner.new()
	_run_ctl = RunController.new()
	_run_ctl.spawner = _spawner
	_run_ctl.start_run(1)
	_run_ctl.upcoming_wave = _wave()
	# Plenty, so that only the Sugar tests run out.
	_sugar = Sugar.new(1000)
	_deck = Deck.new()
	_player = CardPlayer.new(CardContext.new(_run_ctl, _placer, _sugar, _deck))
	_played = []
	_player.card_played.connect(func(card: CardData, target: Variant) -> void:
			_played.append([card, target]))


func _set_sugar(amount: int) -> void:
	_sugar.per_round = amount
	_sugar.refill()


func _wave() -> WaveData:
	var wave := WaveData.new()
	for entry: Array in [[&"carrot", 3], [&"potato", 2], [&"carrot", 1]]:
		var group := WaveGroup.new()
		group.enemy = EnemyRegistry.get_enemy(entry[0])
		group.count = entry[1]
		wave.groups.append(group)
	return wave


func _card(effect: CardEffect) -> CardData:
	var card := CardData.new()
	card.id = &"test"
	card.effect = effect
	return card


func _place_card(id := &"jellybean_shooter") -> CardData:
	var e := PlaceTowerEffect.new()
	e.tower = TowerRegistry.get_tower(id)
	return _card(e)


func _upgrade_card(multipliers: Dictionary) -> CardData:
	var e := UpgradeTowerEffect.new()
	for stat: String in multipliers:
		e.set(stat + "_multiplier", multipliers[stat])
	return _card(e)


func _sabotage_card(health := 1.0, speed := 1.0, remove := &"") -> CardData:
	var e := SabotageWaveEffect.new()
	e.health_multiplier = health
	e.speed_multiplier = speed
	e.remove_enemy_id = remove
	return _card(e)


func _tower(id := &"jellybean_shooter", cell := FREE) -> Tower:
	return _placer.place(cell, TowerRegistry.get_tower(id))


## Checks that the target is refused for this reason, by every method.
func _check_refused(card: CardData, target: Variant, reason: CardPlayer.Reason, msg: String) -> void:
	var before := _played.size()
	var result := _player.check(card, target)
	_check(result.reason == reason, "%s: expected %s, got %s" % [msg, R.find_key(reason), R.find_key(result.reason)])
	_check(not result.is_ok() and not result.text.is_empty(), "%s: has a text" % msg)
	_check(not _player.can_play(card, target), "%s: can_play is false" % msg)
	_check(not _player.play(card, target), "%s: play returns false" % msg)
	_check(_played.size() == before, "%s: card_played not emitted" % msg)


func _check_card_reason(card: CardData, reason: CardPlayer.Reason, msg: String) -> void:
	var result := _player.check_card(card)
	_check(result.reason == reason, "%s: expected %s, got %s" % [msg, R.find_key(reason), R.find_key(result.reason)])
	_check(result.text.is_empty() == (reason == R.OK), "%s: text only when refused" % msg)
	_check(_player.get_valid_targets(card).is_empty() == (reason != R.OK),
			"%s: get_valid_targets agrees with check_card" % msg)


func _test_target_kinds() -> void:
	var tower := _tower()
	var wave := _run_ctl.upcoming_wave
	var cards: Array[CardData] = [_card(NoTargetEffect.new()), _place_card(),
			_upgrade_card({"damage": 1.5}), _sabotage_card(0.8)]
	var targets := [null, FREE_2, tower, wave]
	for i in cards.size():
		_check(_player.can_play(cards[i], targets[i]), "target %d fits its card" % i)
		_check_card_reason(cards[i], R.OK, "card %d" % i)
		for j in targets.size():
			if i != j:
				_check_refused(cards[i], targets[j], R.WRONG_TARGET_KIND, "card %d on target %d" % [i, j])
		for odd: Variant in [Vector2(2, 2), "text", _map]:
			_check_refused(cards[i], odd, R.WRONG_TARGET_KIND, "card %d on %s" % [i, odd])
	_check(_player.get_valid_targets(cards[2]) == [tower], "upgrade: the placed tower")
	var waves := _player.get_valid_targets(cards[3])
	_check(waves.size() == 1 and is_same(waves[0], wave), "sabotage: the upcoming wave itself")


func _test_invalid_card() -> void:
	for card: CardData in [null, _card(null)]:
		_check_refused(card, null, R.INVALID_CARD, "broken card")
		_check_card_reason(card, R.INVALID_CARD, "broken card")


func _test_phases() -> void:
	var effect := NoTargetEffect.new()
	var card := _card(effect)
	var check_phase := func(phase: String) -> void:
		_check(_run_ctl.phase == RunController.Phase[phase], "run is in %s" % phase)
		_check_refused(card, null, R.WRONG_PHASE, phase)
		_check_card_reason(card, R.WRONG_PHASE, phase)
		_check_refused(_place_card(), FREE, R.WRONG_PHASE, "tower in %s" % phase)
		_check_refused(_sabotage_card(0.8), _wave(), R.WRONG_PHASE, "sabotage in %s" % phase)
	_run_ctl.end_build_phase()
	check_phase.call("WAVE")
	_run_ctl.skip_wave()
	check_phase.call("REWARD")
	_run_ctl.finish_reward()
	_check(_player.play(card, null) and effect.applied == 1, "playable in the next build phase")
	_run_ctl.lives.lose(999)
	check_phase.call("LOST")
	_check(_placer.get_towers().is_empty(), "nothing was placed")


func _test_none() -> void:
	var effect := NoTargetEffect.new()
	var card := _card(effect)
	_check(_player.get_valid_targets(card) == [null], "NONE has null as its only target")
	_check(effect.applied == 0, "checking applies nothing")
	_check(_player.play(card, null), "play returns true")
	_check(effect.applied == 1, "applied exactly once")
	_check(_played == [[card, null]], "card_played emitted once with card and target")
	effect.problem = "Not now"
	_check_refused(card, null, R.INVALID_TARGET, "the effect refuses")
	_check_card_reason(card, R.NO_TARGET, "the effect refuses")
	_check(_player.check_card(card).text == "Not now", "shows the effect's own text")
	_check(effect.applied == 1, "refused play doesn't apply")


func _test_sugar() -> void:
	var card := _place_card()
	card.sugar_cost = 2
	_set_sugar(3)
	var changes := []
	_sugar.sugar_changed.connect(func(current: int, previous: int) -> void:
			changes.append([current, previous]))
	_check_refused(card, PATH, R.INVALID_TARGET, "bad cell")
	_check_refused(card, null, R.WRONG_TARGET_KIND, "no cell")
	_check(_sugar.current == 3 and changes.is_empty(), "a refused card costs nothing")
	var seen := []
	_placer.tower_placed.connect(func(_t: Tower, _c: Vector2i) -> void: seen.append(_sugar.current))
	_check(_player.play(card, FREE), "affordable card played")
	_check(_sugar.current == 1 and changes == [[1, 3]], "paid exactly once")
	_check(seen == [1], "already paid when the effect's signals fire")
	_check_refused(card, FREE_2, R.NOT_ENOUGH_SUGAR, "too expensive")
	_check_card_reason(card, R.NOT_ENOUGH_SUGAR, "too expensive")
	_check(_player.check(card, FREE_2).text == "Not enough Sugar", "says so")
	_check(_sugar.current == 1 and _placer.get_towers().size() == 1, "nothing paid or placed")
	card.sugar_cost = 1
	_check(_player.play(card, FREE_2) and _sugar.current == 0, "the last Sugar can be spent")


func _test_sugar_free_card() -> void:
	var effect := NoTargetEffect.new()
	var card := _card(effect)
	card.sugar_cost = 0
	_set_sugar(0)
	_check_card_reason(card, R.OK, "0-cost card without Sugar")
	_check(_player.play(card, null) and effect.applied == 1, "0-cost card played")
	_check(_sugar.current == 0, "it costs nothing")


func _test_place() -> void:
	var card := _place_card()
	var cells := _player.get_valid_targets(card)
	_check(cells.size() == 18 and FREE in cells and not PATH in cells and not BLOCKED in cells,
			"every buildable cell is a target")
	for cell: Vector2i in [PATH, BLOCKED, Vector2i(9, 9)]:
		_check_refused(card, cell, R.INVALID_TARGET, "cell %s" % cell)
	_check(_player.check(card, PATH).text == TowerPlacer.get_reason_text(TowerPlacer.Reason.PATH),
			"shows the placer's reason")
	_check(_player.play(card, FREE), "tower card played")
	var tower := _placer.get_tower_at(FREE)
	_check(_placer.get_towers().size() == 1 and tower != null and tower.data == (card.effect as PlaceTowerEffect).tower,
			"one tower of the right type placed")
	_check(_played == [[card, FREE]], "card_played emitted once")
	_check_refused(card, FREE, R.INVALID_TARGET, "occupied cell")
	_check(not FREE in _player.get_valid_targets(card), "occupied cell is no longer a target")


func _test_place_full_map() -> void:
	_map.grid.fill(GridModel.CellState.PATH)
	_check_card_reason(_place_card(), R.NO_TARGET, "no buildable cell")


func _test_upgrade() -> void:
	var card := _upgrade_card({"damage": 1.5, "fire_rate": 0.5, "attack_range": 2.0})
	_check_card_reason(card, R.NO_TARGET, "no towers yet")
	var tower := _tower()
	var other := _tower(&"jellybean_shooter", FREE_2)
	_check(_player.get_valid_targets(card) == [tower, other], "both towers are targets")
	_check(_player.play(card, tower), "upgrade played")
	_check(_played == [[card, tower]], "card_played emitted once")
	var data := tower.data
	_check(is_equal_approx(tower.damage, data.damage * 1.5)
			and is_equal_approx(tower.fire_rate, data.fire_rate * 0.5)
			and is_equal_approx(tower.attack_range, data.attack_range * 2.0), "stats multiplied once")
	_check(tower.splash_radius == data.splash_radius, "splash unchanged")
	_check(other.damage == data.damage and other.fire_rate == data.fire_rate
			and other.attack_range == data.attack_range, "the other tower is unchanged")


func _test_upgrade_stacks() -> void:
	var tower := _tower()
	_player.play(_upgrade_card({"damage": 1.5}), tower)
	_player.play(_upgrade_card({"damage": 2.0}), tower)
	_check(is_equal_approx(tower.damage, tower.data.damage * 3.0), "upgrades multiply")


func _test_upgrade_irrelevant_stat() -> void:
	var jelly := _tower()
	var splash := _upgrade_card({"splash_radius": 1.5})
	_check_refused(splash, jelly, R.INVALID_TARGET, "splash on a Jellybean Shooter")
	_check_card_reason(splash, R.NO_TARGET, "only a Jellybean Shooter")
	_check_refused(_upgrade_card({"splash_radius": 1.5, "damage": 0.8}), jelly, R.INVALID_TARGET,
			"only the downside would apply")
	_check(jelly.damage == jelly.data.damage, "not weakened")
	_check(_player.can_play(_upgrade_card({"splash_radius": 1.5, "damage": 1.2}), jelly),
			"one useful stat is enough")
	var lolly := _tower(&"lollipop_catapult", FREE_2)
	_check(_player.get_valid_targets(splash) == [lolly], "only the splash tower is a target")
	_check(_player.play(splash, lolly), "splash upgrade played")
	_check(is_equal_approx(lolly.splash_radius, lolly.data.splash_radius * 1.5), "splash multiplied")
	# No tower deals zero damage yet, but T21's may.
	jelly.damage = 0.0
	_check_refused(_upgrade_card({"damage": 1.5}), jelly, R.INVALID_TARGET, "damage on a tower without damage")


func _test_upgrade_gone_tower() -> void:
	var card := _upgrade_card({"damage": 1.5})
	var tower: Variant = _tower()
	_placer.clear()
	_check_refused(card, tower, R.INVALID_TARGET, "removed tower")
	tower.free()
	_check_refused(card, tower, R.WRONG_TARGET_KIND, "freed tower")
	var stray := Tower.new()
	stray.setup(TowerRegistry.get_tower(&"jellybean_shooter"), FREE)
	_tower()
	_check_refused(card, stray, R.INVALID_TARGET, "a tower the placer doesn't know")
	stray.free()


func _test_sabotage() -> void:
	var wave := _run_ctl.upcoming_wave
	var card := _sabotage_card(0.8, 0.5)
	_check(_player.play(card, wave), "sabotage played")
	_check(_played.size() == 1 and _played[0][0] == card and is_same(_played[0][1], wave), "card_played emitted once")
	_check(is_equal_approx(wave.health_multiplier, 0.8) and is_equal_approx(wave.speed_multiplier, 0.5),
			"multipliers applied once")
	_check(wave.get_enemy_count() == 6, "no enemies removed")
	_player.play(card, wave)
	_check(is_equal_approx(wave.health_multiplier, 0.64) and wave.speed_multiplier == 0.5,
			"health multiplies, speed stays at the floor")
	_check(is_same(_run_ctl.upcoming_wave, wave), "the run keeps the same wave object")
	_run_ctl.end_build_phase()
	_check(is_same(_spawner.waves[0], wave), "the spawner gets the sabotaged wave")
	_run_ctl.skip_wave()
	_run_ctl.finish_reward()
	_check(_run_ctl.upcoming_wave.health_multiplier == 1.0, "the wave after it is not weakened")


func _test_sabotage_remove() -> void:
	var wave := _run_ctl.upcoming_wave
	var absent := _sabotage_card(1.0, 1.0, &"pea_pod")
	_check_refused(absent, wave, R.INVALID_TARGET, "enemy not in the wave")
	_check_card_reason(absent, R.NO_TARGET, "enemy not in the wave")
	_check(_player.check_card(absent).text.contains(EnemyRegistry.get_enemy(&"pea_pod").display_name),
			"the text names the enemy")
	_check(_player.play(_sabotage_card(1.0, 1.0, &"carrot"), wave), "carrots removed")
	_check(wave.get_enemy_count() == 2 and wave.groups.size() == 1, "only the potatoes are left")
	_check_refused(_sabotage_card(1.0, 1.0, &"carrot"), wave, R.INVALID_TARGET, "already removed")
	_check(_player.play(_sabotage_card(0.8, 1.0, &"carrot"), wave), "playable for its other part")
	_check(is_equal_approx(wave.health_multiplier, 0.8) and wave.get_enemy_count() == 2, "other part applied")


func _test_sabotage_empties_wave() -> void:
	var wave := _run_ctl.upcoming_wave
	_player.play(_sabotage_card(1.0, 1.0, &"carrot"), wave)
	_check(_player.play(_sabotage_card(1.0, 1.0, &"potato"), wave), "the last enemy type can be removed")
	_check(wave.groups.is_empty(), "the wave is empty")
	_check_card_reason(_sabotage_card(0.8), R.NO_TARGET, "nothing left to weaken")
	_check(_run_ctl.end_build_phase(), "the run accepts the empty wave")


func _test_sabotage_other_wave() -> void:
	var other := _wave()
	_check_refused(_sabotage_card(0.8), other, R.INVALID_TARGET, "a wave that isn't the upcoming one")
	_check(other.health_multiplier == 1.0 and _run_ctl.upcoming_wave.health_multiplier == 1.0, "no wave changed")


func _test_speed_floor() -> void:
	var wave := _run_ctl.upcoming_wave
	var slow := _sabotage_card(1.0, 0.7)
	_check(_player.play(slow, wave) and is_equal_approx(wave.speed_multiplier, 0.7), "first slow in full")
	_check(_player.play(slow, wave) and wave.speed_multiplier == WaveData.MIN_SABOTAGED_SPEED,
			"second slow only down to the floor")
	var sugar_before := _sugar.current
	_check_refused(slow, wave, R.INVALID_TARGET, "slow at the floor")
	_check_card_reason(slow, R.NO_TARGET, "slow at the floor")
	_check(_player.check_card(slow).text == "The next wave can't get any slower", "says why")
	_check(_sugar.current == sugar_before and wave.speed_multiplier == WaveData.MIN_SABOTAGED_SPEED,
			"nothing paid or changed")


func _test_speed_floor_mixed_cards() -> void:
	var wave := _run_ctl.upcoming_wave
	wave.speed_multiplier = WaveData.MIN_SABOTAGED_SPEED
	_check(_player.play(_sabotage_card(0.8, 0.5), wave), "playable for its health part")
	_check(is_equal_approx(wave.health_multiplier, 0.8) and wave.speed_multiplier == WaveData.MIN_SABOTAGED_SPEED,
			"only health changed")
	_check_refused(_sabotage_card(1.0, 0.5, &"pea_pod"), wave, R.INVALID_TARGET, "nothing to slow or remove")
	_check(_player.play(_sabotage_card(1.0, 0.5, &"carrot"), wave) and wave.get_enemy_count() == 2,
			"playable for its removal part")


## The slowest wave under the strongest tower slow, for every enemy type.
func _test_speed_floor_with_tower_slow() -> void:
	var wave := _run_ctl.upcoming_wave
	for i in 20:
		_player.play(_sabotage_card(1.0, 0.05), wave)
	var cells: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
	var path := EnemyPath.new(cells, _map.grid)
	for id in EnemyRegistry.PATHS:
		var enemy := Enemy.new()
		enemy.setup(EnemyRegistry.get_enemy(id), path, 100.0)
		enemy.speed *= wave.speed_multiplier # As WaveSpawner does.
		enemy.apply_slow(1.0, 10.0)
		enemy.apply_slow(1.0, 10.0)
		_check(is_equal_approx(enemy.get_current_speed(), enemy.data.speed * 0.5 * 0.05), "%s: both slows multiply" % id)
		enemy.advance(1.0)
		_check(enemy.distance > 0.0, "%s still moves" % id)
		enemy.free()


## Played sabotage is part of the saved run; the wave isn't made again from the seed.
func _test_sabotage_is_saved() -> void:
	var wave := _run_ctl.upcoming_wave
	_player.play(CardRegistry.get_card(&"wilt"), wave)
	_player.play(_sabotage_card(0.8, 0.7, &"potato"), wave)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_run_ctl.to_dict()))
	var loaded := RunController.new()
	loaded.spawner = FakeSpawner.new()
	_check(loaded.from_dict(saved), "the sabotaged run loads")
	var restored := loaded.upcoming_wave
	_check(is_equal_approx(restored.health_multiplier, 0.64) and is_equal_approx(restored.speed_multiplier, 0.7),
			"multipliers restored")
	_check(restored.get_enemy_count() == 4 and restored.get_enemy_types() == [EnemyRegistry.get_enemy(&"carrot")],
			"the removed enemy type stays away")
	var player := CardPlayer.new(CardContext.new(loaded, _placer, _sugar))
	_check(player.play(_sabotage_card(1.0, 0.5), restored) and restored.speed_multiplier == WaveData.MIN_SABOTAGED_SPEED,
			"the floor counts the slow from before the save")
	loaded.end_build_phase()
	_check(is_same((loaded.spawner as FakeSpawner).waves[0], restored), "the spawner gets the restored wave")
	loaded.spawner.free()
	loaded.free()


func _test_upgrades_recorded() -> void:
	var tower := _tower()
	var other := _tower(&"jellybean_shooter", FREE_2)
	var coating := CardRegistry.get_card(&"sour_coating")
	var custom := _upgrade_card({"fire_rate": 2.0})
	var seen := []
	_player.card_played.connect(func(_c: CardData, target: Variant) -> void:
			seen.append((target as Tower).upgrades.size()))
	for card: CardData in [coating, custom, coating]:
		_player.play(card, tower)
	var expected: Array[StringName] = [&"sour_coating", &"test", &"sour_coating"]
	_check(tower.upgrades == expected, "card ids recorded in order")
	_check(seen == [1, 2, 3], "recorded before card_played")
	_check(not _player.play(_upgrade_card({"splash_radius": 2.0}), tower) and tower.upgrades == expected,
			"a refused card isn't recorded")
	_check(other.upgrades.is_empty(), "the other tower has none")


func _test_upgrade_slow() -> void:
	var fluff := CardRegistry.get_card(&"extra_fluff")
	var jelly := _tower()
	_check_refused(fluff, jelly, R.INVALID_TARGET, "a slow card on a tower that doesn't slow")
	_check_card_reason(fluff, R.NO_TARGET, "no tower slows")
	var cloud := _tower(&"cotton_candy_cloud", FREE_2)
	_check(_player.get_valid_targets(fluff) == [cloud], "only the cloud is a target")
	for expected: float in [0.52, 0.616, 0.6928]:
		_check(_player.play(fluff, cloud) and is_equal_approx(cloud.slow_amount, expected),
				"slow is %s (got %s)" % [expected, cloud.slow_amount])
	_check(is_equal_approx(cloud.attack_range, cloud.data.attack_range * 1.2 ** 3), "its range grows too")
	_check(is_equal_approx(cloud.data.slow_amount, 0.4) and jelly.slow_amount == 0.0, "nothing else changed")


func _test_upgrade_slow_limits() -> void:
	var cloud := _tower(&"cotton_candy_cloud")
	var slow := _upgrade_card({"slowed_speed": 0.1})
	_check(_player.play(slow, cloud) and is_equal_approx(cloud.slow_amount, 0.94), "a strong slow")
	_check(_player.play(slow, cloud) and cloud.slow_amount == Enemy.MAX_SLOW, "stops at MAX_SLOW")
	_check_refused(slow, cloud, R.INVALID_TARGET, "a slow at MAX_SLOW")
	_check(_player.play(_upgrade_card({"slowed_speed": 0.5, "attack_range": 1.2}), cloud)
			and cloud.slow_amount == Enemy.MAX_SLOW, "playable for its range, the slow stays")
	# A slow amount that the tower never applies.
	var jelly := _tower(&"jellybean_shooter", FREE_2)
	jelly.slow_amount = 0.4
	_check_refused(slow, jelly, R.INVALID_TARGET, "a projectile tower doesn't slow")


func _test_upgrade_all_of_type() -> void:
	var pack := CardRegistry.get_card(&"family_pack")
	var a := _tower()
	var lolly := _tower(&"lollipop_catapult", FREE_2)
	var b := _tower(&"jellybean_shooter", Vector2i(4, 2))
	_player.play(CardRegistry.get_card(&"sour_coating"), b)
	_sugar.per_round = 10
	_sugar.refill()
	_check(_player.play(pack, a), "played on one of them")
	_check(_sugar.current == 10 - pack.sugar_cost and _played.size() == 2, "paid and emitted once")
	_check(is_equal_approx(a.damage, a.data.damage * 1.5) and is_equal_approx(b.damage, b.data.damage * 2.25),
			"every tower of the type is upgraded, on top of earlier upgrades")
	var a_ids: Array[StringName] = [&"family_pack"]
	var b_ids: Array[StringName] = [&"sour_coating", &"family_pack"]
	_check(a.upgrades == a_ids and b.upgrades == b_ids, "recorded on each of them")
	_check(lolly.damage == lolly.data.damage and lolly.upgrades.is_empty(), "other types are unchanged")
	var later := _tower(&"jellybean_shooter", Vector2i(3, 3))
	_check(later.damage == later.data.damage and later.upgrades.is_empty(), "later towers don't get it")


func _test_gain_sugar() -> void:
	var rush := CardRegistry.get_card(&"sugar_rush")
	_set_sugar(3)
	_check(_player.play(rush, null) and _sugar.current == 5, "gains Sugar above the round's amount")
	_sugar.refill()
	_check(_sugar.current == 3, "the extra is lost at the refill")
	_sugar.spend(3)
	_check(_player.play(rush, null) and _sugar.current == 2, "playable without Sugar")


## As HandSelection does it: the effect draws first, then the card leaves the hand.
func _test_draw_cards() -> void:
	var jar := CardRegistry.get_card(&"candy_jar")
	var cards: Array[CardData] = []
	for i in 8:
		cards.append(jar)
	_deck.setup(cards, 1)
	_deck.start_turn()
	var card := _deck.hand[0]
	_check(_player.play(card.data, null) and _deck.play(card), "played from the hand")
	_check(_deck.hand.size() == 6 and _deck.draw_pile.size() == 1 and _deck.discard_pile == [card],
			"two drawn, one discarded")
	card = _deck.hand[0]
	_check(_player.play(card.data, null) and _deck.play(card), "played again")
	_check(_deck.hand.size() == 7 and _deck.draw_pile.is_empty() and _deck.discard_pile == [card],
			"the discard pile was shuffled in, without the card being played")


func _test_draw_cards_limits() -> void:
	var jar := CardRegistry.get_card(&"candy_jar")
	_check_refused(jar, null, R.INVALID_TARGET, "both piles empty")
	_check_card_reason(jar, R.NO_TARGET, "both piles empty")
	_check(_player.check_card(jar).text == "There are no cards left to draw", "says why")
	var cards: Array[CardData] = []
	for i in 12:
		cards.append(jar)
	_deck.setup(cards, 1)
	_deck.draw(Deck.MAX_HAND_SIZE - 1)
	_check(_player.play(jar, null) and _deck.hand.size() == Deck.MAX_HAND_SIZE, "draws until the hand is full")
	_check_refused(jar, null, R.INVALID_TARGET, "full hand")
	_player.context.deck = null
	_check_refused(jar, null, R.INVALID_TARGET, "a context without a deck")


## A listener may play another card at once.
func _test_play_from_listener() -> void:
	var first := _place_card()
	var second := _upgrade_card({"damage": 2.0})
	_player.card_played.connect(func(card: CardData, _target: Variant) -> void:
			if card == first:
				_player.play(second, _placer.get_tower_at(FREE)))
	_check(_player.play(first, FREE), "first card played")
	var tower := _placer.get_tower_at(FREE)
	_check(_played.size() == 2 and is_equal_approx(tower.damage, tower.data.damage * 2.0), "both played once")


## Plays every real card and compares the shared resources before and after.
func _test_shared_resources() -> void:
	# Held here, because a resource nobody uses is unloaded, and would come back
	# from disk without any change made to it.
	var shared := _get_shared_resources()
	var before := shared.map(_dump)
	_tower(&"jellybean_shooter", FREE)
	_tower(&"lollipop_catapult", FREE_2)
	_tower(&"cotton_candy_cloud", Vector2i(4, 2))
	_deck.setup(CardRegistry.get_all(), 1)
	var cards := CardRegistry.get_all()
	cards.append(_sabotage_card(0.5, 0.5, &"carrot"))
	cards.append(_upgrade_card({"damage": 2.0, "fire_rate": 2.0, "attack_range": 2.0, "splash_radius": 2.0}))
	for card in cards:
		var own_before := _dump(card) + _dump(card.effect)
		var targets := _player.get_valid_targets(card)
		_check(not targets.is_empty(), "%s can be played" % card.id)
		if card.type == CardData.Type.TOWER:
			targets = targets.slice(0, 2) # Leave room for the other tower cards.
		for target: Variant in targets:
			_check(_player.play(card, target), "%s played on a valid target" % card.id)
		_check(_dump(card) + _dump(card.effect) == own_before, "%s and its effect are unchanged" % card.id)
	_check(_played.size() > cards.size(), "cards were played")
	for i in shared.size():
		var after := _dump(shared[i])
		_check(after == before[i], "%s is unchanged (was %s, now %s)" % [shared[i], before[i], after])


func _get_shared_resources() -> Array[Resource]:
	var result: Array[Resource] = []
	for card in CardRegistry.get_all():
		result.append_array([card, card.effect])
	for id in TowerRegistry.PATHS:
		result.append(TowerRegistry.get_tower(id))
	for id in EnemyRegistry.PATHS:
		result.append(EnemyRegistry.get_enemy(id))
	return result


## Every script property of a resource, as text.
func _dump(resource: Resource) -> Array:
	var values := []
	for p in resource.get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			values.append("%s=%s" % [p["name"], resource.get(p["name"])])
	return values
