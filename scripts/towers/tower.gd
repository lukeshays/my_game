class_name Tower
extends Node2D
## One candy tower standing on a grid cell. Created by TowerPlacer.place(), which
## instances res://scenes/towers/tower.tscn, calls setup() and positions it.
##
## Runtime state lives here, not in the TowerData: setup() copies the attack
## stats into this instance, and upgrade cards (T34) should change those copies.
## The TowerData resource is shared by every tower of its type and is never
## modified. Read stats from the tower, not from `data`, when attacking.
##
## Targeting: `target` is the living enemy in range that is furthest along the
## path. It follows the leader, so it switches when another enemy in range
## overtakes, not only when the target dies, escapes or leaves range. Listen to
## target_changed, or read `target` when attacking. A tower doesn't attack yet:
## projectiles are T18.
##
## Looking at every enemy is the expensive part (20 towers x 50 enemies), so each
## tower does it only every SCAN_INTERVAL seconds. A lost target is noticed and
## replaced at once; only a new arrival or an overtake can wait that long.
##
## Range is measured from `position` (the cell's centre) to Enemy.position. Both
## must be in the same map-local space: enemies are children of the Map, and
## towers of a TowerPlacer at the Map's origin. The enemy's radius is not
## counted. That matches TowerData.attack_range (1.0 reaches the centre of the
## next cell), keeps the drawn range circle exact and treats all enemy sizes alike.

## Emitted when the target changes, and only then. `new_target` is null when no
## enemy is left in range. If the target dies while another enemy is in range,
## this fires once, with the replacement.
signal target_changed(new_target: Enemy)

## Seconds between full scans for the best target.
const SCAN_INTERVAL := 0.1

## Outline drawn around the placeholder so it stands out from the tiles.
const OUTLINE_COLOR := Color(0.12, 0.08, 0.06)
const OUTLINE_WIDTH := 5.0
## Corner radius of the placeholder, as a fraction of its width.
const CORNER_FRACTION := 0.25

## The tower type. Read only: never change its values.
var data: TowerData
## The grid cell this tower stands on. Fixed once placed.
var cell := Vector2i.ZERO
## Cell size of the grid the tower stands on, used to convert cells to px.
var cell_size: float = GridModel.DEFAULT_CELL_SIZE

## This tower's own copy of its stats. Safe to change at runtime. Units and
## meanings are the same as in TowerData.
var attack_range: float = 0.0
var damage: float = 0.0
var fire_rate: float = 0.0
var projectile_type := TowerData.ProjectileType.SINGLE
var projectile_speed: float = 0.0
var splash_radius: float = 0.0
var slow_amount: float = 0.0

## The enemy to attack, or null. Never a dead, escaped or freed enemy, so it is
## safe to use without further checks. Read only.
var target: Enemy:
	get:
		return _target if is_targetable(_target) else null

## May be a freed enemy until the next update. Use `target` instead.
var _target: Enemy
## Tells "no target" apart from "target was freed", which must still be reported.
var _has_target := false
## Seconds until the next full scan. Starts random so that towers created in the
## same frame (a restored save) don't all scan in the same frame ever after.
var _scan_left := randf() * SCAN_INTERVAL


func _init() -> void:
	# Run after the enemies (priority 0), so targets are picked from where they
	# are this frame.
	process_priority = 1


## Prepares the tower: remembers its cell and copies the stats from `p_data`.
## Does not set `position`; TowerPlacer does, because it knows the grid.
func setup(p_data: TowerData, p_cell: Vector2i, p_cell_size: float = GridModel.DEFAULT_CELL_SIZE) -> void:
	assert(p_data != null, "Tower.setup: data is null")
	assert(p_cell_size > 0.0, "Tower.setup: cell_size must be > 0")
	data = p_data
	cell = p_cell
	cell_size = p_cell_size
	attack_range = data.attack_range
	damage = data.damage
	fire_rate = data.fire_rate
	projectile_type = data.projectile_type
	projectile_speed = data.projectile_speed
	splash_radius = data.splash_radius
	slow_amount = data.slow_amount
	if data.id != &"":
		name = String(data.id).to_pascal_case()
	queue_redraw()


