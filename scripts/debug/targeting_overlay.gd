class_name TargetingOverlay
extends Node2D
## Debug drawing for tower targeting (T17): a line from each tower to its target,
## and range circles. Put it as a child of the Map at position zero; it draws in
## the map's local space, above towers and enemies.

const LINE_COLOR := Color("ff4530")
const LINE_WIDTH := 4.0
const RANGE_COLOR := Color("2f6fed")
const RANGE_WIDTH := 4.0
const RANGE_FILL_ALPHA := 0.12

## The towers to draw for.
@export var placer: TowerPlacer
@export var show_lines := true
## Draw every tower's range, not just the selected one's.
@export var show_all_ranges := false

## The tower whose range circle is shown, or null.
var selected_tower: Tower


func _ready() -> void:
	z_index = 2 # Above enemies (added to the map later) and their health bars.
	process_priority = 2 # After towers have picked their targets.


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if placer == null:
		return
	for tower in placer.get_towers():
		if show_all_ranges or tower == selected_tower:
			var radius := tower.get_range_px()
			draw_circle(tower.position, radius, Color(RANGE_COLOR, RANGE_FILL_ALPHA))
			draw_circle(tower.position, radius, RANGE_COLOR, false, RANGE_WIDTH, true)
		var target := tower.target
		if show_lines and target != null:
			draw_line(tower.position, target.position, LINE_COLOR, LINE_WIDTH, true)
			draw_circle(target.position, LINE_WIDTH * 2.0, LINE_COLOR)
