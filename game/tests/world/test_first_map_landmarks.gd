# The first map's landmarks and hidden routes: at least six Landmark nodes, every camp
# point can name its place by at least one landmark it can actually see, and every camp
# room hides one spawn route — a corridor whose approach to the camp the camp point
# cannot see into, so no camp is ever truly safe (docs/design/map.md, Landmarks and
# Doors and Spawns).
extends GdUnitTestSuite

const SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")

## The plan's count floor for the blockout (Task 5's Interfaces line). The same line also
## asked that every landmark be visible from two or more camp points; that clause is
## geometrically infeasible under the spec-mandated layout — four sealed campable rooms
## with one camp point each and one escape gap each, walls fixed — and the supervisor
## ruled it out on 2026-12-23. The operative contract is Step 1's: from every camp point,
## at least one landmark is visible. A later design task may add camp points or openings
## if the maintainer wants the stricter reading.
const MIN_LANDMARKS := 6
## A hidden route starts at the room's door mouth: the horde arrives through the priced
## door, so the route's first waypoint stands within this reach of the DoorMarker.
const MOUTH_TO_DOOR_M := 2.5
## A hidden route leads to its camp area: its last waypoint stands within this reach of
## the room's CampPoint — close enough to threaten the camp, far enough to stay a route.
const END_TO_CAMP_M := 8.0
## A hidden route ends where its camp area begins: its last waypoint stands at least this
## far from the CampPoint — the route threatens the camp, it does not stand in it.
const MIN_END_TO_CAMP_M := 2.0
## The reach past the mouth within which the route may be seen from the camp: the mouth
## approach sits in the door's own sightline (the arrival must read, map.md, Spawns), so
## hiddenness is asserted for every sample further than this from the mouth.
const MOUTH_SEEN_REACH_M := 4.0
## The polyline sampling step of a route, as the choke test samples its emergency route.
const ROUTE_SAMPLE_STEP_M := 0.25
## The perimeter sampling inset of a room's floor, as the structure test samples it.
const SAMPLE_INSET_M := 0.25

var _map: Node3D


func before_test() -> void:
	_map = auto_free(load(SCENE).instantiate() as Node3D)
	add_child(_map)
	await get_tree().process_frame


## The campable rooms, by the group the choke test pins: the hidden-route check is a camp
## room's contract (one route each), so a non-camp room landing under Rooms must not fail it.
func _camp_rooms() -> Array[Node]:
	var found: Array[Node] = []
	for node in _map.get_tree().get_nodes_in_group("CampRoom"):
		found.append(node)
	return found


func _room_floor(room: Node) -> AABB:
	for node in room.get_children():
		if node is MeshInstance3D and str(node.name).begins_with("Floor"):
			return MARKERS.world_aabb(node)
	return AABB()


## Every solid block in the map except the walkable floors: walls, arcs, the loop core,
## the choke stubs and the hidden-route baffles (the choke test's solid set). A Ring
## child counts as a floor segment only when its top face sits at floor level (issue
## #20's narrowing of the whole-Ring-subtree exclusion).
func _solid_aabbs() -> Array[AABB]:
	var found: Array[AABB] = []
	var ring := _map.get_node("Ring")
	for node in _map.find_children("*", "MeshInstance3D", true, false):
		if str(node.name).begins_with("Floor"):
			continue
		var aabb := MARKERS.world_aabb(node)
		if (node as Node).get_parent() == ring and MARKERS.is_floor_block(node):
			continue
		found.append(aabb)
	return found


