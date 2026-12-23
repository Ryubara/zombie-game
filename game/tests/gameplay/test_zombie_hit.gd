# The zombie's hit reaction and death from docs/design/numbers.md: a landed hit chips the
# round-scaled health and emits hit_registered with the damage and whether the struck limb was
# the head (the convention: limb == &"head" flags a headshot); a hit staggers the zombie to 50%
# of its tier speed for 0.4 s while hits still register (no stun-lock); health at or below zero
# emits died once and the body is queued for free.
extends GdUnitTestSuite

const ARENA := "res://tests/fixtures/zombie_arena.tscn"
const ZOMBIE := "res://gameplay/zombie/zombie.tscn"

# The pinned values, verbatim: the melee damage and the stagger window and factor.
const DAMAGE := 50
const STAGGER_SECONDS := 0.4
const STAGGER_SPEED_FACTOR := 0.5
# The float slack for speed comparisons: frame-quantised sampling of an exactly-set velocity.
const SPEED_EPSILON := 0.001


func _arena() -> Node3D:
	var arena: Node3D = auto_free(load(ARENA).instantiate())
	add_child(arena)
	# The arena bakes its navmesh in _ready; let the region reach the navigation map.
	for _frame in 3:
		await get_tree().physics_frame
	return arena


func _zombie(arena: Node3D, at: Vector3) -> Zombie:
	var zombie: Zombie = auto_free(load(ZOMBIE).instantiate())
	arena.add_child(zombie)
	zombie.global_position = at
	for _frame in 2:
		await get_tree().physics_frame
	return zombie


func _target(arena: Node3D, at: Vector3) -> Node3D:
	var target := Node3D.new()
	target.position = at
	arena.add_child(target)
	auto_free(target)
	return target


func test_a_hit_reduces_health_and_emits_hit_registered() -> void:
	# The health is drawn from the round at setup: a round-1 zombie carries 150.
	var zombie: Zombie = auto_free(load(ZOMBIE).instantiate())
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	assert_int(zombie.health).is_equal(150)
	# A lambda captures a plain array by value, so the emissions live there.
	var emissions: Array = []
	zombie.hit_registered.connect(
		func(damage: int, headshot: bool) -> void: emissions.append([damage, headshot])
	)
	zombie.take_hit(DAMAGE, &"arm")
	assert_int(zombie.health).is_equal(100)
	assert_int(emissions.size()).is_equal(1)
	assert_int(emissions[0][0]).is_equal(DAMAGE)
	# The headshot convention: a limb other than the head is not a headshot.
	assert_bool(emissions[0][1]).is_false()
	zombie.take_hit(DAMAGE, &"head")
	assert_int(emissions.size()).is_equal(2)
	assert_int(emissions[1][0]).is_equal(DAMAGE)
	assert_bool(emissions[1][1]).is_true()
	assert_int(zombie.health).is_equal(50)


func test_two_hits_inside_the_stagger_window_both_register_and_the_zombie_moves_at_half_speed(
) -> void:
	var arena := await _arena()
	# The zombie walks south along the open floor east of the divider toward a target 8 m away,
	# far enough that the 0.4 s stagger window cannot end the chase.
	var zombie := await _zombie(arena, Vector3(5.0, 0.0, 8.0))
	var target := _target(arena, Vector3(5.0, 0.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	zombie.target = target
	var horizontal := func() -> float: return Vector2(zombie.velocity.x, zombie.velocity.z).length()
	var emissions := [0]
	zombie.hit_registered.connect(func(_damage: int, _headshot: bool) -> void: emissions[0] += 1)
	# Let the chase establish its path and reach the tier speed.
	for _frame in 30:
		await get_tree().physics_frame
	# The measured speed carries the path's slight y offsets, so the stagger is judged against
	# it rather than the raw tier speed: the halving is the claim, not the navmesh rounding.
	var moving: float = horizontal.call()
	assert_float(moving).is_greater(0.0)
	# The first hit staggers; the second lands one frame later, inside the window, and still
	# registers: the stagger slows the zombie, it never blocks a hit.
	zombie.take_hit(DAMAGE, &"arm")
	await get_tree().physics_frame
	zombie.take_hit(DAMAGE, &"arm")
	assert_int(emissions[0]).is_equal(2)
	assert_int(zombie.health).is_equal(150 - 2 * DAMAGE)
	# Inside the window the zombie still moves, at half its tier speed. Two frames of slack
	# keep the sampling inside the window despite frame quantisation.
	var stagger_frames := int(STAGGER_SECONDS / get_physics_process_delta_time()) - 2
	for _frame in stagger_frames:
		await get_tree().physics_frame
		assert_float(horizontal.call()).is_equal_approx(
			moving * STAGGER_SPEED_FACTOR, SPEED_EPSILON
		)


func test_a_round_one_zombie_dies_on_its_third_fifty_damage_hit_and_emits_died_once() -> void:
	var zombie: Zombie = auto_free(load(ZOMBIE).instantiate())
	add_child(zombie)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	var deaths := [0]
	zombie.died.connect(func() -> void: deaths[0] += 1)
	zombie.take_hit(DAMAGE, &"arm")
	zombie.take_hit(DAMAGE, &"leg")
	# The first two hits leave health above zero: no death yet.
	assert_int(deaths[0]).is_zero()
	assert_int(zombie.health).is_equal(50)
	zombie.take_hit(DAMAGE, &"head")
	assert_int(zombie.health).is_equal(0)
	assert_int(deaths[0]).is_equal(1)
	# A further hit on the body queued for free must not emit a second death.
	zombie.take_hit(DAMAGE, &"arm")
	assert_int(deaths[0]).is_equal(1)


func test_a_dead_zombie_is_queued_for_free() -> void:
	var zombie: Zombie = auto_free(load(ZOMBIE).instantiate())
	add_child(zombie)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	assert_bool(zombie.is_queued_for_deletion()).is_false()
	zombie.take_hit(150, &"head")
	assert_bool(zombie.is_queued_for_deletion()).is_true()
