class_name HandView
extends Control
## The hand along the bottom of the screen (T32): the cards, the Sugar left, a
## line of text and the confirm button. All decisions are HandSelection's.
##
## Put scenes/ui/hand_view.tscn in a CanvasLayer and call setup(). It keeps itself
## in the camera's safe area, and reserves its height at the bottom of the camera
## so that the map is never under the hand.
##
## Taps between the cards cancel the selection. Nothing in the strip lets a tap
## through to the map.

const CardViewScene := preload("res://scenes/ui/card_view.tscn")

const CARD_SIZE := Vector2(240.0, 176.0)
const GAP := 12.0
## How far the selected card moves up.
const LIFT := 20.0
const MESSAGE_HEIGHT := 44.0
const BOTTOM_PADDING := 8.0
## Height of the whole strip above the bottom of the safe area.
const HEIGHT := MESSAGE_HEIGHT + LIFT + CARD_SIZE.y + BOTTOM_PADDING
const SUGAR_WIDTH := 170.0
const CONFIRM_SIZE := Vector2(460.0, 100.0)

const REASON_SECONDS := 2.0
const REASON_COLOR := Color("ff9a8a")
const HINTS: Dictionary[CardEffect.TargetKind, String] = {
	CardEffect.TargetKind.NONE: "Tap the button to play it.",
	CardEffect.TargetKind.CELL: "Tap a highlighted cell.",
	CardEffect.TargetKind.TOWER: "Tap a highlighted tower.",
	CardEffect.TargetKind.NEXT_WAVE: "Tap the button to play it.",
}

var _selection: HandSelection
var _camera: MapCamera
var _views: Dictionary[CardInstance, CardView] = {}

@onready var _background: Button = $Background
@onready var _message: Label = $Message
@onready var _sugar: Label = $Sugar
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
	_camera.margin_bottom = HEIGHT
	_on_selection_changed()
	# Last, because the layout needs the card views.
	_camera.fitted.connect(func(_fit: MapCamera.Fit) -> void: _update_layout())


## The view of a card in the hand, or null.
func get_card_view(card: CardInstance) -> CardView:
	return _views.get(card)


## Where `count` cards go, unselected, inside the safe area (viewport units).
## They are centred next to the Sugar, and get narrower when they don't fit.
static func get_card_rects(safe: Rect2, count: int) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if count <= 0:
		return rects
	var left := safe.position.x + SUGAR_WIDTH + GAP
	var available := safe.end.x - GAP - left
	var width := minf(CARD_SIZE.x, (available - GAP * (count - 1)) / count)
	var total := width * count + GAP * (count - 1)
	var x := left + (available - total) * 0.5
	var y := safe.end.y - BOTTOM_PADDING - CARD_SIZE.y
	for i in count:
		rects.append(Rect2(x + i * (width + GAP), y, width, CARD_SIZE.y))
	return rects


func _on_selection_changed() -> void:
	_update_views()
	var sugar := _selection.player.context.sugar
	_sugar.text = "Sugar\n%d/%d" % [sugar.current, sugar.per_round]
	_confirm.visible = _selection.needs_confirm()
	if _confirm.visible:
		var on_wave := _selection.selected.data.get_target_kind() == CardEffect.TargetKind.NEXT_WAVE
		_confirm.text = "Play on the next wave" if on_wave else "Play"
	_reason_timer.stop()
	_update_message()
	_update_layout()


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
	var top := safe.end.y - HEIGHT
	# The whole width, so that taps beside the safe area don't reach the map.
	_place(_background, Rect2(0.0, top, viewport_size.x, viewport_size.y - top))
	_place(_message, Rect2(safe.position.x, top, safe.size.x, MESSAGE_HEIGHT))
	_place(_sugar, Rect2(safe.position.x + GAP, safe.end.y - BOTTOM_PADDING - CARD_SIZE.y,
			SUGAR_WIDTH - GAP, CARD_SIZE.y))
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
	_message.text = "%s  %s" % [data.get_rules_text(), HINTS[data.get_target_kind()]]


func _show_reason(text: String) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", REASON_COLOR)
	_reason_timer.start(REASON_SECONDS)
