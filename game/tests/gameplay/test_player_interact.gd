# Interact holds: the common 0.4 s and priced 0.5 s holds complete only after their hold, the
# priced confirm consults the injected points source and reports an insufficient cost as
# refused (no deduction, no partial state), damage mid-hold cancels, cancelling stops the
# hold, and movement input while a hold is running produces no velocity.
extends GdUnitTestSuite

const EPS := 0.001
## One physics tick at the pinned test rate.
const TICK := 1.0 / 60.0

var body: CharacterBody3D
var movement: PlayerMovement
var interact: PlayerInteract
## The points double: it records every consult it gets, and the balance the wired deduction
## (issue #8's job, simulated here) would move if a completion ever arrives.
var points_balance := 0
var points_consults: Array[int] = []
var completed: Array[String] = []
var completed_costs: Array[int] = []
var cancelled := [0]


func before_test() -> void:
	body = CharacterBody3D.new()
	add_child(body)
	# The engine indexes a new body on its next step; wait two frames before hand-driven steps
	# (kit `engines/godot/test-speed.md`).
	await get_tree().physics_frame
	await get_tree().physics_frame
	movement = PlayerMovement.new(body)
	interact = PlayerInteract.new(body, movement)
	points_consults.clear()
	completed.clear()
	completed_costs.clear()
	cancelled[0] = 0
	interact.interact_completed.connect(
		func(action: StringName, cost: int) -> void:
			completed.append(String(action))
			completed_costs.append(cost)
			# The deduction issue #8 wires: a completed priced action pays the cost.
			points_balance -= cost
	)
	interact.interact_cancelled.connect(func() -> void: cancelled[0] += 1)
	# The double: it can always answer whether the balance covers a cost.
	interact.points_source = func(cost: int) -> bool:
		points_consults.append(cost)
		return points_balance >= cost
	points_balance = 1000


func test_the_common_hold_completes_only_after_its_hold() -> void:
	interact.begin_interact(&"board_window", Player.INTERACT_HOLD_COMMON, 0)
	assert_bool(interact.is_interacting).is_true()
	# Just short of the 0.4 s hold: nothing has completed yet.
	interact.tick(Player.INTERACT_HOLD_COMMON - TICK)
	assert_bool(interact.is_interacting).is_true()
	assert_int(completed.size()).is_equal(0)
	# One more tick runs the hold out: the completion carries the action.
	interact.tick(TICK)
	assert_bool(interact.is_interacting).is_false()
	assert_int(completed.size()).is_equal(1)
	assert_str(completed[0]).is_equal("board_window")
	assert_int(cancelled[0]).is_equal(0)


func test_a_priced_interact_with_enough_points_completes_and_reports_the_cost() -> void:
	interact.begin_interact(&"open_door", Player.INTERACT_HOLD_PRICED, 750)
	interact.tick(Player.INTERACT_HOLD_PRICED)
	assert_int(completed.size()).is_equal(1)
	assert_str(completed[0]).is_equal("open_door")
	assert_int(completed_costs[0]).is_equal(750)
	# The source was consulted with the cost, and the wired deduction moved the balance.
	assert_int(points_consults.size()).is_equal(1)
	assert_int(points_consults[0]).is_equal(750)
	assert_int(points_balance).is_equal(250)


func test_a_priced_interact_with_insufficient_points_reports_the_cost_refused() -> void:
	points_balance = 100
	interact.begin_interact(&"buy_wall_weapon", Player.INTERACT_HOLD_PRICED, 750)
	# The hold runs to completion (the hold itself is never refused early)...
	interact.tick(Player.INTERACT_HOLD_PRICED)
	# ...but the insufficient cost is reported as refused: no completion (so no deduction),
	# the source was consulted with the cost, and the state is clean -- no partial state.
	assert_int(completed.size()).is_equal(0)
	assert_int(points_balance).is_equal(100)
	assert_int(points_consults.size()).is_equal(1)
	assert_int(points_consults[0]).is_equal(750)
	assert_int(cancelled[0]).is_equal(1)
	assert_bool(interact.is_interacting).is_false()


func test_the_revive_hold_uses_the_pinned_revive_duration() -> void:
	interact.begin_interact(&"revive", Player.INTERACT_HOLD_REVIVE, 0)
	interact.tick(Player.INTERACT_HOLD_REVIVE - TICK)
	assert_int(completed.size()).is_equal(0)
	interact.tick(TICK)
	assert_int(completed.size()).is_equal(1)
	assert_str(completed[0]).is_equal("revive")


func test_damage_mid_hold_cancels_the_interact() -> void:
	interact.begin_interact(&"revive", Player.INTERACT_HOLD_REVIVE, 0)
	interact.tick(0.5)
	interact.notify_damage()
	assert_int(cancelled[0]).is_equal(1)
	assert_bool(interact.is_interacting).is_false()
	assert_int(completed.size()).is_equal(0)
	# Ticking past the hold after the cancel completes nothing.
	interact.tick(Player.INTERACT_HOLD_REVIVE)
	assert_int(completed.size()).is_equal(0)
	assert_int(cancelled[0]).is_equal(1)


func test_cancelling_stops_the_hold_and_leaves_the_state_clean() -> void:
	interact.begin_interact(&"board_window", Player.INTERACT_HOLD_COMMON, 0)
	interact.tick(0.2)
	interact.cancel_interact()
	assert_int(cancelled[0]).is_equal(1)
	assert_bool(interact.is_interacting).is_false()
	# Cancelling with no hold running is a no-op.
	interact.cancel_interact()
	assert_int(cancelled[0]).is_equal(1)


func test_movement_input_while_held_produces_no_velocity() -> void:
	interact.begin_interact(&"open_door", Player.INTERACT_HOLD_PRICED, 750)
	movement.move_direction(Vector3(1, 0, 0), TICK)
	assert_vector(body.velocity).is_equal(Vector3.ZERO)
	# The movement resumes as soon as the hold ends.
	interact.tick(Player.INTERACT_HOLD_PRICED)
	movement.move_direction(Vector3(1, 0, 0), TICK)
	assert_vector(body.velocity).is_equal(Vector3(Player.WALK_SPEED, 0.0, 0.0))
