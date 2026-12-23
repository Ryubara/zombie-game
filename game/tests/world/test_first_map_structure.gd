# The first map's blockout structure: one closed exterior ring, rooms that open only
# through their priced door, their tagged emergency gap or their boarded window (the
# opening the dead enter through — the maintainer's session-9 ruling on #33), and the
# tagged markers the later systems read.
extends GdUnitTestSuite

const SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")

## The ring is at least 6 m wide everywhere (the plan's pinned value).
const MIN_RING_WIDTH_M := 6.0
## A ring-to-ring step must be wide enough for two bodies (P2's narrowest width).
const MIN_STEP_WIDTH_M := 2.0
## Door prices stay inside the band the economy allows: first doors 500-750, later doors up
## to 1,200 (docs/design/numbers.md and the plan's pinned values).
const DOOR_COST_MIN := 500
const DOOR_COST_MAX := 1200
## A door gap is 2 m wide; a perimeter sample open to the walk belongs to the nearest door
## gap, or to the room's tagged emergency gap (an EmergencyRoute waypoint), within this
## reach (the gap's half-width plus a sample step).
const DOOR_SAMPLE_REACH_M := 1.5
## How far past a door's centre the test looks for the ring floor a door opens onto.
const OUTSIDE_DOOR_M := 1.5
## The perimeter sampling grid of a room's wall line.
const SAMPLE_INSET_M := 0.25
const SAMPLE_STEP_M := 0.5

var _map: Node3D


func before_test() -> void:
	_map = auto_free(load(SCENE).instantiate() as Node3D)
	add_child(_map)
	await get_tree().process_frame


func _ring_segments() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node in _map.get_node("Ring").get_children():
		found.append(node)
	return found


func _rooms() -> Array[Node]:
	var found: Array[Node] = []
	for node in _map.get_node("Rooms").get_children():
		found.append(node)
	return found


## The campable rooms, by the group the choke test pins: the per-room behaviour checks
## (door, emergency gap) belong to camp rooms; a non-camp room landing under Rooms must
## not fail them. The walkable sets keep `_rooms()`: every room's floor is walkable space
## whether or not it is campable.
func _camp_rooms() -> Array[Node]:
	var found: Array[Node] = []
	for node in _map.get_tree().get_nodes_in_group("CampRoom"):
		found.append(node)
	return found


## The room's floor box. A room with no Floor* child fails the assertion here instead of
## returning an empty AABB of its own: a zero-sized box passes every intersection and
## containment check vacuously (the world_aabb sentinel class), so a walkable set built
## from one would prove nothing about that room.
func _room_floor(room: Node) -> AABB:
	for node in room.get_children():
		if node is MeshInstance3D and str(node.name).begins_with("Floor"):
			return MARKERS.world_aabb(node)
	(
		assert_object(null)
		. override_failure_message(str(room.name) + " has no floor of its own")
		. is_not_null()
	)
	return AABB()


func _room_walls(room: Node) -> Array[AABB]:
	var found: Array[AABB] = []
	for node in room.find_children("*", "MeshInstance3D", false, false):
		if str(node.name).begins_with("Wall"):
			found.append(MARKERS.world_aabb(node))
	return found


func _point_on_floor(point: Vector3, aabbs: Array[AABB]) -> bool:
	for aabb in aabbs:
		if (
			point.x >= aabb.position.x - 0.01
			and point.x <= aabb.end.x + 0.01
			and point.z >= aabb.position.z - 0.01
			and point.z <= aabb.end.z + 0.01
		):
			return true
	return false


func test_the_scene_loads_with_a_ring_and_four_rooms() -> void:
	assert_object(_map).is_not_null()
	assert_str(_map.name).is_equal("FirstMap")
	assert_int(_ring_segments().size()).is_greater_equal(4)
	assert_int(_rooms().size()).is_greater_equal(4)
	assert_int(_camp_rooms().size()).is_greater_equal(4)


