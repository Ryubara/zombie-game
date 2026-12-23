# The first map's chokes and second escapes: every campable room carries a priced door
# exit and a true physical second opening — a narrow escape gap in its side wall that
# the EmergencyRoute runs through, landing on the ring at a different point than the
# door — and every choke corridor is 2-3 zombies wide. A boarded window (the maintainer's
# session-9 ruling on #33: the dead enter where a window or board exists) is a third,
# spawn-side opening: it stands apart from the door, but it is not an escape gap.
extends GdUnitTestSuite

const SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")

## A choke is designed 2-3 zombies wide: 1.2-1.8 m clear (the plan's pinned values).
## The escape gap is held to the same band: narrow enough to read as the less
## comfortable exit, wide enough for the player (capsule radius 0.4, no crouch).
const CHOKE_WIDTH_MIN_M := 1.2
const CHOKE_WIDTH_MAX_M := 1.8
## The exported width must match the built gap between the corridor's wall runs.
const WIDTH_TOLERANCE_M := 0.05
## The two exits of a camp room must land at clearly different points: the escape
## gap's centre is at least this far from the room's door.
const MIN_EXIT_SEPARATION_M := 6.0
## The door gap is 2 m wide in a 1 m wall; the cell around a door marker stands for
## it. An escape route must never sample inside this cell.
const DOOR_GAP_HALF_WIDTH_M := 1.0
const DOOR_GAP_HALF_DEPTH_M := 0.5
## The perimeter sampling grid used to find a room's wall openings.
const SAMPLE_INSET_M := 0.25
## The step along a route's polyline when sampling it against walls and floor.
const ROUTE_SAMPLE_STEP_M := 0.25
## A route waypoint must stand near the escape gap it runs through.
const WAYPOINT_TO_GAP_M := 1.0

var _map: Node3D


func before_test() -> void:
	_map = auto_free(load(SCENE).instantiate() as Node3D)
	add_child(_map)
	await get_tree().process_frame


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


## Every solid block in the map: every mesh except the room floors and the ring's floor
## segments. Walls, arcs, the loop core and the choke stubs are all solid here. A Ring
## child counts as a floor segment only when its top face sits at floor level — anything
## else standing under Ring is solid, not a blind subtree exclusion (issue #20).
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


func _ring_aabbs() -> Array[AABB]:
	var found: Array[AABB] = []
	for node in _map.get_node("Ring").get_children():
		found.append(MARKERS.world_aabb(node))
	return found


## The room's EmergencyRoute waypoints in tree order — the authored route order — as 2D
## points.
func _route_points(room: Node) -> Array[Vector2]:
	var route: Node = room.get_node_or_null("EmergencyRoute")
	assert_object(route).is_not_null()
	# Tree order is the authored route order. No name sort: StringName comparison is
	# not lexicographic, and sorting by it scrambled the waypoint order.
	var points: Array[Vector2] = []
	for waypoint in route.get_children():
		var p: Vector3 = waypoint.global_position
		points.append(Vector2(p.x, p.z))
	return points


## Samples along the polyline through `points` at a fine step, endpoints included.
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


## The room's perimeter edges, inset from the floor, as [from, to] point pairs.
func _room_edges(room: Node) -> Array:
	var floor_aabb := _room_floor(room)
	return [
		[
			Vector2(floor_aabb.position.x + SAMPLE_INSET_M, floor_aabb.position.z + SAMPLE_INSET_M),
			Vector2(floor_aabb.end.x - SAMPLE_INSET_M, floor_aabb.position.z + SAMPLE_INSET_M),
		],
		[
			Vector2(floor_aabb.end.x - SAMPLE_INSET_M, floor_aabb.position.z + SAMPLE_INSET_M),
			Vector2(floor_aabb.end.x - SAMPLE_INSET_M, floor_aabb.end.z - SAMPLE_INSET_M),
		],
		[
			Vector2(floor_aabb.end.x - SAMPLE_INSET_M, floor_aabb.end.z - SAMPLE_INSET_M),
			Vector2(floor_aabb.position.x + SAMPLE_INSET_M, floor_aabb.end.z - SAMPLE_INSET_M),
		],
		[
			Vector2(floor_aabb.position.x + SAMPLE_INSET_M, floor_aabb.end.z - SAMPLE_INSET_M),
			Vector2(floor_aabb.position.x + SAMPLE_INSET_M, floor_aabb.position.z + SAMPLE_INSET_M),
		],
	]


func _point_in_aabb_xz(point: Vector2, aabb: AABB) -> bool:
	return (
		point.x >= aabb.position.x
		and point.x <= aabb.end.x
		and point.y >= aabb.position.z
		and point.y <= aabb.end.z
	)