## True when nothing solid stands between the two eye-height points: every block carries
## collision (proto_block's Body), so any hit on the way is an obstruction. The cast runs
## through the physics space, not the render space.
func _line_is_clear(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := _map.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


## Samples along the polyline through `points` at a fine step, endpoints included — the
## choke test's sampler.
func _sample_polyline(points: Array[Vector2]) -> Array[Vector2]:
	var samples: Array[Vector2] = []
	for i in range(points.size() - 1):
		var from: Vector2 = points[i]
		var to: Vector2 = points[i + 1]
		var steps := int(ceil(from.distance_to(to) / ROUTE_SAMPLE_STEP_M))
		for s in steps:
			samples.append(from.lerp(to, float(s) / float(steps)))
	if points.size() > 0:
		samples.append(points[points.size() - 1])
	return samples


func test_there_are_at_least_six_landmarks() -> void:
	var landmarks := MARKERS.landmarks(_map)
	assert_int(landmarks.size()).override_failure_message("too few landmarks").is_greater_equal(
		MIN_LANDMARKS
	)


func test_every_camp_point_sees_at_least_one_landmark() -> void:
	var camps := MARKERS.camp_points(_map)
	var landmarks := MARKERS.landmarks(_map)
	assert_int(camps.size()).is_greater(0)
	assert_int(landmarks.size()).is_greater(0)
	for found in camps:
		var camp := found as Node3D
		var visible := 0
		for landmark_found in landmarks:
			var landmark := landmark_found as Node3D
			var from := camp.global_position + Vector3(0.0, MARKERS.PLAYER_EYE_M, 0.0)
			var to := landmark.global_position + Vector3(0.0, MARKERS.PLAYER_EYE_M, 0.0)
			if _line_is_clear(from, to):
				visible += 1
		(
			assert_int(visible)
			. override_failure_message(
				str(camp.name) + " sees no landmark: every ray is obstructed"
			)
			. is_greater(0)
		)


## Every camp room carries one HiddenRoute: a walkable corridor from its door mouth
## whose approach to the camp the camp point cannot see, so a horde fed through the door
## reaches the camp area by a route no camp is ever truly safe against (map.md, Doors:
## "Geometry may hide one spawn route per area"). The mouth approach may sit in the
## door's sightline — the arrival reads — but every sample beyond the mouth reach is
## hidden from the camp point.
func test_every_camp_room_hides_one_spawn_route_from_its_camp_point() -> void:
	var solids := _solid_aabbs()
	for room in _camp_rooms():
		var label := str(room.name)
		var routes: Array[Node] = []
		for child in room.get_children():
			if str(child.name) == "HiddenRoute":
				routes.append(child)
		(
			assert_int(routes.size())
			. override_failure_message(
				label + " has " + str(routes.size()) + " hidden routes, want 1"
			)
			. is_equal(1)
		)
		if routes.size() != 1:
			continue
		var route := routes[0]
		var points: Array[Vector2] = []
		for waypoint in route.get_children():
			var p: Vector3 = waypoint.global_position
			points.append(Vector2(p.x, p.z))
		(
			assert_int(points.size())
			. override_failure_message(label + "'s route has no waypoints")
			. is_greater_equal(3)
		)
		if points.size() < 2:
			continue
		var floor_aabb := _room_floor(room)
		var camp_found: Node3D = null
		for camp in MARKERS.camp_points(room):
			camp_found = camp as Node3D
		(
			assert_object(camp_found)
			. override_failure_message(label + " has no camp point")
			. is_not_null()
		)
		var door_found: Node3D = null
		for door in MARKERS.door_markers(room):
			door_found = door as Node3D
		assert_object(door_found).override_failure_message(label + " has no door").is_not_null()
		if camp_found == null or door_found == null:
			continue
		var samples := _sample_polyline(points)
		var mouth := points[0]
		for sample in samples:
			# The route stays on the room's walkable floor and never inside a solid.
			(
				assert_bool(
					(
						sample.x >= floor_aabb.position.x + SAMPLE_INSET_M
						and sample.x <= floor_aabb.end.x - SAMPLE_INSET_M
						and sample.y >= floor_aabb.position.z + SAMPLE_INSET_M
						and sample.y <= floor_aabb.end.z - SAMPLE_INSET_M
					)
				)
				. override_failure_message(
					label + "'s route stands off its floor at " + str(sample)
				)
				. is_true()
			)
			for solid in solids:
				(
					assert_bool(
						not (
							sample.x > solid.position.x
							and sample.x < solid.end.x
							and sample.y > solid.position.z
							and sample.y < solid.end.z
						)
					)
					. override_failure_message(
						label + "'s route runs through a solid block at " + str(sample)
					)
					. is_true()
				)
		# The mouth is the door's: the horde arrives through the priced door.
		var door_point := Vector2(door_found.global_position.x, door_found.global_position.z)
		(
			assert_float(mouth.distance_to(door_point))
			. override_failure_message(
				(
					label
					+ "'s route mouth is "
					+ str(mouth.distance_to(door_point))
					+ " m from its door"
				)
			)
			. is_less_equal(MOUTH_TO_DOOR_M)
		)
		# The route ends near its camp: it leads to the camp area, not away from it, and
		# ends where the camp area begins rather than standing in the camp itself.
		var camp_point := Vector2(camp_found.global_position.x, camp_found.global_position.z)
		var end_distance := points[points.size() - 1].distance_to(camp_point)
		(
			assert_float(end_distance)
			. override_failure_message(
				label + "'s route ends " + str(end_distance) + " m from its camp point"
			)
			. is_between(MIN_END_TO_CAMP_M, END_TO_CAMP_M)
		)
		# Hiddenness: past the mouth reach, no sample is visible from the camp point's eye.
		for sample in samples:
			if mouth.distance_to(sample) <= MOUTH_SEEN_REACH_M:
				continue
			var from := Vector3(camp_point.x, MARKERS.PLAYER_EYE_M, camp_point.y)
			var to := Vector3(sample.x, MARKERS.PLAYER_EYE_M, sample.y)
			(
				assert_bool(not _line_is_clear(from, to))
				. override_failure_message(
					label + "'s camp sees its hidden route at " + str(sample)
				)
				. is_true()
			)
