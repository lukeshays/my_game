class_name Enemy
extends Node2D
## One vegetable walking the enemy path. Instance res://scenes/enemies/enemy.tscn,
## call setup() and add it as a child of the Map (or any node that shares the
## map's local space, since EnemyPath positions are in that space).
##
## Runtime state lives here, not in the EnemyData: setup() copies max_health and
## speed into this instance, and the wave's multipliers (WaveSpawner) change those
## copies. The EnemyData resource is shared by every enemy of its type and is
## never modified.
##
## Slows: apply_slow() removes a fraction of `speed` for a while. It never touches
## `speed` itself, so a slow combines with the wave's speed multiplier and nothing
## has to be restored when it ends. Slows don't add up: only the strongest active
## one counts, and when it ends a weaker one that is still running takes over.
##
## Progress is `distance` (pixels walked from the path's entry point). Towers
## find enemies through GROUP, which setup() joins, and target the living one in
## range with the greatest distance.
##
## Removal: the enemy frees itself. When it dies or reaches the exit it stops,
## emits died or reached_exit (listeners run straight away, while the enemy is
## still in the tree and its position is valid), then calls queue_free(). Owners
## (wave spawner T23, lives T12) only listen; they must not free it themselves.
## Each enemy emits at most one of the two signals, at most once. Code that keeps
## references to enemies (tower targets) should drop them on either signal, or
## check is_alive().
##
## Splitting: an enemy whose data has split_into (the onion) breaks into smaller
## ones when killed. The enemy doesn't add them itself, because whoever spawned it
## also has to track them: a died listener calls create_split_children() and adds
## the result. WaveSpawner does; code that spawns enemies by hand must too, or
## they simply don't split.

## Emitted once when health reaches 0. The enemy frees itself afterwards.
signal died(enemy: Enemy)
## Emitted once when the enemy walks off the end of the path. The lives system
## (T12) should charge data.lives_cost. The enemy frees itself afterwards.
signal reached_exit(enemy: Enemy)
## Emitted when health changes (for the health bar, T11).
signal health_changed(health: float, max_health: float)

## Loaded when needed: preloading it here would be circular, as it uses this script.
const SCENE_PATH := "res://scenes/enemies/enemy.tscn"

## Scene tree group every enemy is in, so towers can find them.
const GROUP := &"enemies"

## Outline drawn around every placeholder shape so it stands out from the path.
const OUTLINE_COLOR := Color(0.12, 0.08, 0.06)
const OUTLINE_WIDTH := 3.0

## Gap between split children along the path, as a fraction of a child's size.
const SPLIT_SPACING := 0.8

## Strongest slow possible, so a slowed enemy always keeps moving.
const MAX_SLOW := 0.95
## A slowed enemy's fill is mixed with this colour, and its outline takes it.
const SLOW_COLOR := Color("ffb3dc")
const SLOW_TINT := 0.5

## The enemy type. Read only: never change its values.
var data: EnemyData
## The route being walked. Null before setup().
var path: EnemyPath
## Cell size of the grid the path was built for, used to convert cells to px.
var cell_size: float = GridModel.DEFAULT_CELL_SIZE

## This enemy's own copy of its stats. Safe to change at runtime.
var max_health: float = 1.0
var health: float = 1.0
## Walking speed in cells per second when not slowed: data.speed times the wave's
## multiplier. get_current_speed() includes slows.
var speed: float = 0.0

## Pixels walked along the path from its entry point, up to path.length. Can start
## slightly below 0 (waiting at the entry) for the children of an enemy that split
## right there.
var distance: float = 0.0

var _alive := false
## Active slows: fraction removed -> seconds left. Two slows of the same strength
## share an entry, so this stays as small as the number of different strengths.
var _slows: Dictionary[float, float] = {}


## Prepares the enemy to walk `p_path` from its entry point. `p_cell_size`
## should be the grid's cell_size (map.grid.cell_size). Call before adding the
## enemy to the tree, or at least before its first frame.
func setup(p_data: EnemyData, p_path: EnemyPath, p_cell_size: float = GridModel.DEFAULT_CELL_SIZE) -> void:
	assert(p_data != null, "Enemy.setup: data is null")
	assert(p_path != null, "Enemy.setup: path is null")
	assert(p_cell_size > 0.0, "Enemy.setup: cell_size must be > 0")
	data = p_data
	path = p_path
	cell_size = p_cell_size
	max_health = data.max_health
	health = max_health
	speed = data.speed
	distance = 0.0
	_slows.clear()
	_alive = true
	add_to_group(GROUP)
	name = String(data.id).to_pascal_case() if data.id != &"" else name
	position = path.position_at(distance)
	queue_redraw()


## False once the enemy has died or escaped (and before setup()).
func is_alive() -> bool:
	return _alive


## Current speed in cells per second, with the strongest active slow applied.
func get_current_speed() -> float:
	return speed * (1.0 - get_slow())


## Current speed in pixels per second, with the strongest active slow applied.
func get_speed_px() -> float:
	return get_current_speed() * cell_size