## Current attack range in pixels (from this tower's own attack_range).
func get_range_px() -> float:
	return attack_range * cell_size


# --- Targeting ---

## The enemy in `candidates` that is furthest along the path and within
## `range_px` of `from` (centre to centre, exactly on the edge counts), or null.
## Entries that are freed, dead, escaped or not enemies are skipped. On a tie
## `current` wins, so a tower doesn't flicker between enemies walking side by
## side; otherwise the first in the list does.
static func select_target(candidates: Array, from: Vector2, range_px: float, current: Enemy = null) -> Enemy:
	var best: Enemy = null
	var best_distance := -1.0
	var range_squared := range_px * range_px
	# Untyped, because assigning a freed object to a typed variable is an error.
	for candidate: Variant in candidates:
		if not is_targetable(candidate):
			continue
		var enemy: Enemy = candidate
		if enemy.distance < best_distance or (enemy.distance == best_distance and enemy != current):
			continue
		if from.distance_squared_to(enemy.position) <= range_squared:
			best = enemy
			best_distance = enemy.distance
	return best


## True if `candidate` is an enemy that can be attacked: not freed or about to
## be, dead or escaped.
static func is_targetable(candidate: Variant) -> bool:
	return is_instance_valid(candidate) and candidate is Enemy \
			and candidate.is_alive() and not candidate.is_queued_for_deletion()


## Scans all enemies and picks the target again, now. Runs by itself every
## SCAN_INTERVAL and whenever the target dies, escapes or leaves range.
func update_target() -> void:
	_scan_left = SCAN_INTERVAL
	if not is_inside_tree():
		_set_target(null)
		return
	_set_target(select_target(get_tree().get_nodes_in_group(Enemy.GROUP), position, get_range_px(), target))


func _process(delta: float) -> void:
	_scan_left -= delta
	if _scan_left <= 0.0 or (_has_target and not _can_hit_target()):
		update_target()


## Whether the current target is still alive and in range.
func _can_hit_target() -> bool:
	return is_targetable(_target) \
			and position.distance_squared_to(_target.position) <= get_range_px() ** 2


func _exit_tree() -> void:
	_set_target(null)


func _set_target(new_target: Enemy) -> void:
	if is_instance_valid(_target):
		if _target == new_target:
			return
		_target.died.disconnect(_on_target_lost)
		_target.reached_exit.disconnect(_on_target_lost)
	elif new_target == null and not _has_target:
		return
	_target = new_target
	_has_target = new_target != null
	if _has_target:
		_target.died.connect(_on_target_lost)
		_target.reached_exit.connect(_on_target_lost)
	target_changed.emit(new_target)


func _on_target_lost(_enemy: Enemy) -> void:
	update_target()


# --- Placeholder look (real art is T44) ---

## A rounded square with a glossy stripe, like a boxy candy. Enemies are ovals,
## capsules and triangles, so the two are easy to tell apart.
func _draw() -> void:
	if data == null:
		return
	var width := data.get_size_px(cell_size)
	var points := _rounded_square(width)
	draw_colored_polygon(points, data.color)
	var shine_y := -width * 0.25
	draw_line(Vector2(-width * 0.22, shine_y), Vector2(width * 0.22, shine_y),
			data.color.lightened(0.6), width * 0.1, true)
	points.append(points[0])
	draw_polyline(points, OUTLINE_COLOR, OUTLINE_WIDTH, true)


static func _rounded_square(width: float) -> PackedVector2Array:
	const STEPS := 6
	var radius := width * CORNER_FRACTION
	var inset := width * 0.5 - radius
	var points := PackedVector2Array()
	for corner in 4:
		var start := corner * PI * 0.5
		var center := Vector2(inset, inset).rotated(start)
		for i in STEPS + 1:
			points.append(center + Vector2.from_angle(start + PI * 0.5 * i / STEPS) * radius)
	return points