func test_the_ring_is_one_closed_loop_wide_enough_to_run() -> void:
	var segments := _ring_segments()
	# Every segment is at least 6 m wide on its walkable footprint.
	for segment in segments:
		var aabb := MARKERS.world_aabb(segment)
		var width := minf(aabb.size.x, aabb.size.z)
		assert_float(width).override_failure_message(str(segment.name)).is_greater_equal(
			MIN_RING_WIDTH_M
		)
	# A graph walk from any segment returns to it, stepping only between touching segments
	# wide enough for two bodies, and never through a door.
	var doors := MARKERS.door_markers(_map)
	for start in segments:
		var seen: Array[Node3D] = []
		var current := start
		for _step in segments.size():
			seen.append(current)
			var next: Node3D = null
			var best := 0.0
			for other in segments:
				if other == current or (seen.has(other) and other != start):
					continue
				var overlap := _step_overlap(MARKERS.world_aabb(current), MARKERS.world_aabb(other))
				if overlap >= MIN_STEP_WIDTH_M and overlap > best:
					best = overlap
					next = other
			(
				assert_object(next)
				. override_failure_message("%s has no way on" % str(current.name))
				. is_not_null()
			)
			# The step between two ring segments never runs through a door.
			var contact := _step_contact_midpoint(
				MARKERS.world_aabb(current), MARKERS.world_aabb(next)
			)
			for door in doors:
				var door_point := (door as Node3D).global_position
				(
					assert_float(door_point.distance_to(contact))
					. override_failure_message(
						"%s steps through %s" % [str(current.name), str(door.name)]
					)
					. is_greater(MIN_RING_WIDTH_M)
				)
			current = next
		(
			assert_object(current)
			. override_failure_message("the walk from %s does not return to it" % str(start.name))
			. is_same(start)
		)
		assert_int(seen.size()).is_equal(segments.size())


## The width of the strip where two floor pieces touch: the overlap along the axis they meet
## on. Zero when they neither touch nor overlap.
func _step_overlap(a: AABB, b: AABB) -> float:
	var x_overlap := minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
	var z_overlap := minf(a.end.z, b.end.z) - maxf(a.position.z, b.position.z)
	if x_overlap >= -0.01 and z_overlap >= -0.01:
		return maxf(x_overlap, z_overlap)
	return 0.0


## The midpoint of the strip where two floor pieces touch.
func _step_contact_midpoint(a: AABB, b: AABB) -> Vector3:
	var x0 := maxf(a.position.x, b.position.x)
	var x1 := minf(a.end.x, b.end.x)
	var z0 := maxf(a.position.z, b.position.z)
	var z1 := minf(a.end.z, b.end.z)
	return Vector3((x0 + x1) * 0.5, 0.0, (z0 + z1) * 0.5)


