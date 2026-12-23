class_name PlayerInteract
extends RefCounted
## The player's interact state (docs/design/controller.md): an action runs as a timed hold
## that movement cannot escape and damage always cancels. Expensive or risky actions are never
## instant-mash -- the hold IS the commitment -- and a priced action's confirm consults the
## injected points source before it completes, so an accidental hold never loses currency.
##
## The points source (`var points_source: Callable`) answers `(cost: int) -> bool`: can the
## player pay this cost? Issue #8 wires the real economy; tests inject a double. The state
## itself never deducts -- a completed priced action emits `interact_completed(action, cost)`
## and whoever wired the economy pays from there. An insufficient cost is reported as refused:
## the hold runs to completion, the source is consulted, and the result is `interact_cancelled`
## -- no completion, no deduction, no partial state. With no source wired, a priced action
## (cost > 0) is refused, because nothing can vouch for the payment.

## Emitted when a hold completes and the cost (if any) is payable: the action and its cost.
signal interact_completed(action: StringName, cost: int)
## Emitted when a hold ends without completing: cancelled by the player, by damage, or by a
## priced confirm the points source refused.
signal interact_cancelled

## The body this state drives: movement is blocked on it while a hold runs.
var body: CharacterBody3D
## The movement state: a running hold blocks its movement input.
var movement: PlayerMovement
## Whether the player is downed now: the health state flips it on the way down and off on
## the revive; the downed state owns the body, so no hold starts while it is on.
var is_downed := false
## The points source, injected as `(cost: int) -> bool` (issue #8 wires the real economy).
var points_source: Callable

## Whether an interact hold is running now.
var is_interacting: bool:
	get:
		return _interacting

## The action the running hold belongs to.
var _action := &""
## Seconds the running hold takes.
var _hold := 0.0
## The cost the priced confirm will report, 0 for a common or revive action.
var _cost := 0
## Seconds the running hold has been running.
var _elapsed := 0.0
## Whether a hold is running now.
var _interacting := false


func _init(body_to_drive: CharacterBody3D, movement_state: PlayerMovement) -> void:
	body = body_to_drive
	movement = movement_state


## Starts a hold for `action`: it takes `hold` seconds (the action class pins the duration),
## reports `cost` as the priced confirm (0 for a common or revive action), and blocks
## movement input while it runs. Starting a hold replaces any hold already running. A no-op
## while the player is downed: the downed state owns the body and blocks interact.
func begin_interact(action: StringName, hold: float, cost: int) -> void:
	if is_downed:
		return
	_interacting = true
	_action = action
	_hold = hold
	_cost = cost
	_elapsed = 0.0
	movement.move_blocked = true


## Cancels the running hold: no completion, the movement unblocks, `interact_cancelled`
## announces it. A no-op when no hold runs.
func cancel_interact() -> void:
	if not _interacting:
		return
	_end_hold()
	interact_cancelled.emit()


## Damage ends any running hold at once (controller.md: movement blocked while held, damage
## cancels): the health state calls this on every hit that lands.
func notify_damage() -> void:
	cancel_interact()


## One interact step: counts the running hold down and completes it -- or reports its cost as
## refused -- the moment the hold has run out.
func tick(delta: float) -> void:
	if not _interacting:
		return
	_elapsed += delta
	if _elapsed >= _hold:
		_complete()


## Ends the hold: if it is priced, the points source must vouch for the cost before the
## completion flies; a refusal (or no source to ask) reports `interact_cancelled` instead.
func _complete() -> void:
	if _cost > 0 and (not points_source.is_valid() or not points_source.call(_cost)):
		_end_hold()
		interact_cancelled.emit()
		return
	# The completion carries the hold's action and cost, so they are read before the
	# state is cleared.
	var finished_action := _action
	var finished_cost := _cost
	_end_hold()
	interact_completed.emit(finished_action, finished_cost)


## Clears the running hold and unblocks movement.
func _end_hold() -> void:
	_interacting = false
	_action = &""
	_hold = 0.0
	_cost = 0
	_elapsed = 0.0
	movement.move_blocked = false
