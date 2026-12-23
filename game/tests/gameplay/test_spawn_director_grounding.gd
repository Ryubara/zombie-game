# The grounding proof for issue #29: a round run by the director on the REAL first_map
# must leave every spawned zombie on floor — the spawn volumes' aprons give the dead
# their floor (kit docs/engines/godot/crowds.md: a crowd off physics must be given its
# floor) — and at least one spawned zombie must path to a player standing in a room
# behind walls, which the straight-line fallback can never do: every line from the
# room's two spawn volumes to the player's stand crosses a solid wall segment, so only
# the baked navmesh (rooms + ring + aprons, baked by world/first_map/first_map.gd)
# gets anyone there. The test prints its counts for the session report.
#
# The stage: the player stands in the RoomNorthWest arena's middle, so the director's
# zone rule narrows the candidates to that room's two north volumes; a camera faces the
# room's interior, away from the volumes, so the view-cone rule refuses nothing and the
# round's spawns land on the first ticks.
extends GdUnitTestSuite

const MAP_SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")
## The player's stand: the RoomNorthWest arena's middle — behind the room's north wall
## and the arena's own wall ring, reachable only through the door gap.
const PLAYER_AT := Vector3(-12.0, 0.0, -12.0)
## The camera's eye: inside the room, facing its interior (+z), so no spawn volume sits
## in the view cone and no spawn is refused as line of sight.
const EYE := Vector3(-12.0, 1.6, -16.0)
## The camera's field of view, the project's pinned base fov.
const CAMERA_FOV := 60.0
## A point on the north-west spawn apron: the navmesh wait asks the map for it and fails
## when the region never reaches the map (kit navigation-in-tests.md: never wait a fixed
## number of frames for a mesh — poll the map's answer, bounded).
const APRON_POINT := Vector3(-18.0, 0.0, -34.0)
## The bounded wait for the region to reach the navigation map: the bake itself is
## synchronous in the scene's _ready; only the map's sync is async. 300 physics frames
## is far past the handful an idle machine needs.
const NAV_SETTLE_TICKS := 300
## The bounded grounding wait: the spawn point sits 0.5 m above the apron floor and
## gravity (9.8 m/s²) lands the body in ~0.32 s; 120 physics frames (2 s) is the bound.
const GROUNDING_TICKS := 120
## The chase budget in seconds: the path from the volumes to the stand runs ~23 m at the
## round-1 walk speed (2.4 m/s), ~10 s; 30 s is the bound with the detour's slack.
const CHASE_SECONDS := 30.0

var _map: Node3D


func before_test() -> void:
	_map = auto_free(load(MAP_SCENE).instantiate() as Node3D)
	add_child(_map)


## Every spawned zombie of a round on the real map stands on floor within the bounded
## ticks: the aprons under the spawn volumes catch the fall the void used to take.
func test_every_spawned_zombie_of_a_real_round_lands_on_floor() -> void:
	var zombies := await _run_a_round()
	var grounded_ticks := -1
	for tick in GROUNDING_TICKS:
		await get_tree().physics_frame
		var on_floor := 0
		for zombie in zombies:
			if zombie.is_on_floor():
				on_floor += 1
		if on_floor == zombies.size():
			grounded_ticks = tick
			break
	(
		assert_int(grounded_ticks)
		. override_failure_message(
			(
				(
					"no zombie stood on floor within %d ticks: the spawn aprons do not ground "
					+ "the dead (issue #29's void-fall)"
				)
				% GROUNDING_TICKS
			)
		)
		. is_greater_equal(0)
	)
	print(
		(
			"grounding_proof: all %d zombies on floor within %d ticks"
			% [zombies.size(), grounded_ticks + 1]
		)
	)


## At least one spawned zombie reaches the player standing behind the room's walls: the
## straight line from either north volume to the stand crosses a solid wall segment, so
## arrival is only possible on the baked navmesh's route through the door gap.
func test_a_spawned_zombie_paths_to_a_player_behind_the_rooms_walls() -> void:
	var zombies := await _run_a_round()
	var player := _map.get_node("PlayerStand") as Node3D
	var elapsed := 0.0
	var arrived := false
	while elapsed < CHASE_SECONDS and not arrived:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		for zombie in zombies:
			if (
				is_instance_valid(zombie)
				and (
					zombie.global_position.distance_to(player.global_position)
					<= Zombie.ARRIVE_DISTANCE
				)
			):
				arrived = true
				break
	(
		assert_bool(arrived)
		. override_failure_message(
			(
				(
					"no zombie reached the player behind the walls within %.0f s: the chase "
					+ "fell back to a straight line, so the map carries no pathing navmesh"
				)
				% CHASE_SECONDS
			)
		)
		. is_true()
	)
	print("pathing_proof: a spawned zombie reached the player behind the walls in %.1f s" % elapsed)


## Stages the map, the player, the camera and the director, waits for the baked region
## to reach the navigation map, runs round 1 to its four spawns and returns the field's
## zombies.
func _run_a_round() -> Array[Zombie]:
	# The scene settles into the tree; its script bakes the navmesh synchronously in
	# _ready, so the region exists before the first awaited frame.
	await get_tree().physics_frame
	await _wait_for_navmesh()
	var player := Node3D.new()
	player.name = "PlayerStand"
	player.position = PLAYER_AT
	_map.add_child(player)
	auto_free(player)
	var camera := Camera3D.new()
	camera.position = EYE
	camera.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	camera.fov = CAMERA_FOV
	camera.current = true
	_map.add_child(camera)
	auto_free(camera)
	var director := SpawnDirector.new()
	_map.add_child(director)
	# The test drives tick() itself; the node's own _process must not double-drive it.
	director.set_process(false)
	director.map_root = _map
	director.player = player
	director.rng.seed = 20261229
	# The economy opens every door; the zone rule narrows the candidates to the room
	# the player stands in.
	for door in MARKERS.door_markers(_map):
		director.open_door(door)
	director.start_round(1)
	var delay := SpawnDirector.spawn_delay_for_round(1)
	# Round 1 lands four spawns; with the camera facing away from the volumes no
	# candidate is refused, so the cap is slack, not a hope.
	var ticks := 0
	while director.spawn_events.size() < 4 and ticks < 40:
		director.tick(delay)
		ticks += 1
	assert_int(director.spawn_events.size()).is_equal(4)
	var zombies: Array[Zombie] = []
	for child in director.get_children():
		if child is Zombie:
			zombies.append(child)
	assert_int(zombies.size()).is_equal(4)
	return zombies


## Polls the navigation map for the north-west apron: the wait ends when the map answers
## a closest point on it, and fails with a message when the region never arrives — the
## map's own answer, never a fixed frame count (kit navigation-in-tests.md).
func _wait_for_navmesh() -> void:
	var map_rid := _map.get_world_3d().get_navigation_map()
	for _tick in NAV_SETTLE_TICKS:
		await get_tree().physics_frame
		var closest: Vector3 = NavigationServer3D.map_get_closest_point(map_rid, APRON_POINT)
		if closest.distance_to(APRON_POINT) < 1.0:
			return
	fail(
		(
			"the baked navmesh region never reached the navigation map within %d ticks"
			% NAV_SETTLE_TICKS
		)
	)