func test_every_room_opens_only_through_a_priced_door_or_its_emergency_gap() -> void:
	var ring_aabbs: Array[AABB] = []
	for segment in _ring_segments():
		ring_aabbs.append(MARKERS.world_aabb(segment))
	for room in _camp_rooms():
		var room_floor := _room_floor(room)
		(
			assert_bool(room_floor.size != Vector3.ZERO)
			. override_failure_message(str(room.name) + " has no floor")
			. is_true()
		)
		var walls := _room_walls(room)
		assert_int(walls.size()).override_failure_message(str(room.name)).is_greater(0)
		var doors := MARKERS.door_markers(room)
		(
			assert_int(doors.size())
			. override_failure_message(str(room.name) + " has no door to the ring")
			. is_greater(0)
		)
		# The room's emergency-gap waypoints: the tagged second opening's approach.
		var escape_points: Array[Vector2] = []
		var route := room.get_node_or_null("EmergencyRoute")
		(
			assert_object(route)
			. override_failure_message(str(room.name) + " has no emergency route")
			. is_not_null()
		)
		for waypoint in route.get_children():
			var wp: Vector3 = (waypoint as Node3D).global_position
			escape_points.append(Vector2(wp.x, wp.z))
		# Sample the room's perimeter: every open sample belongs to a door gap, to the
		# room's boarded window (the opening the dead enter through — the maintainer's
		# session-9 ruling on #33), or to the room's tagged emergency gap, so the room is
		# reached only through one of the three.
		var windows := MARKERS.boarded_windows(_map)
		var open_samples := 0
		var edges := [
			[
				Vector2(
					room_floor.position.x + SAMPLE_INSET_M, room_floor.position.z + SAMPLE_INSET_M
				),
				Vector2(room_floor.end.x - SAMPLE_INSET_M, room_floor.position.z + SAMPLE_INSET_M),
			],
			[
				Vector2(room_floor.end.x - SAMPLE_INSET_M, room_floor.position.z + SAMPLE_INSET_M),
				Vector2(room_floor.end.x - SAMPLE_INSET_M, room_floor.end.z - SAMPLE_INSET_M),
			],
			[
				Vector2(room_floor.end.x - SAMPLE_INSET_M, room_floor.end.z - SAMPLE_INSET_M),
				Vector2(room_floor.position.x + SAMPLE_INSET_M, room_floor.end.z - SAMPLE_INSET_M),
			],
			[
				Vector2(room_floor.position.x + SAMPLE_INSET_M, room_floor.end.z - SAMPLE_INSET_M),
				Vector2(
					room_floor.position.x + SAMPLE_INSET_M, room_floor.position.z + SAMPLE_INSET_M
				),
			],
		]
		for edge in edges:
			var from: Vector2 = edge[0]
			var to: Vector2 = edge[1]
			var samples := int(ceil(from.distance_to(to) / SAMPLE_STEP_M))
			for i in samples + 1:
				var point: Vector2 = from.lerp(to, float(i) / float(samples))
				var covered := false
				for wall in walls:
					if (
						point.x >= wall.position.x - 0.01
						and point.x <= wall.end.x + 0.01
						and point.y >= wall.position.z - 0.01
						and point.y <= wall.end.z + 0.01
					):
						covered = true
						break
				if covered:
					continue
				open_samples += 1
				var nearest := INF
				for door in doors:
					var door_pos := (door as Node3D).global_position
					var door_point := Vector2(door_pos.x, door_pos.z)
					nearest = minf(nearest, door_point.distance_to(point))
				for escape_point in escape_points:
					nearest = minf(nearest, escape_point.distance_to(point))
				for window in windows:
					var window_pos := (window as Node3D).global_position
					nearest = minf(
						nearest, Vector2(window_pos.x, window_pos.z).distance_to(point)
					)
				(
					assert_float(nearest)
					. override_failure_message(
						(
							"%s has an open sample at %s with no door, boarded window or "
							+ "emergency gap near it"
							% [str(room.name), str(point)]
						)
					)
					. is_less_equal(DOOR_SAMPLE_REACH_M)
				)
		assert_int(open_samples).override_failure_message(str(room.name)).is_greater(0)
		# Every door opens onto walkable ring floor: a step past it lands on the ring.
		var room_centre := Vector2(
			room_floor.position.x + room_floor.size.x * 0.5,
			room_floor.position.z + room_floor.size.z * 0.5
		)
		for door in doors:
			var door_pos := (door as Node3D).global_position
			var door_point := Vector2(door_pos.x, door_pos.z)
			var outward := (door_point - room_centre).normalized()
			var outside := Vector3(
				door_point.x + outward.x * OUTSIDE_DOOR_M,
				0.0,
				door_point.y + outward.y * OUTSIDE_DOOR_M
			)
			(
				assert_bool(_point_on_floor(outside, ring_aabbs))
				. override_failure_message("%s does not open onto the ring" % str(door.name))
				. is_true()
			)


