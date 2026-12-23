class_name PlayerHealth
extends RefCounted
## The player's health state (docs/design/numbers.md, "The player"): the base 100 health, the
## delayed regen and the downed state. Regen waits out the pinned 4.0 s without damage --
## every hit resets the delay -- then climbs at the pinned 50 hp/s to the maximum. Health at
## zero downs the player: the body crawls at the pinned 1.0 m/s (the movement state's own
## crawl flag, never the sprint hold), fire and interact are blocked, and any running reload
## or interact clears -- the downed state owns the body (ruling F1). Solo self-revive is one
## 10 s hold per run; a second down ends the run in death.
##
## Damage while downed is ignored: the horde's targeting ignores downed players
## (numbers.md), so only the standing player takes damage. The state reads the pinned figures
## from `Player` and drives the movement, combat and interact states it gates one way: the
## rig builds health last, and health flips the states' own downed flags -- the states hold
## no reference back, so no reference cycle forms.

## Emitted with the amount taken whenever damage lands on the standing player.
signal damaged(amount: float)
## Emitted when health reaches zero and the player goes down (the self-revive may still run).
signal downed
## Emitted when the solo self-revive hold completes: the player is up at full health.
signal revived
## Emitted when a downed player with no self-revive left goes down again: the run is over.
signal died

## The movement state: the downed flip turns its crawl on and off.
var movement: PlayerMovement
## The combat state: the downed flip clears its running reload.
var combat: PlayerCombat
## The interact state: damage cancels its running hold, the downed flip clears it.
var interact: PlayerInteract

## The health now, from the pinned maximum down to zero.
var health := Player.MAX_HEALTH

## Whether the player is downed now: health exhausted, the revive (if any left) pending.
var is_downed: bool:
	get:
		return _downed

## The solo self-revive hold, as the run has spent it: once per run, then a down is death.
var _self_revive_used := false
## Whether the self-revive hold is running now.
var _self_reviving := false
## Seconds the running self-revive hold has been running.
var _revive_elapsed := 0.0
## Seconds since the last damage: the regen delay counts down this.
var _clean_time := 0.0
## Whether the player is downed now.
var _downed := false


func _init(
	movement_state: PlayerMovement, combat_state: PlayerCombat, interact_state: PlayerInteract
) -> void:
	movement = movement_state
	combat = combat_state
	interact = interact_state


## Takes `amount` damage: the health drops (never below zero), the regen delay resets, and
## any running interact hold cancels at once (controller.md: damage cancels). Health at zero
## goes downed. A no-op while downed -- the horde ignores downed players.
func damage(amount: float) -> void:
	if _downed:
		return
	health = maxf(health - amount, 0.0)
	_clean_time = 0.0
	damaged.emit(amount)
	interact.notify_damage()
	if health <= 0.0:
		_go_down()


## Starts the solo self-revive hold: the pinned 10 s, once per run. Returns false while the
## player stands, the hold already runs, or the run has spent its only revive.
func begin_self_revive() -> bool:
	if not _downed or _self_revive_used or _self_reviving:
		return false
	_self_reviving = true
	_revive_elapsed = 0.0
	return true


## One health step: while downed it counts the self-revive hold down to the revive; while
## standing it regenerates at the pinned rate once the clean time has passed the pinned delay.
func tick(delta: float) -> void:
	if _downed:
		if _self_reviving:
			_revive_elapsed += delta
			if _revive_elapsed >= Player.SELF_REVIVE_HOLD:
				_complete_self_revive()
		return
	if health < Player.MAX_HEALTH:
		_clean_time += delta
		if _clean_time > Player.REGEN_DELAY:
			health = minf(health + Player.REGEN_RATE * delta, Player.MAX_HEALTH)


## Downs the player: the crawl replaces every other speed, fire and interact are blocked, and
## the running reload and interact clear whatever their windows say -- the downed state owns
## the body (F1). The run's only self-revive decides between the downed state and death.
func _go_down() -> void:
	_self_reviving = false
	_revive_elapsed = 0.0
	_downed = true
	movement.is_crawling = true
	combat.is_downed = true
	interact.is_downed = true
	combat.cancel_reload(true)
	interact.cancel_interact()
	downed.emit()
	if _self_revive_used:
		died.emit()


## Completes the self-revive: the player is up at full health, the crawl is off and fire and
## interact are allowed again. The run has spent its only revive; a further down is death.
func _complete_self_revive() -> void:
	_self_reviving = false
	_self_revive_used = true
	_revive_elapsed = 0.0
	_downed = false
	_clean_time = 0.0
	health = Player.MAX_HEALTH
	movement.is_crawling = false
	combat.is_downed = false
	interact.is_downed = false
	revived.emit()
