# The spawn director's spawn-point rules (docs/design/map.md, Spawns): candidates are the
# DoorMarker-gated SpawnVolumes whose door is open, the player's zone is preferred, and a
# candidate inside the player's line of sight (view cone plus an unobstructed ray) or inside
# a camp loop is refused. The fixtures are built in code — a floor, a current camera, gated
# volumes, and the room/camp meshes the rules measure — and the director is driven by
# tick() with its _process stopped, so every spawn event is accounted for.
extends GdUnitTestSuite

const VOLUME_SCRIPT := "res://world/first_map/spawn_volume.gd"
const DOOR_SCRIPT := "res://world/first_map/door_marker.gd"
const CAMP_SCRIPT := "res://world/first_map/camp_point.gd"
## The camera's eye: the cone and the sight ray leave from here.
const EYE := Vector3(0.0, 1.6, 8.0)


func _root(with_floor := true) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	auto_free(root)
	if with_floor:
		var floor_body := StaticBody3D.new()
		floor_body.position = Vector3(0.0, -0.5, 0.0)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(40.0, 1.0, 40.0)
		shape.shape = box
		floor_body.add_child(shape)
		root.add_child(floor_body)
	return root


func _camera(root: Node3D, at: Vector3) -> Camera3D:
	var camera := Camera3D.new()
	camera.position = at
	camera.fov = 60.0
	camera.current = true
	root.add_child(camera)
	return camera


func _door(root: Node3D, door_name: String, opens_to: NodePath = NodePath()) -> Node3D:
	var door := Node3D.new()
	door.name = door_name
	door.set_script(load(DOOR_SCRIPT))
	if opens_to != NodePath():
		door.set(&"opens_to", opens_to)
	root.add_child(door)
	return door


func _volume(root: Node3D, volume_name: String, at: Vector3, gate: NodePath) -> Area3D:
	var volume := Area3D.new()
	volume.name = volume_name
	volume.set_script(load(VOLUME_SCRIPT))
	volume.position = at
	volume.set(&"gates_to", gate)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 4.0, 2.0)
	shape.shape = box
	volume.add_child(shape)
	root.add_child(volume)
	return volume


## A room: a mesh floor named `Floor` (what the camp and zone rules measure) under `root`.
func _room(root: Node3D, room_name: String, at: Vector3, size_xz: float) -> Node3D:
	var room := Node3D.new()
	room.name = room_name
	room.position = at
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "Floor"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size_xz, 1.0, size_xz)
	floor_mesh.mesh = mesh
	floor_mesh.position = Vector3(0.0, -0.5, 0.0)
	room.add_child(floor_mesh)
	root.add_child(room)
	return room


func _camp(room: Node3D, at: Vector3) -> Node3D:
	var camp := Node3D.new()
	camp.set_script(load(CAMP_SCRIPT))
	camp.position = at
	room.add_child(camp)
	return camp


func _player(root: Node3D, at: Vector3) -> Node3D:
	var player := Node3D.new()
	player.position = at
	root.add_child(player)
	return player


## A director over `root` with the player, driven by tick() alone.
func _director(root: Node3D, player: Node3D) -> SpawnDirector:
	var director := SpawnDirector.new()
	root.add_child(director)
	director.set_process(false)
	director.map_root = root
	director.player = player
	director.rng.seed = 20261223
	return director


func test_a_volume_in_the_view_cone_with_clear_sight_is_refused() -> void:
	var root := _root()
	_camera(root, EYE)
	var player := _player(root, EYE)
	var door := _door(root, "Door")
	# Volume A stands in front of the camera with nothing between: every sample of it is
	# in the cone with clear sight, so with A the only candidate the round cannot spawn.
	_volume(root, "VolumeA", Vector3(0.0, 2.0, -5.0), NodePath("../Door"))
	var director := _director(root, player)
	director.open_door(door)
	director.start_round(1)
	for _spawn in 4:
		director.tick(SpawnDirector.spawn_delay_for_round(1))
	assert_int(director.spawn_events.size()).is_equal(0)
	assert_int(director.alive_count).is_equal(0)
	# The pool holds: a refused point is not a spawn, and the round retries.
	assert_int(director.pool_remaining).is_equal(4)
	assert_int(director.spawn_refusals.size()).is_equal(4)
	for refusal in director.spawn_refusals:
		assert_str(str(refusal["reason"])).is_equal("view-cone")
		assert_str(str(refusal["volume"])).is_equal("VolumeA")