func test_every_door_is_priced_in_the_band_and_points_at_its_room() -> void:
	var doors := MARKERS.door_markers(_map)
	assert_int(doors.size()).is_greater_equal(4)
	var rooms := _rooms()
	for found in doors:
		var door := found as Node3D
		assert_int(door.get(&"cost")).override_failure_message(str(door.name)).is_between(
			DOOR_COST_MIN, DOOR_COST_MAX
		)
		var opens_to: Node = door.get_node_or_null(door.get(&"opens_to"))
		assert_object(opens_to).override_failure_message(str(door.name)).is_not_null()
		(
			assert_bool(rooms.has(opens_to))
			. override_failure_message(str(door.name) + " must open into a room")
			. is_true()
		)


func test_spawn_volumes_sit_outside_every_walkable_area() -> void:
	var walkable: Array[AABB] = []
	for segment in _ring_segments():
		walkable.append(MARKERS.world_aabb(segment))
	for room in _rooms():
		walkable.append(_room_floor(room))
		walkable.append_array(_room_walls(room))
	var doors := MARKERS.door_markers(_map)
	var windows := MARKERS.boarded_windows(_map)
	var volumes := MARKERS.spawn_volumes(_map)
	assert_int(volumes.size()).is_greater(0)
	for found in volumes:
		var volume := found as Node3D
		var aabb := MARKERS.world_aabb(volume)
		# A zero box means world_aabb could not measure this volume; it must never
		# intersect-check as "outside everything".
		(
			assert_bool(aabb.size != Vector3.ZERO)
			. override_failure_message(str(volume.name) + " has no measurable box")
			. is_true()
		)
		for floor_aabb in walkable:
			(
				assert_bool(not aabb.intersects(floor_aabb))
				. override_failure_message(str(volume.name) + " leaks into walkable space")
				. is_true()
			)
		var gates_to: Node = volume.get_node_or_null(volume.get(&"gates_to"))
		assert_object(gates_to).override_failure_message(str(volume.name)).is_not_null()
		(
			assert_bool(doors.has(gates_to) or windows.has(gates_to))
			. override_failure_message(str(volume.name) + " must be gated by a door or boarded window")
			. is_true()
		)


func test_world_aabb_fails_loudly_on_a_node_without_a_measurable_shape() -> void:
	# A bare node, and a collision node whose shape is not a box, both return the
	# zero-sized sentinel: callers can detect the failure instead of intersecting
	# against a silently empty box.
	var bare := Node3D.new()
	bare.name = "BareShapeless"
	add_child(bare)
	var bare_aabb := MARKERS.world_aabb(bare)
	assert_bool(bare_aabb.size == Vector3.ZERO).is_true()
	var capsule := CollisionShape3D.new()
	capsule.name = "CapsuleShape"
	capsule.shape = CapsuleShape3D.new()
	bare.add_child(capsule)
	var capsule_aabb := MARKERS.world_aabb(bare)
	assert_bool(capsule_aabb.size == Vector3.ZERO).is_true()
	# The sentinel is exactly the box that silently passes intersection tests: prove
	# the covering assertion catches it.
	var volume_box := AABB(Vector3(10.0, 0.0, 10.0), Vector3(2.0, 2.0, 2.0))
	assert_bool(bare_aabb.intersects(volume_box)).is_false()


func test_the_map_tags_its_landmarks_and_camp_points_on_walkable_floor() -> void:
	var walkable: Array[AABB] = []
	for segment in _ring_segments():
		walkable.append(MARKERS.world_aabb(segment))
	for room in _rooms():
		walkable.append(_room_floor(room))
	assert_int(MARKERS.landmarks(_map).size()).is_greater(0)
	var camps := MARKERS.camp_points(_map)
	assert_int(camps.size()).is_greater(0)
	for camp in camps:
		var point := (camp as Node3D).global_position
		(
			assert_bool(_point_on_floor(point, walkable))
			. override_failure_message(str(camp.name) + " stands off the walkable floor")
			. is_true()
		)
