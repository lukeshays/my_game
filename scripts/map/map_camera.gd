class_name MapCamera
extends Camera2D
## Fits a Map's whole grid into the screen, inside the safe area and any
## reserved margins, keeping its aspect and centring it. Refits whenever the
## viewport size changes.
##
## Add it next to the Map (or anywhere in the scene) and point `map` at it.
##
## Coordinate spaces
## -----------------
## - Viewport (canvas) units: what InputEvent.position, get_visible_rect() and
##   the margins below use. The project stretches canvas_items with aspect
##   "expand", so the viewport is always at least 1920x1080 units and grows on
##   one axis to match the screen's shape (2410x1080 on a 19.5:9 phone, 1920x1440
##   on 4:3). One unit is not one physical pixel.
## - Map-local: the space Map draws in and GridModel.world_to_grid() expects.
##
## Screen/input position -> map cell (for T8 and later):
##     var local := map_camera.viewport_to_map(event.position)
##     var cell := map.grid.world_to_grid(local)
## or, equivalently, from inside any CanvasItem: map.get_local_mouse_position().
##
## Zoom policy
## -----------
## The fit is a uniform "contain": zoom = the largest scale at which the whole
## grid fits the available area. Nothing is cropped. With the default 16x9
## grid and no margins, the stretch settings mean zoom is exactly 1 on 16:9
## and wider screens and on 4:3 (only the spare axis changes); it drops below 1
## only when safe-area insets or margins eat into the limiting axis. Zooming in
## past 1:1 is allowed (a smaller map then fills the screen, giving bigger tap
## targets); cap it with `max_zoom` if pixel art ever needs that. There are no
## black bars: the spare space on the other axis is filled with
## `background_color` and is where the card hand (T32) and HUD (T41) can go, by
## reserving it with the margins.

## The map whose grid to fit. Refits when set.
@export var map: Map:
	set(value):
		map = value
		refit()

@export_group("Reserved margins")
## Extra space kept free inside the safe area, per side, in viewport units.
## Later UI (card hand T32, HUD T41) sets these to keep the grid clear of it.
@export var margin_left := 0.0:
	set(value):
		margin_left = value
		refit()
@export var margin_top := 0.0:
	set(value):
		margin_top = value
		refit()
@export var margin_right := 0.0:
	set(value):
		margin_right = value
		refit()
@export var margin_bottom := 0.0:
	set(value):
		margin_bottom = value
		refit()
@export_group("")

## Keep the grid out of the display cutout / system bars on mobile. On desktop
## the safe area is always the whole window.
@export var respect_safe_area := true:
	set(value):
		respect_safe_area = value
		refit()

## Largest zoom the fit may use. 0 means no limit.
@export var max_zoom := 0.0:
	set(value):
		max_zoom = value
		refit()

## Colour behind and around the grid (the window's clear colour).
## A deep grape that frames the pastel candy grid.
@export var background_color := Color("3b2747"):
	set(value):
		background_color = value
		if is_inside_tree():
			RenderingServer.set_default_clear_color(background_color)

## Emitted after each refit, e.g. for UI that wants to align with the grid.
signal fitted(fit: Fit)

## The last fit applied. Null before the first one.
var current_fit: Fit

var _last_log := ""


## Result of compute_fit().
class Fit:
	extends RefCounted
	## Camera2D.zoom (uniform) to apply.
	var zoom: float
	## Camera2D.position to apply (global space; anchor mode is drag-centre).
	var position: Vector2
	## The area the grid was fitted into, in viewport units.
	var area: Rect2
	## Where the grid lands on screen, in viewport units.
	var grid_screen_rect: Rect2