func _point_strictly_in_aabb_xz(point: Vector2, aabb: AABB) -> bool:
	return (
		point.x > aabb.position.x
		and point.x < aabb.end.x
		and point.y > aabb.position.z
		and point.y < aabb.end.z
	)


## Every campable room is tagged with the `CampRoom` group, carries a DoorMarker exit
## and an `EmergencyRoute` with at least one waypoint. What the two exits are
## physically is asserted by the tests below, not by this one.
func test_every_camp_room_is_tagged_and_carries_a_door_and_an_emergency_route() -> void:
	var camp_rooms := _camp_rooms()
	assert_int(camp_rooms.size()).is_greater_equal(4)
	for room in camp_rooms:
		(
			assert_int(MARKERS.door_markers(room).size())
			. override_failure_message(str(room.name) + " has no door exit")
			. is_greater(0)
		)
		var route := room.get_node_or_null("EmergencyRoute")
		(
			assert_object(route)
			. override_failure_message(str(room.name) + " has no emergency route")
			. is_not_null()
		)
		(
			assert_int(route.get_child_count())
			. override_failure_message(str(room.name) + "'s emergency route has no waypoints")
			. is_greater(0)
		)


## Every CampRoom tag lands on a room of the map: the group names exactly the four rooms.
func test_the_camp_room_tags_are_the_four_rooms() -> void:
	var tagged: Array[String] = []
	for found in _map.get_tree().get_nodes_in_group("CampRoom"):
		tagged.append(str((found as Node).get_parent().name) + "/" + str((found as Node).name))
	tagged.sort()
	(
		assert_array(tagged)
		. is_equal(
			[
				"Rooms/RoomNorthEast",
				"Rooms/RoomNorthWest",
				"Rooms/RoomSouthEast",
				"Rooms/RoomSouthWest",
			]
		)
	)


## The solid set's narrowing (issue #20): a Ring child counts as a floor segment only at
## floor level. A stub standing under Ring above the floor is solid — the set no longer
## excludes the whole Ring subtree blindly when Ring gains children.
func test_a_ring_child_above_floor_level_is_a_solid() -> void:
	var solid_count := _solid_aabbs().size()
	var ring := _map.get_node("Ring")
	var stub := MeshInstance3D.new()
	stub.name = "RingStubTest"
	var box := BoxMesh.new()
	box.size = Vector3(2.0, 4.0, 2.0)
	stub.mesh = box
	ring.add_child(stub)
	stub.position = Vector3(0.0, 2.0, 0.0)
	var stub_aabb := MARKERS.world_aabb(stub)
	assert_float(stub_aabb.end.y).is_greater(MARKERS.FLOOR_TOP_TOLERANCE_M)
	(
		assert_int(_solid_aabbs().size())
		. override_failure_message("the stub did not enter the solid set")
		. is_equal(solid_count + 1)
	)
	assert_bool(_solid_aabbs().has(stub_aabb)).is_true()


## Every choke corridor node exports its clear width, the export sits inside the pinned
## 1.2-1.8 m band, and the built geometry backs it: the corridor's two child wall runs
## stand exactly that far apart, inner face to inner face.
func test_every_choke_corridor_measures_in_the_two_to_three_zombie_band() -> void:
	var chokes: Array[Node] = []
	var every: Array[Node] = [_map]
	every.append_array(_map.find_children("*", "Node", true, false))
	for node in every:
		if node.is_in_group("ChokeCorridor"):
			chokes.append(node)
	assert_int(chokes.size()).is_greater_equal(4)
	for choke in chokes:
		var label := str(choke.get_parent().name) + "/" + str(choke.name)
		assert_bool(choke.has_meta("clear_width_m")).override_failure_message(label).is_true()
		var exported: float = float(choke.get_meta("clear_width_m"))
		assert_float(exported).override_failure_message(label).is_between(
			CHOKE_WIDTH_MIN_M, CHOKE_WIDTH_MAX_M
		)
		var walls: Array[AABB] = []
		for child in choke.get_children():
			if child is MeshInstance3D:
				walls.append(MARKERS.world_aabb(child))
		assert_int(walls.size()).override_failure_message(label).is_equal(2)
		if walls.size() != 2:
			continue
		# The two runs face each other across the passage: their inner faces bound the clear
		# width along the corridor's cross axis (the axis both runs are thin on).
		var first := walls[0]
		var second := walls[1]
		var gap := 0.0
		if first.size.x < first.size.z:
			gap = maxf(first.position.x, second.position.x) - minf(first.end.x, second.end.x)
		else:
			gap = maxf(first.position.z, second.position.z) - minf(first.end.z, second.end.z)
		(
			assert_bool(absf(gap - exported) <= WIDTH_TOLERANCE_M)
			. override_failure_message(
				"%s measures %.2f m clear, exports %.2f m" % [label, gap, exported]
			)
			. is_true()
		)
		assert_float(gap).override_failure_message(label).is_between(
			CHOKE_WIDTH_MIN_M, CHOKE_WIDTH_MAX_M
		)


