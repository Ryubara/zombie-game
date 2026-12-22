# The player's combat state: hip spread (the first settled shot is 0 degrees and every shot
# past it adds the pinned 0.4 degrees, recovering at 2.0 degrees per second while settled),
# firing blocked while sprinting, the 0.25 s sprint-out tax that makes shots count as moving
# after a sprint is RELEASED (exhaustion taxes nothing), and the deterministic recoil the
# weapon's array is read in order -- visual only, never altering the ray.
extends GdUnitTestSuite

const EPS := 0.001

var body: CharacterBody3D
var movement: PlayerMovement
var combat: PlayerCombat
var second_body: CharacterBody3D
var second_combat: PlayerCombat


func before_test() -> void:
	body = CharacterBody3D.new()
	add_child(body)
	second_body = CharacterBody3D.new()
	add_child(second_body)
	# The engine indexes new bodies on their next step; wait two frames before hand-driven
	# steps (kit `engines/godot/test-speed.md`).
	await get_tree().physics_frame
	await get_tree().physics_frame
	movement = PlayerMovement.new(body)
	combat = PlayerCombat.new(body, movement)
	second_combat = PlayerCombat.new(second_body, PlayerMovement.new(second_body))
	# The spread cone is seeded so a recorded run is deterministic (kit: seeded randomness).
	combat.rng.seed = 12345
	second_combat.rng.seed = 12345


func test_the_first_settled_shot_has_zero_spread_and_hits_the_crosshair() -> void:
	var rays: Array[Vector3] = []
	combat.shot_fired.connect(
		func(origin: Vector3, direction: Vector3) -> void: rays.append(direction)
	)
	assert_bool(combat.fire()).is_true()
	assert_float(combat.current_spread_deg()).is_equal(0.0)
	# The body looks down -Z: a zero-spread ray is exactly the crosshair direction.
	assert_vector(rays[0]).is_equal(Vector3(0.0, 0.0, -1.0))


func test_the_sixth_shot_of_a_burst_carries_at_least_two_degrees() -> void:
	for _shot in 6:
		assert_bool(combat.fire()).is_true()
	# The settled first shot is 0 degrees; the five shots past it each added the pinned 0.4.
	assert_float(combat.current_spread_deg()).is_greater_equal(2.0)


func test_spread_recovers_to_zero_after_one_second_settled() -> void:
	for _shot in 6:
		combat.fire()
	combat.tick(1.0)
	assert_float(combat.current_spread_deg()).is_equal_approx(0.0, EPS)
	# A fully recovered spread is a new burst: the next settled shot is a first shot again.
	assert_bool(combat.fire()).is_true()
	assert_float(combat.current_spread_deg()).is_equal_approx(0.0, EPS)


func test_fire_is_blocked_while_sprinting() -> void:
	var blocked := [0]
	combat.fire_blocked.connect(func() -> void: blocked[0] += 1)
	movement.is_sprinting = true
	assert_bool(combat.fire()).is_false()
	assert_int(blocked[0]).is_equal(1)
	# The sprint ends: firing is allowed again.
	movement.is_sprinting = false
	assert_bool(combat.fire()).is_true()
	assert_int(blocked[0]).is_equal(1)


func test_releasing_sprint_taxes_the_next_window_of_fire() -> void:
	movement.is_sprinting = true
	movement.move_direction(Vector3(1.0, 0.0, 0.0), 0.1)
	movement.is_sprinting = false
	# Stand still: from here only the tax, not movement, denies the first-shot contract.
	movement.move_direction(Vector3.ZERO, 0.1)
	assert_bool(combat.fire()).is_true()
	# Inside the 0.25 s window the shot counts as moving: it carries the pinned 0.4 degrees.
	assert_float(combat.current_spread_deg()).is_equal_approx(0.4, EPS)
	# The window passes (and the 0.4 recovers): the first-shot contract holds again.
	combat.tick(Player.SPRINT_OUT_TAX)
	assert_bool(combat.fire()).is_true()
	assert_float(combat.current_spread_deg()).is_equal_approx(0.0, EPS)


func test_sprint_exhaustion_does_not_tax_accuracy() -> void:
	movement.is_sprinting = true
	for _tick in 10:
		movement.move_direction(Vector3(1.0, 0.0, 0.0), 0.5)
	# The budget ran out mid-hold: sprint_ended(by_exhaustion := true) taxes nothing.
	movement.move_direction(Vector3.ZERO, 0.1)
	assert_bool(combat.fire()).is_true()
	assert_float(combat.current_spread_deg()).is_equal_approx(0.0, EPS)


func test_two_identical_bursts_read_the_recoil_array_in_order() -> void:
	var pattern: Array[Vector2] = [
		Vector2(0.3, 0.9),
		Vector2(-0.2, 0.6),
		Vector2(0.1, -0.4),
	]
	combat.weapon.recoil = pattern
	second_combat.weapon.recoil = pattern
	var first := _recoil_of_a_burst(combat, 5)
	var again := _recoil_of_a_burst(second_combat, 5)
	assert_int(first.size()).is_equal(again.size())
	for index in first.size():
		assert_vector(first[index]).is_equal(again[index])
	# The array is read in order and wraps: five shots over three entries.
	var expected: Array[Vector2] = [
		Vector2(0.3, 0.9),
		Vector2(-0.2, 0.6),
		Vector2(0.1, -0.4),
		Vector2(0.3, 0.9),
		Vector2(-0.2, 0.6),
	]
	assert_int(first.size()).is_equal(expected.size())
	for index in expected.size():
		assert_vector(first[index]).is_equal(expected[index])


## Fires `shots` times on `firing` and collects the recoil kicks the signal carried.
func _recoil_of_a_burst(firing: PlayerCombat, shots: int) -> Array[Vector2]:
	var kicks: Array[Vector2] = []
	firing.recoil.connect(func(offset: Vector2) -> void: kicks.append(offset))
	for _shot in shots:
		assert_bool(firing.fire()).is_true()
	return kicks
