extends SceneTree
## Headless tests for CardRegistry and the card definitions in res://data/cards/.
## Run from the project root:
##   godot --headless --script res://tests/test_card_defs.gd
## Exits with code 0 if all checks pass, 1 otherwise.

var _failures := 0
var _checks := 0


func _init() -> void:
	_test_registry()
	_test_definitions()
	_test_coverage()
	_test_save_round_trip()

	if _failures == 0:
		print("Card definition tests: all %d checks passed" % _checks)
	else:
		printerr("Card definition tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _test_registry() -> void:
	_check(not CardRegistry.PATHS.is_empty(), "registry has cards")
	_check(not CardRegistry.has_id(&"no_such_card"), "registry doesn't have an unknown id")
	_check(CardRegistry.get_card(&"no_such_card") == null, "an unknown id gives null")
	var ids: Array = CardRegistry.get_all().map(func(c: CardData) -> StringName: return c.id if c else &"")
	_check(ids == CardRegistry.PATHS.keys(), "get_all() gives every card in order (got %s)" % [ids])
	# Folder scanning is fine here: tests run from the project, not an export.
	for file in DirAccess.get_files_at("res://data/cards"):
		if file.ends_with(".tres"):
			_check(CardRegistry.PATHS.values().has("res://data/cards/" + file), "%s is in the registry" % file)
			_check(CardRegistry.has_id(file.get_basename()), "%s is registered under its file name" % file)


func _test_definitions() -> void:
	var seen := {}
	var types := {}
	var names := {}
	for id in CardRegistry.PATHS:
		var path := CardRegistry.PATHS[id]
		_check(ResourceLoader.exists(path), "%s exists" % path)
		var card := CardRegistry.get_card(id)
		_check(card != null, "%s loads as a CardData" % path)
		if card == null:
			continue
		var problems := card.validate()
		_check(problems.is_empty(), "%s is valid (got %s)" % [path, problems])
		_check(card.id == id, "%s has id %s (got %s)" % [path, id, card.id])
		_check(not seen.has(card.id), "id %s is unique" % card.id)
		seen[card.id] = true
		_check(path.get_file().get_basename() == String(card.id), "%s is named after its id %s" % [path, card.id])
		_check(card.sugar_cost >= 0 and card.sugar_cost <= 3, "%s costs 0-3 (got %d)" % [id, card.sugar_cost])
		_check(not names.has(card.display_name), "name %s is unique" % card.display_name)
		names[card.display_name] = true
		var text := card.get_rules_text()
		_check(not text.is_empty() and not text.contains("{") and not text.contains("}"),
				"%s has no unfilled placeholder (got %s)" % [id, text])
		_check(not text.contains("+0%") and not text.contains("-0%"), "%s names no unchanged stat (got %s)" % [id, text])
		# Otherwise it would be free Sugar every time it is drawn.
		if card.effect is GainSugarEffect:
			_check(card.exhausts or card.sugar_cost >= (card.effect as GainSugarEffect).amount,
					"%s isn't endless free Sugar" % id)
		types[card.type] = true
		if card.effect is PlaceTowerEffect:
			# The same object, not a copy embedded in the card, so balance changes
			# to the tower reach the card.
			var tower: TowerData = card.effect.tower
			_check(tower == TowerRegistry.get_tower(tower.id), "%s uses the registered tower" % path)
	_check(types.size() == CardData.Type.size(), "there is a card of every type")


## What T36 asks of the set as a whole.
func _test_coverage() -> void:
	var cards := CardRegistry.get_all()
	var towers := {}
	var rarities := {}
	var costs := {}
	var health := false
	var speed := false
	var removes := false
	var slows := false
	for card in cards:
		rarities[card.rarity] = true
		costs[card.sugar_cost] = true
		if card.effect is PlaceTowerEffect:
			towers[card.effect.tower.id] = true
		elif card.effect is UpgradeTowerEffect:
			slows = slows or card.effect.slowed_speed_multiplier < 1.0
		elif card.effect is SabotageWaveEffect:
			health = health or card.effect.health_multiplier < 1.0
			speed = speed or card.effect.speed_multiplier < 1.0
			removes = removes or card.effect.remove_enemy_id != &""
	for id in TowerRegistry.PATHS:
		_check(towers.has(id), "tower %s has a card" % id)
	_check(rarities.size() == CardData.Rarity.size(), "there is a card of every rarity")
	_check(costs.size() == 4, "there is a card of every cost from 0 to 3 (got %s)" % [costs.keys()])
	_check(health and speed and removes, "sabotage covers health, speed and removing an enemy")
	_check(slows, "an upgrade improves a slow")
	_check(cards.any(func(c: CardData) -> bool: return c.exhausts), "some cards exhaust")


## A deck is saved as a list of ids, and must survive JSON, which turns
## StringNames into Strings. The same card can be in a deck more than once.
func _test_save_round_trip() -> void:
	var deck := CardRegistry.get_all()
	deck.append(deck[0])
	var ids: Array = deck.map(func(c: CardData) -> StringName: return c.id)
	var loaded: Array = JSON.parse_string(JSON.stringify(ids))
	var restored: Array[CardData] = []
	for id: String in loaded:
		restored.append(CardRegistry.get_card(id))
	_check(restored == deck, "a deck survives being saved as ids in JSON")
