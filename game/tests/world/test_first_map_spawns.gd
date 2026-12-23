# The first map's spawn volumes: at least eight of them, each gated to a DoorMarker or a
# boarded window so the spawn economy opens a zone when its door opens — and the window
# route is open from run start (docs/design/map.md, Spawns: "a zone opens when its door
# opens"; the maintainer's session-9 ruling on #33), each clear of every floor and wall
# footprint, and each within the pathing search bound of the gate it names.
extends GdUnitTestSuite

const SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")

## The plan's count floor for the blockout.
const MIN_VOLUMES := 8
## A volume's AABB misses every floor/wall collision AABB by at least this much: a
## volume touching walkable space spawns zombies inside camps.
const MIN_CLEARANCE_M := 0.5
## The pathing search bound (~13 m, docs/design/map.md): a zombie that cannot reach its
## target gives up after searching this far, so a volume is only useful within it of its
## gated door. This is NOT a walkability promise: the bound measures search radius, not
## a route — #7 (the spawn director) must not assume volume-to-door is walkable within
## it (Task 1's ledger carry).
const PATHING_BOUND_M := 13.0
## Float tolerance for the clearance and bound comparisons.
const TOLERANCE_M := 0.001

var _map: Node3D


func before_test() -> void:
	_map = auto_free(load(SCENE).instantiate() as Node3D)
	add_child(_map)
	await get_tree().process_frame


## Every mesh in the map: the ring and room floors are walkable, everything else is a
## wall, board or solid dressing; a spawn volume must clear all of them.
func _floor_and_wall_aabbs() -> Array[AABB]:
	var found: Array[AABB] = []
	for node in _map.find_children("*", "MeshInstance3D", true, false):
		found.append(MARKERS.world_aabb(node))
	return found


## The shortest distance between two axis-aligned boxes: the length of the per-axis gap
## vector. Zero when they touch or overlap.
func _box_distance(a: AABB, b: AABB) -> float:
	var gaps := Vector3(
		maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x)),
		maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y)),
		maxf(0.0, maxf(a.position.z - b.end.z, b.position.z - a.end.z))
	)
	return gaps.length()


## At least eight spawn volumes exist; every one gates to a DoorMarker of the map, and
## every door is gated by at least one volume — the honest coverage claim: a zone opens
## when its door opens, so every door needs a volume feeding it. (The plan's "one per
## ring segment" is unsatisfiable as written: all four doors sit on the north/south ring
## faces and the 13 m bound puts no volume within reach of the east/west faces —
## maintainer ruling 2026-12-23. A later task may add east/west doors or rule the
## distribution.)
func test_there_are_at_least_eight_spawn_volumes_and_every_door_is_gated() -> void:
	var volumes := MARKERS.spawn_volumes(_map)
	assert_int(volumes.size()).override_failure_message("too few spawn volumes").is_greater_equal(
		MIN_VOLUMES
	)
	var doors := MARKERS.door_markers(_map)
	assert_int(doors.size()).is_greater(0)
	var windows := MARKERS.boarded_windows(_map)
	var gated: Array[Node] = []
	for found in volumes:
		var volume := found as Node
		var label := str(volume.name)
		var target: Node = volume.get_node_or_null(volume.get(&"gates_to"))
		assert_object(target).override_failure_message(label + " names no gate").is_not_null()
		if target == null:
			continue
		(
			assert_bool(doors.has(target) or windows.has(target))
			. override_failure_message(
				label + " must be gated by a door or boarded window of the map"
			)
			. is_true()
		)
		if doors.has(target):
			gated.append(target)
	for door in doors:
		(
			assert_bool(gated.has(door))
			. override_failure_message(str(door.name) + " gates no spawn volume")
			. is_true()
		)


## Each volume's AABB misses every floor and wall AABB by at least 0.5 m. A zero-sized
## measured box means world_aabb could not measure the volume; it fails here rather than
## passing vacuously.
func test_every_spawn_volume_clears_every_floor_and_wall() -> void:
	var floors_and_walls := _floor_and_wall_aabbs()
	assert_int(floors_and_walls.size()).is_greater(0)
	var volumes := MARKERS.spawn_volumes(_map)
	assert_int(volumes.size()).is_greater(0)
	for found in volumes:
		var volume := found as Node3D
		var label := str(volume.name)
		var aabb := MARKERS.world_aabb(volume)
		(
			assert_bool(aabb.size != Vector3.ZERO)
			. override_failure_message(label + " has no measurable box")
			. is_true()
		)
		for box in floors_and_walls:
			var distance := _box_distance(aabb, box)
			(
				assert_float(distance)
				. override_failure_message(
					(
						"%s sits %.2f m from a floor or wall (0 means it leaks into walkable space)"
						% [label, distance]
					)
				)
				. is_greater_equal(MIN_CLEARANCE_M - TOLERANCE_M)
			)


## Each volume reaches its gate — its DoorMarker or boarded window — within the pathing
## search bound, measured both from the volume's centre and from the nearest point of its
## AABB. The bound is a search radius, NOT a walkability promise (#7 carry, Task 1's
## ledger): the route volume-to-gate need not be walkable within it — the gate opens the
## zone, and the search gives up beyond the bound.
func test_each_spawn_volume_reaches_its_door_within_the_pathing_bound() -> void:
	var volumes := MARKERS.spawn_volumes(_map)
	assert_int(volumes.size()).is_greater(0)
	for found in volumes:
		var volume := found as Node3D
		var label := str(volume.name)
		# The gate is the volume's DoorMarker or boarded window (the window route gates
		# to the window itself); the bound measures the search radius either way.
		var gate: Node = volume.get_node_or_null(volume.get(&"gates_to"))
		assert_object(gate).override_failure_message(label + " names no gate").is_not_null()
		if gate == null:
			continue
		var gate_point: Vector3 = (gate as Node3D).global_position
		var aabb := MARKERS.world_aabb(volume)
		(
			assert_bool(aabb.size != Vector3.ZERO)
			. override_failure_message(label + " has no measurable box")
			. is_true()
		)
		var centre_distance := volume.global_position.distance_to(gate_point)
		(
			assert_float(centre_distance)
			. override_failure_message(
				(
					"%s centres %.2f m from %s — beyond the ~13 m search bound"
					% [label, centre_distance, str(gate.name)]
				)
			)
			. is_less_equal(PATHING_BOUND_M + TOLERANCE_M)
		)
		var nearest := Vector3(
			clampf(gate_point.x, aabb.position.x, aabb.end.x),
			clampf(gate_point.y, aabb.position.y, aabb.end.y),
			clampf(gate_point.z, aabb.position.z, aabb.end.z)
		)
		var edge_distance := nearest.distance_to(gate_point)
		(
			assert_float(edge_distance)
			. override_failure_message(
				(
					"%s's nearest corner sits %.2f m from %s — beyond the ~13 m search bound"
					% [label, edge_distance, str(gate.name)]
				)
			)
			. is_less_equal(PATHING_BOUND_M + TOLERANCE_M)
		)
