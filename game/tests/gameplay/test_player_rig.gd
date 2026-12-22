# The player rig: the main scene holds a Player CharacterBody3D with a capsule collision shape,
# and the PhantomCameraHost follows the player-attached PlayerCamera (priority above the
# ViewCamera) once the scene settles.
extends GdUnitTestSuite

const SCENE := "res://main.tscn"
## Idle frames the host needs to pick and tween to the active camera.
const SETTLE_FRAMES := 8


func test_the_player_is_a_character_body_with_a_capsule_shape() -> void:
	var runner := scene_runner(SCENE)
	await await_idle_frame()
	var scene := runner.scene()
	var player := scene.get_node_or_null("Player") as CharacterBody3D
	assert_object(player).is_not_null()
	if player == null:
		return
	var collision := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	assert_object(collision).is_not_null()
	if collision == null:
		return
	var capsule := collision.shape as CapsuleShape3D
	assert_object(capsule).is_not_null()
	if capsule == null:
		return
	assert_float(capsule.radius).is_equal_approx(0.4, 0.001)
	assert_float(capsule.height).is_equal_approx(1.8, 0.001)


func test_the_host_follows_the_player_camera_above_the_view_camera() -> void:
	var runner := scene_runner(SCENE)
	for _frame in SETTLE_FRAMES:
		await await_idle_frame()
	var scene := runner.scene()
	var player := scene.get_node_or_null("Player") as CharacterBody3D
	var player_camera := scene.get_node_or_null("Player/PlayerCamera") as PhantomCamera3D
	assert_object(player_camera).is_not_null()
	if player_camera == null or player == null:
		return
	# The camera rides with the player and out-raises the menu's ViewCamera.
	assert_object(player_camera.follow_target).is_same(player)
	var view := scene.get_node("ViewCamera") as PhantomCamera3D
	assert_int(player_camera.priority).is_greater(int(view.priority))
	assert_bool(player_camera.is_active()).is_true()
	var host: PhantomCameraHost = scene.get_node("Camera/PhantomCameraHost")
	assert_object(host.get_active_pcam()).is_same(player_camera)
