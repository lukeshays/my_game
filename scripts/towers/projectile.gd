class_name Projectile
extends Node2D
## One shot from a tower, flying to an enemy. Tower fires it: it instances
## res://scenes/towers/projectile.tscn, calls setup() and adds it to the Map, so
## it shares the enemies' local space.
##
## The damage and splash are copied when the shot is fired, so upgrading the
## tower doesn't change shots already in the air.
##
## Homing: the shot follows its target, so a tower that fires always hits what it
## aimed at. With a fixed aim point, shots would land behind walking enemies (a
## carrot walks most of a cell while a shot crosses three), and a slow or a corner
## would throw off any lead that was calculated.
##
## Lost target: if the target dies, escapes or is removed mid-flight, the shot
## flies on to where the target was last seen, instead of vanishing in mid-air.
## There a splash goes off as usual, hurting whoever is near, and a single shot
## fizzles. A single shot never picks a new target: it hits what it was fired at
## or nothing. The target is checked every frame, because WaveSpawner.stop_wave()
## removes enemies without any signal.
##
## Splash radius is measured from the impact point to Enemy.position (exactly on
## the edge counts), like tower range: the enemy's own size is not counted.
##
## A shot hits once, leaves GROUP and frees itself (after its ring has faded, for
## a splash).

## Scene tree group of the shots still in flight.
const GROUP := &"projectiles"

## Placeholder look. The pale outline tells shots from enemies, which have a dark
## one.
const OUTLINE_COLOR := Color(1.0, 0.98, 0.94)
const OUTLINE_WIDTH := 4.0
const SINGLE_WIDTH := 16.0
const SPLASH_WIDTH := 28.0
const RING_SECONDS := 0.3
const RING_WIDTH := 6.0
const RING_FILL_ALPHA := 0.25

## The enemy it was fired at. May be freed, so check Tower.is_targetable() first.
var _target: Enemy
## Where the target is, or was last seen.
var _aim := Vector2.ZERO
var _damage := 0.0
var _speed_px := 0.0
## 0 for a shot that only hits its target.
var _splash_px := 0.0
var _color := Color.WHITE
## Seconds the splash ring still shows. Above 0 only after landing.
var _ring_left := 0.0


func _init() -> void:
	# Run after enemies (0) and towers (1), to follow where the target is now.
	process_priority = 2


## Prepares the shot to fly from `from` to `target`. Positions are in the Map's
## local space; speed is in px/s and the splash radius in px (0 = no splash, hit
## only the target). Call before adding it to the tree.
func setup(from: Vector2, target: Enemy, damage: float, speed_px: float, splash_px: float, color: Color) -> void:
	assert(Tower.is_targetable(target), "Projectile.setup: target can't be attacked")
	assert(speed_px > 0.0, "Projectile.setup: speed must be > 0")
	position = from
	_target = target
	_aim = target.position
	_damage = damage
	_speed_px = speed_px
	_splash_px = splash_px
	_color = color
	z_index = 1 # Above enemies, which are added to the Map later.
	rotation = from.angle_to_point(_aim)
	add_to_group(GROUP)


## Moves the shot (or fades its ring) by `delta` seconds. Called every frame from
## _process(); tests call it directly.
func advance(delta: float) -> void:
	if is_queued_for_deletion():
		return
	if _ring_left > 0.0:
		_ring_left -= delta
		queue_redraw()
		if _ring_left <= 0.0:
			queue_free()
		return
	if Tower.is_targetable(_target):
		_aim = _target.position
	var step := _speed_px * delta
	if position.distance_to(_aim) > step:
		rotation = position.angle_to_point(_aim)
		position = position.move_toward(_aim, step)
		return
	position = _aim
	_land()


func _process(delta: float) -> void:
	advance(delta)


func _land() -> void:
	remove_from_group(GROUP)
	if _splash_px <= 0.0:
		if Tower.is_targetable(_target):
			_target.take_damage(_damage)
		queue_free()
		return
	_ring_left = RING_SECONDS
	queue_redraw()
	# Untyped, and checked one by one: a death can end the wave, which removes the
	# enemies still to come in this list.
	for candidate: Variant in get_tree().get_nodes_in_group(Enemy.GROUP):
		if Tower.is_targetable(candidate) \
				and position.distance_squared_to(candidate.position) <= _splash_px * _splash_px:
			candidate.take_damage(_damage)


# --- Placeholder look (real art is T44) ---

## A jellybean for a single shot, a bigger round candy for a splash shot, and a
## ring growing to the splash radius once that has landed.
func _draw() -> void:
	if _ring_left > 0.0:
		var fade := _ring_left / RING_SECONDS
		var radius := _splash_px * (1.0 - 0.6 * fade * fade)
		draw_circle(Vector2.ZERO, radius, Color(_color, RING_FILL_ALPHA * fade))
		draw_circle(Vector2.ZERO, radius, Color(OUTLINE_COLOR, fade), false, RING_WIDTH, true)
	elif _splash_px > 0.0:
		_draw_bean(0.0, SPLASH_WIDTH)
	else:
		_draw_bean(SINGLE_WIDTH * 0.8, SINGLE_WIDTH)


## A capsule along the direction of flight; a circle if `length` is 0.
func _draw_bean(length: float, width: float) -> void:
	var half := Vector2(length * 0.5, 0.0)
	for layer: Array in [[OUTLINE_COLOR, width + OUTLINE_WIDTH * 2.0], [_color, width]]:
		draw_circle(-half, layer[1] * 0.5, layer[0])
		draw_circle(half, layer[1] * 0.5, layer[0])
		if length > 0.0:
			draw_line(-half, half, layer[0], layer[1])
