class_name HandView
extends Control
## The hand along the bottom of the screen (T32, T48): the cards, the confirm
## button, and the rules text of the selected card. All decisions are
## HandSelection's. The Sugar left is in the Hud.
##
## Put scenes/ui/hand_view.tscn in a CanvasLayer and call setup(). It keeps itself
## in the camera's safe area. The text goes above the StartWaveButton, in the
## column which that button reserves.
##
## Folding
## -------
## Without a selected card the hand is folded: only the top of each card (cost
## and name) shows, and only that strip is reserved at the bottom of the camera.
## It raises over the map while a card is selected, without resizing the map.
## The exception is a card with a valid target that the raised hand would cover:
## then it stays folded, with the selected card lifted and highlighted.
##
## Taps between the cards cancel the selection. Nothing in the strip lets a tap
## through to the map.

const CardViewScene := preload("res://scenes/ui/card_view.tscn")

const CARD_SIZE := Vector2(240.0, 176.0)
const GAP := 12.0
## How far the selected card moves up.
const LIFT := 12.0
const BOTTOM_PADDING := 8.0
## Heights of the whole strip above the bottom of the safe area.
const RAISED_HEIGHT := LIFT + CARD_SIZE.y + BOTTOM_PADDING
## On the test phone the side columns limit the map to 112 units per cell, which
## leaves this much below it. More would make the cells smaller.
const FOLDED_HEIGHT := 68.0
const FOLD_SECONDS := 0.15
const CONFIRM_SIZE := Vector2(460.0, 100.0)
const MESSAGE_SIZE := Vector2(StartWaveButton.SIZE.x, 284.0)

const REASON_SECONDS := 2.0
const REASON_COLOR := Color("ff9a8a")
const HINTS: Dictionary[CardEffect.TargetKind, String] = {
	CardEffect.TargetKind.NONE: "Tap the button to play it.",
	CardEffect.TargetKind.CELL: "Tap a highlighted cell.",
	CardEffect.TargetKind.TOWER: "Tap a highlighted tower.",
	CardEffect.TargetKind.NEXT_WAVE: "Tap the button to play it.",
}

## Whether the hand is raised, or on its way up. Read only from outside.
var raised := false

var _selection: HandSelection
var _camera: MapCamera
var _views: Dictionary[CardInstance, CardView] = {}
## How far the strip is moved down now: 0 when raised.
var _fold_offset := RAISED_HEIGHT - FOLDED_HEIGHT
var _fold_tween: Tween

@onready var _background: Button = $Background
@onready var _message: Label = $Message
@onready var _cards: Control = $Cards
@onready var _confirm: Button = $Confirm
@onready var _reason_timer: Timer = $ReasonTimer


## Call once, after this node is ready.
func setup(selection: HandSelection, camera: MapCamera) -> void:
	assert(_selection == null, "HandView.setup: already set up")
	_selection = selection
	_camera = camera
	_selection.changed.connect(_on_selection_changed)
	_selection.refused.connect(_show_reason)
	_background.pressed.connect(_selection.cancel)
	_confirm.pressed.connect(_selection.confirm)
	_reason_timer.timeout.connect(_update_message)
	_camera.margin_bottom = FOLDED_HEIGHT
	_on_selection_changed()
	# Last, because the layout needs the card views.
	_camera.fitted.connect(_on_camera_fitted)


## The view of a card in the hand, or null.
func get_card_view(card: CardInstance) -> CardView:
	return _views.get(card)


## Where `count` cards of a raised hand go, unselected, inside the safe area (viewport units).
## They are centred, and get narrower when they don't fit.
static func get_card_rects(safe: Rect2, count: int) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if count <= 0:
		return rects
	var left := safe.position.x + GAP
	var available := safe.end.x - GAP - left
	var width := minf(CARD_SIZE.x, (available - GAP * (count - 1)) / count)
	var total := width * count + GAP * (count - 1)
	var x := left + (available - total) * 0.5
	var y := safe.end.y - BOTTOM_PADDING - CARD_SIZE.y
	for i in count:
		rects.append(Rect2(x + i * (width + GAP), y, width, CARD_SIZE.y))
	return rects


