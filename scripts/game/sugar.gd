class_name Sugar
extends RefCounted
## The Sugar of one run, spent to play cards (T31).
##
## Usage:
##   var sugar := Sugar.new()                 # or Sugar.new(4) for a passive (T39)
##   SugarRunLink.link(sugar, run)            # refills it every build phase
##   CardPlayer.new(CardContext.new(run, placer, sugar, deck))  # cards spend it
##
## Rules:
## - refill() sets current to per_round. Unspent Sugar is lost, and so is
##   anything above per_round.
## - gain() may go above per_round. The extra lasts until the next refill.

## Emitted whenever current changes (not when a call has no effect).
signal sugar_changed(current: int, previous: int)

const DEFAULT_PER_ROUND := 3

## Sugar left, never below 0. Change it through the methods, not directly.
var current: int
## What refill() gives. A change takes effect at the next refill.
var per_round: int:
	set(value):
		per_round = maxi(value, 0)


func _init(p_per_round: int = DEFAULT_PER_ROUND) -> void:
	per_round = p_per_round
	current = per_round


func refill() -> void:
	_set_current(per_round)


## False for a negative cost, which would be a broken card.
func can_afford(cost: int) -> bool:
	return cost >= 0 and cost <= current


## Pays `cost`. Returns false and changes nothing if can_afford() is false.
func spend(cost: int) -> bool:
	if not can_afford(cost):
		return false
	_set_current(current - cost)
	return true


## Adds Sugar for this build phase. Ignored if amount <= 0.
func gain(amount: int) -> void:
	if amount > 0:
		_set_current(current + amount)


## State for saving (T43), JSON-safe.
func to_dict() -> Dictionary:
	return {"current": current, "per_round": per_round}


## Restores to_dict() output, including after a trip through JSON. Not static,
## so that the card context and other holders keep the same object. Returns
## false, with an error and without changing anything, if the data is unusable.
func from_dict(d: Dictionary) -> bool:
	for key: String in ["current", "per_round"]:
		var value: Variant = d.get(key)
		if not (value is int or value is float) or value < 0:
			push_error("Sugar.from_dict: no usable %s" % key)
			return false
	per_round = int(d["per_round"])
	_set_current(int(d["current"]))
	return true


func _set_current(value: int) -> void:
	if value == current:
		return
	var previous := current
	current = value
	sugar_changed.emit(current, previous)
