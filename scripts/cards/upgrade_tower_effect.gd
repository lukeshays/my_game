class_name UpgradeTowerEffect
extends CardEffect
## Boosts the stats of one placed tower, or of every placed tower of its type
## (upgrade cards).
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
## Slow works on the speed that is left, so it has diminishing returns: 0.8 takes a
## 40% slow to 52%, then 62%, then 69%, and never past Enemy.MAX_SLOW. A card with a
## slow part can only be played on a tower that slows, whatever else it improves.
##
## Description placeholders: {damage}, {fire_rate}, {range}, {splash_radius},
## each a signed percentage such as "+50%", and {slow}, how much less speed slowed
## enemies have left, without a sign, such as "20%".

@export_range(0.05, 10.0, 0.05, "or_greater") var damage_multiplier: float = 1.0
@export_range(0.05, 10.0, 0.05, "or_greater") var fire_rate_multiplier: float = 1.0
@export_range(0.05, 10.0, 0.05, "or_greater") var attack_range_multiplier: float = 1.0
## Does nothing for towers without splash damage.
@export_range(0.05, 10.0, 0.05, "or_greater") var splash_radius_multiplier: float = 1.0
## Multiplies the speed that enemies slowed by this tower have left. Lower is
## better; 1.0 means no change.
@export_range(0.05, 1.0, 0.05) var slowed_speed_multiplier: float = 1.0

## If true, every tower of the chosen tower's type that is on the map now gets the
## upgrade. Towers placed later don't.
@export var all_of_type: bool = false


func get_target_kind() -> TargetKind:
	return TargetKind.TOWER


func get_target_problem(target: Variant, context: CardContext) -> String:
	var tower: Tower = target
	if context.placer.get_tower_at(tower.cell) != tower:
		return "This tower is no longer there"
	if slowed_speed_multiplier < 1.0 and not _slows(tower):
		return "This tower doesn't slow enemies"
	if not _improves(tower):
		return "This card wouldn't improve this tower"
	return ""


func apply(target: Variant, context: CardContext) -> void:
	for tower in get_affected_towers(target, context):
		apply_to(tower)


## The towers that playing the card on `target` upgrades. CardPlayer records the
## card on each of them, which is all that saving needs.
func get_affected_towers(target: Tower, context: CardContext) -> Array[Tower]:
	if not all_of_type:
		return [target]
	return context.placer.get_towers().filter(func(tower: Tower) -> bool:
			return tower.data.id == target.data.id)


## The upgrade itself, without a context: also used to restore saved towers.
func apply_to(tower: Tower) -> void:
	tower.damage *= damage_multiplier
	tower.fire_rate *= fire_rate_multiplier
	tower.attack_range *= attack_range_multiplier
	tower.splash_radius *= splash_radius_multiplier
	if slowed_speed_multiplier < 1.0 and _slows(tower):
		tower.slow_amount = minf(1.0 - (1.0 - tower.slow_amount) * slowed_speed_multiplier, Enemy.MAX_SLOW)


func _improves(tower: Tower) -> bool:
	return (damage_multiplier > 1.0 and tower.damage > 0.0) \
			or (fire_rate_multiplier > 1.0 and tower.fire_rate > 0.0) \
			or (attack_range_multiplier > 1.0 and tower.attack_range > 0.0) \
			or (splash_radius_multiplier > 1.0 and tower.splash_radius > 0.0
					and tower.projectile_type == TowerData.ProjectileType.SPLASH) \
			or (slowed_speed_multiplier < 1.0 and _slows(tower) and tower.slow_amount < Enemy.MAX_SLOW)


## Only NONE towers apply their slow.
static func _slows(tower: Tower) -> bool:
	return tower.slow_amount > 0.0 and tower.projectile_type == TowerData.ProjectileType.NONE


func get_text_values() -> Dictionary[String, String]:
	return {
		"damage": format_percent(damage_multiplier),
		"fire_rate": format_percent(fire_rate_multiplier),
		"range": format_percent(attack_range_multiplier),
		"splash_radius": format_percent(splash_radius_multiplier),
		"slow": "%d%%" % roundi((1.0 - slowed_speed_multiplier) * 100.0),
	}


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var multipliers: Dictionary[String, float] = {
		"damage_multiplier": damage_multiplier,
		"fire_rate_multiplier": fire_rate_multiplier,
		"attack_range_multiplier": attack_range_multiplier,
		"splash_radius_multiplier": splash_radius_multiplier,
	}
	if slowed_speed_multiplier <= 0.0 or slowed_speed_multiplier > 1.0:
		problems.append("slowed_speed_multiplier must be in (0, 1] (got %s)" % slowed_speed_multiplier)
	var improves := slowed_speed_multiplier < 1.0
	for stat in multipliers:
		if multipliers[stat] <= 0.0:
			problems.append("%s must be > 0 (got %s)" % [stat, multipliers[stat]])
		improves = improves or multipliers[stat] > 1.0
	if not improves:
		problems.append("an upgrade must improve at least one stat")
	return problems
