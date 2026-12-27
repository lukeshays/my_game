class_name UpgradeTowerEffect
extends CardEffect
## Boosts the stats of one placed tower (upgrade cards, T34).
##
## Every stat uses a multiplier on the tower's current value, where 1.0 means no
## change. With only multipliers, the order in which upgrades are played on a
## tower never matters. A value below 1.0 is allowed, for trade-off cards.
##
## Description placeholders: {damage}, {fire_rate}, {range}, {splash_radius},
## each a signed percentage such as "+50%".

@export_range(0.05, 10.0, 0.05, "or_greater") var damage_multiplier: float = 1.0
@export_range(0.05, 10.0, 0.05, "or_greater") var fire_rate_multiplier: float = 1.0
@export_range(0.05, 10.0, 0.05, "or_greater") var attack_range_multiplier: float = 1.0
## Does nothing for towers without splash damage.
@export_range(0.05, 10.0, 0.05, "or_greater") var splash_radius_multiplier: float = 1.0


func get_target_kind() -> TargetKind:
	return TargetKind.TOWER


func get_text_values() -> Dictionary[String, String]:
	return {
		"damage": format_percent(damage_multiplier),
		"fire_rate": format_percent(fire_rate_multiplier),
		"range": format_percent(attack_range_multiplier),
		"splash_radius": format_percent(splash_radius_multiplier),
	}


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var multipliers: Dictionary[String, float] = {
		"damage_multiplier": damage_multiplier,
		"fire_rate_multiplier": fire_rate_multiplier,
		"attack_range_multiplier": attack_range_multiplier,
		"splash_radius_multiplier": splash_radius_multiplier,
	}
	var improves := false
	for stat in multipliers:
		if multipliers[stat] <= 0.0:
			problems.append("%s must be > 0 (got %s)" % [stat, multipliers[stat]])
		improves = improves or multipliers[stat] > 1.0
	if not improves:
		problems.append("an upgrade must improve at least one stat")
	return problems
