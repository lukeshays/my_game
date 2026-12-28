extends SceneTree
## Headless tests for CardData and the card effects. Run from the project root:
##   godot --headless --script res://tests/test_card_data.gd
## Exits with code 0 if all checks pass, 1 otherwise.

var _failures := 0
var _checks := 0


func _init() -> void:
	_test_valid_cards()
	_test_card_rules()
	_test_type_fits_effect()
	_test_place_tower()
	_test_upgrade()
	_test_sabotage()
	_test_economy()
	_test_target_kinds()
	_test_rules_text()
	_test_look()

	if _failures == 0:
		print("Card data tests: all %d checks passed" % _checks)
	else:
		printerr("Card data tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


## Checks that `problems` is exactly one problem, and that it contains `text`.
func _check_problem(problems: PackedStringArray, text: String) -> void:
	_check(problems.size() == 1 and problems[0].contains(text),
			"expected one problem with '%s' (got %s)" % [text, problems])


func _place() -> PlaceTowerEffect:
	var e := PlaceTowerEffect.new()
	e.tower = TowerRegistry.get_tower(&"jellybean_shooter")
	return e


func _upgrade() -> UpgradeTowerEffect:
	var e := UpgradeTowerEffect.new()
	e.damage_multiplier = 1.5
	return e


func _sabotage() -> SabotageWaveEffect:
	var e := SabotageWaveEffect.new()
	e.health_multiplier = 0.8
	return e


func _gain() -> GainSugarEffect:
	var e := GainSugarEffect.new()
	e.amount = 2
	return e


func _draw() -> DrawCardsEffect:
	var e := DrawCardsEffect.new()
	e.count = 3
	return e


func _card(type: CardData.Type, effect: CardEffect) -> CardData:
	var c := CardData.new()
	c.id = &"test"
	c.display_name = "Test"
	c.description = "Does something."
	c.type = type
	c.effect = effect
	return c


func _test_valid_cards() -> void:
	for c: CardData in [
		_card(CardData.Type.TOWER, _place()),
		_card(CardData.Type.UPGRADE, _upgrade()),
		_card(CardData.Type.SABOTAGE, _sabotage()),
		_card(CardData.Type.ECONOMY, _gain()),
		_card(CardData.Type.ECONOMY, _draw()),
	]:
		_check(c.validate().is_empty(), "%s card is valid (got %s)" % [c.get_icon_letter(), c.validate()])
		_check(not c.exhausts, "cards don't exhaust by default")


func _test_card_rules() -> void:
	var c := _card(CardData.Type.UPGRADE, _upgrade())
	c.sugar_cost = 0
	_check(c.validate().is_empty(), "a free card is valid")
	c.sugar_cost = -1
	_check_problem(c.validate(), "sugar_cost")

	c = _card(CardData.Type.UPGRADE, _upgrade())
	c.id = &""
	_check_problem(c.validate(), "id is empty")

	c = _card(CardData.Type.UPGRADE, _upgrade())
	c.display_name = ""
	_check_problem(c.validate(), "display_name")

	c = _card(CardData.Type.UPGRADE, _upgrade())
	c.description = ""
	_check_problem(c.validate(), "description is empty")

	_check_problem(_card(CardData.Type.UPGRADE, null).validate(), "effect is not set")

	# Numbers a .tres could hold if an enum value were removed.
	c = _card(CardData.Type.UPGRADE, _upgrade())
	c.set(&"type", 99)
	_check_problem(c.validate(), "unknown type")
	c = _card(CardData.Type.UPGRADE, _upgrade())
	c.set(&"rarity", 99)
	_check_problem(c.validate(), "unknown rarity")


func _test_type_fits_effect() -> void:
	var effects: Dictionary[CardData.Type, CardEffect] = {
		CardData.Type.TOWER: _place(),
		CardData.Type.UPGRADE: _upgrade(),
		CardData.Type.SABOTAGE: _sabotage(),
		CardData.Type.ECONOMY: _gain(),
	}
	for type in effects:
		for other in effects:
			if type != other:
				_check_problem(_card(type, effects[other]).validate(), "doesn't fit type")


func _test_place_tower() -> void:
	var e := _place()
	e.tower = null
	_check_problem(e.validate(), "tower is not set")
	_check_problem(_card(CardData.Type.TOWER, e).validate(), "effect: tower is not set")

	var unregistered: TowerData = _place().tower.duplicate()
	unregistered.id = &"no_such_tower"
	e.tower = unregistered
	_check_problem(e.validate(), "TowerRegistry")

	var broken: TowerData = _place().tower.duplicate()
	broken.fire_rate = 0.0
	e.tower = broken
	_check_problem(e.validate(), "tower: fire_rate")


func _test_upgrade() -> void:
	_check_problem(UpgradeTowerEffect.new().validate(), "improve at least one stat")
	for stat: StringName in [&"damage_multiplier", &"fire_rate_multiplier",
			&"attack_range_multiplier", &"splash_radius_multiplier"]:
		var e := UpgradeTowerEffect.new()
		e.set(stat, 1.25)
		_check(e.validate().is_empty(), "%s alone is a valid upgrade" % stat)
		e = UpgradeTowerEffect.new()
		e.set(stat, 0.5)
		_check_problem(e.validate(), "improve at least one stat")

	var trade := _upgrade()
	trade.fire_rate_multiplier = 0.75
	_check(trade.validate().is_empty(), "a trade-off upgrade is valid")
	trade.fire_rate_multiplier = 0.0
	_check_problem(trade.validate(), "fire_rate_multiplier")

	var slow := UpgradeTowerEffect.new()
	slow.slowed_speed_multiplier = 0.8
	_check(slow.validate().is_empty(), "a slow alone is a valid upgrade")
	for bad: float in [0.0, 1.2]:
		slow = _upgrade()
		slow.slowed_speed_multiplier = bad
		_check_problem(slow.validate(), "slowed_speed_multiplier")
	var all := UpgradeTowerEffect.new()
	all.all_of_type = true
	_check_problem(all.validate(), "improve at least one stat")


func _test_sabotage() -> void:
	_check_problem(SabotageWaveEffect.new().validate(), "weaken the wave")

	var e := SabotageWaveEffect.new()
	e.speed_multiplier = 0.7
	_check(e.validate().is_empty(), "slowing alone is valid")
	e.speed_multiplier = 1.2
	_check_problem(e.validate(), "speed_multiplier")

	e = _sabotage()
	e.health_multiplier = 0.0
	_check_problem(e.validate(), "health_multiplier")

	e = SabotageWaveEffect.new()
	e.remove_enemy_id = &"carrot"
	_check(e.validate().is_empty(), "removing an enemy alone is valid")
	e.remove_enemy_id = &"no_such_enemy"
	_check_problem(e.validate(), "EnemyRegistry")


func _test_economy() -> void:
	var gain := _gain()
	gain.amount = 0
	_check_problem(gain.validate(), "amount")
	var draw := _draw()
	draw.count = 0
	_check_problem(draw.validate(), "count")


func _test_target_kinds() -> void:
	for effect: CardEffect in [_gain(), _draw()]:
		_check(_card(CardData.Type.ECONOMY, effect).get_target_kind() == CardEffect.TargetKind.NONE,
				"economy cards have no target")
	_check(_card(CardData.Type.TOWER, _place()).get_target_kind() == CardEffect.TargetKind.CELL,
			"tower cards target a cell")
	_check(_card(CardData.Type.UPGRADE, _upgrade()).get_target_kind() == CardEffect.TargetKind.TOWER,
			"upgrade cards target a tower")
	_check(_card(CardData.Type.SABOTAGE, _sabotage()).get_target_kind() == CardEffect.TargetKind.NEXT_WAVE,
			"sabotage cards target the next wave")
	_check(_card(CardData.Type.TOWER, null).get_target_kind() == CardEffect.TargetKind.NONE,
			"a card without an effect has no target")


func _check_text(c: CardData, template: String, expected: String) -> void:
	c.description = template
	_check(c.get_rules_text() == expected, "'%s' gives '%s' (got '%s')" % [template, expected, c.get_rules_text()])


func _test_rules_text() -> void:
	var tower := TowerData.new()
	tower.display_name = "Tester"
	tower.damage = 4.0
	tower.fire_rate = 0.25
	tower.attack_range = 2.5
	var place := PlaceTowerEffect.new()
	place.tower = tower
	_check_text(_card(CardData.Type.TOWER, place), "{tower}: {damage}, {fire_rate}, {range}", "Tester: 4, 0.25, 2.5")

	var upgrade := _upgrade()
	upgrade.fire_rate_multiplier = 0.75
	_check_text(_card(CardData.Type.UPGRADE, upgrade), "{damage} {fire_rate} {range} {splash_radius}", "+50% -25% +0% +0%")
	upgrade.slowed_speed_multiplier = 0.8
	_check_text(_card(CardData.Type.UPGRADE, upgrade), "{slow}", "20%")
	_check_text(_card(CardData.Type.ECONOMY, _gain()), "{sugar}", "2")
	_check_text(_card(CardData.Type.ECONOMY, _draw()), "{cards}", "3")

	var sabotage := _sabotage()
	sabotage.remove_enemy_id = &"carrot"
	_check_text(_card(CardData.Type.SABOTAGE, sabotage), "{health} {speed} {enemy}", "-20% +0% Carrot")

	var c := _card(CardData.Type.SABOTAGE, _sabotage())
	_check_text(c, "Plain text.", "Plain text.")
	c.description = "{helth} enemy health"
	_check_problem(c.validate(), "placeholder")
	c.description = "Remove every {enemy}"
	_check_problem(c.validate(), "placeholder")


func _test_look() -> void:
	var colors := {}
	var letters := {}
	for type: CardData.Type in CardData.Type.values():
		_check(CardData.TYPE_COLORS.has(type) and CardData.TYPE_LETTERS.has(type), "type %d has a look" % type)
		var c := _card(type, null)
		colors[c.get_color()] = true
		letters[c.get_icon_letter()] = true
	_check(colors.size() == CardData.Type.size(), "each type has its own colour")
	_check(letters.size() == CardData.Type.size(), "each type has its own letter")