## Each camp room's side wall carries exactly one physical opening besides its door
## gap and its boarded window: the intervals the room's wall blocks leave along each
## perimeter edge line. Every opening but the door gap and the window opening is the
## escape gap: exactly one per room, 1.2-1.8 m wide (the pinned choke band, and walkable
## for the 0.8 m capsule), at least 6 m from the door, and matching the width the
## EmergencyRoute exports.
func test_each_camp_room_wall_carries_one_narrow_escape_gap_apart_from_its_door() -> void:
	var solids := _solid_aabbs()
	for room in _camp_rooms():
		var label := str(room.name)
		var floor_aabb := _room_floor(room)
		(
			assert_bool(floor_aabb.size != Vector3.ZERO)
			. override_failure_message(label + " has no measurable floor")
			. is_true()
		)
		var door_positions: Array[Vector2] = []
		for door in MARKERS.door_markers(room):
			var dp: Vector3 = (door as Node3D).global_position
			door_positions.append(Vector2(dp.x, dp.z))
		assert_int(door_positions.size()).is_greater(0)
		# The room's boarded windows: the window gap stands as wide as a door gap (2 m),
		# so a window's marker stands for its opening the same way a door marker stands
		# for its gap.
		var window_positions: Array[Vector2] = []
		for window in MARKERS.boarded_windows(room):
			var wp: Vector3 = (window as Node3D).global_position
			window_positions.append(Vector2(wp.x, wp.z))
		var escape_gaps := 0
		for edge in _room_edges(room):
			var from: Vector2 = edge[0]
			var to: Vector2 = edge[1]
			# The edge runs along one axis; walls whose footprint spans the edge's
			# fixed coordinate cover intervals along the running axis.
			var along_x := absf(to.x - from.x) > absf(to.y - from.y)
			var fixed := from.y if along_x else from.x
			var lo := minf(from.x, to.x) if along_x else minf(from.y, to.y)
			var hi := maxf(from.x, to.x) if along_x else maxf(from.y, to.y)
			var intervals: Array[Array] = []
			for solid in solids:
				# A wall covers the edge when its footprint spans the edge's fixed
				# coordinate; the covered run is its extent along the running axis.
				var band_lo: float = solid.position.z if along_x else solid.position.x
				var band_hi: float = solid.end.z if along_x else solid.end.x
				if fixed < band_lo or fixed > band_hi:
					continue
				var run_lo: float = solid.position.x if along_x else solid.position.z
				var run_hi: float = solid.end.x if along_x else solid.end.z
				run_lo = maxf(run_lo, lo)
				run_hi = minf(run_hi, hi)
				if run_hi > run_lo:
					intervals.append([run_lo, run_hi])
			intervals.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			var merged: Array[Array] = []
			for interval in intervals:
				if merged.size() > 0 and interval[0] <= merged[merged.size() - 1][1] + 0.01:
					merged[merged.size() - 1][1] = maxf(merged[merged.size() - 1][1], interval[1])
				else:
					merged.append([interval[0], interval[1]])
			# The openings are the gaps between covered intervals, plus the ends of
			# the edge that no interval reaches.
			var openings: Array[Array] = []
			if merged.size() == 0 or merged[0][0] > lo + 0.01:
				openings.append([lo, merged[0][0] if merged.size() > 0 else hi])
			for i in range(merged.size() - 1):
				openings.append([merged[i][1], merged[i + 1][0]])
			if merged.size() > 0 and merged[merged.size() - 1][1] < hi - 0.01:
				openings.append([merged[merged.size() - 1][1], hi])
			for opening in openings:
				var width: float = opening[1] - opening[0]
				if width <= 0.05:
					continue
				var mid: float = (opening[0] + opening[1]) * 0.5
				var gap_point := Vector2(mid, fixed) if along_x else Vector2(fixed, mid)
				var nearest_door := INF
				for door_point in door_positions:
					nearest_door = minf(nearest_door, door_point.distance_to(gap_point))
				if nearest_door <= WIDTH_TOLERANCE_M + DOOR_GAP_HALF_WIDTH_M:
					continue  # the door gap itself
				var nearest_window := INF
				for window_point in window_positions:
					nearest_window = minf(nearest_window, window_point.distance_to(gap_point))
				if nearest_window <= WIDTH_TOLERANCE_M + DOOR_GAP_HALF_WIDTH_M:
					continue  # the boarded window's opening: spawn-side, not an escape gap
				escape_gaps += 1
				(
					assert_float(width)
					. override_failure_message(
						"%s has a %.2f m opening at %s" % [label, width, str(gap_point)]
					)
					. is_between(CHOKE_WIDTH_MIN_M, CHOKE_WIDTH_MAX_M)
				)
				(
					assert_float(nearest_door)
					. override_failure_message(
						"%s has an escape gap only %.2f m from its door" % [label, nearest_door]
					)
					. is_greater_equal(MIN_EXIT_SEPARATION_M)
				)
				var route: Node = room.get_node_or_null("EmergencyRoute")
				(
					assert_bool(route.has_meta("escape_gap_width_m"))
					. override_failure_message(label + "'s route exports no escape gap width")
					. is_true()
				)
				if route.has_meta("escape_gap_width_m"):
					var exported_gap: float = route.get_meta("escape_gap_width_m")
					(
						assert_float(absf(exported_gap - width))
						. override_failure_message(
							"%s exports an escape gap width that the wall does not build" % label
						)
						. is_less_equal(WIDTH_TOLERANCE_M)
					)
				var nearest_waypoint := INF
				for point in _route_points(room):
					nearest_waypoint = minf(nearest_waypoint, point.distance_to(gap_point))
				(
					assert_float(nearest_waypoint)
					. override_failure_message(label + "'s route misses its escape gap")
					. is_less_equal(WAYPOINT_TO_GAP_M)
				)
		(
			assert_int(escape_gaps)
			. override_failure_message(label + " has " + str(escape_gaps) + " escape gaps, want 1")
			. is_equal(1)
		)


