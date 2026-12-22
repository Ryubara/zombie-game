# The first map's chokes and second escapes: every campable room carries two distinct exits
# to the ring graph (its priced door plus an emergency bypass), and every choke corridor is
# 2-3 zombies wide.
extends GdUnitTestSuite

const SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")

## A choke is designed 2-3 zombies wide: 1.2-1.8 m clear (the plan's pinned values).
const CHOKE_WIDTH_MIN_M := 1.2
const CHOKE_WIDTH_MAX_M := 1.8
## The exported width must match the built gap between the corridor's wall runs.
const WIDTH_TOLERANCE_M := 0.05

var _map: Node3D


func before_test() -> void:
	_map = auto_free(load(SCENE).instantiate() as Node3D)
	add_child(_map)
	await get_tree().process_frame


## Every campable room is tagged with the `CampRoom` group and carries at least two
## distinct exit paths to the ring graph: its DoorMarker exit and an `EmergencyRoute`
## bypass node carrying at least one waypoint of its own.
func test_every_camp_room_has_a_door_exit_and_an_emergency_route() -> void:
	var camp_rooms := _map.get_tree().get_nodes_in_group("CampRoom")
	assert_int(camp_rooms.size()).is_greater_equal(4)
	for found in camp_rooms:
		var room := found as Node
		var doors := MARKERS.door_markers(room)
		(
			assert_int(doors.size())
			. override_failure_message(str(room.name) + " has no door exit")
			. is_greater(0)
		)
		var routes: Array[Node] = []
		for child in room.get_children():
			if str(child.name) == "EmergencyRoute":
				routes.append(child)
		(
			assert_int(routes.size())
			. override_failure_message(str(room.name) + " has no emergency route")
			. is_greater(0)
		)
		for route in routes:
			(
				assert_int(route.get_child_count())
				. override_failure_message(str(room.name) + "'s emergency route has no waypoints")
				. is_greater(0)
			)
		# Two distinct exits: the door edge and the bypass edge, however many routes there are.
		assert_int(doors.size() + routes.size()).is_greater_equal(2)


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


## The bypass waypoints stand on the room's walkable floor: an emergency route that runs
## through a wall is not an escape.
func test_the_emergency_route_waypoints_stand_on_walkable_floor() -> void:
	for found in _map.get_tree().get_nodes_in_group("CampRoom"):
		var room := found as Node
		var floor_aabb := AABB()
		for node in room.get_children():
			if node is MeshInstance3D and str(node.name).begins_with("Floor"):
				floor_aabb = MARKERS.world_aabb(node)
		(
			assert_bool(floor_aabb.size != Vector3.ZERO)
			. override_failure_message(str(room.name) + " has no measurable floor")
			. is_true()
		)
		for route in room.get_children():
			if str(route.name) != "EmergencyRoute":
				continue
			for waypoint in route.get_children():
				var point: Vector3 = (waypoint as Node3D).global_position
				(
					assert_bool(
						(
							point.x >= floor_aabb.position.x
							and point.x <= floor_aabb.end.x
							and point.z >= floor_aabb.position.z
							and point.z <= floor_aabb.end.z
						)
					)
					. override_failure_message(
						str(room.name) + "/" + str(waypoint.name) + " stands off the floor"
					)
					. is_true()
				)
