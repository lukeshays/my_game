class_name Lives
extends RefCounted
## The player's lives for one run (T12). Enemies that reach the exit cost
## data.lives_cost; at 0 the run is lost and game_over is emitted, once.
##
## A RefCounted, not a Node: it is plain state with no per-frame work, so it is
## owned by whoever runs the game (run controller, T26) and kept in a variable.
## Tests and the save system (T43) can create one without a scene tree. Note that
## signal connections do not keep it alive: the owner must hold a reference for
## as long as tracked enemies can still escape.
##
## Usage:
##   var lives := Lives.new()          # or Lives.new(25) for a passive (T39)
##   lives.game_over.connect(_on_game_over)
##   lives.track_enemy(enemy)          # per spawned enemy (wave spawner, T23)
##
## Rules: lives never go below 0 or above max_lives. Once at 0 the game is over
## for good: further lose() and gain() calls do nothing, so game_over fires
## exactly once. Healing (gain) is capped at max_lives.

## Emitted whenever current changes (not when a call has no effect).
signal lives_changed(current: int, previous: int)
## Emitted once, when current first reaches 0.
signal game_over

## Default starting lives for a 10-wave run.
const DEFAULT_STARTING := 20

## Lives left, 0..max_lives. Change it through lose()/gain(), not directly.
var current: int = DEFAULT_STARTING
## Cap for gain(). Starts equal to the starting lives.
var max_lives: int = DEFAULT_STARTING


func _init(starting: int = DEFAULT_STARTING) -> void:
	assert(starting > 0, "Lives: starting lives must be > 0")
	max_lives = maxi(starting, 1)
	current = max_lives


## True once lives have reached 0.
func is_game_over() -> bool:
	return current <= 0


## Removes `amount` lives (clamped at 0). Ignored if amount <= 0 or the game is
## already over. Emits lives_changed, then game_over if this reached 0.
func lose(amount: int) -> void:
	if amount <= 0 or is_game_over():
		return
	var previous := current
	current = maxi(current - amount, 0)
	lives_changed.emit(current, previous)
	if current == 0:
		game_over.emit()


## Adds `amount` lives, capped at max_lives. Ignored if amount <= 0, if lives
## are already full, or if the game is over (no coming back from 0).
func gain(amount: int) -> void:
	if amount <= 0 or is_game_over():
		return
	var previous := current
	current = mini(current + amount, max_lives)
	if current != previous:
		lives_changed.emit(current, previous)


## Charges the enemy's data.lives_cost when it reaches the exit. Enemies that die
## cost nothing. Safe to call twice for the same enemy (connects once).
func track_enemy(enemy: Enemy) -> void:
	if not enemy.reached_exit.is_connected(_on_enemy_reached_exit):
		enemy.reached_exit.connect(_on_enemy_reached_exit)


func _on_enemy_reached_exit(enemy: Enemy) -> void:
	lose(enemy.data.lives_cost)


## State for saving (T43).
func to_dict() -> Dictionary:
	return {"current": current, "max_lives": max_lives}


## Restores state saved by to_dict(). Values are clamped to valid ranges. Emits
## no signals (a restored run at 0 is simply over): refresh any display
## yourself afterwards.
static func from_dict(d: Dictionary) -> Lives:
	var lives := Lives.new(maxi(int(d.get("max_lives", DEFAULT_STARTING)), 1))
	lives.current = clampi(int(d.get("current", lives.max_lives)), 0, lives.max_lives)
	return lives
