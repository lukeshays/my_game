class_name SabotageWaveEffect
extends CardEffect
## Weakens the next wave (sabotage cards, T35). The fields match what WaveData
## offers: its two multipliers and remove_enemy_type().
##
## Description placeholders: {health} and {speed}, signed percentages such as
## "-20%", and {enemy}, the name of the removed enemy type.

## Multiplies the wave's health_multiplier. 1.0 means no change.
@export_range(0.05, 1.0, 0.05) var health_multiplier: float = 1.0

## Multiplies the wave's speed_multiplier. 1.0 means no change.
@export_range(0.05, 1.0, 0.05) var speed_multiplier: float = 1.0

## Id of an enemy type to take out of the wave, or empty for none.
@export var remove_enemy_id: StringName = &""


func get_target_kind() -> TargetKind:
	return TargetKind.NEXT_WAVE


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
