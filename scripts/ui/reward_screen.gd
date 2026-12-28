class_name RewardScreen
extends Control
## The screen between waves where the player adds one of three cards to the deck,
## or none (T37). Shows itself during REWARD, and moves the run on when done.
##
## Put scenes/ui/reward_screen.tscn last in a CanvasLayer, above the other UI, and
## call setup(). Set `character` before a run to include its exclusive cards.
##
## Tapping a card only selects it; the green button takes it. Tapping the selected
## card again does nothing, so a double tap can't undo itself.
##
## While the screen fades in or out, a shield on top swallows every tap: one meant
## for the map can't skip the reward, and the second half of a double tap can't
## press Start wave underneath.
##
## For saving (T43): a run saved in REWARD shows the same cards again after
## from_dict(); the selection is not kept. Save the deck and the run together, and
## not from a Deck signal: taking a card adds it just before the phase changes, so a
## save in between would hold the card and still offer the reward.

const RewardCardScene := preload("res://scenes/ui/reward_card.tscn")

const CARD_SIZE := Vector2(480.0, 640.0)
const CARD_GAP := 40.0
## How far the selected card moves up.
const LIFT := 20.0
const TITLE_HEIGHT := 90.0
const BUTTON_HEIGHT := 130.0
const SKIP_WIDTH := 380.0
const TAKE_WIDTH := 760.0
const BUTTON_GAP := 60.0
## Between the title, the cards and the buttons.
const ROW_GAP := 40.0
const FADE_SECONDS := 0.3

## Whose exclusive cards can be offered. Null: only shared cards.
var character: CharacterData

## The cards on offer. Empty while the screen is closed.
var offer: Array[CardData] = []
## The card that the take button would add, or null.
var selected: CardData

var _run: RunController
var _deck: Deck
var _camera: MapCamera
var _views: Array[RewardCard] = []
var _fade: Tween

@onready var _title: Label = $Title
@onready var _cards: Control = $Cards
@onready var _skip: Button = $Skip
@onready var _take: Button = $Take
@onready var _shield: Control = $Shield


## Call once, after this node is ready. The run may already be in REWARD.
func setup(run: RunController, deck: Deck, camera: MapCamera) -> void:
	assert(_run == null, "RewardScreen.setup: already set up")
	_run = run
	_deck = deck
	_camera = camera
	_skip.pressed.connect(skip)
	_take.pressed.connect(take_selected)
	_camera.fitted.connect(func(_fit: MapCamera.Fit) -> void: _update_layout())
	_run.phase_changed.connect(
			func(_phase: RunController.Phase, _previous: RunController.Phase) -> void: _on_phase_changed())
	hide()
	_on_phase_changed()


## True while the player can choose. False as soon as they have.
func is_open() -> bool:
	return not offer.is_empty()


## Ignored if the card isn't on offer.
func select(card: CardData) -> void:
	if not offer.has(card):
		return
	selected = card
	_update_selection()


## Adds the selected card to the deck and starts the next build phase.
func take_selected() -> void:
	if selected != null:
		_finish(selected)


## Starts the next build phase without a new card.
func skip() -> void:
	_finish(null)


func _finish(card: CardData) -> void:
	if not is_open() or _run.phase != RunController.Phase.REWARD:
		return
	# Before the calls, because their listeners could get here again.
	_close()
	# The card first: finish_reward() draws the next hand, which can include it.
	if card != null:
		_deck.add_card(card)
	_run.finish_reward()


func _on_phase_changed() -> void:
	if _run.phase == RunController.Phase.REWARD:
		_open()
	elif is_open():
		_close()


func _open() -> void:
	offer = RewardOffer.make(_run.run_seed, _run.wave_number, character)
	selected = null
	_title.text = "Wave %d cleared! Pick a card" % _run.wave_number
	for view in _views:
		view.queue_free()
	_views.clear()
	for card in offer:
		var view: RewardCard = RewardCardScene.instantiate()
		view.setup(card)
		view.pressed.connect(select.bind(card))
		_cards.add_child(view)
		_views.append(view)
	_update_selection()
	show()
	_start_fade(1.0).tween_callback(_shield.hide)


func _close() -> void:
	offer = []
	selected = null
	_start_fade(0.0).tween_callback(hide)


func _start_fade(alpha: float) -> Tween:
	_shield.show()
	if _fade != null:
		_fade.kill()
	if alpha > 0.0:
		modulate.a = 0.0
	# In real time, so that a sped-up game doesn't shorten the protection.
	_fade = create_tween().set_ignore_time_scale(true)
	_fade.tween_property(self, "modulate:a", alpha, FADE_SECONDS)
	return _fade


func _update_selection() -> void:
	for view in _views:
		view.update_state(view.card == selected, selected != null and view.card != selected)
	_take.disabled = selected == null
	_take.text = "Tap a card to select it" if selected == null else "Take %s" % selected.display_name
	_update_layout()


## Centres everything in the safe area.
func _update_layout() -> void:
	var safe := _camera.get_safe_rect()
	var height := TITLE_HEIGHT + CARD_SIZE.y + BUTTON_HEIGHT + 2.0 * ROW_GAP
	var center_x := safe.get_center().x
	var y := safe.position.y + (safe.size.y - height) * 0.5
	_place(_title, Rect2(safe.position.x, y, safe.size.x, TITLE_HEIGHT))
	y += TITLE_HEIGHT + ROW_GAP
	var width := CARD_SIZE.x * _views.size() + CARD_GAP * (_views.size() - 1)
	for i in _views.size():
		var x := center_x - width * 0.5 + i * (CARD_SIZE.x + CARD_GAP)
		var lift := LIFT if _views[i].card == selected else 0.0
		_place(_views[i], Rect2(Vector2(x, y - lift), CARD_SIZE))
	y += CARD_SIZE.y + ROW_GAP
	var left := center_x - (SKIP_WIDTH + BUTTON_GAP + TAKE_WIDTH) * 0.5
	_place(_skip, Rect2(left, y, SKIP_WIDTH, BUTTON_HEIGHT))
	_place(_take, Rect2(left + SKIP_WIDTH + BUTTON_GAP, y, TAKE_WIDTH, BUTTON_HEIGHT))


static func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size
