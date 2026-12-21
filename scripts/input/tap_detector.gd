class_name TapDetector
extends RefCounted
## Turns raw pointer events into taps. Not a node: feed it events from any
## _unhandled_input (or _gui_input) and it tells you when one completes a tap.
##
## A tap is one pointer going down and coming back up without moving more than
## `threshold` (viewport units) from where it went down. Anything else is not a
## tap: a drag or swipe past the threshold, a cancelled touch, or a multi-touch
## gesture (a second finger going down while the first is still down cancels
## the tap for every finger, so a pinch never selects anything). Long presses
## still count as taps; there is no time limit.
##
## Works the same for touch (InputEventScreenTouch/Drag) and the left mouse
## button. Mouse events that Godot emulates from touch (the default
## input_devices/pointing/emulate_mouse_from_touch) are ignored, so one finger
## tap is never counted twice.
##
## Usage:
##     var taps := TapDetector.new()
##     func _unhandled_input(event):
##         if taps.process_event(event):
##             do_something_at(taps.tap_position)

## Default movement allowed during a tap, in viewport units. A cell is 120 units
## and the phone's viewport is about one unit per physical pixel, so this is a
## bit more than Android's own touch slop (8 dp, about 22 px on the test phone)
## and a quarter of a cell.
const DEFAULT_THRESHOLD := 32.0

## Pointer id used for the mouse. Touch indices are 0 and up.
const MOUSE_ID := -1

## Largest distance (viewport units) the pointer may move and still be a tap.
var threshold := DEFAULT_THRESHOLD

## Where the last tap went down, in the events' coordinates (viewport units for
## events from _unhandled_input). Valid after process_event() returns true.
var tap_position := Vector2.ZERO

var _down := {} # pointer ids currently down -> true
var _start_id := 0
var _start := Vector2.ZERO
var _valid := false # the current gesture can still become a tap


func _init(p_threshold := DEFAULT_THRESHOLD) -> void:
	threshold = p_threshold


## Feeds one event. Returns true if it completed a tap; tap_position then holds
## where the tap went down. Events of other types are ignored.
func process_event(event: InputEvent) -> bool:
	var touch := event as InputEventScreenTouch
	if touch:
		return _on_button(touch.index, touch.pressed, touch.position, touch.canceled)
	var drag := event as InputEventScreenDrag
	if drag:
		_on_move(drag.index, drag.position)
		return false
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	var button := event as InputEventMouseButton
	if button:
		if button.button_index != MOUSE_BUTTON_LEFT:
			return false
		return _on_button(MOUSE_ID, button.pressed, button.position, button.canceled)
	var motion := event as InputEventMouseMotion
	if motion:
		_on_move(MOUSE_ID, motion.position)
	return false


## True while a pointer that could still become a tap is down.
func is_pending() -> bool:
	return _valid


## Forgets every pointer, e.g. when the app loses focus and releases may never
## arrive.
func reset() -> void:
	_down.clear()
	_valid = false


func _on_button(id: int, pressed: bool, pos: Vector2, canceled: bool) -> bool:
	if pressed:
		# The same id going down twice means its release was lost. (Don't read
		# anything into index 0: Android reuses the lowest free pointer id, so a
		# new finger can be index 0 while finger 1 is still down.)
		_down.erase(id)
		if _down.is_empty():
			_valid = true
			_start_id = id
			_start = pos
		else:
			_valid = false
		_down[id] = true
		return false

	if not _down.has(id):
		return false # went down somewhere we never saw (e.g. on a UI control)
	_down.erase(id)
	var is_tap := _valid and id == _start_id and not canceled and pos.distance_to(_start) <= threshold
	if id == _start_id:
		_valid = false
	if is_tap:
		tap_position = _start
	return is_tap


func _on_move(id: int, pos: Vector2) -> void:
	if _valid and id == _start_id and pos.distance_to(_start) > threshold:
		_valid = false
