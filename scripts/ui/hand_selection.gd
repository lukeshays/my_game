class_name HandSelection
extends RefCounted
## The logic of "tap a card, then tap a target" (T32), without any drawing or
## input handling. HandView reports taps on cards, CardTargetOverlay reports taps
## on the map, and both show the state again whenever `changed` is emitted.
##
## Usage:
##   var selection := HandSelection.new(deck, CardPlayer.new(context))
##   selection.tap_card(card)      # a card in the hand
##   selection.tap_map(pos)        # a point on the map, in the grid's coordinates
##   selection.tap_cell(cell)      # exactly this cell, in or out of the grid
##   selection.confirm()           # the confirm button
##   selection.cancel()            # empty space
##
## Rules:
## - Tapping a playable card selects it. Tapping it again cancels.
## - Tapping a card that can't be played selects nothing and emits `refused`.
## - With a CELL card, a tap on any cell of the grid tries to play it there. With
##   a TOWER card, a tap on a tower does. A refused target emits `refused` and
##   keeps the card selected, because small cells are easy to miss.
## - For the same reason tap_map() moves a tap that just missed to the nearest
##   valid target (T48). See SNAP_RADIUS.
## - Any other tap on the map cancels.
## - NONE and NEXT_WAVE cards have nothing to tap on the map, so they are played
##   with confirm(). Tapping the card twice doesn't play them: that always cancels.
## - The selection is dropped when the card leaves the hand or stops being
##   playable, for example because the build phase ended.
##
## Every reason comes from CardPlayer.

## How far outside a valid target a tap still counts as on it, in cells. Measured
## from the tap to the target's edge. Below 0.5, so that a tap in the middle of a
## wrong cell is never moved, and a target across the path is always too far.
const SNAP_RADIUS := 0.35

## The selection, the hand or what can be played may have changed.
signal changed
## A tap did nothing. `text` is the reason to show to the player.
signal refused(text: String)

# Read only from outside.
var deck: Deck
var player: CardPlayer
## The selected card, or null.
var selected: CardInstance


func _init(p_deck: Deck, p_player: CardPlayer) -> void:
	assert(p_deck != null and p_player != null, "HandSelection: deck and player are required")
	deck = p_deck
	player = p_player
	deck.hand_changed.connect(_refresh)
	player.card_played.connect(func(_card: CardData, _target: Variant) -> void: _refresh())
	player.context.sugar.sugar_changed.connect(func(_current: int, _previous: int) -> void: _refresh())
	player.context.run.phase_changed.connect(
			func(_phase: RunController.Phase, _previous: RunController.Phase) -> void: _refresh())


func tap_card(card: CardInstance) -> void:
	if not deck.hand.has(card):
		return
	if card == selected:
		cancel()
		return
	var check := player.check_card(card.data)
	if check.is_ok():
		selected = card
		changed.emit()
	else:
		cancel()
		refused.emit(check.text)


## A tap at `pos`, in the coordinates of the map's grid (GridModel's "world").
func tap_map(pos: Vector2) -> void:
	tap_cell(_snap(pos))


func tap_cell(cell: Vector2i) -> void:
	if selected == null:
		return
	var placer := player.context.placer
	match selected.data.get_target_kind():
		CardEffect.TargetKind.CELL when placer.map.grid.is_in_bounds(cell):
			_try_play(cell)
		CardEffect.TargetKind.TOWER when placer.get_tower_at(cell) != null:
			_try_play(placer.get_tower_at(cell))
		_:
			cancel()


## True if the selected card is played with confirm() instead of a map target.
func needs_confirm() -> bool:
	return selected != null and selected.data.get_target_kind() in [
			CardEffect.TargetKind.NONE, CardEffect.TargetKind.NEXT_WAVE]


## Plays the selected card on its only target. Does nothing unless needs_confirm().
func confirm() -> void:
	if not needs_confirm():
		return
	var targets := get_valid_targets()
	if targets.is_empty():
		var text := player.check_card(selected.data).text
		cancel()
		refused.emit(text)
	else:
		_try_play(targets[0])


func cancel() -> void:
	if selected != null:
		selected = null
		changed.emit()


## What the selected card can be played on, to highlight. Empty without one.
func get_valid_targets() -> Array:
	return player.get_valid_targets(selected.data) if selected != null else []


## The cells of the valid targets on the map. Empty for a card played with confirm().
func get_target_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for target: Variant in get_valid_targets():
		if target is Vector2i:
			cells.append(target)
		elif target is Tower:
			cells.append(target.cell)
	return cells


## The cell of the valid target nearest to `pos` within SNAP_RADIUS, or else the
## cell at `pos`.
func _snap(pos: Vector2) -> Vector2i:
	var grid := player.context.placer.map.grid
	var tapped := grid.world_to_grid(pos)
	var cells := get_target_cells()
	if cells.has(tapped):
		return tapped
	var best := tapped
	var best_distance := SNAP_RADIUS * grid.cell_size
	for cell in cells:
		var rect := grid.get_cell_rect(cell)
		var distance := pos.distance_to(pos.clamp(rect.position, rect.end))
		if distance <= best_distance and (best == tapped or distance < best_distance):
			best = cell
			best_distance = distance
	return best


func _try_play(target: Variant) -> void:
	var card := selected
	var check := player.check(card.data, target)
	if not check.is_ok():
		refused.emit(check.text)
		return
	# Deselect first: playing emits signals, and no listener may see a selected
	# card that has already been paid for.
	cancel()
	if player.play(card.data, target):
		deck.play(card)


func _refresh() -> void:
	if selected != null and not (deck.hand.has(selected) and player.check_card(selected.data).is_ok()):
		selected = null
	changed.emit()
