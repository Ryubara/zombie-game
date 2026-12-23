# Aiming down sights: the `is_aiming` flag the input layer holds; the same burst state reads a
# quarter of the hip spread while aiming (the pinned ADS spread factor), the move speed while
# aiming and walking drops to the pinned ADS move factor (2.4 m/s), and the rig camera's lens
# fov tweens between the pinned base fov and ADS fov over 0.15 s and back.
extends GdUnitTestSuite

const EPS := 0.001
## One physics tick at the pinned test rate.
const TICK := 1.0 / 60.0
## Idle frames the host needs to pick the player camera (see test_player_rig.gd).
const SETTLE_FRAMES := 8

var body: CharacterBody3D
var movement: PlayerMovement
var combat: PlayerCombat


func after_test() -> void:
	# The fov-tween test holds the aim action; a failed assert must not leak it into the suite.
	Input.action_release(&"aim")


## Waits for the player's fov tween in flight to finish. The tween advances by wall time, so a
## fixed frame count lands mid-tween at frame rates other than 60; waiting on the tween itself
## settles it at any rate (kit `engines/godot/test-speed.md`).
func _await_fov_tween(player: Player) -> void:
	while player.fov_tween != null and player.fov_tween.is_running():
		await await_idle_frame()


func before_test() -> void:
	body = CharacterBody3D.new()
	add_child(body)
	# The engine indexes a new body on its next step; wait two frames before hand-driven steps
	# (kit `engines/godot/test-speed.md`).
	await get_tree().physics_frame
	await get_tree().physics_frame
	movement = PlayerMovement.new(body)
	combat = PlayerCombat.new(body, movement)
	# The spread cone is seeded so a recorded run is deterministic (kit: seeded randomness).
	combat.rng.seed = 12345


func test_aiming_slows_walk_to_the_ads_move_factor() -> void:
	movement.is_aiming = true
	movement.move_direction(Vector3(1, 0, 0), TICK)
	# Aiming and walking measures the pinned 2.4 m/s: walk 4.0 x ADS move factor 0.6.
	assert_float(movement.current_speed()).is_equal_approx(2.4, EPS)
	assert_vector(body.velocity).is_equal(Vector3(2.4, 0.0, 0.0))
	# Releasing the aim restores the walk speed.
	movement.is_aiming = false
	movement.move_direction(Vector3(1, 0, 0), TICK)
	assert_float(movement.current_speed()).is_equal_approx(Player.WALK_SPEED, EPS)


func test_the_same_burst_reads_a_quarter_spread_while_aiming() -> void:
	for _shot in 6:
		combat.fire()
	var hip := combat.current_spread_deg()
	# The same state (the same accumulated burst) reads the pinned quarter while aiming.
	movement.is_aiming = true
	assert_float(combat.current_spread_deg()).is_equal_approx(hip * Player.ADS_SPREAD_FACTOR, EPS)
	# And the full hip spread again once the aim is released.
	movement.is_aiming = false
	assert_float(combat.current_spread_deg()).is_equal_approx(hip, EPS)


func test_a_burst_fired_while_aiming_tightens_to_a_quarter() -> void:
	movement.is_aiming = true
	for _shot in 6:
		assert_bool(combat.fire()).is_true()
	# The first settled shot is still zero; the five shots past it each add a pinned increment
	# at the quarter spread: 5 x 0.4 x 0.25.
	assert_float(combat.current_spread_deg()).is_equal_approx(0.5, EPS)


func test_the_camera_fov_tweens_to_ads_fov_and_back() -> void:
	var runner := scene_runner("res://main.tscn")
	for _frame in SETTLE_FRAMES:
		await await_idle_frame()
	var scene := runner.scene()
	var player := scene.get_node_or_null("Player") as Player
	assert_object(player).is_not_null()
	if player == null:
		return
	var camera := player.get_node_or_null("PlayerCamera") as PhantomCamera3D
	assert_object(camera).is_not_null()
	if camera == null:
		return
	var lens = camera.camera_3d_resource
	assert_object(lens).is_not_null()
	if lens == null:
		return
	# The rig's lens rests at the pinned base fov.
	assert_float(lens.fov).is_equal_approx(Player.BASE_FOV, EPS)
	# Holding the aim flags the player and tweens the lens to the pinned ADS fov over 0.15 s.
	# The wiring reads the aim action every physics step and owns the flag, so the test holds
	# the action rather than the setter (issue #12).
	Input.action_press(&"aim")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(player.is_aiming).is_true()
	assert_bool(player.movement.is_aiming).is_true()
	await _await_fov_tween(player)
	assert_float(lens.fov).is_equal_approx(Player.ADS_FOV, 0.01)
	# Releasing the aim tweens back to the base fov.
	Input.action_release(&"aim")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(player.is_aiming).is_false()
	assert_bool(player.movement.is_aiming).is_false()
	await _await_fov_tween(player)
	assert_float(lens.fov).is_equal_approx(Player.BASE_FOV, 0.01)
