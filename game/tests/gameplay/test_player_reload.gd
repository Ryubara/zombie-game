# Reload: the tactical and empty durations (an empty magazine takes the pinned 1.4x the
# weapon's reload base), the 0.3 s cancel window (inside it a cancel restores fire at once,
# after it a cancel is refused and the reload runs to completion), sprint cancelling a reload
# whatever the window says, and the auto empty reload when the last round is fired. A reload
# never touches the spread state (ruling R1: the burst contract survives a reload).
extends GdUnitTestSuite

const EPS := 0.001

var body: CharacterBody3D
var movement: PlayerMovement
var combat: PlayerCombat


func before_test() -> void:
	body = CharacterBody3D.new()
	add_child(body)
	# The engine indexes new bodies on their next step; wait two frames before hand-driven
	# steps (kit `engines/godot/test-speed.md`).
	await get_tree().physics_frame
	await get_tree().physics_frame
	movement = PlayerMovement.new(body)
	combat = PlayerCombat.new(body, movement)
	# The spread cone is seeded so a recorded run is deterministic (kit: seeded randomness).
	combat.rng.seed = 12345


func test_tactical_and_empty_reloads_differ_by_the_pinned_factor() -> void:
	var durations: Array[float] = []
	combat.reload_started.connect(func(duration: float) -> void: durations.append(duration))
	# Fire half the magazine: the reload that follows is tactical, at the weapon's base.
	for _shot in 5:
		assert_bool(combat.fire()).is_true()
	assert_bool(combat.reload()).is_true()
	# Run the tactical reload out: the magazine refills from the reserve.
	combat.tick(combat.weapon.reload_base)
	assert_int(combat.rounds_in_mag).is_equal(combat.weapon.mag_size)
	# Fire the rest down: the last round empties the magazine and auto-starts the empty
	# reload, at the pinned 1.4x the tactical duration.
	for _shot in combat.weapon.mag_size:
		assert_bool(combat.fire()).is_true()
	assert_int(durations.size()).is_equal(2)
	assert_float(durations[1]).is_equal_approx(durations[0] * Player.RELOAD_EMPTY_FACTOR, EPS)


func test_firing_the_last_round_starts_an_empty_reload() -> void:
	var started: Array[float] = []
	combat.reload_started.connect(func(duration: float) -> void: started.append(duration))
	# Every round but the last fires without a reload.
	for _shot in combat.weapon.mag_size - 1:
		assert_bool(combat.fire()).is_true()
	assert_bool(combat.is_reloading).is_false()
	# The last round still flies -- and empties the magazine into an auto empty reload.
	assert_bool(combat.fire()).is_true()
	assert_bool(combat.is_reloading).is_true()
	assert_int(started.size()).is_equal(1)
	assert_float(started[0]).is_equal_approx(
		combat.weapon.reload_base * Player.RELOAD_EMPTY_FACTOR, EPS
	)


func test_cancel_inside_the_window_restores_fire_at_once() -> void:
	var cancelled := [0]
	combat.reload_cancelled.connect(func() -> void: cancelled[0] += 1)
	combat.fire()
	assert_bool(combat.reload()).is_true()
	# While the reload runs, fire is blocked.
	assert_bool(combat.fire()).is_false()
	# Inside the pinned 0.3 s window the cancel lands and fire works at once.
	combat.tick(0.2)
	assert_bool(combat.cancel_reload()).is_true()
	assert_bool(combat.is_reloading).is_false()
	assert_int(cancelled[0]).is_equal(1)
	assert_bool(combat.fire()).is_true()


func test_cancel_after_the_window_is_refused_and_the_reload_completes() -> void:
	combat.fire()
	assert_bool(combat.reload()).is_true()
	# Past the pinned window a cancel is refused: the reload still runs.
	combat.tick(Player.RELOAD_CANCEL_WINDOW + 0.1)
	assert_bool(combat.cancel_reload()).is_false()
	assert_bool(combat.is_reloading).is_true()
	# The reload runs to completion: the magazine refills, one round taken from the reserve.
	combat.tick(combat.weapon.reload_base)
	assert_bool(combat.is_reloading).is_false()
	assert_int(combat.rounds_in_mag).is_equal(combat.weapon.mag_size)
	assert_int(combat.reserve_ammo).is_equal(combat.weapon.reserve - 1)


func test_sprinting_cancels_a_reload_whatever_the_window_says() -> void:
	var cancelled := [0]
	combat.reload_cancelled.connect(func() -> void: cancelled[0] += 1)
	combat.fire()
	assert_bool(combat.reload()).is_true()
	# The sprint cancels the reload inside the window...
	movement.is_sprinting = true
	assert_bool(combat.is_reloading).is_false()
	assert_int(cancelled[0]).is_equal(1)
	# ...and outside it too: the sprint cancel is not bound by the window. Release the sprint
	# first -- firing is blocked while sprinting -- then reload and sprint again.
	movement.is_sprinting = false
	combat.fire()
	assert_bool(combat.reload()).is_true()
	combat.tick(Player.RELOAD_CANCEL_WINDOW + 0.1)
	movement.is_sprinting = true
	assert_bool(combat.is_reloading).is_false()
	assert_int(cancelled[0]).is_equal(2)


func test_a_reload_never_touches_the_spread_state() -> void:
	# Six shots carry the pinned burst spread: the first settled shot at 0, five past it at
	# 0.4 degrees each.
	for _shot in 6:
		combat.fire()
	var spread := combat.current_spread_deg()
	assert_float(spread).is_greater_equal(2.0)
	# A tactical reload and its cancel (no tick between: cancel lands inside the window at
	# elapsed zero) leave the accumulated burst alone -- R1.
	assert_bool(combat.reload()).is_true()
	assert_bool(combat.cancel_reload()).is_true()
	assert_float(combat.current_spread_deg()).is_equal_approx(spread, EPS)
	# And the burst is still a burst: the next shot is not a first shot, it adds the pinned
	# increment instead of flying the crosshair.
	assert_bool(combat.fire()).is_true()
	assert_float(combat.current_spread_deg()).is_equal_approx(spread + 0.4, EPS)