func test_a_volume_behind_the_camera_is_allowed_while_the_in_cone_one_is_refused() -> void:
	var root := _root()
	_camera(root, EYE)
	var player := _player(root, EYE)
	var door := _door(root, "Door")
	# Volume A stands in front of the camera with clear sight (always refused); volume B
	# stands behind the camera (always legal). Whatever the shuffle draws, every spawn
	# lands in B's footprint.
	var volume_b := _volume(root, "VolumeB", Vector3(0.0, 2.0, 12.0), NodePath("../Door"))
	_volume(root, "VolumeA", Vector3(0.0, 2.0, -5.0), NodePath("../Door"))
	var director := _director(root, player)
	director.open_door(door)
	director.start_round(1)
	for _spawn in 4:
		director.tick(SpawnDirector.spawn_delay_for_round(1))
	assert_int(director.spawn_events.size()).is_equal(4)
	for event in director.spawn_events:
		var position: Vector3 = event["position"]
		(
			assert_bool(position.z > volume_b.position.z - 2.0)
			. override_failure_message(str(position) + " landed in the in-cone volume's footprint")
			. is_true()
		)
		assert_str(str(event["volume"])).is_equal(str(volume_b.name))


func test_the_same_volume_is_allowed_once_a_wall_blocks_the_sight() -> void:
	var root := _root()
	_camera(root, EYE)
	var player := _player(root, EYE)
	# The wall stands between the camera and the only volume: the candidate is still in
	# the cone, but the ray is obstructed, so it is no longer line of sight — it may
	# spawn. The contrast with the refused run above is the rule: direction is not sight.
	var wall := StaticBody3D.new()
	wall.position = Vector3(0.0, 1.0, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 4.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	var door := _door(root, "Door")
	_volume(root, "VolumeA", Vector3(0.0, 2.0, -5.0), NodePath("../Door"))
	var director := _director(root, player)
	director.open_door(door)
	director.start_round(1)
	for _spawn in 4:
		director.tick(SpawnDirector.spawn_delay_for_round(1))
	assert_int(director.spawn_events.size()).is_equal(4)
	assert_int(director.spawn_refusals.size()).is_equal(0)
	for event in director.spawn_events:
		assert_str(str(event["volume"])).is_equal("VolumeA")


func test_a_volume_inside_a_camp_room_is_never_picked() -> void:
	var root := _root()
	_camera(root, Vector3(0.0, 1.6, -20.0))
	var player := _player(root, Vector3(0.0, 0.0, 0.0))
	var room := _room(root, "Room", Vector3.ZERO, 12.0)
	_camp(room, Vector3(2.0, 0.0, 2.0))
	var door := _door(root, "Door")
	# Volume C stands inside the camp room's footprint: with C the only candidate every
	# sample is refused as camp-loop, and the round cannot spawn.
	_volume(root, "VolumeC", Vector3(0.0, 2.0, 0.0), NodePath("../Door"))
	var director := _director(root, player)
	director.open_door(door)
	director.start_round(1)
	for _spawn in 4:
		director.tick(SpawnDirector.spawn_delay_for_round(1))
	assert_int(director.spawn_events.size()).is_equal(0)
	assert_int(director.pool_remaining).is_equal(4)
	assert_int(director.spawn_refusals.size()).is_equal(4)
	for refusal in director.spawn_refusals:
		assert_str(str(refusal["reason"])).is_equal("camp-loop")
		assert_str(str(refusal["volume"])).is_equal("VolumeC")


func test_a_clear_volume_still_spawns_beside_a_camp_room() -> void:
	var root := _root()
	_camera(root, Vector3(0.0, 1.6, -20.0))
	var player := _player(root, Vector3(0.0, 0.0, 0.0))
	var room := _room(root, "Room", Vector3.ZERO, 12.0)
	_camp(room, Vector3(2.0, 0.0, 2.0))
	var door := _door(root, "Door")
	# Volume C stands inside the camp room's footprint; volume D stands well clear of it.
	# Whatever the shuffle draws, no spawn lands inside the room and every spawn is D's.
	_volume(root, "VolumeC", Vector3(0.0, 2.0, 0.0), NodePath("../Door"))
	_volume(root, "VolumeD", Vector3(15.0, 2.0, 15.0), NodePath("../Door"))
	var director := _director(root, player)
	director.open_door(door)
	director.start_round(1)
	for _spawn in 4:
		director.tick(SpawnDirector.spawn_delay_for_round(1))
	assert_int(director.spawn_events.size()).is_equal(4)
	for event in director.spawn_events:
		var position: Vector3 = event["position"]
		var inside := absf(position.x) <= 6.0 and absf(position.z) <= 6.0
		(
			assert_bool(not inside)
			. override_failure_message(str(position) + " landed inside the camp loop")
			. is_true()
		)
		assert_str(str(event["volume"])).is_equal("VolumeD")


func test_a_volume_whose_door_is_not_open_is_never_picked() -> void:
	var root := _root()
	_camera(root, Vector3(0.0, 1.6, -20.0))
	var player := _player(root, Vector3(0.0, 0.0, 0.0))
	var door := _door(root, "Door")
	var shut_door := _door(root, "ShutDoor")
	_volume(root, "VolumeOpen", Vector3(0.0, 2.0, -8.0), NodePath("../Door"))
	_volume(root, "VolumeShut", Vector3(0.0, 2.0, 12.0), NodePath("../ShutDoor"))
	var director := _director(root, player)
	# Only the first door is open: the zone behind the shut door stays shut (#8 opens it).
	director.open_door(door)
	director.start_round(1)
	for _spawn in 4:
		director.tick(SpawnDirector.spawn_delay_for_round(1))
	assert_int(director.spawn_events.size()).is_equal(4)
	for event in director.spawn_events:
		assert_str(str(event["volume"])).is_equal("VolumeOpen")


func test_the_players_room_volumes_are_preferred_over_another_open_rooms() -> void:
	var root := _root()
	_camera(root, Vector3(0.0, 1.6, -20.0))
	var player := _player(root, Vector3(0.0, 0.0, 0.0))
	var room_a := _room(root, "RoomA", Vector3.ZERO, 10.0)
	var room_b := _room(root, "RoomB", Vector3(30.0, 0.0, 0.0), 10.0)
	var door_a := _door(root, "DoorA", room_a.get_path())
	var door_b := _door(root, "DoorB", room_b.get_path())
	_volume(root, "VolumeA", Vector3(0.0, 2.0, -8.0), NodePath("../DoorA"))
	_volume(root, "VolumeB", Vector3(30.0, 2.0, -8.0), NodePath("../DoorB"))
	var director := _director(root, player)
	director.open_door(door_a)
	director.open_door(door_b)
	director.start_round(1)
	for _spawn in 4:
		director.tick(SpawnDirector.spawn_delay_for_round(1))
	assert_int(director.spawn_events.size()).is_equal(4)
	# The player stands in RoomA: its volumes are the zone's, and the zone wins while it
	# holds candidates — every spawn lands in VolumeA's footprint.
	for event in director.spawn_events:
		assert_str(str(event["volume"])).is_equal("VolumeA")
		var position: Vector3 = event["position"]
		assert_bool(position.distance_to(Vector3(0.0, 0.0, -8.0)) < 3.0).is_true()


func test_a_refusal_streak_does_not_burst_the_cadence() -> void:
	var root := _root()
	var camera := _camera(root, EYE)
	var player := _player(root, EYE)
	var door := _door(root, "Door")
	# The single candidate stands in the cone with clear sight: every sample is refused
	# while the camera stares at it.
	_volume(root, "VolumeA", Vector3(0.0, 2.0, -5.0), NodePath("../Door"))
	var director := _director(root, player)
	director.open_door(door)
	# Round 10: 33 in the pool against the 24 cap — a debt left unclamped would dump the
	# cap's worth of spawns into the first legal tick.
	director.start_round(10)
	for _second in 60:
		director.tick(1.0)
	assert_int(director.spawn_events.size()).is_equal(0)
	assert_int(director.spawn_refusals.size()).is_greater(0)
	# The player looks away: the candidate leaves the cone, and the round resumes.
	camera.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	director.tick(1.0)
	# Exactly one spawn resumes — not the streak's worth of debt spent in one frame.
	assert_int(director.spawn_events.size()).is_equal(1)
	# The cadence re-arms: the next spawn waits out the round's delay.
	director.tick(SpawnDirector.spawn_delay_for_round(10))
	assert_int(director.spawn_events.size()).is_equal(2)