## Pure fit math. Given the viewport size and the safe rect (both in viewport
## units), the grid's rect in global space, margins inside the safe rect as
## (left, top, right, bottom) and an optional zoom cap (0 = none), returns the
## zoom and camera position that show the whole grid centred in what is left.
## A drag-centre Camera2D at `position` with `zoom` shows global point p at
## viewport point (p - position) * zoom + viewport_size / 2.
static func compute_fit(viewport_size: Vector2, safe_rect: Rect2, grid_rect: Rect2,
		margins := Vector4.ZERO, p_max_zoom := 0.0) -> Fit:
	var area := safe_rect.grow_individual(-margins.x, -margins.y, -margins.z, -margins.w)
	# Margins larger than the safe area would give a negative size: keep at
	# least a 1-unit area, centred where it would have been.
	if area.size.x < 1.0:
		area.position.x += area.size.x * 0.5 - 0.5
		area.size.x = 1.0
	if area.size.y < 1.0:
		area.position.y += area.size.y * 0.5 - 0.5
		area.size.y = 1.0
	var zoom := 1.0
	if grid_rect.size.x > 0.0 and grid_rect.size.y > 0.0:
		zoom = minf(area.size.x / grid_rect.size.x, area.size.y / grid_rect.size.y)
	if p_max_zoom > 0.0:
		zoom = minf(zoom, p_max_zoom)

	var fit := Fit.new()
	fit.zoom = zoom
	fit.area = area
	fit.position = grid_rect.get_center() - (area.get_center() - viewport_size * 0.5) / zoom
	var screen_size := grid_rect.size * zoom
	fit.grid_screen_rect = Rect2(area.get_center() - screen_size * 0.5, screen_size)
	return fit


## Converts a safe area in screen pixels (DisplayServer.get_display_safe_area())
## into viewport units, given the window's rect in screen pixels and the
## viewport's size in units. The result is clipped to the window; if the two
## don't overlap the whole viewport is returned.
static func safe_rect_to_viewport(safe_rect: Rect2i, window_rect: Rect2i, viewport_size: Vector2) -> Rect2:
	var full := Rect2(Vector2.ZERO, viewport_size)
	if window_rect.size.x <= 0 or window_rect.size.y <= 0:
		return full
	var clipped := safe_rect.intersection(window_rect)
	if clipped.size.x <= 0 or clipped.size.y <= 0:
		return full
	var scale := viewport_size / Vector2(window_rect.size)
	return Rect2(Vector2(clipped.position - window_rect.position) * scale, Vector2(clipped.size) * scale)


func _ready() -> void:
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	ignore_rotation = true
	position_smoothing_enabled = false
	RenderingServer.set_default_clear_color(background_color)
	get_viewport().size_changed.connect(refit)
	make_current()
	refit()


## Recomputes and applies the fit. Called automatically on viewport resize and
## when a setting changes; call it yourself if the map's grid or transform changes.
func refit() -> void:
	if not is_inside_tree() or map == null or map.grid == null:
		return
	var viewport_size := get_viewport_rect().size
	var safe := get_safe_rect()
	var local_rect := map.grid.get_world_rect()
	var grid_rect := map.get_global_transform() * local_rect
	var fit := compute_fit(viewport_size, safe, grid_rect,
			Vector4(margin_left, margin_top, margin_right, margin_bottom), max_zoom)
	zoom = Vector2(fit.zoom, fit.zoom)
	global_position = fit.position
	force_update_scroll()
	current_fit = fit
	_log_fit(viewport_size, safe, fit)
	fitted.emit(fit)


## The safe area in viewport units: the whole viewport on desktop or when
## respect_safe_area is off, else DisplayServer's safe area mapped onto the window.
func get_safe_rect() -> Rect2:
	var viewport_size := get_viewport_rect().size
	if not respect_safe_area or not OS.has_feature("mobile") or DisplayServer.get_name() == "headless":
		return Rect2(Vector2.ZERO, viewport_size)
	var window_rect := Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	return safe_rect_to_viewport(DisplayServer.get_display_safe_area(), window_rect, viewport_size)


## Converts a viewport position (InputEvent.position, in viewport units) to
## map-local coordinates, ready for map.grid.world_to_grid().
func viewport_to_map(viewport_pos: Vector2) -> Vector2:
	var global_pos := get_viewport().get_canvas_transform().affine_inverse() * viewport_pos
	return map.to_local(global_pos) if map else global_pos


func _log_fit(viewport_size: Vector2, safe: Rect2, fit: Fit) -> void:
	if not OS.is_debug_build():
		return
	var line := "MapCamera: window %s px, safe area %s px, viewport %s, safe %s, area %s -> zoom %.3f, grid on screen %s" % [
			DisplayServer.window_get_size(), DisplayServer.get_display_safe_area(),
			viewport_size, safe, fit.area, fit.zoom, fit.grid_screen_rect]
	if line != _last_log:
		_last_log = line
		print(line)
