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
## A tower doesn't attack yet: targeting is T17 and projectiles are T18. Range is
## measured from `position` (the cell's centre), in the same map-local space as
## Enemy.position.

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
