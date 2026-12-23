# The wiring layer of issue #12: the input actions exist in the project's input map and drive
# the controller's state setters -- the sprint hold assigned from input every frame (never
# read-modify-written while exhausted), fire and reload on press, interact to the common hold
# or the self-revive -- and the per-frame step runs the movement plus the three ticks on a
# clamped, non-negative delta. The issue's carries are pinned here: a reload started while
# already sprinting runs to completion, aim+sprint is 3.84 m/s, the crawl ignores the aim hold,
# and the fov tween retargets when the aim flips mid-flight.
extends GdUnitTestSuite

const SCENE := "res://main.tscn"
const EPS := 0.001
## The input actions the wiring reads; every one must exist in the project's input map.
const ACTIONS: Array[StringName] = [
	&"move_forward",
	&"move_back",
	&"move_left",
	&"move_right",
	&"sprint",
	&"aim",
	&"fire",
	&"reload",
	&"interact"
]
## Physics frames a simulated press is held for: `Input.action_press` from a test registers
## its just-pressed edge on the frame after the call, so a one-frame press is missed.
const PRESS_FRAMES := 2


func after_test() -> void:
	# The wiring reads these every physics step: no test may leak a held action into the next.
	for action in ACTIONS:
		Input.action_release(action)


## Loads the main scene and returns its Player rig.
func _scene_player() -> Player:
	var runner := scene_runner(SCENE)
	await await_idle_frame()
	return runner.scene().get_node("Player")


func test_the_controller_input_actions_exist() -> void:
	for action in ACTIONS:
		assert_bool(InputMap.has_action(action)).is_true()


func test_move_forward_walks_the_body_toward_its_forward() -> void:
	var player := await _scene_player()
	Input.action_press(&"move_forward")
	await get_tree().physics_frame
	await get_tree().physics_frame
	# No yaw, so the body's forward is -Z at the pinned walk speed.
	assert_float(player.velocity.z).is_equal_approx(-Player.WALK_SPEED, EPS)
	assert_float(player.velocity.x).is_equal_approx(0.0, EPS)
	Input.action_release(&"move_forward")


func test_the_sprint_hold_reaches_the_sprint_speed_and_releases_back() -> void:
	var player := await _scene_player()
	Input.action_press(&"sprint")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(player.movement.is_sprinting).is_true()
	assert_float(player.movement.current_speed()).is_equal_approx(Player.SPRINT_SPEED, EPS)
	Input.action_release(&"sprint")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(player.movement.is_sprinting).is_false()
	assert_float(player.movement.current_speed()).is_equal_approx(Player.WALK_SPEED, EPS)


func test_the_aim_hold_arms_the_ads_state() -> void:
	var player := await _scene_player()
	Input.action_press(&"aim")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(player.is_aiming).is_true()
	assert_bool(player.movement.is_aiming).is_true()
	Input.action_release(&"aim")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(player.is_aiming).is_false()


func test_a_held_fire_presses_fires_one_shot_not_a_burst() -> void:
	var player := await _scene_player()
	var shots: Array[Vector3] = []
	player.combat.shot_fired.connect(
		func(_origin: Vector3, direction: Vector3) -> void: shots.append(direction)
	)
	Input.action_press(&"fire")
	for _frame in 5:
		await get_tree().physics_frame
	Input.action_release(&"fire")
	await get_tree().physics_frame
	# Fire is edge-triggered (ruling R1: no fire rate is pinned): one press, one round.
	assert_int(shots.size()).is_equal(1)
	assert_int(player.combat.rounds_in_mag).is_equal(player.combat.weapon.mag_size - 1)


func test_a_reload_press_starts_and_a_second_press_cancels_inside_the_window() -> void:
	var player := await _scene_player()
	var cancelled := [0]
	player.combat.reload_cancelled.connect(func() -> void: cancelled[0] += 1)
	Input.action_press(&"reload")
	for _frame in PRESS_FRAMES:
		await get_tree().physics_frame
	Input.action_release(&"reload")
	assert_bool(player.combat.is_reloading).is_true()
	Input.action_press(&"reload")
	for _frame in PRESS_FRAMES:
		await get_tree().physics_frame
	Input.action_release(&"reload")
	# The second press lands inside the pinned cancel window: the reload is cancelled, not
	# restarted, and fire is restored at once.
	assert_bool(player.combat.is_reloading).is_false()
	assert_int(cancelled[0]).is_equal(1)


func test_the_exhausted_sprint_hold_never_round_trips_through_the_getter() -> void:
	var player := await _scene_player()
	var ended_by_exhaustion: Array[bool] = []
	player.movement.sprint_ended.connect(
		func(by_exhaustion: bool) -> void: ended_by_exhaustion.append(by_exhaustion)
	)
	# Spend the budget down to its last moments, then hold the sprint.
	player.movement.sprint_budget = 0.05
	Input.action_press(&"sprint")
	for _frame in 6:
		await get_tree().physics_frame
	# The budget ran out under the hold: the active sprint is over, the hold is not.
	assert_bool(player.movement.is_sprinting).is_false()
	assert_int(ended_by_exhaustion.size()).is_equal(1)
	assert_bool(ended_by_exhaustion[0]).is_true()
	# More frames of the held input: the wiring keeps assigning the hold from the action's
	# state, and the getter stays false. A read-modify-write of the getter would have
	# released the hold here.
	for _frame in 6:
		await get_tree().physics_frame
	assert_bool(player.movement.is_sprinting).is_false()
	assert_float(player.movement.sprint_budget).is_equal_approx(0.0, EPS)
	# Releasing the hold now starts the recharge -- proof the hold survived the exhaustion.
	Input.action_release(&"sprint")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_float(player.movement.sprint_budget).is_greater(0.0)


