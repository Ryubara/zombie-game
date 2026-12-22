# The zombie's stuck rule from docs/design/numbers.md: a zombie with no path progress — less
# than 0.1 m of position change over 5.0 s — toward a target outside the 1.6 m melee reach
# despawns and asks for a respawn; a zombie in melee range or one that keeps moving never
# triggers it. The rule is the recovery for a zombie wedged in geometry: it despawns cleanly,
# it never crashes and never leaves a half-applied attack behind.
extends GdUnitTestSuite

const ARENA := "res://tests/fixtures/zombie_arena.tscn"
const ZOMBIE := "res://gameplay/zombie/zombie.tscn"

# The pinned values, verbatim: the progress floor and the window of the stuck rule.
const STUCK_MIN_PROGRESS := 0.1
const STUCK_SECONDS := 5.0
# The chaser's budget: the corner-to-target chase of the movement suite arrives near 6.5 s;
# the extra window proves a zombie that arrived and stands still is not called stuck.
const CHASE_BUDGET := 12.0
# The walled-off budget: the wedge plus the 5.0 s window, with room for the walk to the wall.
const SEALED_BUDGET := 10.0


func _arena() -> Node3D:
	var arena: Node3D = auto_free(load(ARENA).instantiate())
	add_child(arena)
	# The arena bakes its navmesh in _ready; let the region reach the navigation map.
	for _frame in 3:
		await get_tree().physics_frame
	return arena


# The arena fixture with the divider line sealed end to end: a blocker from z = 3.8 to
# z = 9.8 closes the gap the fixture leaves at the north end, so the west and east halves of
# the floor hold no nav path between them. The blocker joins the arena before it enters the
# tree, so the bake parses it.
func _sealed_arena() -> Node3D:
	var arena: Node3D = load(ARENA).instantiate()
	var blocker := StaticBody3D.new()
	blocker.position = Vector3(0.0, 1.0, 6.8)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 2.0, 6.0)
	shape.shape = box
	blocker.add_child(shape)
	arena.add_child(blocker)
	auto_free(arena)
	add_child(arena)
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


func test_a_zombie_walled_off_without_a_nav_path_despawns_and_asks_for_a_respawn() -> void:
	var arena := await _sealed_arena()
	# The zombie west of the sealed divider and the target east of it: no path exists between
	# the halves, so the zombie walks into the wall and wedges. The watch must fire once it
	# has stood still for the window, inside the budget.
	var zombie := await _zombie(arena, Vector3(-5.0, 0.0, -5.0))
	var target := _target(arena, Vector3(5.0, 0.0, -5.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	zombie.target = target
	# A lambda captures a plain array by value, so the emissions live there. The wedge
	# position is captured at the emission: queue_free frees the body at the end of the frame,
	# so nothing may touch the instance afterwards.
	var respawns: Array = []
	var wedged_at := [Vector3.INF]
	zombie.respawn_requested.connect(
		func(spawned: Node) -> void:
			respawns.append(spawned)
			wedged_at[0] = spawned.global_position
	)
	var elapsed := 0.0
	while elapsed < SEALED_BUDGET and is_instance_valid(zombie):
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	# The wedge is the despawn, once: the body left the tree and the spawner is asked for
	# exactly one replacement.
	assert_bool(not is_instance_valid(zombie)).is_true()
	assert_int(respawns.size()).is_equal(1)
	assert_bool(respawns[0] == zombie).is_true()
	assert_float(elapsed).is_greater_equal(STUCK_SECONDS)
	# The zombie never got around: it stood on its own side of the divider when it despawned.
	assert_float(wedged_at[0].x).is_less(0.0)


func test_a_zombie_in_melee_range_of_its_target_never_triggers_the_stuck_rule() -> void:
	var arena := await _arena()
	# 1.3 m apart: inside the 1.6 m melee reach, so the watch stays off. The zombie closes
	# the last steps and then stands swinging; standing there is melee, never being stuck.
	var zombie := await _zombie(arena, Vector3(5.0, 0.0, 1.3))
	var target := _target(arena, Vector3(5.0, 0.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	zombie.target = target
	var respawns: Array = []
	zombie.respawn_requested.connect(func(spawned: Node) -> void: respawns.append(spawned))
	# Longer than the whole window plus the walk in: a rule that counted this as stuck would
	# have fired by now.
	var elapsed := 0.0
	while elapsed < STUCK_SECONDS + 3.0:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	assert_int(respawns.size()).is_zero()
	assert_bool(zombie.is_queued_for_deletion()).is_false()


func test_a_zombie_that_keeps_moving_never_triggers_the_stuck_rule() -> void:
	var arena := await _arena()
	# The corner-to-target chase of the movement suite: the zombie covers 15 m without ever
	# standing still for a window, arrives, and stands swinging. No moment of the run is the
	# stuck rule's.
	var zombie := await _zombie(arena, Vector3(-9.0, 0.0, -9.0))
	var target := _target(arena, Vector3(-9.0, 0.0, 6.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	zombie.setup(1, rng)
	zombie.target = target
	var respawns: Array = []
	zombie.respawn_requested.connect(func(spawned: Node) -> void: respawns.append(spawned))
	# The arrival flag is the evidence the zombie kept moving: it walked the whole way.
	var arrived := [false]
	zombie.arrived_at_target.connect(func() -> void: arrived[0] = true)
	var elapsed := 0.0
	while elapsed < CHASE_BUDGET:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	assert_bool(arrived[0]).is_true()
	assert_int(respawns.size()).is_zero()
	assert_bool(zombie.is_queued_for_deletion()).is_false()
