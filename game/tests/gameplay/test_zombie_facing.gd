# The zombie's facing from issue #11's ruling: it turns to its travel direction while
# chasing, and once the target is within the 1.6 m melee reach it turns to the target, at
# the bounded rate ledgered in docs/superpowers/plans/2026-12-23-face-the-zombie.md
# (540 deg/s — a full 180° flip in 1/3 s). A zombie with no target keeps its facing, so the
# pinned 60° cone stays reachable in play without the body ever snapping.
extends GdUnitTestSuite

const ARENA := "res://tests/fixtures/zombie_arena.tscn"
const ZOMBIE := "res://gameplay/zombie/zombie.tscn"

# The ledgered turn rate, verbatim from the plan (the reference does not pin one).
const TURN_SPEED_DEGREES := 540.0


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


# The yaw angle in degrees between the zombie's flattened forward and a flattened direction.
func _yaw_off_degrees(zombie: Zombie, direction: Vector3) -> float:
	var forward: Vector3 = -zombie.global_transform.basis.z
	forward.y = 0.0
	var flat := direction
	flat.y = 0.0
	return rad_to_deg(acos(clampf(forward.dot(flat.normalized()), -1.0, 1.0)))


func test_a_chasing_zombie_turns_to_face_its_travel_direction() -> void:
	var arena := await _arena()
	# The zombie at (-9, -9) faces the default -Z; the target at (-9, 6) is 15 m straight
	# behind it, so the chase turns it a full 180° toward its +Z travel before it closes.
	var zombie := await _zombie(arena, Vector3(-9.0, 0.0, -9.0))
	var target := _target(arena, Vector3(-9.0, 0.0, 6.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	zombie.setup(1, rng)
	zombie.target = target
	# A second of chase is well past the 1/3 s flip and well short of the 15 m arrival.
	for _frame in 60:
		await get_tree().physics_frame
	assert_float(zombie.global_position.distance_to(target.global_position)).is_greater(1.0)
	assert_float(_yaw_off_degrees(zombie, target.global_position - zombie.global_position)).is_less(
		10.0
	)


func test_a_zombie_within_reach_turns_on_its_target_and_lands_the_hit() -> void:
	var arena := await _arena()
	# The ruling made concrete: the zombie stands 1.2 m from the target inside the reach but
	# faces away from it; it turns onto the target at the ledgered rate and the pinned cone
	# then admits the swing — melee is reachable in play, not just from the spawn forward.
	var zombie := await _zombie(arena, Vector3(5.0, 0.0, 1.2))
	zombie.rotation = Vector3(0.0, PI, 0.0)
	var target := _target(arena, Vector3(5.0, 0.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	zombie.target = target
	var hits := [0]
	zombie.hit_landed.connect(func(_hit: Node3D, _damage: int) -> void: hits[0] += 1)
	var elapsed := 0.0
	while hits[0] == 0 and elapsed < 3.0:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	assert_int(hits[0]).is_greater(0)
	# The 180° flip takes 1/3 s at the ledgered rate; the hit lands near it, never later
	# than the walk-in alone would need.
	assert_float(elapsed).is_less(1.5)


func test_the_turn_is_bounded_and_not_an_instant_snap() -> void:
	var arena := await _arena()
	# The zombie faces +Z, away from a target 6 m to its -Z: a snap would face it at once,
	# the ledgered 540 deg/s rate turns it about 9° per physics frame instead.
	var zombie := await _zombie(arena, Vector3(5.0, 0.0, 4.0))
	zombie.rotation = Vector3(0.0, PI, 0.0)
	var target := _target(arena, Vector3(5.0, 0.0, -2.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	zombie.target = target
	var to_target := target.global_position - zombie.global_position
	for _frame in 2:
		await get_tree().physics_frame
	# Two frames at 540 deg/s and 60 Hz turn about 18° of the 180° flip.
	assert_float(_yaw_off_degrees(zombie, to_target)).is_greater(120.0)
	# The full flip completes near the ledgered 1/3 s: not faster than the rate allows,
	# and not left hanging.
	var elapsed := 0.0
	while _yaw_off_degrees(zombie, to_target) > 5.0 and elapsed < 1.0:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	assert_float(elapsed).is_greater(0.25)
	assert_float(elapsed).is_less(0.6)
	assert_float(_yaw_off_degrees(zombie, to_target)).is_less(5.0)


func test_a_zombie_without_a_target_keeps_its_facing() -> void:
	var arena := await _arena()
	# A stationary zombie — setup but no target — has nothing to face: it neither walks nor
	# rotates, so whatever facing it spawned with is the facing it keeps.
	var zombie := await _zombie(arena, Vector3(5.0, 0.0, 0.0))
	zombie.rotation = Vector3(0.0, 0.7, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	var started_at := zombie.global_position
	for _frame in 30:
		await get_tree().physics_frame
	assert_float(zombie.rotation.y).is_between(0.6999, 0.7001)
	assert_float(zombie.global_position.distance_to(started_at)).is_less(0.001)
