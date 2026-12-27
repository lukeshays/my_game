class_name PlaceTowerEffect
extends CardEffect
## Places a new tower on the chosen cell (tower cards, T33).
##
## Description placeholders: {tower}, {damage}, {fire_rate}, {range}.

## The type of tower to place. Must be in TowerRegistry.
@export var tower: TowerData


func get_target_kind() -> TargetKind:
	return TargetKind.CELL


func get_target_problem(target: Variant, context: CardContext) -> String:
	return TowerPlacer.get_reason_text(context.placer.check(target, tower))


func apply(target: Variant, context: CardContext) -> void:
	context.placer.place(target, tower)


func get_text_values() -> Dictionary[String, String]:
	if tower == null:
		return {}
	return {
		"tower": tower.display_name,
		"damage": format_number(tower.damage),
		"fire_rate": format_number(tower.fire_rate),
		"range": format_number(tower.attack_range),
	}


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if tower == null:
		problems.append("tower is not set")
		return problems
	for p in tower.validate():
		problems.append("tower: %s" % p)
	# Placed towers are saved by id, so an unregistered one couldn't be restored.
	if not TowerRegistry.has_id(tower.id):
		problems.append("tower %s is not in TowerRegistry" % tower.id)
	return problems
