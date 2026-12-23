class_name PlayerMovement
extends RefCounted
## The player's movement state: walk, sprint, the sprint budget and the rig's aim flag
## (docs/design/controller.md). It owns the sprint bookkeeping and the speed the body moves at,
## and reads every pinned figure from `Player` -- the constants live there, never duplicated
## here. The sprint-out tax
## (accuracy after a sprint) is not tracked here: it belongs to the combat state, armed by a
## sprint that ends by RELEASE (controller.md:9, "after releasing sprint"); `sprint_ended`
## carries the exhaustion-vs-release distinction so combat can tell the two apart.

## Emitted when the sprint becomes active: held with budget left.
signal sprint_started
## Emitted when the sprint stops: released (`by_exhaustion` false), or the budget ran out and
## the player dropped to walk while the hold goes on (`by_exhaustion` true).
signal sprint_ended(by_exhaustion: bool)
## Emitted with the new speed whenever the speed the body moves at changes.
signal speed_changed(new_speed: float)

## The body this state drives.
var body: CharacterBody3D

## Seconds of sprint left in the budget.
var sprint_budget := Player.SPRINT_BUDGET

## The equipped weapon's move-speed factor (the pistol is 1.0); a later task sets it from the
## weapon data of the equipped class.
var weapon_move_factor := 1.0:
	set(value):
		if is_equal_approx(value, weapon_move_factor):
			return
		weapon_move_factor = value
		speed_changed.emit(current_speed())

## Whether the sprint is active now: held, with budget left. Setting it is how the input layer
## holds and releases the sprint; the budget running out flips it to false on its own while the
## hold goes on.
var is_sprinting: bool:
	get:
		return _sprinting
	set(value):
		_sprint_held = value
		_refresh_sprint()

## Whether movement input is blocked now (a running interact hold blocks it --
## controller.md): blocked input produces no velocity. The interact state flips it on and
## back off; it is not the input layer's to set.
var move_blocked := false

## Whether the player aims down sights now: the rig mirrors its flag here; while aiming, the
## speed the body moves at carries the pinned ADS move factor.
var is_aiming: bool:
	get:
		return _aiming
	set(value):
		if value == _aiming:
			return
		_aiming = value
		speed_changed.emit(current_speed())

## Whether the downed crawl is active: the downed health state flips it on and off, and
## while it is on the body moves at the pinned crawl speed whatever the sprint or aim holds
## say. It is its own flag kept apart from the sprint hold -- the sprint's getter and setter
## do not round-trip while the budget is exhausted, so the crawl never rides on them.
var is_crawling := false:
	set(value):
		if value == is_crawling:
			return
		is_crawling = value
		speed_changed.emit(current_speed())

## The sprint hold, as the input layer sets it; the budget can end the sprint while the hold
## goes on, so the hold and the active sprint are kept apart.
var _sprint_held := false
## Whether the sprint is active now.
var _sprinting := false
## Whether the aim is held now.
var _aiming := false


func _init(body_to_drive: CharacterBody3D) -> void:
	body = body_to_drive


## The speed the body moves at now: the pinned crawl speed while downed, else the walk speed
## times the weapon factor, sprinted at the sprint multiplier the pinned speeds derive
## (SPRINT_SPEED / WALK_SPEED), and slowed at the pinned ADS move factor while aiming.
func current_speed() -> float:
	if is_crawling:
		return Player.CRAWL_SPEED
	var speed := Player.WALK_SPEED * weapon_move_factor
	if _sprinting:
		speed *= Player.SPRINT_SPEED / Player.WALK_SPEED
	if _aiming:
		speed *= Player.ADS_MOVE_FACTOR
	return speed


## One movement step: ticks the sprint budget by `delta`, then moves the body across the ground
## at `current_speed()` toward `dir` (flat). A budget that runs out drops the player to the walk
## speed -- never a stop.
func move_direction(dir: Vector3, delta: float) -> void:
	_tick_sprint_budget(delta)
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.0:
		flat = flat.normalized()
	if move_blocked:
		flat = Vector3.ZERO
	var speed := current_speed()
	body.velocity = Vector3(flat.x * speed, body.velocity.y, flat.z * speed)
	body.move_and_slide()


## Drains the budget while the sprint is active; recharges it at the pinned rate once the
## sprint is released. A held sprint with no budget left neither drains nor recharges.
func _tick_sprint_budget(delta: float) -> void:
	if _sprinting:
		sprint_budget = maxf(sprint_budget - delta, 0.0)
		if sprint_budget <= 0.0:
			_refresh_sprint()
	elif not _sprint_held:
		sprint_budget = minf(
			sprint_budget + Player.SPRINT_RECHARGE_RATE * delta, Player.SPRINT_BUDGET
		)


## Flips the active sprint to match the hold and the budget, emitting the transition signals
## once each and the speed with them.
func _refresh_sprint() -> void:
	var active := _sprint_held and sprint_budget > 0.0
	if active == _sprinting:
		return
	_sprinting = active
	if active:
		sprint_started.emit()
	else:
		sprint_ended.emit(_sprint_held)
	speed_changed.emit(current_speed())