## The EmergencyRoute is a real, walkable escape: sampled along its waypoints, it
## stands on the room floor or the ring floor at every step, never inside a solid
## block, and it leaves the room through its wall — at least one sample on the room
## floor and at least one on the ring, outside the room.
func test_the_emergency_route_is_a_walkable_route_out_of_the_room() -> void:
	var solids := _solid_aabbs()
	var ring := _ring_aabbs()
	for room in _camp_rooms():
		var label := str(room.name)
		var floor_aabb := _room_floor(room)
		var points := _route_points(room)
		assert_int(points.size()).is_greater_equal(2)
		var on_room_floor := 0
		var on_ring_outside := 0
		for sample in _sample_polyline(points):
			for solid in solids:
				(
					assert_bool(not _point_strictly_in_aabb_xz(sample, solid))
					. override_failure_message(
						"%s's route runs through a solid block at %s" % [label, str(sample)]
					)
					. is_true()
				)
			var inside_room := _point_in_aabb_xz(sample, floor_aabb)
			var inside_ring := false
			for ring_aabb in ring:
				inside_ring = inside_ring or _point_in_aabb_xz(sample, ring_aabb)
			(
				assert_bool(inside_room or inside_ring)
				. override_failure_message(
					"%s's route stands off every floor at %s" % [label, str(sample)]
				)
				. is_true()
			)
			if inside_room:
				on_room_floor += 1
			elif inside_ring:
				on_ring_outside += 1
		(
			assert_int(on_room_floor)
			. override_failure_message(label + "'s route never stands on the room floor")
			. is_greater(0)
		)
		(
			assert_int(on_ring_outside)
			. override_failure_message(label + "'s route never reaches the ring")
			. is_greater(0)
		)


## The escape route is physically distinct from the door: no sample of it falls
## inside the door gap's cell, and its last waypoint — where it lands on the ring —
## is at least 6 m from the door.
func test_the_bypass_exit_does_not_run_through_the_door_gap() -> void:
	for room in _camp_rooms():
		var label := str(room.name)
		var doors := MARKERS.door_markers(room)
		assert_int(doors.size()).is_greater(0)
		var points := _route_points(room)
		var samples := _sample_polyline(points)
		for door in doors:
			var dp: Vector3 = (door as Node3D).global_position
			var door_point := Vector2(dp.x, dp.z)
			var cell := AABB(
				Vector3(
					door_point.x - DOOR_GAP_HALF_WIDTH_M, 0.0, door_point.y - DOOR_GAP_HALF_DEPTH_M
				),
				Vector3(DOOR_GAP_HALF_WIDTH_M * 2.0, 4.0, DOOR_GAP_HALF_DEPTH_M * 2.0),
			)
			for sample in samples:
				(
					assert_bool(not _point_in_aabb_xz(sample, cell))
					. override_failure_message(
						(
							"%s's escape route passes through %s's door gap at %s"
							% [label, str(door.name), str(sample)]
						)
					)
					. is_true()
				)
			var last: Vector2 = points[points.size() - 1]
			(
				assert_float(last.distance_to(door_point))
				. override_failure_message(
					(
						"%s's escape route lands %.2f m from %s — not a distinct exit"
						% [label, last.distance_to(door_point), str(door.name)]
					)
				)
				. is_greater_equal(MIN_EXIT_SEPARATION_M)
			)
