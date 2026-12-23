# The player's movement state: walking at the pinned walk speed, sprinting at the pinned sprint
# speed while the budget holds, the budget draining at 1.0/s and recharging at 1.0x after
# release, and the sprint transitions signalling exactly once each -- a budget that runs out
# mid-hold drops the player to the walk speed, never a stop.
extends GdUnitTestSuite

const EPS := 0.001
## One physics tick at the pinned test rate.
const TICK := 1.0 / 60.0

var body: CharacterBody3D
var movement: PlayerMovement


func before_test() -> void:
	body = CharacterBody3D.new()
	add_child(body)
	# The engine indexes a new body on its next step; wait two frames before hand-driven steps
	# (kit `engines/godot/test-speed.md`).
	await get_tree().physics_frame
	await get_tree().physics_frame
	movement = PlayerMovement.new(body)


func test_walking_moves_at_the_walk_speed_in_the_input_direction() -> void:
	movement.move_direction(Vector3(1, 0, 0), TICK)
	assert_float(movement.current_speed()).is_equal_approx(Player.WALK_SPEED, EPS)
	assert_vector(body.velocity).is_equal(Vector3(Player.WALK_SPEED, 0.0, 0.0))


func test_holding_sprint_reaches_the_sprint_speed() -> void:
	movement.is_sprinting = true
	movement.move_direction(Vector3(0, 0, -1), TICK)
	assert_float(movement.current_speed()).is_equal_approx(Player.SPRINT_SPEED, EPS)
	assert_vector(body.velocity).is_equal(Vector3(0.0, 0.0, -Player.SPRINT_SPEED))


func test_sprinting_drains_the_budget_and_drops_to_walk_at_zero() -> void:
	var ended_by_exhaustion: Array[bool] = []
	movement.sprint_ended.connect(
		func(by_exhaustion: bool) -> void: ended_by_exhaustion.append(by_exhaustion)
	)
	movement.is_sprinting = true
	# Ten half-second steps drain the 5.0 s budget at 1.0/s exactly.
	for _tick in 10:
		movement.move_direction(Vector3(1, 0, 0), 0.5)
	assert_float(movement.sprint_budget).is_equal_approx(0.0, EPS)
	# The sprint ended once, and by exhaustion (the hold is still on).
	assert_int(ended_by_exhaustion.size()).is_equal(1)
	assert_bool(ended_by_exhaustion[0]).is_true()
	# The budget is gone but the hold goes on: the player drops to the walk speed, never stops.
	movement.move_direction(Vector3(1, 0, 0), 0.5)
	assert_float(movement.current_speed()).is_equal_approx(Player.WALK_SPEED, EPS)
	assert_vector(body.velocity).is_equal(Vector3(Player.WALK_SPEED, 0.0, 0.0))
	# The sprint ended once, not again while the exhausted hold continues.
	assert_int(ended_by_exhaustion.size()).is_equal(1)


func test_releasing_sprint_recharges_the_budget_at_the_pinned_rate() -> void:
	movement.is_sprinting = true
	for _tick in 10:
		movement.move_direction(Vector3(1, 0, 0), 0.5)
	assert_float(movement.sprint_budget).is_equal_approx(0.0, EPS)
	movement.is_sprinting = false
	movement.move_direction(Vector3(1, 0, 0), 1.0)
	# Recharge is 1.0x the drain: one second of no hold returns one second of budget.
	assert_float(movement.sprint_budget).is_equal_approx(Player.SPRINT_RECHARGE_RATE, EPS)
	# The budget never overfills past the pinned maximum.
	for _tick in 10:
		movement.move_direction(Vector3(1, 0, 0), 1.0)
	assert_float(movement.sprint_budget).is_equal_approx(Player.SPRINT_BUDGET, EPS)


func test_sprint_signals_fire_once_per_transition() -> void:
	var started := [0]
	var ended := [0]
	var ended_by_exhaustion: Array[bool] = []
	var speeds := [0.0]
	movement.sprint_started.connect(func() -> void: started[0] += 1)
	movement.sprint_ended.connect(
		func(by_exhaustion: bool) -> void:
			ended[0] += 1
			ended_by_exhaustion.append(by_exhaustion)
	)
	movement.speed_changed.connect(func(new_speed: float) -> void: speeds[0] = new_speed)
	# Hold: the sprint starts once and the speed rises to the sprint speed.
	movement.is_sprinting = true
	assert_int(started[0]).is_equal(1)
	assert_int(ended[0]).is_equal(0)
	assert_float(speeds[0]).is_equal_approx(Player.SPRINT_SPEED, EPS)
	# Release with budget left: the sprint ends once, by release rather than exhaustion.
	movement.move_direction(Vector3(1, 0, 0), 0.5)
	movement.is_sprinting = false
	assert_int(ended[0]).is_equal(1)
	assert_bool(ended_by_exhaustion[0]).is_false()
	# Press again and run the budget out mid-hold: the sprint ends once more, by exhaustion.
	movement.is_sprinting = true
	for _tick in 10:
		movement.move_direction(Vector3(1, 0, 0), 0.5)
	assert_int(ended[0]).is_equal(2)
	assert_bool(ended_by_exhaustion[1]).is_true()
	assert_float(speeds[0]).is_equal_approx(Player.WALK_SPEED, EPS)
	movement.move_direction(Vector3(1, 0, 0), 0.5)
	assert_int(ended[0]).is_equal(2)
	# Release after the exhaustion: the sprint already ended, so nothing fires again.
	movement.is_sprinting = false
	assert_int(ended[0]).is_equal(2)
	# Pressing again with no budget left does not start the sprint.
	movement.is_sprinting = true
	assert_int(started[0]).is_equal(2)
	# Release, let the budget recharge, press again: the sprint starts once more.
	movement.is_sprinting = false
	for _tick in 5:
		movement.move_direction(Vector3(1, 0, 0), 1.0)
	movement.is_sprinting = true
	assert_int(started[0]).is_equal(3)
	assert_int(ended[0]).is_equal(2)


func test_the_weapon_move_factor_scales_the_speed() -> void:
	# The pistol default is full speed; a heavier class scales it down, sprint included.
	assert_float(movement.weapon_move_factor).is_equal_approx(1.0, EPS)
	movement.weapon_move_factor = 0.95
	movement.move_direction(Vector3(1, 0, 0), TICK)
	assert_float(movement.current_speed()).is_equal_approx(Player.WALK_SPEED * 0.95, EPS)
	movement.is_sprinting = true
	movement.move_direction(Vector3(1, 0, 0), TICK)
	assert_float(movement.current_speed()).is_equal_approx(Player.SPRINT_SPEED * 0.95, EPS)
