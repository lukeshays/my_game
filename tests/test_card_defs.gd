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


func _test_definitions() -> void:
	var seen := {}
	var types := {}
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
		types[card.type] = true
		if card.effect is PlaceTowerEffect:
			# The same object, not a copy embedded in the card, so balance changes
			# to the tower reach the card.
			var tower: TowerData = card.effect.tower
			_check(tower == TowerRegistry.get_tower(tower.id), "%s uses the registered tower" % path)
	_check(types.size() == CardData.Type.size(), "there is a card of every type")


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
