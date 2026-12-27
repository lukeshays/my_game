class_name SabotageWaveEffect
extends CardEffect
## Weakens the next wave (sabotage cards). The fields match what WaveData
## offers: health_multiplier, slow_down() and remove_enemy_type().
##
## Sabotage stacks by multiplying: two -20% health cards leave 64%.
## Speed has a floor, WaveData.MIN_SABOTAGED_SPEED: the card that reaches it only
## slows the wave that far, and after that slowing counts as doing nothing.
##
## Removing the wave's only enemy type is allowed and leaves an empty wave, which
## is won at once. A card that would do nothing can't be played: one that only
## removes an enemy type the wave doesn't have, one that only slows a wave already
## at the floor, or any card on an empty wave. If any part of a card would still do
## something, it can be played.
##
## Description placeholders: {health} and {speed}, signed percentages such as
## "-20%", and {enemy}, the name of the removed enemy type.

## Multiplies the wave's health_multiplier. 1.0 means no change.
@export_range(0.05, 1.0, 0.05) var health_multiplier: float = 1.0

## Multiplies the wave's speed_multiplier, down to the floor. 1.0 means no change.
@export_range(0.05, 1.0, 0.05) var speed_multiplier: float = 1.0

## Id of an enemy type to take out of the wave, or empty for none.
@export var remove_enemy_id: StringName = &""


func get_target_kind() -> TargetKind:
	return TargetKind.NEXT_WAVE


func get_target_problem(target: Variant, context: CardContext) -> String:
	var wave: WaveData = target
	if wave != context.get_upcoming_wave():
		return "This is not the next wave"
	if wave.get_enemy_count() == 0:
		return "The next wave is already empty"
	if health_multiplier != 1.0 or (speed_multiplier != 1.0 and wave.can_slow_down()):
		return ""
	for enemy in wave.get_enemy_types():
		if enemy.id == remove_enemy_id:
			return ""
	if speed_multiplier != 1.0:
		return "The next wave can't get any slower"
	var missing := EnemyRegistry.get_enemy(remove_enemy_id)
	if missing == null:
		return "This card wouldn't change the next wave"
	return "The next wave has no %s" % missing.display_name


func apply(target: Variant, _context: CardContext) -> void:
	var wave: WaveData = target
	wave.health_multiplier *= health_multiplier
	wave.slow_down(speed_multiplier)
	if remove_enemy_id != &"":
		wave.remove_enemy_type(remove_enemy_id)


func get_text_values() -> Dictionary[String, String]:
	var values: Dictionary[String, String] = {
		"health": format_percent(health_multiplier),
		"speed": format_percent(speed_multiplier),
	}
	var enemy := EnemyRegistry.get_enemy(remove_enemy_id)
	if enemy != null:
		values["enemy"] = enemy.display_name
	return values


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if health_multiplier <= 0.0 or health_multiplier > 1.0:
		problems.append("health_multiplier must be in (0, 1] (got %s)" % health_multiplier)
	if speed_multiplier <= 0.0 or speed_multiplier > 1.0:
		problems.append("speed_multiplier must be in (0, 1] (got %s)" % speed_multiplier)
	if remove_enemy_id != &"" and not EnemyRegistry.has_id(remove_enemy_id):
		problems.append("remove_enemy_id %s is not in EnemyRegistry" % remove_enemy_id)
	if health_multiplier == 1.0 and speed_multiplier == 1.0 and remove_enemy_id == &"":
		problems.append("a sabotage must weaken the wave in some way")
	return problems
