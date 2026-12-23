class_name PlayerCombat
extends RefCounted
## The player's combat state: hip spread, the sprint-out tax, the deterministic recoil read
## and the reload (docs/design/controller.md). It reads the pinned figures from `Player` and
## the sprint and aim state from `PlayerMovement`.
##
## ADS spread: while the aim is held the shot cone reads at the pinned ADS spread factor (a
## quarter of the hip spread of the same state); the accumulated burst itself is untouched, so
## releasing the aim gives the full hip spread back.
##
## Spread reading (plan task 3): the brief's "each shot past the 5th in a burst adds 0.4
## degrees" is the design notes' punished-behaviour phrasing ("spraying past bullet 5"), not a
## literal five-shot grace -- the task's own test list (the sixth shot of a burst carries at
## least 2.0 degrees) is the operative rule: the first settled shot is 0 degrees and every
## shot past it adds the pinned 0.4 degrees, so the sixth shot carries five increments.
##
## Sprint-out tax: controller.md:9 phrases the tax as a weapon-raise accuracy delay "after
## releasing sprint"; the plan's "taxes the NEXT sprint start" is loose phrasing of the same
## thing -- the sprint that just ended is over, so the tax can only land on the fire that
## follows it. So a sprint that ends by RELEASE (not exhaustion, which already costs the
## sprint) taxes the next Player.SPRINT_OUT_TAX seconds of fire: inside the window shots count
## as moving, which is the pinned 0.4-degrees rule, with no new number.
##
## Reload (plan task 5): a tactical reload (rounds left) takes the weapon's `reload_base`, an
## empty one the pinned 1.4x factor; the magazine refills from the tracked reserve. A cancel
## is allowed only inside the pinned 0.3 s window from the start -- a sprint cancels the
## reload whatever the window says (controller.md allows the sprint-cancel as a deliberate
## risk). The reload never touches the spread state: the burst contract survives it.

## Emitted with the ray the shot follows: the aim direction deviated by the shot's spread.
signal shot_fired(origin: Vector3, direction: Vector3)
## Emitted when fire is refused: the player is sprinting, reloading, or the magazine is empty.
signal fire_blocked
## Emitted with the next kick of the weapon's recoil pattern; the camera reads it, visual only.
signal recoil(offset: Vector2)
## Emitted with the total duration when a reload starts, tactical or empty.
signal reload_started(duration: float)
## Emitted when a reload runs to completion: the magazine is full again.
signal reload_finished
## Emitted when a reload is cancelled -- inside the window by the player, or by a sprint.
signal reload_cancelled

## The body this state drives: its position is the shot's origin and its basis the aim.
var body: CharacterBody3D
## The movement state: an active sprint blocks fire, and its end by release arms the tax.
var movement: PlayerMovement
## Whether the player is downed now: the health state flips it on the way down and off on
## the revive; fire is blocked while it is on.
var is_downed := false
## The equipped weapon's data; the equip flow sets it from the five classes.
var weapon: WeaponData = WeaponData.pistol()
## Rounds left in the magazine; fire consumes, a completed reload refills from the reserve.
var rounds_in_mag := 0
## Rounds carried outside the magazine, tracked at runtime against the weapon's data.
var reserve_ammo := 0
## Whether a reload is running now.
var is_reloading := false
## The accumulated hip spread in degrees; recovery walks it back to zero while settled.
var spread_deg := 0.0
## The spread cone's randomness, seedable so a recorded run is deterministic.
var rng := RandomNumberGenerator.new()

## Shots fired since the last full spread recovery: the burst's length.
var _shots_in_burst := 0
## Seconds of the sprint-out tax window left.
var _tax_remaining := 0.0
## The next entry of the weapon's recoil pattern.
var _recoil_index := 0
## Seconds the running reload still needs, and how long it has been running (the cancel
## window reads the elapsed time).
var _reload_remaining := 0.0
var _reload_elapsed := 0.0


func _init(body_to_drive: CharacterBody3D, movement_state: PlayerMovement) -> void:
	body = body_to_drive
	movement = movement_state
	movement.sprint_ended.connect(_on_sprint_ended)
	movement.sprint_started.connect(_on_sprint_started)
	rounds_in_mag = weapon.mag_size
	reserve_ammo = weapon.reserve


