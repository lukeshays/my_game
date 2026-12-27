extends SceneTree
## Headless tests for the enemy definitions in res://data/enemies/. Run from the
## project root:
##   godot --headless --script res://tests/test_enemy_defs.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const EnemyDataScript := preload("res://scripts/enemies/enemy_data.gd")

const PATHS := {
	&"pea_pod": "res://data/enemies/pea_pod.tres",
	&"carrot": "res://data/enemies/carrot.tres",
	&"potato": "res://data/enemies/potato.tres",
	&"onion": "res://data/enemies/onion.tres",
	&"onion_sprout": "res://data/enemies/onion_sprout.tres",
}

var _failures := 0
var _checks := 0


func _init() -> void:
	var defs := {}
	for key in PATHS:
		var res := ResourceLoader.load(PATHS[key])
		_check(res != null, "%s loads" % PATHS[key])
		if res == null:
			continue
		_check(res.get_script() == EnemyDataScript, "%s is an EnemyData" % PATHS[key])
		var problems: PackedStringArray = res.validate()
		_check(problems.is_empty(), "%s is valid (got %s)" % [PATHS[key], problems])
		_check(res.id == key, "%s has id %s (got %s)" % [PATHS[key], key, res.id])
		defs[key] = res

	if defs.size() == PATHS.size():
		_test_unique_ids(defs.values())
		_test_relationships(defs[&"pea_pod"], defs[&"carrot"], defs[&"potato"])
		_test_onion(defs)

	if _failures == 0:
		print("Enemy definition tests: all %d checks passed" % _checks)
	else:
		printerr("Enemy definition tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _test_unique_ids(defs: Array) -> void:
	var seen := {}
	for d in defs:
		_check(not seen.has(d.id), "id %s is unique" % d.id)
		seen[d.id] = true


func _test_onion(defs: Dictionary) -> void:
	var onion: EnemyData = defs[&"onion"]
	var sprout: EnemyData = defs[&"onion_sprout"]
	var carrot: EnemyData = defs[&"carrot"]
	var potato: EnemyData = defs[&"potato"]
	_check(onion.split_into == sprout and onion.split_count == 2, "onion splits into 2 sprouts")
	_check(sprout.split_into == null, "sprout doesn't split")
	for id: StringName in [&"pea_pod", &"carrot", &"potato"]:
		_check(defs[id].split_into == null, "%s doesn't split" % id)
	_check(EnemyRegistry.get_enemy(&"onion") == onion, "onion is in the registry")
	_check(not EnemyRegistry.has_id(&"onion_sprout"), "sprout is not in the registry")
	_check(onion.budget_cost > carrot.budget_cost and onion.budget_cost < potato.budget_cost,
			"onion's price is between carrot and potato")
	_check(onion.get_total_health() > carrot.max_health and onion.get_total_health() < potato.max_health,
			"onion's health, sprouts included, is between carrot and potato")
	_check(onion.lives_cost == onion.split_count * sprout.lives_cost,
			"killing an onion at the exit never costs more lives than letting it through")
	_check(sprout.size < onion.size and sprout.max_health < onion.max_health and sprout.speed > onion.speed,
			"sprouts are smaller, weaker and faster than the onion")


func _test_relationships(pea: Resource, carrot: Resource, potato: Resource) -> void:
	# Carrot is the fast one.
	_check(carrot.speed > pea.speed and carrot.speed > potato.speed, "carrot is fastest")
	# Potato is the tank: slowest, most health, costs the most lives.
	_check(potato.speed < pea.speed, "potato is slowest")
	_check(potato.max_health > carrot.max_health and potato.max_health > pea.max_health,
			"potato has the most health")
	_check(potato.lives_cost > carrot.lives_cost and potato.lives_cost > pea.lives_cost,
			"potato costs the most lives")
	# Pea pod is the weak swarm unit: cheapest and weakest.
	_check(pea.budget_cost < carrot.budget_cost and pea.budget_cost < potato.budget_cost,
			"pea pod is cheapest")
	_check(pea.max_health < carrot.max_health, "pea pod has the least health")
	# Bigger veggies look bigger and cost more lives.
	_check(pea.size < carrot.size and carrot.size < potato.size, "sizes grow pea < carrot < potato")
	_check(pea.lives_cost <= carrot.lives_cost, "carrot costs at least as many lives as a pea pod")
	# Budget roughly tracks threat: the tank costs more than the runner.
	_check(carrot.budget_cost < potato.budget_cost, "potato costs more budget than carrot")