func test_a_reload_started_while_already_sprinting_runs_to_completion() -> void:
	var player := await _scene_player()
	var finished := [0]
	var cancelled := [0]
	player.combat.reload_finished.connect(func() -> void: finished[0] += 1)
	player.combat.reload_cancelled.connect(func() -> void: cancelled[0] += 1)
	# The sprint is active BEFORE the reload starts: the sprint-cancel path only fires on the
	# sprint transition (issue #12 carry (b)), so this reload must run to completion.
	Input.action_press(&"sprint")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(player.movement.is_sprinting).is_true()
	Input.action_press(&"reload")
	for _frame in PRESS_FRAMES:
		await get_tree().physics_frame
	Input.action_release(&"reload")
	assert_bool(player.combat.is_reloading).is_true()
	# Longer than the pistol's reload base: the reload completes under the held sprint.
	for _frame in 70:
		await get_tree().physics_frame
	assert_int(finished[0]).is_equal(1)
	assert_int(cancelled[0]).is_equal(0)
	assert_bool(player.combat.is_reloading).is_false()
	# The sprint hold is untouched by all of it.
	assert_bool(player.movement.is_sprinting).is_true()
	Input.action_release(&"sprint")


func test_aiming_while_sprinting_moves_at_the_composed_speed() -> void:
	var player := await _scene_player()
	Input.action_press(&"sprint")
	Input.action_press(&"aim")
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Issue #12 carry (c): walk 4.0 x sprint 1.6 x ADS move factor 0.6 = 3.84 m/s.
	assert_float(player.movement.current_speed()).is_equal_approx(3.84, EPS)
	Input.action_release(&"sprint")
	Input.action_release(&"aim")


func test_the_downed_crawl_ignores_the_aim_hold() -> void:
	var player := await _scene_player()
	player.health.damage(Player.MAX_HEALTH)
	assert_bool(player.health.is_downed).is_true()
	Input.action_press(&"aim")
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Issue #12 carry (c): the crawl speed stands whatever the aim hold says.
	assert_bool(player.movement.is_aiming).is_true()
	assert_float(player.movement.current_speed()).is_equal_approx(Player.CRAWL_SPEED, EPS)
	Input.action_release(&"aim")


func test_the_fov_tween_retargets_when_the_aim_flips_mid_flight() -> void:
	var player := await _scene_player()
	var lens = player.player_camera.camera_3d_resource
	# The aim hold drives the tween through the wiring (the input read owns the flag).
	Input.action_press(&"aim")
	for _frame in PRESS_FRAMES:
		await get_tree().physics_frame
	# Let the tween run until the lens has clearly left the base fov but not reached the ADS
	# fov: the interruption happens mid-flight.
	while lens.fov >= Player.BASE_FOV - 1.0:
		await await_idle_frame()
	assert_float(lens.fov).is_less(Player.BASE_FOV)
	assert_float(lens.fov).is_greater(Player.ADS_FOV)
	var first_tween := player.fov_tween
	Input.action_release(&"aim")
	for _frame in PRESS_FRAMES + 1:
		await get_tree().physics_frame
	# The interrupted tween is replaced, not run on.
	assert_object(player.fov_tween).is_not_same(first_tween)
	while player.fov_tween != null and player.fov_tween.is_running():
		await await_idle_frame()
	assert_float(lens.fov).is_equal_approx(Player.BASE_FOV, EPS)


func test_a_negative_step_delta_never_reaches_the_states() -> void:
	var player := await _scene_player()
	# A negative delta would grow the sprint budget (issue #12); the step clamps it away.
	player._step(-0.5)
	assert_float(player.movement.sprint_budget).is_equal_approx(Player.SPRINT_BUDGET, EPS)
	assert_float(player.health.health).is_equal_approx(Player.MAX_HEALTH, EPS)


func test_an_interact_press_downed_starts_the_self_revive_and_standing_starts_the_hold() -> void:
	var player := await _scene_player()
	# Standing: the press starts the common hold and blocks movement input while it runs.
	Input.action_press(&"interact")
	for _frame in PRESS_FRAMES:
		await get_tree().physics_frame
	Input.action_release(&"interact")
	assert_bool(player.interact.is_interacting).is_true()
	assert_bool(player.movement.move_blocked).is_true()
	for _frame in 30:
		await get_tree().physics_frame
	assert_bool(player.interact.is_interacting).is_false()
	assert_bool(player.movement.move_blocked).is_false()
	# Downed: the press starts the settled 3 s self-revive instead.
	player.health.damage(Player.MAX_HEALTH)
	Input.action_press(&"interact")
	for _frame in PRESS_FRAMES:
		await get_tree().physics_frame
	Input.action_release(&"interact")
	assert_bool(player.health.is_downed).is_true()
	# The hold runs: three seconds of ticks complete the revive.
	for _frame in 190:
		await get_tree().physics_frame
	assert_bool(player.health.is_downed).is_false()
	assert_float(player.health.health).is_equal_approx(Player.MAX_HEALTH, EPS)
