class_name PlayerCombat
extends RefCounted
## The player's combat state: hip spread, the sprint-out tax and the deterministic recoil read
## (docs/design/controller.md). It reads the pinned figures from `Player` and the sprint and aim
## state from `PlayerMovement`; magazine state and reload durations are a later task.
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

## Emitted with the ray the shot follows: the aim direction deviated by the shot's spread.
signal shot_fired(origin: Vector3, direction: Vector3)
## Emitted when fire is refused: the player is sprinting.
signal fire_blocked
## Emitted with the next kick of the weapon's recoil pattern; the camera reads it, visual only.
signal recoil(offset: Vector2)

## The body this state drives: its position is the shot's origin and its basis the aim.
var body: CharacterBody3D
## The movement state: an active sprint blocks fire, and its end by release arms the tax.
var movement: PlayerMovement
## The equipped weapon's data; the equip flow sets it from the five classes.
var weapon: WeaponData = WeaponData.pistol()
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


func _init(body_to_drive: CharacterBody3D, movement_state: PlayerMovement) -> void:
	body = body_to_drive
	movement = movement_state
	movement.sprint_ended.connect(_on_sprint_ended)


## Fires one shot. Returns false -- and emits `fire_blocked` -- while the sprint is active;
## magazine state is a later task, so ammo is not checked here.
func fire() -> bool:
	if movement.is_sprinting:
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


## One combat step: counts the sprint-out tax window down and recovers the spread at the
## pinned rate. A burst ends when the spread has fully recovered -- the next shot is a first
## shot again.
func tick(delta: float) -> void:
	_tax_remaining = maxf(_tax_remaining - delta, 0.0)
	if spread_deg > 0.0:
		spread_deg = maxf(spread_deg - Player.SPREAD_RECOVERY_DEG_PER_SEC * delta, 0.0)
		if spread_deg == 0.0:
			_shots_in_burst = 0


## A sprint that ends by release arms the tax; exhaustion taxes nothing (controller.md:9 says
## "after releasing sprint", and an exhausted sprint already cost its speed).
func _on_sprint_ended(by_exhaustion: bool) -> void:
	if not by_exhaustion:
		_tax_remaining = Player.SPRINT_OUT_TAX


## The aim direction (the body's forward, the crosshair at rest) deviated by a random point
## inside the shot's spread cone: zero spread is exactly the crosshair, a spray is not.
func _aim_direction() -> Vector3:
	var deviation := deg_to_rad(rng.randf() * current_spread_deg())
	var azimuth := rng.randf() * TAU
	var local := Vector3(
		sin(deviation) * sin(azimuth), sin(deviation) * cos(azimuth), -cos(deviation)
	)
	return (body.global_basis * local).normalized()