## The other UI and the size of the screen decide what the raised hand covers.
func _on_camera_fitted(_fit: MapCamera.Fit) -> void:
	_update_layout()
	_update_fold()


func _on_selection_changed() -> void:
	_update_views()
	_confirm.visible = _selection.needs_confirm()
	if _confirm.visible:
		var on_wave := _selection.selected.data.get_target_kind() == CardEffect.TargetKind.NEXT_WAVE
		_confirm.text = "Play on the next wave" if on_wave else "Play"
	_reason_timer.stop()
	_update_message()
	_update_layout()
	_update_fold()


func _update_fold() -> void:
	var raise := _selection.selected != null and not _would_cover_target()
	if raise == raised:
		return
	raised = raise
	if _fold_tween != null:
		_fold_tween.kill()
	_fold_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fold_tween.tween_method(_set_fold_offset, _fold_offset,
			0.0 if raised else RAISED_HEIGHT - FOLDED_HEIGHT, FOLD_SECONDS)


func _set_fold_offset(offset: float) -> void:
	_fold_offset = offset
	_cards.position.y = offset
	_background.position.y = _camera.get_safe_rect().end.y - RAISED_HEIGHT + offset


## True if the raised hand would be over a valid map target of the selected card.
func _would_cover_target() -> bool:
	if _camera.current_fit == null:
		return false
	var hand_top := _camera.get_safe_rect().end.y - RAISED_HEIGHT
	var grid_rect := _camera.current_fit.grid_screen_rect
	for cell in _selection.get_target_cells():
		if grid_rect.position.y + grid_rect.size.y * (cell.y + 1) / _camera.map.grid.height > hand_top:
			return true
	return false


func _update_views() -> void:
	var hand := _selection.deck.hand
	for card: CardInstance in _views.keys():
		if not hand.has(card):
			# Not free(): this may run inside the view's own `pressed` signal.
			_views[card].hide()
			_views[card].queue_free()
			_views.erase(card)
	for card in hand:
		if not _views.has(card):
			var view: CardView = CardViewScene.instantiate()
			view.setup(card)
			view.pressed.connect(_selection.tap_card.bind(card))
			_cards.add_child(view)
			_views[card] = view
		_views[card].update_state(card == _selection.selected,
				_selection.player.check_card(card.data).is_ok())


func _update_layout() -> void:
	var viewport_size := get_viewport_rect().size
	var safe := _camera.get_safe_rect()
	var top := safe.end.y - RAISED_HEIGHT
	# The whole width, so that taps beside the safe area don't reach the map.
	_place(_background, Rect2(0.0, top, viewport_size.x, viewport_size.y - top))
	_set_fold_offset(_fold_offset)
	var start_button := StartWaveButton.get_button_rect(safe)
	_place(_message, Rect2(start_button.position - Vector2(0.0, GAP + MESSAGE_SIZE.y), MESSAGE_SIZE))
	var hand := _selection.deck.hand
	var rects := get_card_rects(safe, hand.size())
	for i in hand.size():
		var rect := rects[i]
		if hand[i] == _selection.selected:
			rect.position.y -= LIFT
			# Over the map, which has no targets while this button is visible.
			var x := clampf(rect.get_center().x - CONFIRM_SIZE.x * 0.5,
					safe.position.x + GAP, safe.end.x - GAP - CONFIRM_SIZE.x)
			_place(_confirm, Rect2(Vector2(x, top - GAP - CONFIRM_SIZE.y), CONFIRM_SIZE))
		_place(_views[hand[i]], rect)


static func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size


func _update_message() -> void:
	_message.remove_theme_color_override("font_color")
	if _selection.selected == null:
		_message.text = ""
		return
	var data := _selection.selected.data
	_message.text = "%s\n%s" % [data.get_rules_text(), HINTS[data.get_target_kind()]]


func _show_reason(text: String) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", REASON_COLOR)
	_reason_timer.start(REASON_SECONDS)
