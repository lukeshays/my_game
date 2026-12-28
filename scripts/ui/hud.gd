class_name Hud
extends Control
## The run's HUD (T41): lives, Sugar and wave number, and below them the next
## wave during the build phase or the enemies left during a wave.
##
## Put scenes/ui/hud.tscn in a CanvasLayer and call setup(). It is one column at
## the left edge of the camera's safe area, and reserves COLUMN_WIDTH there so
## that it never covers the map. On 16:9 the hand's height already leaves that
## much room beside the map, so the column costs the map nothing; a bar along the
## top would make it smaller. Where the screen has more room (phones), the column
## and its text get bigger.
##
## It ignores all input: a tap on it counts as a tap beside the map.

## Reserved left of the map. More makes the map smaller on 16:9.
const COLUMN_WIDTH := 216.0
const MAX_COLUMN_WIDTH := 376.0
const GAP := 8.0
## Kept free above the hand, where its confirm button can reach the left edge.
const BOTTOM_GAP := HandView.CONFIRM_SIZE.y + 2.0 * HandView.GAP

## From this column width on, the text is large.
const LARGE_TEXT_WIDTH := 320.0
## Font sizes as [normal text, HudStat labels, HudSmall labels].
const FONT_SIZES: Array[int] = [24, 30, 20]
const FONT_SIZES_LARGE: Array[int] = [30, 38, 26]

const FLASH_SECONDS := 0.8

var _run: RunController
var _sugar: Sugar
var _camera: MapCamera
# What the HUD is connected to now. Both are replaced during and between runs.
var _lives: Lives
var _wave: WaveData
var _flash_tween: Tween

@onready var _column: VBoxContainer = $Column
@onready var _lives_value: Label = $Column/Stats/Rows/Lives/Row/Value
@onready var _lives_flash: ColorRect = $Column/Stats/Rows/Lives/Flash
@onready var _sugar_value: Label = $Column/Stats/Rows/Sugar/Value
@onready var _wave_value: Label = $Column/Stats/Rows/Wave/Value
@onready var _preview: WavePreviewPanel = $Column/WavePreviewPanel


## Call once, after this node is ready. The run may already have started. The
## lives come from `run`, because every new or loaded run has its own Lives.
func setup(run: RunController, sugar: Sugar, camera: MapCamera) -> void:
	assert(_run == null, "Hud.setup: already set up")
	_run = run
	_sugar = sugar
	_camera = camera
	theme = Theme.new()
	for variation: StringName in [&"HudStat", &"HudSmall"]:
		theme.set_type_variation(variation, &"Label")
	_run.phase_changed.connect(
			func(_phase: RunController.Phase, _previous: RunController.Phase) -> void: refresh())
	_sugar.sugar_changed.connect(func(_current: int, _previous: int) -> void: _update_sugar())
	refresh()
	_camera.fitted.connect(_update_layout)
	_camera.margin_left = COLUMN_WIDTH # Refits, which also places the column.


## Shows the current state of everything. Only needed after a change that has no
## signal, such as a new Sugar.per_round.
func refresh() -> void:
	_follow_lives(_run.lives)
	_follow_wave(_run.upcoming_wave)
	_update_lives()
	_update_sugar()
	_wave_value.text = "%d / %d" % [_run.wave_number, _run.total_waves]
	_update_preview()


## Where the column may be, in viewport units: beside the map, above the hand.
static func get_column_rect(safe: Rect2, fit: MapCamera.Fit) -> Rect2:
	var width := clampf(fit.grid_screen_rect.position.x - safe.position.x, COLUMN_WIDTH, MAX_COLUMN_WIDTH)
	# The bottom of the fitted area is the top of the hand.
	return Rect2(safe.position, Vector2(width, fit.area.end.y - BOTTOM_GAP - safe.position.y)).grow(-GAP)


func _ready() -> void:
	set_process(false)


## Only runs during a wave.
func _process(_delta: float) -> void:
	_update_enemies_left()


func _follow_lives(lives: Lives) -> void:
	if lives == _lives:
		return
	if _lives != null:
		_lives.lives_changed.disconnect(_on_lives_changed)
	_lives = lives
	if _lives != null:
		_lives.lives_changed.connect(_on_lives_changed)
	_stop_flash() # It was about the old run.


func _follow_wave(wave: WaveData) -> void:
	if wave == _wave:
		return
	if _wave != null:
		_wave.changed.disconnect(_update_preview)
	_wave = wave
	if _wave != null:
		_wave.changed.connect(_update_preview)


func _on_lives_changed(current: int, previous: int) -> void:
	_update_lives()
	if current < previous:
		_stop_flash()
		_lives_flash.color.a = 1.0
		_flash_tween = create_tween()
		_flash_tween.tween_property(_lives_flash, "color:a", 0.0, FLASH_SECONDS)


func _stop_flash() -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	_lives_flash.color.a = 0.0


func _update_lives() -> void:
	_lives_value.text = str(_lives.current) if _lives != null else "-"


func _update_sugar() -> void:
	_sugar_value.text = "%d / %d" % [_sugar.current, _sugar.per_round]


func _update_preview() -> void:
	var in_wave := _run.phase == RunController.Phase.WAVE and is_instance_valid(_run.spawner)
	var preview := _run.get_wave_preview()
	set_process(in_wave)
	_preview.visible = in_wave or preview != null
	if preview != null:
		_preview.show_preview(preview)
	elif in_wave:
		_update_enemies_left()


func _update_enemies_left() -> void:
	if is_instance_valid(_run.spawner):
		_preview.show_enemies_left(_run.spawner.get_enemies_left())


func _update_layout(fit: MapCamera.Fit) -> void:
	var rect := get_column_rect(_camera.get_safe_rect(), fit)
	var large := rect.size.x >= LARGE_TEXT_WIDTH
	var sizes := FONT_SIZES_LARGE if large else FONT_SIZES
	theme.default_font_size = sizes[0]
	theme.set_font_size(&"font_size", &"HudStat", sizes[1])
	theme.set_font_size(&"font_size", &"HudSmall", sizes[2])
	if _preview.wide != large:
		_preview.wide = large
		_update_preview()
	_column.position = rect.position
	_column.size = Vector2(rect.size.x, 0.0) # As high as its content.
