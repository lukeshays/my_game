class_name StartWaveButton
extends Button
## The button that ends the build phase (T27). It names the wave it will start,
## and outside the build phase it is disabled and says what is going on instead.
##
## Put scenes/ui/start_wave_button.tscn in a CanvasLayer and call setup(). It
## places itself at the right edge of the camera's safe area, and reserves a
## column there so that it never covers the map. It stays above the row where
## HandView shows its confirm button, which can reach the right edge.
##
## One tap starts one wave: like CardView it relies on Button ignoring touch
## events and using only the mouse events emulated from them, and the first press
## disables it until the next build phase.

const SIZE := Vector2(200.0, 160.0)
const GAP := 12.0
## Space below the button, down to the top of the hand.
const BOTTOM_GAP := HandView.CONFIRM_SIZE.y + HandView.GAP + 2.0 * GAP

var _run: RunController
var _camera: MapCamera


## Call once, after this node is ready. The run may already have started.
func setup(run: RunController, camera: MapCamera) -> void:
	assert(_run == null, "StartWaveButton.setup: already set up")
	_run = run
	_camera = camera
	pressed.connect(_on_pressed)
	_run.phase_changed.connect(
			func(_phase: RunController.Phase, _previous: RunController.Phase) -> void: _update_state())
	_update_state()
	_camera.fitted.connect(_update_layout)
	_camera.margin_right = SIZE.x + 2.0 * GAP # Refits, which also places the button.


func _on_pressed() -> void:
	if disabled or _run.phase != RunController.Phase.BUILD:
		return
	# Before the call, because its listeners run while the phase is still BUILD.
	disabled = true
	_run.end_build_phase()
	_update_state() # Enabled again if the wave could not start.


func _update_state() -> void:
	disabled = _run.phase != RunController.Phase.BUILD
	match _run.phase:
		RunController.Phase.BUILD:
			text = "Start wave\n%d of %d" % [_run.wave_number, _run.total_waves]
		RunController.Phase.WAVE:
			text = "Wave %d\nin progress" % _run.wave_number
		RunController.Phase.REWARD:
			text = "Wave %d\ncleared" % _run.wave_number
		RunController.Phase.WON:
			text = "Run won"
		RunController.Phase.LOST:
			text = "Run lost"
		_:
			text = "Start wave"


func _update_layout(fit: MapCamera.Fit) -> void:
	size = SIZE
	# The bottom of the fitted area is the top of the hand.
	position = Vector2(_camera.get_safe_rect().end.x - GAP - SIZE.x,
			fit.area.end.y - BOTTOM_GAP - SIZE.y)
