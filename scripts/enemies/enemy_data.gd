class_name EnemyData
extends Resource
## Definition of one enemy type (a vegetable): its stats and how it looks.
##
## One .tres per enemy type, under res://data/enemies/. This is pure data: the
## enemy scene (T10) reads it and owns runtime state such as current health and
## path progress. Don't change these values at runtime; a card that weakens a
## wave should scale the enemy instance's copy of the numbers, not the resource,
## because every enemy of that type shares this resource.
##
## Units: health is in damage points; speed is in grid cells per second (one cell
## is 120 px with the default grid). Cells keep the numbers readable and stay
## correct if the cell size ever changes. Use get_speed_px() to convert.

## Stable key used by waves and the wave generator to refer to this type
## (for example &"pea_pod"). Keep it unique and don't rename it once used.
@export var id: StringName = &""

## Name shown to the player, for example in the next-wave preview.
@export var display_name: String = ""

@export_group("Stats")
## Health the enemy starts with. It dies when this reaches 0.
@export_range(1.0, 100000.0, 1.0, "or_greater") var max_health: float = 10.0

## Movement speed along the path, in grid cells per second.
@export_range(0.05, 20.0, 0.05, "or_greater") var speed: float = 1.0

## Lives the player loses if this enemy reaches the end of the path.
@export_range(0, 100, 1, "or_greater") var lives_cost: int = 1

## Price of this enemy when the wave generator spends a wave's difficulty
## budget. Roughly, how much of a threat one of these is.
@export_range(1, 1000, 1, "or_greater") var budget_cost: int = 1

@export_group("Split")
## The enemy this one breaks into when it is killed (not when it escapes). Unset
## for enemies that just die. The children may split again, but the chain must
## end: an enemy can't split into itself, directly or through others.
@export var split_into: EnemyData

## How many of them appear. Ignored if split_into is unset.
@export_range(1, 20, 1, "or_greater") var split_count: int = 2

@export_group("Placeholder look")
## Colour of the placeholder shape until real art exists.
@export var color: Color = Color(0.3, 0.7, 0.2)

## Size of the placeholder shape, as a fraction of one cell's width
## (1.0 = a full 120 px cell). Bigger veggies should look bigger.
@export_range(0.1, 1.0, 0.05) var size: float = 0.5


## Speed in pixels per second for a grid whose cells are cell_size px wide.
func get_speed_px(cell_size: float = 120.0) -> float:
	return speed * cell_size


## Placeholder diameter in pixels for a grid whose cells are cell_size px wide.
func get_size_px(cell_size: float = 120.0) -> float:
	return size * cell_size


## This enemy, then what it splits into, then what that splits into, and so on.
## Stops at the first repeat, so it is safe on a definition that loops.
func get_split_chain() -> Array[EnemyData]:
	var chain: Array[EnemyData] = []
	var next: EnemyData = self
	while next != null and not chain.has(next):
		chain.append(next)
		next = next.split_into
	return chain


## Damage needed to be rid of one of these completely, children included.
func get_total_health() -> float:
	var total := 0.0
	var count := 1
	for enemy in get_split_chain():
		total += enemy.max_health * count
		count *= enemy.split_count
	return total


## Problems with this definition and everything it splits into, as human-readable
## strings. Empty means valid.
func validate() -> PackedStringArray:
	var chain := get_split_chain()
	var problems := _validate_own()
	for i in range(1, chain.size()):
		for p in chain[i]._validate_own():
			problems.append("split_into %s: %s" % [chain[i].id, p])
	if chain[-1].split_into != null:
		problems.append("splitting never ends (%s splits into %s again)" % [chain[-1].id, chain[-1].split_into.id])
	return problems


func _validate_own() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("id is empty")
	if display_name.is_empty():
		problems.append("display_name is empty")
	if max_health <= 0.0:
		problems.append("max_health must be > 0 (got %s)" % max_health)
	if speed <= 0.0:
		problems.append("speed must be > 0 (got %s)" % speed)
	if lives_cost < 0:
		problems.append("lives_cost must be >= 0 (got %d)" % lives_cost)
	if budget_cost < 1:
		problems.append("budget_cost must be >= 1 (got %d)" % budget_cost)
	if size <= 0.0:
		problems.append("size must be > 0 (got %s)" % size)
	if split_into != null and split_count < 1:
		problems.append("split_count must be >= 1 (got %d)" % split_count)
	return problems
