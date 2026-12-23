# The escape gaps' player re-entry gate (issue #14's ruling, implemented under #20): while a
# camp room's door is unbought, a Player-group body crossing inward through the room's gap
# is stopped at the gap's outer face; a body leaving passes freely, a bought door carries
# the player both ways, a non-player (zombie) body keeps both directions, and the gate
# never physically blocks — it senses on SENSORS, which no character mask lists.
extends GdUnitTestSuite

const SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")
const DOOR_MARKER := preload("res://world/first_map/door_marker.gd")
## Position tolerance: the clamp lands the body on the stop plane to float noise.
const EPS := 0.01
## The player capsule main.tscn pins (Resource_capsule): the test bodies mirror it.
const CAPSULE_RADIUS_M := 0.4
const CAPSULE_HEIGHT_M := 1.8
## The north-west gap's stop plane: the wall's outer face (x -24) less the capsule radius.
const NW_STOP_X := -24.4
## Where the test bodies stand: inside the gate's sensing box, one body-step past the
## stop plane, on the floor at the capsule centre height main.tscn pins.
const NW_IN_GAP := Vector3(-23.9, 0.9, -17.75)

var _map: Node3D


func before_test() -> void:
	_map = auto_free(load(SCENE).instantiate() as Node3D)
	add_child(_map)
	await get_tree().process_frame


## A character body at `at`, on the CHARACTERS layer the gate senses, in the Player group
## when `gated`. The engine indexes a new body on its next steps (kit test-speed.md), so
## callers wait physics frames before and after driving it.
func _body(at: Vector3, gated: bool) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = CAPSULE_RADIUS_M
	capsule.height = CAPSULE_HEIGHT_M
	shape.shape = capsule
	body.add_child(shape)
	body.collision_layer = PhysicsLayers.CHARACTERS
	body.collision_mask = PhysicsLayers.WORLD
	if gated:
		body.add_to_group("Player")
	_map.add_child(body)
	body.global_position = at
	return body


## Lets the physics step index a fresh body, the area register the overlap, and the gate
## run on the registered overlap (kit test-speed.md: two frames index a new body).
func _settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame


## The gate stops a player crossing inward: the body stands one step past the stop plane
## with inward velocity; the clamp holds it at the plane — capsule surface at the outer face.
func test_a_player_crossing_inward_is_stopped_at_the_gaps_outer_face() -> void:
	var body := _body(NW_IN_GAP, true)
	body.velocity = Vector3(4.0, 0.0, 0.0)
	await _settle()
	assert_float(body.global_position.x).is_equal_approx(NW_STOP_X, EPS)


## Outward motion is never touched: a body leaving through the gap keeps its place.
func test_a_player_leaving_through_the_gap_passes_freely() -> void:
	var body := _body(Vector3(-23.5, 0.9, -17.75), true)
	body.velocity = Vector3(-4.0, 0.0, 0.0)
	await _settle()
	assert_float(body.global_position.x).is_equal_approx(-23.5, EPS)


## A bought door carries the player both ways: the same inward crossing runs unclamped.
func test_a_bought_door_carries_the_player_through_the_gap() -> void:
	(_map.get_node("Rooms/RoomNorthWest/Door") as Node3D).set("bought", true)
	var body := _body(NW_IN_GAP, true)
	body.velocity = Vector3(4.0, 0.0, 0.0)
	await _settle()
	assert_float(body.global_position.x).is_equal_approx(NW_IN_GAP.x, EPS)


## The gate ignores a non-player body: a zombie keeps both directions through the gap.
func test_a_non_player_body_keeps_both_directions() -> void:
	var body := _body(NW_IN_GAP, false)
	body.velocity = Vector3(4.0, 0.0, 0.0)
	await _settle()
	assert_float(body.global_position.x).is_equal_approx(NW_IN_GAP.x, EPS)


## The gap stays a physical opening: the gate senses on SENSORS with a characters mask, and
## no character mask lists SENSORS — no body is ever physically stopped by the gate.
func test_the_gate_never_physically_blocks() -> void:
	var gate := _map.get_node("Rooms/RoomNorthWest/EscapeGate") as Area3D
	assert_object(gate).is_not_null()
	assert_int(gate.collision_layer).is_equal(PhysicsLayers.SENSORS)
	assert_int(gate.collision_mask).is_equal(PhysicsLayers.CHARACTERS)
	assert_int(PhysicsLayers.CHARACTER_MASK & PhysicsLayers.SENSORS).is_equal(0)


## Every camp room carries exactly one gate whose door resolves to the room's DoorMarker,
## and whose sensing box covers the EmergencyRoute's gap-crossing waypoint.
func test_every_camp_room_carries_a_gate_at_its_gap() -> void:
	for room: Node in _map.get_tree().get_nodes_in_group("CampRoom"):
		var gates := room.find_children("*", "Area3D", false, false)
		(
			assert_int(gates.size())
			. override_failure_message(str(room.name) + " does not carry exactly one gate")
			. is_equal(1)
		)
		if gates.size() != 1:
			continue
		var gate := gates[0] as Area3D
		var door_node := gate.get_node_or_null(gate.get("door") as NodePath)
		(
			assert_object(door_node)
			. override_failure_message(str(room.name) + "'s gate has no door")
			. is_not_null()
		)
		if door_node == null:
			continue
		(
			assert_bool(door_node.get_script() == DOOR_MARKER)
			. override_failure_message(str(room.name) + "'s gate does not point at a DoorMarker")
			. is_true()
		)
		var route := room.get_node_or_null("EmergencyRoute") as Node3D
		(
			assert_object(route)
			. override_failure_message(str(room.name) + " has no emergency route")
			. is_not_null()
		)
		if route == null:
			continue
		var gap_point := _nearest_waypoint(route, gate)
		var gate_box := MARKERS.world_aabb(gate)
		(
			assert_bool(gate_box.has_point(Vector3(gap_point.x, 2.0, gap_point.z)))
			. override_failure_message(str(room.name) + "'s gate does not cover its gap")
			. is_true()
		)


## The EmergencyRoute waypoint nearest the gate: the route's crossing of the wall plane.
func _nearest_waypoint(route: Node3D, gate: Area3D) -> Vector3:
	var best := INF
	var nearest := Vector3.ZERO
	for waypoint in route.get_children():
		var wp: Vector3 = (waypoint as Node3D).global_position
		var dist := Vector2(wp.x - gate.global_position.x, wp.z - gate.global_position.z).length()
		if dist < best:
			best = dist
			nearest = wp
	return nearest
