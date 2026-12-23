# The camera-look source of issue #12: standard mouse look -- yaw turns the Player body (the
# GLUED camera rides it), pitch turns the PlayerCamera node itself, clamped at the pitch
# limit -- and mouse motion feeds the same path through the pinned sensitivity. The degrees
# convention is x right, y down: the touch layer's own, so it can drive this path unchanged.
extends GdUnitTestSuite

const SCENE := "res://main.tscn"
const EPS := 0.001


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
