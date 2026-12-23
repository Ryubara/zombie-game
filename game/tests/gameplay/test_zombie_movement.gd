# The zombie agent's chase from docs/design/numbers.md: a zombie from a corner reaches a target
# 15 m away within 12 s, two zombies 2 m apart never crowd into one cell, and a wall between
# zombie and target makes it path around to the target's side.
extends GdUnitTestSuite

const ARENA := "res://tests/fixtures/zombie_arena.tscn"
const ZOMBIE := "res://gameplay/zombie/zombie.tscn"

# The brief's budget: a corner-to-target chase of 15 m finishes within 12 simulated seconds.
const TIME_BUDGET := 12.0
# The brief's arrival radius: the zombie has arrived within 1.0 m of its target.
const ARRIVE_DISTANCE := 1.0
# Two capsule radii: the closest the two bodies may come before they share a cell.
const TWO_RADII := 0.7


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


# Runs the zombie until it arrives or the budget runs out; returns the seconds it took
# (TIME_BUDGET when it never arrived).
func _run_until_arrived(zombie: Zombie, target: Node3D) -> float:
	var elapsed := 0.0
	while elapsed < TIME_BUDGET:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		if zombie.global_position.distance_to(target.global_position) <= ARRIVE_DISTANCE:
			break
	return elapsed


func test_a_zombie_from_a_corner_reaches_a_target_fifteen_metres_away_within_twelve_seconds(
) -> void:
	var arena := await _arena()
	# The corner (-9, -9) and the target (-9, 6) are 15 m apart on the open west side of the
	# arena, so a walk-tier zombie has a straight 15 m path inside the 12 s budget.
	var zombie := await _zombie(arena, Vector3(-9.0, 0.0, -9.0))
	var target := _target(arena, Vector3(-9.0, 0.0, 6.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	zombie.setup(1, rng)
	zombie.target = target
	# A lambda captures a plain bool by value, so the flag lives in an array.
	var arrived := [false]
	zombie.arrived_at_target.connect(func() -> void: arrived[0] = true)
	var elapsed := await _run_until_arrived(zombie, target)
	assert_bool(arrived[0]).is_true()
	assert_float(elapsed).is_less(TIME_BUDGET)
	assert_float(zombie.global_position.distance_to(target.global_position)).is_less_equal(
		ARRIVE_DISTANCE
	)


func test_two_zombies_two_metres_apart_never_share_a_cell() -> void:
	var arena := await _arena()
	# The two start 2 m apart and chase the same target; the crowd's separation, not physics
	# bodies pushing, must keep them out of one cell.
	var first := await _zombie(arena, Vector3(-1.0, 0.0, 0.0))
	var second := await _zombie(arena, Vector3(1.0, 0.0, 0.0))
	var target := _target(arena, Vector3(7.0, 0.0, 7.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	first.setup(20, rng)
	second.setup(20, rng)
	first.target = target
	second.target = target
	# Separation is judged while both are still chasing: once one arrives it stops, and the
	# horde gathering on a target is the design's emergent clustering, not a failure.
	var closest := INF
	for _frame in int(TIME_BUDGET * 60.0):
		await get_tree().physics_frame
		var first_chasing := (
			first.global_position.distance_to(target.global_position) > ARRIVE_DISTANCE
		)
		var second_chasing := (
			second.global_position.distance_to(target.global_position) > ARRIVE_DISTANCE
		)
		if not (first_chasing and second_chasing):
			break
		closest = minf(closest, first.global_position.distance_to(second.global_position))
	assert_bool(closest < INF).is_true()
	assert_float(closest).is_greater_equal(TWO_RADII)


func test_a_wall_between_zombie_and_target_makes_it_path_around() -> void:
	var arena := await _arena()
	# The wall at x = 0 spans z -10 to 4; the zombie at (-6, -6) and the target at (6, -6)
	# cannot walk straight through it, so the path goes around through the gap at the north end
	# and the zombie ends on the target's side of the wall.
	var zombie := await _zombie(arena, Vector3(-6.0, 0.0, -6.0))
	var target := _target(arena, Vector3(6.0, 0.0, -6.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	zombie.setup(20, rng)
	zombie.target = target
	# A lambda captures a plain bool by value, so the flag lives in an array.
	var arrived := [false]
	zombie.arrived_at_target.connect(func() -> void: arrived[0] = true)
	await _run_until_arrived(zombie, target)
	assert_bool(arrived[0]).is_true()
	assert_float(zombie.global_position.x).is_greater(0.0)