## Fires one shot. Returns false -- and emits `fire_blocked` -- while the sprint is active,
## while a reload runs, while the player is downed, or with an empty magazine.
func fire() -> bool:
	if is_downed or movement.is_sprinting or is_reloading or rounds_in_mag <= 0:
		fire_blocked.emit()
		return false
	# The first-shot contract: a settled burst's first shot flies the current spread (zero
	# from a full recovery); every other shot -- or any shot while moving or taxed -- adds the
	# pinned increment before it flies.
	var covered := _shots_in_burst == 0 and spread_deg == 0.0 and is_settled()
	if not covered:
		spread_deg += Player.SPREAD_PER_SHOT_DEG
	_shots_in_burst += 1
	shot_fired.emit(body.global_position, _aim_direction())
	if not weapon.recoil.is_empty():
		recoil.emit(weapon.recoil[_recoil_index])
		_recoil_index = (_recoil_index + 1) % weapon.recoil.size()
	rounds_in_mag -= 1
	if rounds_in_mag <= 0:
		# The magazine emptied with this shot: the auto empty reload starts at once.
		reload()
	return true


## Starts a reload: tactical at the weapon's `reload_base` while rounds remain, empty at the
## pinned 1.4x factor when the magazine is empty. Returns false while a reload is running.
func reload() -> bool:
	if is_reloading:
		return false
	var duration := weapon.reload_base
	if rounds_in_mag <= 0:
		duration *= Player.RELOAD_EMPTY_FACTOR
	is_reloading = true
	_reload_remaining = duration
	_reload_elapsed = 0.0
	reload_started.emit(duration)
	return true


## Cancels the running reload. The player's own cancel is allowed only inside the pinned
## cancel window from the start and restores fire at once; `force` bypasses the window -- the
## downed state owns the body and clears the reload whatever the window says. Returns false
## when no reload runs (or the window closed and `force` is false).
func cancel_reload(force: bool = false) -> bool:
	if not is_reloading:
		return false
	if not force and _reload_elapsed > Player.RELOAD_CANCEL_WINDOW:
		return false
	is_reloading = false
	reload_cancelled.emit()
	return true


## The spread the shot cone carries now, in degrees: the accumulated burst, tightened at the
## pinned ADS spread factor while the player aims.
func current_spread_deg() -> float:
	if movement.is_aiming:
		return spread_deg * Player.ADS_SPREAD_FACTOR
	return spread_deg


## Whether the player stands still with no sprint-out tax running: the state the first-shot
## contract needs.
func is_settled() -> bool:
	var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
	return flat.length_squared() == 0.0 and _tax_remaining <= 0.0


## One combat step: counts the sprint-out tax window down, recovers the spread at the pinned
## rate and runs the reload to completion. A burst ends when the spread has fully recovered
## -- the next shot is a first shot again. The reload never touches the spread state.
func tick(delta: float) -> void:
	_tax_remaining = maxf(_tax_remaining - delta, 0.0)
	if spread_deg > 0.0:
		spread_deg = maxf(spread_deg - Player.SPREAD_RECOVERY_DEG_PER_SEC * delta, 0.0)
		if spread_deg == 0.0:
			_shots_in_burst = 0
	if is_reloading:
		_reload_elapsed += delta
		_reload_remaining -= delta
		if _reload_remaining <= 0.0:
			_finish_reload()


## Completes the running reload: the magazine refills to its size, the rounds taken come out
## of the reserve (never below zero), and `reload_finished` announces it.
func _finish_reload() -> void:
	is_reloading = false
	var taken := maxi(weapon.mag_size - rounds_in_mag, 0)
	taken = mini(taken, reserve_ammo)
	reserve_ammo -= taken
	rounds_in_mag += taken
	reload_finished.emit()


## A sprint that ends by release arms the tax; exhaustion taxes nothing (controller.md:9 says
## "after releasing sprint", and an exhausted sprint already cost its speed).
func _on_sprint_ended(by_exhaustion: bool) -> void:
	if not by_exhaustion:
		_tax_remaining = Player.SPRINT_OUT_TAX


## A sprint cancels a running reload whatever the cancel window says -- controller.md allows
## the sprint-cancel as a deliberate mid-fight risk decision.
func _on_sprint_started() -> void:
	if is_reloading:
		is_reloading = false
		reload_cancelled.emit()


## The aim direction (the body's forward, the crosshair at rest) deviated by a random point
## inside the shot's spread cone: zero spread is exactly the crosshair, a spray is not.
func _aim_direction() -> Vector3:
	var deviation := deg_to_rad(rng.randf() * current_spread_deg())
	var azimuth := rng.randf() * TAU
	var local := Vector3(
		sin(deviation) * sin(azimuth), sin(deviation) * cos(azimuth), -cos(deviation)
	)
	return (body.global_basis * local).normalized()
