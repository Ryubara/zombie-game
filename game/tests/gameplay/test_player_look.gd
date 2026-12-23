# The camera-look source of issue #12, carried through issue #28: standard mouse look -- yaw
# turns the Player body and the GLUED camera node together (the node is top-level, so the body's
# turn does not ride it on its own), pitch turns the camera node clamped at the pitch limit --
# and mouse motion feeds the same path through the pinned sensitivity. The view tests read the
# camera the viewport draws through, not the node values: the bug #28 fixed passed every node
# assertion while the view never turned. The degrees convention is x right, y down: the touch
# layer's own, so it can drive this path unchanged.
extends GdUnitTestSuite

const SCENE := "res://main.tscn"
const EPS := 0.001
## Idle frames the host needs to pick the player camera, and physics ticks after the last look:
## the follow target is a physics body, so the GLUED output is recomputed and copied onto the
## viewport's Camera3D on the host's physics ticks (kit docs: one current camera per viewport).
const SETTLE_FRAMES := 8
const VIEW_TICKS := 2


## Loads the main scene and returns its Player rig.
func _scene_player() -> Player:
	var runner := scene_runner(SCENE)
	await await_idle_frame()
	return runner.scene().get_node("Player")


func test_turning_right_yaws_the_body_and_turning_left_yaws_back() -> void:
	var player := await _scene_player()
	player.turn_look(Vector2(90.0, 0.0))
	# Right is negative around Y: the view turns clockwise seen from above.
	assert_float(player.rotation.y).is_equal_approx(-deg_to_rad(90.0), EPS)
	player.turn_look(Vector2(-90.0, 0.0))
	assert_float(player.rotation.y).is_equal_approx(0.0, EPS)


func test_the_pitch_clamps_at_the_limit_in_both_directions() -> void:
	var player := await _scene_player()
	var camera := player.player_camera
	# Mouse down (y positive) pitches the camera down to the clamp and no further.
	player.turn_look(Vector2(0.0, 200.0))
	assert_float(camera.rotation.x).is_equal_approx(-deg_to_rad(Player.PITCH_LIMIT_DEG), EPS)
	# Mouse up pitches back up through level to the opposite clamp.
	player.turn_look(Vector2(0.0, -400.0))
	assert_float(camera.rotation.x).is_equal_approx(deg_to_rad(Player.PITCH_LIMIT_DEG), EPS)


func test_mouse_motion_feeds_the_look_through_the_sensitivity() -> void:
	var player := await _scene_player()
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(100.0, 0.0)
	player._unhandled_input(motion)
	# 100 pixels at the pinned sensitivity: 20 degrees of yaw, right being negative.
	assert_float(player.rotation.y).is_equal_approx(
		-deg_to_rad(100.0 * Player.LOOK_SENSITIVITY_DEG_PER_PIX), EPS
	)


## Lets the host pick the player camera, then hands over the camera the viewport really looks
## through -- the engine's answer, never the pcam node: a view test that reads the rig's own
## values passes while the drawn view stays behind (issue #28).
func _settled_view(player: Player) -> Camera3D:
	for _frame in SETTLE_FRAMES:
		await await_idle_frame()
	for _tick in VIEW_TICKS:
		await get_tree().physics_frame
	return player.get_viewport().get_camera_3d()


func test_yaw_turns_the_view_the_viewport_draws_through() -> void:
	var player := await _scene_player()
	player.turn_look(Vector2(90.0, 0.0))
	var view := await _settled_view(player)
	assert_object(view).is_not_null()
	if view == null:
		return
	# The host drives the viewport's camera through the player camera, not the ViewCamera.
	var host := player.get_parent().get_node("Camera/PhantomCameraHost")
	assert_object(host.get_active_pcam()).is_same(player.player_camera)
	# The drawn yaw turns with the body: read about the up axis from where the basis points,
	# never from a rotation value (kit docs: reading a rotation). Right is negative.
	var basis := view.global_transform.basis
	assert_float(atan2(basis.z.x, basis.z.z)).is_equal_approx(-deg_to_rad(90.0), EPS)
	# The turn stays level: no pitch and no roll leaked into the view.
	assert_float(-basis.z.y).is_equal_approx(0.0, EPS)


func test_mouse_pitch_tilts_the_view_and_clamps_at_the_limit() -> void:
	var player := await _scene_player()
	# 225 pixels down at the pinned sensitivity: 45 degrees of pitch, mouse down being down.
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(0.0, 225.0)
	player._unhandled_input(motion)
	var view := await _settled_view(player)
	assert_object(view).is_not_null()
	if view == null:
		return
	# The drawn forward tips down by 45 degrees and still points along -Z.
	var forward := -view.global_transform.basis.z
	assert_float(forward.y).is_equal_approx(-sin(deg_to_rad(45.0)), EPS)
	assert_float(forward.x).is_equal_approx(0.0, EPS)
	assert_float(forward.z).is_equal_approx(-cos(deg_to_rad(45.0)), EPS)
	# A long drag down stops at the pinned clamp, in the drawn view too.
	player.turn_look(Vector2(0.0, 600.0))
	view = await _settled_view(player)
	assert_float(asin(-view.global_transform.basis.z.y)).is_equal_approx(
		-deg_to_rad(Player.PITCH_LIMIT_DEG), EPS
	)
