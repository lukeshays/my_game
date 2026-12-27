class_name TowerData
extends Resource
## Definition of one tower type (a candy): its stats and how it looks.
##
## One .tres per tower type, under res://data/towers/. This is pure data: the
## tower scene reads it and owns runtime state such as its cooldown and target.
## Don't change these values at runtime; an upgrade card boosts one placed tower,
## so it should change that tower's own copy of the numbers, not the resource,
## because every tower of that type shares this resource.
##
## Units: distances (attack range, splash radius) are in grid cells, and
## projectile speed is in cells per second, like EnemyData.speed. One cell is
## 120 px with the default grid. Use the get_*_px() helpers to convert. Damage
## is in damage points per hit; fire rate is in attacks per second.

## How a tower delivers its attack.
## Values are saved in .tres files as numbers: add new kinds at the end, never
## reorder or remove one.
enum ProjectileType {
	## A projectile flies to one target and damages only it (Jellybean Shooter).
	SINGLE,
	## A projectile flies to one target and damages every enemy within
	## splash_radius of where it lands (Lollipop Catapult).
	SPLASH,
	## No projectile: each attack affects every enemy in range at once, and the
	## slow applies to enemies in range (Cotton Candy Cloud).
	NONE,
}

## Stable key used by cards and saves to refer to this type
## (for example &"jellybean_shooter"). Keep it unique and don't rename it once used.
@export var id: StringName = &""

## Name shown to the player, for example on the tower card.
@export var display_name: String = ""

@export_group("Attack")
## How far the tower reaches, in grid cells, measured from the tower's centre.
## 1.0 reaches the centre of the next cell over.
@export_range(0.5, 20.0, 0.1, "or_greater") var attack_range: float = 2.5

## Damage dealt to each enemy hit, per attack. 0 is allowed for a tower that
## only slows (projectile type NONE with slow_amount > 0).
@export_range(0.0, 10000.0, 0.5, "or_greater") var damage: float = 8.0

## Attacks per second. 1.0 means one attack each second.
@export_range(0.05, 30.0, 0.05, "or_greater") var fire_rate: float = 1.0

## How the attack is delivered. See ProjectileType.
@export var projectile_type: ProjectileType = ProjectileType.SINGLE

## Projectile flight speed in grid cells per second. Unused when
## projectile_type is NONE. Should be well above enemy speeds (about 0.5-2
## cells/s) so shots don't miss.
@export_range(0.5, 50.0, 0.5, "or_greater") var projectile_speed: float = 8.0

## Radius of the splash, in grid cells, around where a SPLASH projectile lands.
## Unused for other projectile types.
@export_range(0.0, 10.0, 0.05, "or_greater") var splash_radius: float = 0.0

## Fraction of speed removed from enemies this tower affects, from 0 (no slow)
## to just under 1 (almost stopped). 0.4 means enemies move at 60% speed.
## Only NONE towers apply it. Slows from several towers don't add up: the strongest
## counts (Enemy.apply_slow()). Tower.get_slow_seconds() says how long one lasts.
@export_range(0.0, 0.95, 0.05) var slow_amount: float = 0.0

@export_group("Placeholder look")
## Colour of the placeholder shape until real art exists.
@export var color: Color = Color(0.9, 0.3, 0.6)

## Size of the placeholder shape, as a fraction of one cell's width
## (1.0 = a full 120 px cell).
@export_range(0.1, 1.0, 0.05) var size: float = 0.7


## Attack range in pixels for a grid whose cells are cell_size px wide.
func get_range_px(cell_size: float = 120.0) -> float:
	return attack_range * cell_size


## Splash radius in pixels for a grid whose cells are cell_size px wide.
func get_splash_radius_px(cell_size: float = 120.0) -> float:
	return splash_radius * cell_size


## Projectile speed in pixels per second for a grid whose cells are cell_size px wide.
func get_projectile_speed_px(cell_size: float = 120.0) -> float:
	return projectile_speed * cell_size


## Placeholder diameter in pixels for a grid whose cells are cell_size px wide.
func get_size_px(cell_size: float = 120.0) -> float:
	return size * cell_size


## Seconds between attacks.
func get_fire_interval() -> float:
	return 1.0 / fire_rate


## Damage per second against one enemy (damage x fire rate). For SPLASH and
## NONE towers this is per enemy hit, so the total can be several times higher.
func get_dps() -> float:
	return damage * fire_rate


## Problems with this definition, as human-readable strings. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("id is empty")
	if display_name.is_empty():
		problems.append("display_name is empty")
	if attack_range <= 0.0:
		problems.append("attack_range must be > 0 (got %s)" % attack_range)
	if damage < 0.0:
		problems.append("damage must be >= 0 (got %s)" % damage)
	if fire_rate <= 0.0:
		problems.append("fire_rate must be > 0 (got %s)" % fire_rate)
	if slow_amount < 0.0 or slow_amount >= 1.0:
		problems.append("slow_amount must be in [0, 1) (got %s)" % slow_amount)
	if size <= 0.0:
		problems.append("size must be > 0 (got %s)" % size)
	match projectile_type:
		ProjectileType.SINGLE, ProjectileType.SPLASH:
			if damage <= 0.0:
				problems.append("a tower with a projectile must deal damage > 0")
			if projectile_speed <= 0.0:
				problems.append("projectile_speed must be > 0 (got %s)" % projectile_speed)
			if projectile_type == ProjectileType.SPLASH and splash_radius <= 0.0:
				problems.append("SPLASH needs splash_radius > 0 (got %s)" % splash_radius)
		ProjectileType.NONE:
			if damage <= 0.0 and slow_amount <= 0.0:
				problems.append("a NONE tower must deal damage or slow (both are 0)")
		_:
			problems.append("unknown projectile_type %d" % projectile_type)
	return problems
