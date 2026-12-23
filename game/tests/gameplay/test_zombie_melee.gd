# The zombie melee from docs/design/numbers.md: 50 damage at most once per 1.0 s within a
# 1.6 m reach and a 60° yaw cone, downed targets skipped. The plan's ruling (ledger F1) is
# that the cooldown is per zombie: one zombie never lands two hits inside its cooldown, while
# two zombies may each land one hit on the same frame — simultaneous flank hits are the
# reference behaviour, never serialized globally.
extends GdUnitTestSuite


# A stand-in player that reports itself downed, for the skip check.
class DownedTarget:
	extends Node3D

	func is_downed() -> bool:
		return true


const ARENA := "res://tests/fixtures/zombie_arena.tscn"
const ZOMBIE := "res://gameplay/zombie/zombie.tscn"

# The brief's closing budget: a walk-tier zombie covers a few metres well inside 12 s.
const TIME_BUDGET := 12.0
# The pinned melee values, verbatim from docs/design/numbers.md.
const DAMAGE := 50
const RANGE := 1.6
const COOLDOWN := 1.0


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


# The default-rotation zombie faces -Z; this stands it on the open floor east of the divider
# and puts a target inside the reach at yaw_degrees off that forward.
func _aimed_pair(arena: Node3D, yaw_degrees: float) -> Zombie:
	var zombie := await _zombie(arena, Vector3(5.0, 0.0, 0.0))
	var forward := -zombie.global_transform.basis.z
	var target := _target(
		arena,
		(
			zombie.global_position
			+ forward.rotated(Vector3.UP, deg_to_rad(yaw_degrees)) * (RANGE - 0.1)
		)
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	zombie.target = target
	return zombie


func test_a_zombie_closing_on_a_target_lands_a_fifty_damage_hit() -> void:
	var arena := await _arena()
	# The zombie at (5, 0, 4) faces its default -Z, straight at the target at (5, 0, 0) on the
	# open floor east of the divider, so the cone holds the whole way in; the hit lands once
	# the chase closes the 1.6 m reach.
	var zombie := await _zombie(arena, Vector3(5.0, 0.0, 4.0))
	var target := _target(arena, Vector3(5.0, 0.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	zombie.target = target
	var hits: Array[float] = []
	var sim_time := [0.0]
	var damages: Array[int] = []
	zombie.hit_landed.connect(
		func(_hit: Node3D, damage: int) -> void:
			hits.append(sim_time[0])
			damages.append(damage)
	)
	var elapsed := 0.0
	while hits.is_empty() and elapsed < TIME_BUDGET:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		sim_time[0] = elapsed
	assert_bool(not hits.is_empty()).is_true()
	# Every landed hit carries the pinned damage.
	for damage in damages:
		assert_int(damage).is_equal(DAMAGE)


func test_one_zombie_never_lands_two_hits_inside_the_one_second_cooldown() -> void:
	var arena := await _arena()
	# The zombie starts just outside the reach and walks in; it swings, waits out its 1.0 s
	# cooldown, and swings again. A lambda captures a plain array by value, so hits live there.
	var zombie := await _zombie(arena, Vector3(5.0, 0.0, 1.8))
	var target := _target(arena, Vector3(5.0, 0.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	zombie.target = target
	var hits: Array[float] = []
	var sim_time := [0.0]
	zombie.hit_landed.connect(func(_hit: Node3D, _damage: int) -> void: hits.append(sim_time[0]))
	var elapsed := 0.0
	while elapsed < 3.5:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		sim_time[0] = elapsed
	# The 0.2 m walk in plus three cooldown cycles fit the window; the gaps are the point.
	assert_bool(hits.size() >= 3).is_true()
	for index in range(1, hits.size()):
		# Frame quantisation allows a hair under a second, never a second hit inside the cooldown.
		assert_float(hits[index] - hits[index - 1]).is_greater(COOLDOWN - 0.05)


func test_a_target_just_outside_the_reach_fails_the_range_check() -> void:
	# Geometry is judged by can_attack() itself, off the tree: the chase would only walk the
	# zombie in, which is the closing test's business, not the range check's.
	var zombie: Zombie = auto_free(load(ZOMBIE).instantiate())
	var target: Node3D = auto_free(Node3D.new())
	target.position = Vector3(0.0, 0.0, -(RANGE + 0.1))
	zombie.target = target
	assert_bool(zombie.melee.can_attack()).is_false()


# The zombie's facing turn (issue #11) rotates it onto anything within its reach, so the cone
# geometry is judged synchronously by can_attack() at an explicit standoff — the pattern the
# range test uses, with the nodes through the tree, because a Node3D's global transform reads
# zero while it sits outside one. The pinned cone stays 60° full width: ±30° around the
# forward. No physics frame runs between the standoff and the check, so the turn never gets
# a step in.
func test_a_target_behind_outside_the_cone_fails_the_cone_check() -> void:
	var zombie: Zombie = auto_free(load(ZOMBIE).instantiate())
	add_child(zombie)
	var target: Node3D = auto_free(Node3D.new())
	# 120° yaw off the default -Z forward: inside the reach but well outside the cone.
	target.position = Vector3(0.0, 0.0, -(RANGE - 0.1)).rotated(Vector3.UP, deg_to_rad(120.0))
	add_child(target)
	zombie.target = target
	assert_bool(zombie.melee.can_attack()).is_false()


func test_a_target_inside_the_cone_but_past_the_half_angle_fails() -> void:
	var zombie: Zombie = auto_free(load(ZOMBIE).instantiate())
	add_child(zombie)
	# One target per angle: each node takes its standoff once, in the tree.
	var past: Node3D = auto_free(Node3D.new())
	# 45° off the forward: beyond the cone's 30° half-angle, so the 60° cone excludes it...
	past.position = Vector3(0.0, 0.0, -(RANGE - 0.1)).rotated(Vector3.UP, deg_to_rad(45.0))
	add_child(past)
	zombie.target = past
	assert_bool(zombie.melee.can_attack()).is_false()
	# ...while 20° off passes: the cone is exactly the pinned 60° full width.
	var inside: Node3D = auto_free(Node3D.new())
	inside.position = Vector3(0.0, 0.0, -(RANGE - 0.1)).rotated(Vector3.UP, deg_to_rad(20.0))
	add_child(inside)
	zombie.target = inside
	assert_bool(zombie.melee.can_attack()).is_true()


func test_a_downed_target_is_skipped() -> void:
	var arena := await _arena()
	var zombie := await _aimed_pair(arena, 0.0)
	# A plain Node3D has no is_downed(); a stand-in with the method reports downed and the
	# zombie must not swing at it.
	var downed: Node3D = auto_free(DownedTarget.new())
	downed.position = zombie.target.position
	zombie.target = downed
	var hits := [0]
	zombie.hit_landed.connect(func(_hit: Node3D, _damage: int) -> void: hits[0] += 1)
	for _frame in 10:
		await get_tree().physics_frame
	assert_int(hits[0]).is_zero()


func test_two_zombies_may_each_land_one_hit_on_the_same_frame() -> void:
	var arena := await _arena()
	# The ruling (ledger F1): the cooldown is per zombie. Both stand inside the reach and the
	# cone of their own forward, 0.8 m apart, and each lands one hit on the first frame.
	var first := await _zombie(arena, Vector3(4.6, 0.0, 1.4))
	var second := await _zombie(arena, Vector3(5.4, 0.0, 1.4))
	var target := _target(arena, Vector3(5.0, 0.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	first.setup(1, rng)
	second.setup(1, rng)
	first.target = target
	second.target = target
	var hits := {"first": 0, "second": 0}
	first.hit_landed.connect(func(_hit: Node3D, _damage: int) -> void: hits["first"] += 1)
	second.hit_landed.connect(func(_hit: Node3D, _damage: int) -> void: hits["second"] += 1)
	await get_tree().physics_frame
	assert_int(hits["first"]).is_equal(1)
	assert_int(hits["second"]).is_equal(1)
