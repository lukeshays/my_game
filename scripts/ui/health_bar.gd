class_name HealthBar
extends Node2D
## Small health bar drawn with _draw(): a dark backing with a coloured fill that
## goes green -> yellow -> red as health drops.
##
## As a child of an Enemy (scenes/enemies/enemy.tscn has one) it follows the
## enemy's health_changed signal and sizes and places itself just above the
## enemy's shape. It can also be used on its own: set bar_width / position and
## call set_health().
##
## Cheap by design: it only redraws when health changes. Moving with its parent
## costs nothing, since Godot moves a child's existing draw commands with it.
## The Enemy node never rotates, so the bar stays upright.

## Show the bar at full health too? Off by default: a full bar tells the player
## nothing, and a wave of many Pea Pods would be a wall of identical green bars.
## A bar appearing is also a clear "this one is being hit" cue. Set true to show
## bars on every enemy (for example while balancing).
const ALWAYS_SHOW_DEFAULT := false

## Bar size in world px. The game world is 1920x1080 and on a phone it is shown
## at roughly 0.5-1x, so 10 px tall is about 5-10 screen px.
const HEIGHT := 10.0
const MIN_WIDTH := 56.0
## Gap between the top of the enemy shape and the bottom of the bar.
const GAP := 6.0
const BORDER := 2.0

const BACK_COLOR := Color(0.12, 0.08, 0.06, 0.9)  # same dark as the enemy outline
const FULL_COLOR := Color(0.25, 0.85, 0.3)
const HALF_COLOR := Color(0.98, 0.82, 0.2)
const LOW_COLOR := Color(0.92, 0.22, 0.18)

## Per-bar override of ALWAYS_SHOW_DEFAULT.
var always_show := ALWAYS_SHOW_DEFAULT:
	set(value):
		always_show = value
		_update_visibility()

## Outer width of the bar in px. When attached to an Enemy this is set from the
## enemy's size (never less than MIN_WIDTH).
var bar_width := MIN_WIDTH:
	set(value):
		bar_width = value
		queue_redraw()

## Current health as a fraction of max, 0..1.
var fraction := 1.0

var _enemy: Enemy


func _ready() -> void:
	var enemy := get_parent() as Enemy
	if enemy != null:
		attach(enemy)
	_update_visibility()


## Follows `enemy`: sizes and places the bar above it and listens to its
## health_changed. Called automatically when the bar is a child of an Enemy.
func attach(enemy: Enemy) -> void:
	if _enemy != null and _enemy.health_changed.is_connected(_on_health_changed):
		_enemy.health_changed.disconnect(_on_health_changed)
	_enemy = enemy
	enemy.health_changed.connect(_on_health_changed)
	_layout()
	set_health(enemy.health, enemy.max_health)


## Sets the shown health. Hides the bar at 0 (the enemy is dying) and, unless
## always_show, at full health.
func set_health(health: float, max_health: float) -> void:
	fraction = clampf(health / max_health, 0.0, 1.0) if max_health > 0.0 else 0.0
	_update_visibility()
	queue_redraw()


## Fill colour for a health fraction: green when full, yellow at half, red near 0.
static func color_for(f: float) -> Color:
	if f >= 0.5:
		return HALF_COLOR.lerp(FULL_COLOR, (f - 0.5) * 2.0)
	return LOW_COLOR.lerp(HALF_COLOR, f * 2.0)


func _on_health_changed(health: float, max_health: float) -> void:
	_layout()  # in case setup() ran after _ready()
	set_health(health, max_health)


## Width from the enemy's size, centred just above its shape. The shape turns to
## face its direction of travel, so use its largest extent (shapes fit within
## 1.1x the radius) to keep the bar still on corners.
func _layout() -> void:
	if _enemy == null or _enemy.data == null:
		return
	var size_px := _enemy.data.get_size_px(_enemy.cell_size)
	bar_width = maxf(size_px, MIN_WIDTH)
	position = Vector2(0.0, -size_px * 0.5 * 1.1 - GAP - HEIGHT * 0.5)


func _update_visibility() -> void:
	visible = fraction > 0.0 and (always_show or fraction < 1.0)


## Drawn centred on the node's origin.
func _draw() -> void:
	var outer := Rect2(-bar_width * 0.5, -HEIGHT * 0.5, bar_width, HEIGHT)
	draw_rect(outer, BACK_COLOR)
	var inner := outer.grow(-BORDER)
	inner.size.x *= fraction
	if inner.size.x > 0.0:
		draw_rect(inner, color_for(fraction))