## Fraction of speed removed right now, by the strongest active slow (0 if none).
func get_slow() -> float:
	var strongest := 0.0
	for amount in _slows:
		strongest = maxf(strongest, amount)
	return strongest


func is_slowed() -> bool:
	return not _slows.is_empty()


## Removes `amount` (a fraction, at most MAX_SLOW) of this enemy's speed for the
## next `seconds`. Applying the same strength again restarts its time but never
## shortens it. Ignored if either value is not positive, or if the enemy is dead
## or has escaped.
func apply_slow(amount: float, seconds: float) -> void:
	if not _alive or amount <= 0.0 or seconds <= 0.0:
		return
	amount = minf(amount, MAX_SLOW)
	_slows[amount] = maxf(_slows.get(amount, 0.0), seconds)
	queue_redraw()


## Fraction of the path walked, 0..1.
func get_progress() -> float:
	if path == null or path.length <= 0.0:
		return 0.0
	return clampf(distance / path.length, 0.0, 1.0)


## Deals `amount` damage. Ignored if the enemy is already dead or escaped, or
## if amount is not positive. Dies (once) when health reaches 0 or below.
func take_damage(amount: float) -> void:
	if not _alive or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		_alive = false
		died.emit(self)
		queue_free()


## The enemies this one breaks into, set up but not in the tree yet. Meant for a
## died listener, which must track them and add them next to this enemy (or free
## them). Empty unless this enemy was killed and its data has split_into. Each
## call makes new ones, so call it once.
##
## The first child stands exactly where this enemy died and the others in a row
## behind it, so killing an enemy never moves anything closer to the exit. They
## keep the wave's health and speed multipliers, but start at full health and
## without slows.
func create_split_children() -> Array[Enemy]:
	var children: Array[Enemy] = []
	if data == null or data.split_into == null or health > 0.0:
		return children
	var scene: PackedScene = load(SCENE_PATH)
	for i in data.split_count:
		var child: Enemy = scene.instantiate()
		child.setup(data.split_into, path, cell_size)
		child.max_health *= max_health / data.max_health
		child.health = child.max_health
		child.speed *= speed / data.speed
		child.distance = distance - i * SPLIT_SPACING * child.data.get_size_px(cell_size)
		child.position = path.position_at(child.distance)
		children.append(child)
	return children


## Walks forward for `delta` seconds. Called every frame from _process(); tests
## call it directly to simulate time.
func advance(delta: float) -> void:
	if not _alive or delta <= 0.0:
		return
	# In pieces, so that a slow ending during a long frame counts only until then.
	var left := delta
	while left > 0.0:
		var slow := get_slow()
		var step := minf(left, _slows[slow]) if slow > 0.0 else left
		distance += get_speed_px() * step
		_count_down_slows(step)
		left -= step
	distance = minf(distance, path.length)
	position = path.position_at(distance)
	queue_redraw()
	if path.is_finished(distance):
		_alive = false
		reached_exit.emit(self)
		queue_free()


func _count_down_slows(delta: float) -> void:
	for amount: float in _slows.keys():
		_slows[amount] -= delta
		if _slows[amount] <= 0.0:
			_slows.erase(amount)


func _process(delta: float) -> void:
	advance(delta)


# --- Placeholder look (real art is T44) ---

func _draw() -> void:
	if data == null:
		return
	var points := get_shape_points()
	var slowed := is_slowed()
	draw_colored_polygon(points, data.color.lerp(SLOW_COLOR, SLOW_TINT) if slowed else data.color)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, SLOW_COLOR if slowed else OUTLINE_COLOR, OUTLINE_WIDTH, true)


## Outline of the placeholder shape in local space, sized data.size cells and
## turned to face the direction of travel. Pea pods are long capsules, carrots
## are triangles pointing where they walk, potatoes (and unknown types) are
## lumpy ovals. The node itself is never rotated, so children (health bar, T11)
## stay upright.
func get_shape_points() -> PackedVector2Array:
	var r := data.get_size_px(cell_size) * 0.5
	var pts := PackedVector2Array()
	match data.id:
		&"pea_pod":
			# Capsule along the direction of travel, 2:1.
			var half_len := r
			var rad := r * 0.5
			for i in 9:
				var a := -PI * 0.5 + PI * i / 8.0
				pts.append(Vector2(half_len - rad, 0) + Vector2.from_angle(a) * rad)
			for i in 9:
				var a := PI * 0.5 + PI * i / 8.0
				pts.append(Vector2(-half_len + rad, 0) + Vector2.from_angle(a) * rad)
		&"carrot":
			pts.append(Vector2(r, 0))
			pts.append(Vector2(-r * 0.8, -r * 0.6))
			pts.append(Vector2(-r * 0.8, r * 0.6))
		_:
			# Slightly lumpy oval.
			for i in 16:
				var a := TAU * i / 16.0
				var lump := 1.0 + 0.06 * sin(a * 3.0)
				pts.append(Vector2(cos(a) * r, sin(a) * r * 0.85) * lump)
	var facing := Vector2.RIGHT
	if path != null:
		facing = path.direction_at(distance)
	var angle := facing.angle()
	for i in pts.size():
		pts[i] = pts[i].rotated(angle)
	return pts
