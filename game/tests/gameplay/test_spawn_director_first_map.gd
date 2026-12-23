# The headless proof the issue demands (Ryubara/zombie-game#7): a round run on the real
# first-map scene, the director logging every spawn event, and an independent re-check of
# each landed spawn — a spawn inside the player's view cone with an unobstructed ray would
# violate the map page's hard rule. The test prints the counts for the session report.
#
# The stage: the player stands in RoomNorthEast (the director's zone rule narrows the
# candidates to that room's two volumes), the current camera stands by the room's north
# door looking out over the ring — so the north volumes sit inside the view cone, and the
# door gap and the room walls decide which of their samples are line of sight.
extends GdUnitTestSuite

const MAP_SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")
## The camera's eye: inside RoomNorthEast, by the north door's choke, facing the ring —
## close enough that the door gap opens a visible slice over the north volumes.
const EYE := Vector3(12.0, 1.6, -21.0)
## The player's stand: the room's middle — the zone the director prefers.
const PLAYER_AT := Vector3(12.0, 0.0, -12.0)
## The camera's field of view, the project's pinned base fov.
const CAMERA_FOV := 60.0


func test_a_headless_round_logs_every_spawn_outside_the_view_cone() -> void:
	var map: Node3D = auto_free(load(MAP_SCENE).instantiate())
	add_child(map)
	# The scene settles into the tree before the director reads its markers.
	for _frame in 3:
		await get_tree().physics_frame
	var camera := Camera3D.new()
	camera.position = EYE
	camera.fov = CAMERA_FOV
	camera.current = true
	map.add_child(camera)
	var player := Node3D.new()
	player.position = PLAYER_AT
	map.add_child(player)
	var director := SpawnDirector.new()
	map.add_child(director)
	# The test drives tick() itself; the node's own _process must not double-drive it.
	director.set_process(false)
	director.map_root = map
	director.player = player
	director.rng.seed = 20261223
	director.log_spawns = true
	# The economy opens every door; the zone rule still narrows the candidates to the
	# room the player stands in.
	for door in MARKERS.door_markers(map):
		director.open_door(door)
	director.start_round(1)
	var delay := SpawnDirector.spawn_delay_for_round(1)
	# Drive the round's cadence: visible samples are refused and the tick retries, so the
	# loop runs until the round's four spawns land (the seeded draws need no more than a
	# handful of attempts; the cap keeps a stuck rule from spinning forever).
	var ticks := 0
	while director.spawn_events.size() < 4 and ticks < 40:
		director.tick(delay)
		ticks += 1
	# The round's count lands: four spawns, logged, from the zone's two volumes.
	assert_int(director.spawn_events.size()).is_equal(4)
	assert_int(director.alive_count).is_equal(4)
	var in_zone := 0
	for event in director.spawn_events:
		var volume := str(event["volume"])
		assert_that(["SpawnVolumeNorthEastA", "SpawnVolumeNorthEastB"]).contains(volume)
		in_zone += 1
	assert_int(in_zone).is_equal(4)
	# The independent re-check: no landed spawn sits inside the view cone with an
	# unobstructed ray — the map page's hard rule, judged by this test's own geometry.
	var violations := 0
	for event in director.spawn_events:
		if _spawns_in_line_of_sight(event["position"] as Vector3, camera):
			violations += 1
	(
		assert_int(violations)
		. override_failure_message(
			str(violations) + " spawn(s) landed inside the player's line of sight"
		)
		. is_equal(0)
	)
	# The cone rule fired on the real scene: the door-gap samples were refused as view-
	# cone candidates, and no camp loop ever claimed a volume outside the rooms.
	var view_cone_refusals := 0
	var camp_refusals := 0
	for refusal in director.spawn_refusals:
		match str(refusal["reason"]):
			"view-cone":
				view_cone_refusals += 1
			"camp-loop":
				camp_refusals += 1
	assert_int(view_cone_refusals).is_greater(0)
	assert_int(camp_refusals).is_equal(0)
	print(
		(
			(
				"spawn_proof: round 1 on the first map: %d spawn events, %d view-cone refusals, "
				% [director.spawn_events.size(), view_cone_refusals]
			)
			+ "%d camp-loop refusals, %d line-of-sight violations" % [camp_refusals, violations]
		)
	)
	for event in director.spawn_events:
		print("spawn_proof: spawn at %s from %s" % [event["position"], event["volume"]])


## The test's own line-of-sight judgment of a landed spawn: inside the camera's view cone
## (the wider of the two fov half-angles) AND an unobstructed world-layer ray. This is the
## proof's independent geometry — it shares no code with the director's rule.
func _spawns_in_line_of_sight(point: Vector3, camera: Camera3D) -> bool:
	var to_point := point - camera.global_position
	if to_point.length() < 0.05:
		return false
	var forward: Vector3 = -camera.global_transform.basis.z
	var angle := rad_to_deg(acos(clampf(forward.dot(to_point.normalized()), -1.0, 1.0)))
	var viewport := camera.get_viewport()
	var aspect := 1.0
	if viewport != null and viewport.size.y > 0.0:
		aspect = viewport.size.x / viewport.size.y
	var vertical := CAMERA_FOV / 2.0
	var horizontal := rad_to_deg(atan(tan(deg_to_rad(CAMERA_FOV) / 2.0) * aspect))
	if angle > maxf(vertical, horizontal):
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, point)
	query.collision_mask = 1  # the world layer: walls and floors, never characters or areas
	var hit: Dictionary = viewport.world_3d.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		# Nothing stands between: the point is line of sight.
		return true
	# A hit at the point itself grazes the target (the floor it stands on); a nearer hit
	# blocks the line.
	var hit_distance := Vector3(hit["position"]).distance_to(camera.global_position)
	return hit_distance >= point.distance_to(camera.global_position) - 0.05
