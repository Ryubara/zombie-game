# The damage entry of issue #12: a Zombie joins the `zombies` group and the rig connects its
# landed swings -- a swing aimed at the player chips the player's health by the pinned melee
# damage, and the downed rig exposes `is_downed()` so the horde's targeting skips it (the
# settled design: downed players are ignored by zombie targeting).
extends GdUnitTestSuite

const SCENE := "res://main.tscn"
## One swing lands within the first physics frames (the melee cooldown starts at zero); the
## cap only keeps a broken wiring from hanging the suite.
const SWING_CAP := 10


## Adds a zombie inside the melee reach of the player, facing it, and returns the pair. The
## zombie's origin is its feet and the player's origin its hips, so the stand-off is measured
## origin-to-origin: 1.2 m out, the 0.9 m hip height keeps the pair inside the 1.6 m reach.
## The stand is spawn-relative (the main scene's ring-south spawn, coordinator ruling
## 2026-12-23): the zombie lands 1.2 m behind the rig wherever it spawns, on the ring's floor.
func _zombie_at_the_player(scene: Node) -> Array:
	var player := scene.get_node("Player") as Player
	var zombie := load("res://gameplay/zombie/zombie.tscn").instantiate() as Zombie
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	zombie.setup(1, rng)
	zombie.target = player
	zombie.global_position = player.global_position + Vector3(0.0, -0.9, 1.2)
	scene.add_child(zombie)
	return [player, zombie]


func test_a_zombie_swing_lands_on_the_player_it_targets() -> void:
	var runner := scene_runner(SCENE)
	await await_idle_frame()
	var pair := _zombie_at_the_player(runner.scene())
	var player := pair[0] as Player
	var zombie := pair[1] as Zombie
	var hits := [0]
	zombie.hit_landed.connect(func(_target: Node3D, _damage: int) -> void: hits[0] += 1)
	for _frame in SWING_CAP:
		await get_tree().physics_frame
		if hits[0] >= 1:
			break
	# The pinned 50 damage of one landed swing chipped the standing player.
	assert_int(hits[0]).is_greater(0)
	assert_float(player.health.health).is_equal_approx(
		Player.MAX_HEALTH - ZombieMelee.DAMAGE, 0.001
	)


func test_the_downed_player_takes_no_more_and_is_skipped_by_targeting() -> void:
	var runner := scene_runner(SCENE)
	await await_idle_frame()
	var pair := _zombie_at_the_player(runner.scene())
	var player := pair[0] as Player
	var zombie := pair[1] as Zombie
	var hits := [0]
	zombie.hit_landed.connect(func(_target: Node3D, _damage: int) -> void: hits[0] += 1)
	# Chip the player to its last 50 so the next swing downs it.
	player.health.damage(50.0)
	assert_bool(player.health.is_downed).is_false()
	for _frame in SWING_CAP:
		await get_tree().physics_frame
		if player.health.is_downed:
			break
	assert_bool(player.health.is_downed).is_true()
	assert_float(player.health.health).is_equal_approx(0.0, 0.001)
	var hits_at_down: int = hits[0]
	# The rig reports itself downed, so the horde's targeting skips it: no swing lands after
	# the down, and the health stays at zero.
	assert_bool(player.is_downed()).is_true()
	for _frame in 70:
		await get_tree().physics_frame
	assert_int(hits[0]).is_equal(hits_at_down)
	assert_float(player.health.health).is_equal_approx(0.0, 0.001)
