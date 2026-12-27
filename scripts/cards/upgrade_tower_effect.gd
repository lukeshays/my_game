class_name UpgradeTowerEffect
extends CardEffect
## Boosts the stats of one placed tower (upgrade cards).
##
## Every stat uses a multiplier on the tower's current value, where 1.0 means no
## change. With only multipliers, the order in which upgrades are played on a
## tower never matters. A value below 1.0 is allowed, for trade-off cards.
##
## Upgrades change the tower's own stats, for the rest of the run, and stack by
## multiplying: two +50% cards give x2.25. The tower's list of played cards
## (Tower.upgrades) is kept by the caller, because an effect doesn't know its card.
##
## A tower is only a valid target if the card improves a stat it uses. A splash
## card can't be played on a tower without splash, not even if the card also has
## a downside that would apply.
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


func get_target_problem(target: Variant, context: CardContext) -> String:
	var tower: Tower = target
	if context.placer.get_tower_at(tower.cell) != tower:
		return "This tower is no longer there"
	if not _improves(tower):
		return "This card wouldn't improve this tower"
	return ""


func apply(target: Variant, _context: CardContext) -> void:
	apply_to(target)


## The upgrade itself, without a context: also used to restore saved towers.
func apply_to(tower: Tower) -> void:
	tower.damage *= damage_multiplier
	tower.fire_rate *= fire_rate_multiplier
	tower.attack_range *= attack_range_multiplier
	tower.splash_radius *= splash_radius_multiplier


func _improves(tower: Tower) -> bool:
	return (damage_multiplier > 1.0 and tower.damage > 0.0) \
			or (fire_rate_multiplier > 1.0 and tower.fire_rate > 0.0) \
			or (attack_range_multiplier > 1.0 and tower.attack_range > 0.0) \
			or (splash_radius_multiplier > 1.0 and tower.splash_radius > 0.0
					and tower.projectile_type == TowerData.ProjectileType.SPLASH)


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
