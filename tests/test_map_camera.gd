extends SceneTree
## Headless tests for MapCamera's fit math and its use in the scenes. Run from
## the project root:
##   godot --headless --script res://tests/test_map_camera.gd
## Exits with code 0 if all checks pass, 1 otherwise.

const MapCameraScript := preload("res://scripts/map/map_camera.gd")
const MainScene := preload("res://scenes/main.tscn")
const DemoScene := preload("res://scenes/debug/enemy_demo.tscn")

const GRID := Rect2(0, 0, 1920, 1080) # default 16x9 grid of 120 px
const EPS := 0.01

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_16_9()
	_test_19_5_9()
	_test_4_3()
	_test_notch_left_wide_phone()
	_test_notch_on_16_9()
	_test_margins()
	_test_margins_and_notch()
	_test_oversized_margins()
	_test_zoom_in_and_cap()
	_test_offset_grid()
	_test_safe_rect_to_viewport()
	_run_scene_tests.call_deferred()


func _run_scene_tests() -> void:
	await _test_scene(MainScene, "main")
	await _test_scene(DemoScene, "enemy demo")
	if _failures == 0:
		print("Map camera tests: all %d checks passed" % _checks)
	else:
		printerr("Map camera tests: %d of %d checks FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)


func _near(a, b) -> bool:
	if a is Vector2:
		return a.distance_to(b) < EPS
	if a is Rect2:
		return a.position.distance_to(b.position) < EPS and a.size.distance_to(b.size) < EPS
	return absf(a - b) < EPS


func _fit(vp: Vector2, safe: Rect2, grid := GRID, margins := Vector4.ZERO, max_zoom := 0.0):
	return MapCameraScript.compute_fit(vp, safe, grid, margins, max_zoom)


## Checks that the camera formula really puts the grid where the fit says, that
## it lies inside the area and touches it on the limiting axis (no cropping, no
## wasted zoom), and is centred in it.
func _check_consistent(fit, vp: Vector2, grid: Rect2, name: String) -> void:
	var to_screen := func(p: Vector2) -> Vector2: return (p - fit.position) * fit.zoom + vp * 0.5
	var on_screen := Rect2(to_screen.call(grid.position), grid.size * fit.zoom)
	_check(_near(on_screen, fit.grid_screen_rect), "%s: camera maps grid to grid_screen_rect" % name)
	var r: Rect2 = fit.grid_screen_rect
	var a: Rect2 = fit.area
	_check(r.position.x >= a.position.x - EPS and r.position.y >= a.position.y - EPS
			and r.end.x <= a.end.x + EPS and r.end.y <= a.end.y + EPS, "%s: grid inside area" % name)
	_check(_near(r.get_center(), a.get_center()), "%s: grid centred in area" % name)


func _test_16_9() -> void:
	var vp := Vector2(1920, 1080)
	var fit = _fit(vp, Rect2(Vector2.ZERO, vp))
	_check(_near(fit.zoom, 1.0), "16:9: zoom 1")
	_check(_near(fit.position, Vector2(960, 540)), "16:9: camera at grid centre")
	_check(_near(fit.grid_screen_rect, Rect2(0, 0, 1920, 1080)), "16:9: grid fills screen")
	_check_consistent(fit, vp, GRID, "16:9")


func _test_19_5_9() -> void:
	var vp := Vector2(2410, 1080) # Pixel test phone with aspect expand
	var fit = _fit(vp, Rect2(Vector2.ZERO, vp))
	_check(_near(fit.zoom, 1.0), "19.5:9: zoom 1 (height limits)")
	_check(_near(fit.position, Vector2(960, 540)), "19.5:9: camera at grid centre")
	_check(_near(fit.grid_screen_rect, Rect2(245, 0, 1920, 1080)), "19.5:9: equal side bars")
	_check_consistent(fit, vp, GRID, "19.5:9")


func _test_4_3() -> void:
	var vp := Vector2(1920, 1440) # iPad with aspect expand
	var fit = _fit(vp, Rect2(Vector2.ZERO, vp))
	_check(_near(fit.zoom, 1.0), "4:3: zoom 1 (width limits)")
	_check(_near(fit.grid_screen_rect, Rect2(0, 180, 1920, 1080)), "4:3: equal top/bottom bars")
	_check_consistent(fit, vp, GRID, "4:3")


func _test_notch_left_wide_phone() -> void:
	# A 150-unit cutout on the left of a wide phone: spare width absorbs it, so
	# zoom stays 1 and the grid shifts right to centre in the safe part.
	var vp := Vector2(2410, 1080)
	var fit = _fit(vp, Rect2(150, 0, 2260, 1080))
	_check(_near(fit.zoom, 1.0), "wide notch left: zoom 1")
	_check(_near(fit.grid_screen_rect, Rect2(320, 0, 1920, 1080)), "wide notch left: grid centred in safe area")
	_check(_near(fit.position, Vector2(885, 540)), "wide notch left: camera shifted left")
	_check_consistent(fit, vp, GRID, "wide notch left")


func _test_notch_on_16_9() -> void:
	# On a 16:9 screen there is no spare width: a 120-unit cutout shrinks the grid.
	var vp := Vector2(1920, 1080)
	var left = _fit(vp, Rect2(120, 0, 1800, 1080))
	_check(_near(left.zoom, 0.9375), "16:9 notch left: zoom 1800/1920")
	_check(_near(left.grid_screen_rect, Rect2(120, 33.75, 1800, 1012.5)), "16:9 notch left: grid clear of notch")
	_check(_near(left.position, Vector2(896, 540)), "16:9 notch left: camera position")
	_check_consistent(left, vp, GRID, "16:9 notch left")

	var right = _fit(vp, Rect2(0, 0, 1800, 1080))
	_check(_near(right.zoom, 0.9375), "16:9 notch right: zoom 1800/1920")
	_check(_near(right.grid_screen_rect, Rect2(0, 33.75, 1800, 1012.5)), "16:9 notch right: grid clear of notch")
	_check(_near(right.position, Vector2(1024, 540)), "16:9 notch right: camera position")
	_check_consistent(right, vp, GRID, "16:9 notch right")


func _test_margins() -> void:
	# Reserve 216 units at the bottom (a card hand) on the wide phone.
	var vp := Vector2(2410, 1080)
	var fit = _fit(vp, Rect2(Vector2.ZERO, vp), GRID, Vector4(0, 0, 0, 216))
	_check(_near(fit.area, Rect2(0, 0, 2410, 864)), "margins: area excludes bottom margin")
	_check(_near(fit.zoom, 0.8), "margins: zoom 864/1080")
	_check(_near(fit.grid_screen_rect, Rect2(437, 0, 1536, 864)), "margins: grid above the hand")
	_check(_near(fit.position, Vector2(960, 675)), "margins: camera position")
	_check_consistent(fit, vp, GRID, "margins")

	var none = _fit(vp, Rect2(Vector2.ZERO, vp), GRID, Vector4(200, 0, 200, 0))
	_check(_near(none.zoom, 1.0), "side margins within spare width keep zoom 1")
	_check_consistent(none, vp, GRID, "side margins")


func _test_margins_and_notch() -> void:
	# Margins apply inside the safe area, on top of the cutout.
	var vp := Vector2(1920, 1080)
	var fit = _fit(vp, Rect2(120, 0, 1800, 1080), GRID, Vector4(30, 0, 0, 0))
	_check(_near(fit.area, Rect2(150, 0, 1770, 1080)), "notch + margin: area")
	_check(_near(fit.zoom, 1770.0 / 1920.0), "notch + margin: zoom")
	_check_consistent(fit, vp, GRID, "notch + margin")


func _test_oversized_margins() -> void:
	var vp := Vector2(1920, 1080)
	var fit = _fit(vp, Rect2(Vector2.ZERO, vp), GRID, Vector4(1000, 0, 1000, 0))
	_check(fit.zoom > 0.0 and is_finite(fit.zoom), "oversized margins: zoom stays positive")
	_check(_near(fit.area.size.x, 1.0), "oversized margins: area clamped to 1 unit")


func _test_zoom_in_and_cap() -> void:
	var vp := Vector2(1920, 1080)
	var small := Rect2(0, 0, 960, 540)
	var fit = _fit(vp, Rect2(Vector2.ZERO, vp), small)
	_check(_near(fit.zoom, 2.0), "small grid: zooms in to fill")
	_check_consistent(fit, vp, small, "small grid")
	var capped = _fit(vp, Rect2(Vector2.ZERO, vp), small, Vector4.ZERO, 1.5)
	_check(_near(capped.zoom, 1.5), "max_zoom caps zoom")
	_check(_near(capped.grid_screen_rect, Rect2(240, 135, 1440, 810)), "capped grid still centred")
	_check_consistent(capped, vp, small, "capped grid")


func _test_offset_grid() -> void:
	var vp := Vector2(2410, 1080)
	var grid := Rect2(300, -200, 1920, 1080)
	var fit = _fit(vp, Rect2(Vector2.ZERO, vp), grid)
	_check(_near(fit.position, grid.get_center()), "offset grid: camera at its centre")
	_check_consistent(fit, vp, grid, "offset grid")


func _test_safe_rect_to_viewport() -> void:
	var vp := Vector2(2410, 1080)
	var window := Rect2i(0, 0, 4820, 2160) # 2 px per unit
	var conv := func(safe: Rect2i) -> Rect2: return MapCameraScript.safe_rect_to_viewport(safe, window, vp)
	_check(_near(conv.call(window), Rect2(Vector2.ZERO, vp)), "safe = window -> whole viewport")
	_check(_near(conv.call(Rect2i(100, 0, 4720, 2160)), Rect2(50, 0, 2360, 1080)), "left cutout scaled to units")
	_check(_near(conv.call(Rect2i(0, 0, 4720, 2160)), Rect2(0, 0, 2360, 1080)), "right cutout scaled to units")
	_check(_near(conv.call(Rect2i(-50, -50, 6000, 3000)), Rect2(Vector2.ZERO, vp)), "safe larger than window is clipped")
	_check(_near(conv.call(Rect2i(9000, 0, 10, 10)), Rect2(Vector2.ZERO, vp)), "no overlap -> whole viewport")
	var moved := MapCameraScript.safe_rect_to_viewport(Rect2i(0, 0, 3000, 2000), Rect2i(500, 300, 1280, 720),
			Vector2(1920, 1080))
	_check(_near(moved, Rect2(0, 0, 1920, 1080)), "window offset on a desktop screen")


func _test_scene(scene: PackedScene, name: String) -> void:
	var node: Node = scene.instantiate()
	root.add_child(node)
	await process_frame
	var cam = node.get_node_or_null("MapCamera")
	_check(cam != null and cam.get_script() == MapCameraScript, "%s: has a MapCamera" % name)
	if cam == null:
		node.queue_free()
		return
	var map: Node2D = node.get_node("Map")
	_check(cam.map == map, "%s: camera points at the Map" % name)
	_check(cam.is_current(), "%s: camera is current" % name)
	_check(cam.current_fit != null, "%s: camera has fitted" % name)
	var vp: Vector2 = cam.get_viewport_rect().size
	var expected = MapCameraScript.compute_fit(vp, Rect2(Vector2.ZERO, vp), map.grid.get_world_rect())
	_check(_near(cam.zoom, Vector2(expected.zoom, expected.zoom)), "%s: zoom applied" % name)
	_check(_near(cam.global_position, expected.position), "%s: position applied" % name)
	# Screen -> map: the grid's on-screen corners map back to its local corners.
	var r: Rect2 = cam.current_fit.grid_screen_rect
	_check(_near(cam.viewport_to_map(r.position), map.grid.get_world_rect().position),
			"%s: viewport_to_map top-left" % name)
	_check(_near(cam.viewport_to_map(r.end), map.grid.get_world_rect().end),
			"%s: viewport_to_map bottom-right" % name)
	_check(map.grid.world_to_grid(cam.viewport_to_map(r.position + Vector2(1, 1))) == Vector2i(0, 0),
			"%s: just inside top-left is cell (0, 0)" % name)
	# Margins refit immediately.
	cam.margin_bottom = vp.y * 0.2
	_check(cam.current_fit.area.size.y < vp.y and cam.zoom.x < expected.zoom + EPS,
			"%s: setting a margin refits" % name)
	print("%s: viewport %s -> zoom %.3f" % [name, vp, expected.zoom])
	node.free()
