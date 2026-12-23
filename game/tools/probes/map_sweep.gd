## The first map's review sweep: the blockout's door-skip, out-of-bounds, roost, route
## and spawn-volume checks, run headless against the finished scene (docs/design/map.md,
## Out of bounds: "Door-skips and out-of-bounds sweeps run against the finished
## blockout, before any props land"). The same checks back the capture tour in
## `tools/capture/map_sweep_tour.gd`.
##
## Run it with the kit, from the repository root:
##   gds godot -- --headless --path game -s res://tools/probes/map_sweep.gd
## It reads the scene's own geometry (the same `world_aabb` measurement the world tests
## use), prints one line per finding plus a summary and a JSON line, and exits 1 when a
## finding is a scene fix. It lives in tools/, which the export leaves out, and nothing
## in the game refers to it.
extends SceneTree

const MAP_SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")

## The sweep grid: cell centres sit at odd multiples of 0.125 m, so no centre lands on a
## wall or floor face (every face in the blockout is a multiple of 0.25 m), and the
## strict-interior solid test below stays exact instead of epsilon-driven.
const CELL_M := 0.25
const GRID_MIN_M := -31.0
const GRID_CELLS := 248  # (31 - -31) / 0.25, the ring band at ±30 m with margin

## The door gap cell the choke test pins: 2 m wide in a 1 m wall (DOOR_GAP_HALF_WIDTH_M
## and DOOR_GAP_HALF_DEPTH_M there). A door-skip walk blocks this cell to ask whether the
## room is reachable without the door.
const DOOR_GAP_HALF_WIDTH_M := 1.0
const DOOR_GAP_HALF_DEPTH_M := 0.5
## An opening sample belongs to a door or to the room's tagged emergency gap within this
## reach (the structure test's DOOR_SAMPLE_REACH_M): a ring-to-room transition farther
## from every door marker and every EmergencyRoute waypoint is an out-of-bounds leak.
const TAGGED_OPENING_REACH_M := 1.5
## A route waypoint stands near the escape gap it runs through (the choke test's
## WAYPOINT_TO_GAP_M): the cells within this reach of a room's waypoints are its escape
## opening, blocked in the door-skip walk so the tagged second exit is not read as a skip.
const ESCAPE_WAYPOINT_REACH_M := 1.0
## The player capsule the blockout is walked for: radius 0.4 m, no crouch (the choke
## test's pinned value — the escape band is "wide enough for the player (capsule radius
## 0.4, no crouch)"). A body-walkable cell keeps this clear of every solid.
const BODY_RADIUS_M := 0.4
## The door-skip walk seeds on the ring floor within this reach of the door marker, and
## a camp point stands on the grid cell within this reach of its marker.
const SEED_TO_DOOR_M := 2.0
const CAMP_CELL_REACH_M := 0.5
## Float tolerance for the body-radius comparison.
const TOLERANCE_M := 0.001

## The findings kinds: a scene fix is repaired in the scene before the commit; a design
## question is filed as an issue (it is a question about the design, not a fault of the
## geometry); an advisory is reported honestly and left to the task that owns it.
const KIND_SCENE_FIX := "scene-fix"
const KIND_DESIGN_QUESTION := "design-question"
const KIND_ADVISORY := "advisory"

var _map: Node3D


## The sweep: every check on `map`, as one finding Dictionary each, in run order.
## Pure scene-graph geometry — no physics, no tree needed — so the capture tour runs
## the same checks on the same scene and films what was swept.
static func sweep(map: Node3D) -> Array[Dictionary]:
	var findings: Array[Dictionary] = []
	var grid := _build_grid(map)
	if grid.is_empty():
		findings.append(_finding(KIND_SCENE_FIX, "setup", "the sweep measured nothing"))
		return findings
	_sanity_controls(grid, findings)
	if not findings.is_empty():
		return findings
	_door_skips(grid, findings)
	_ring_walk(grid, findings)
	_camp_roosts(grid, findings)
	_route_bodies(grid, findings)
	_volume_overlap(grid, findings)
	return findings


## The counts by kind, as {"scene_fix": int, "design_question": int, "advisory": int}.
static func count_kinds(findings: Array[Dictionary]) -> Dictionary:
	var counts := {KIND_SCENE_FIX: 0, KIND_DESIGN_QUESTION: 0, KIND_ADVISORY: 0}
	for finding in findings:
		counts[finding["kind"]] = int(counts[finding["kind"]]) + 1
	return counts


## The -s entry point: add the map to the tree, wait for it, sweep, print, quit.
## A check that measured nothing would pass vacuously (the kit's probe rule), so the
## run fails when the map is not in the tree or a sanity control fails.
func _initialize() -> void:
	_map = load(MAP_SCENE).instantiate() as Node3D
	get_root().add_child.call_deferred(_map)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await process_frame
	if _map == null or not _map.is_inside_tree():
		push_error("map_sweep: the map is not in the tree; every check would be vacuous")
		quit(1)
		return
	var findings := sweep(_map)
	var counts := count_kinds(findings)
	for finding in findings:
		print("map_sweep: FINDING [%s] %s" % [finding["kind"], finding["text"]])
	print(
		(
			"map_sweep: summary: %d scene-fix, %d design-question, %d advisory findings"
			% [counts[KIND_SCENE_FIX], counts[KIND_DESIGN_QUESTION], counts[KIND_ADVISORY]]
		)
	)
	print("map_sweep: JSON %s" % JSON.stringify({"findings": findings, "counts": counts}))
	quit(1 if int(counts[KIND_SCENE_FIX]) > 0 else 0)


## One finding: its kind, the check that raised it, and the line printed for it.
static func _finding(kind: String, check: String, text: String) -> Dictionary:
	return {"kind": kind, "check": check, "text": text}


## ---------------------------------------------------------------------------
## The grid
## ---------------------------------------------------------------------------


## Every measurement the checks share, built once per sweep:
##   walkable  1 where a point stands on a floor and strictly inside no solid
##   body_ok   1 where the 0.4 m capsule also keeps clear of every solid
##   ring_cell 1 where the cell centre is on a ring floor segment
##   room_of   the room whose floor holds the cell centre, -1 for none
## plus the measured boxes and the marker lists the checks walk.
static func _build_grid(map: Node3D) -> Dictionary:
	var ring := map.get_node_or_null("Ring") as Node3D
	var rooms_node := map.get_node_or_null("Rooms") as Node3D
	if ring == null or rooms_node == null:
		push_error("map_sweep: the scene has no Ring or Rooms node")
		return {}
	var ring_floors: Array[AABB] = []
	for segment in ring.get_children():
		ring_floors.append(MARKERS.world_aabb(segment))
	var rooms: Array[Node] = []
	var room_floors: Array[AABB] = []
	for room in rooms_node.get_children():
		rooms.append(room)
		var floor_node: Node = null
		for child in room.get_children():
			if child is MeshInstance3D and str(child.name).begins_with("Floor"):
				floor_node = child
				break
		if floor_node == null:
			push_error("map_sweep: %s has no floor" % str(room.name))
			return {}
		room_floors.append(MARKERS.world_aabb(floor_node))
	# Every solid is every meshed block except the floors: walls, arcs, the loop core,
	# the choke stubs and the hidden-route baffles (the choke test's solid set).
	var solids: Array[AABB] = []
	for node in map.find_children("*", "MeshInstance3D", true, false):
		if str(node.name).begins_with("Floor") or (node as Node).get_parent() == ring:
			continue
		var aabb := MARKERS.world_aabb(node)
		if aabb.size == Vector3.ZERO:
			push_error("map_sweep: %s has no measurable box" % str(node.name))
			return {}
		solids.append(aabb)
	var walkable := PackedByteArray()
	var body_ok := PackedByteArray()
	var ring_cell := PackedByteArray()
	var room_of := PackedInt32Array()
	walkable.resize(GRID_CELLS * GRID_CELLS)
	body_ok.resize(GRID_CELLS * GRID_CELLS)
	ring_cell.resize(GRID_CELLS * GRID_CELLS)
	room_of.resize(GRID_CELLS * GRID_CELLS)
	for iz in GRID_CELLS:
		for ix in GRID_CELLS:
			var centre := _cell_centre(ix, iz)
			var index := _cell_index(ix, iz)
			var on_floor := false
			var on_ring := false
			var which_room := -1
			for aabb in ring_floors:
				if _point_on_floor(centre, aabb):
					on_floor = true
					on_ring = true
			for i in rooms.size():
				if _point_on_floor(centre, room_floors[i]):
					on_floor = true
					which_room = i
			var stands := on_floor
			var clear := true
			for aabb in solids:
				if _point_inside_solid(centre, aabb):
					stands = false
					clear = false
					break
				if _distance_to_box(centre, aabb) < BODY_RADIUS_M - TOLERANCE_M:
					clear = false
			walkable[index] = 1 if stands else 0
			body_ok[index] = 1 if (stands and clear) else 0
			ring_cell[index] = 1 if on_ring else 0
			room_of[index] = which_room
	return {
		"walkable": walkable,
		"body_ok": body_ok,
		"ring_cell": ring_cell,
		"room_of": room_of,
		"ring_floors": ring_floors,
		"room_floors": room_floors,
		"solids": solids,
		"rooms": rooms,
		"doors": MARKERS.door_markers(map),
		"volumes": MARKERS.spawn_volumes(map),
		"camps": MARKERS.camp_points(map),
	}


static func _cell_centre(ix: int, iz: int) -> Vector2:
	return Vector2(GRID_MIN_M + (float(ix) + 0.5) * CELL_M, GRID_MIN_M + (float(iz) + 0.5) * CELL_M)


static func _cell_index(ix: int, iz: int) -> int:
	return ix + iz * GRID_CELLS


static func _cell_of(point: Vector2) -> Vector2i:
	var ix := int(floor((point.x - GRID_MIN_M) / CELL_M))
	var iz := int(floor((point.y - GRID_MIN_M) / CELL_M))
	if ix < 0 or ix >= GRID_CELLS or iz < 0 or iz >= GRID_CELLS:
		return Vector2i(-1, -1)
	return Vector2i(ix, iz)


## A point stands on the floor's footprint, with the structure test's 0.01 m tolerance.
static func _point_on_floor(point: Vector2, aabb: AABB) -> bool:
	return (
		point.x >= aabb.position.x - 0.01
		and point.x <= aabb.end.x + 0.01
		and point.y >= aabb.position.z - 0.01
		and point.y <= aabb.end.z + 0.01
	)


## A point is strictly inside the solid's footprint: on its face it stands (the tests'
## exact-float convention), which is why the grid centres avoid the faces.
static func _point_inside_solid(point: Vector2, aabb: AABB) -> bool:
	return (
		point.x > aabb.position.x
		and point.x < aabb.end.x
		and point.y > aabb.position.z
		and point.y < aabb.end.z
	)


## The shortest distance between the point and the box's footprint (zero inside or on it).
## The point's second component is the world z, so it compares against the box's z span.
static func _distance_to_box(point: Vector2, aabb: AABB) -> float:
	var gaps := Vector2(
		maxf(0.0, maxf(aabb.position.x - point.x, point.x - aabb.end.x)),
		maxf(0.0, maxf(aabb.position.z - point.y, point.y - aabb.end.z))
	)
	return gaps.length()


## ---------------------------------------------------------------------------
## The walk
## ---------------------------------------------------------------------------


## A 4-connected flood from `seeds` over the walkable cells, `blocked` marking the cells
## the walker may not enter. Returns the visited mask and the came-from index per cell
## (-1 for a seed or unvisited), so a finding can name the route it walked.
static func _flood(grid: Dictionary, seeds: Array[int], blocked: PackedByteArray) -> Dictionary:
	var walkable: PackedByteArray = grid["walkable"]
	var visited := PackedByteArray()
	var came_from := PackedInt32Array()
	visited.resize(walkable.size())
	came_from.resize(walkable.size())
	came_from.fill(-1)
	var queue: Array[int] = []
	for seed_index in seeds:
		if walkable[seed_index] == 1 and blocked[seed_index] == 0 and visited[seed_index] == 0:
			visited[seed_index] = 1
			queue.append(seed_index)
	var head := 0
	while head < queue.size():
		var current := queue[head]
		head += 1
		for neighbour in _neighbours(current):
			if walkable[neighbour] == 1 and blocked[neighbour] == 0 and visited[neighbour] == 0:
				visited[neighbour] = 1
				came_from[neighbour] = current
				queue.append(neighbour)
	return {"visited": visited, "came_from": came_from}


static func _neighbours(index: int) -> Array[int]:
	var ix := index % GRID_CELLS
	var iz := index / GRID_CELLS
	var found: Array[int] = []
	if ix > 0:
		found.append(index - 1)
	if ix < GRID_CELLS - 1:
		found.append(index + 1)
	if iz > 0:
		found.append(index - GRID_CELLS)
	if iz < GRID_CELLS - 1:
		found.append(index + GRID_CELLS)
	return found


## The cells whose centre lies in the rectangle around `centre` with the given half
## sizes: the door gap cell, or the escape opening's reach around its waypoints.
static func _cells_in_rect(centre: Vector2, half_x: float, half_z: float) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(GRID_CELLS * GRID_CELLS)
	for iz in GRID_CELLS:
		for ix in GRID_CELLS:
			var c := _cell_centre(ix, iz)
			if absf(c.x - centre.x) <= half_x and absf(c.y - centre.y) <= half_z:
				mask[_cell_index(ix, iz)] = 1
	return mask


## The escape opening's cells: within ESCAPE_WAYPOINT_REACH_M of any of the room's
## EmergencyRoute waypoints (tree order is the authored route order).
static func _escape_cells(room: Node) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(GRID_CELLS * GRID_CELLS)
	var route: Node = room.get_node_or_null("EmergencyRoute")
	if route == null:
		return mask
	for waypoint in route.get_children():
		var wp: Vector3 = waypoint.global_position
		var centre := Vector2(wp.x, wp.z)
		for iz in GRID_CELLS:
			for ix in GRID_CELLS:
				var c := _cell_centre(ix, iz)
				if c.distance_to(centre) <= ESCAPE_WAYPOINT_REACH_M:
					mask[_cell_index(ix, iz)] = 1
	return mask


## The route from `came_from` back to a seed, as grid centres, sampled at about 2 m.
static func _route_points(came_from: PackedInt32Array, goal: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var current := goal
	var steps := 0
	while current >= 0 and steps < 100000:
		var ix := current % GRID_CELLS
		var iz := current / GRID_CELLS
		points.append(_cell_centre(ix, iz))
		current = came_from[current]
		steps += 1
	points.reverse()
	if points.size() <= 8:
		return points
	var sampled: Array[Vector2] = [points[0]]
	var stride := maxi(1, points.size() / 8)
	for i in range(stride, points.size() - 1, stride):
		sampled.append(points[i])
	sampled.append(points[points.size() - 1])
	return sampled


## ---------------------------------------------------------------------------
## The checks
## ---------------------------------------------------------------------------


## The controls that must hit before any finding is believed: the loop core's centre is
## inside a solid, a ring corner stands on walkable ring floor, and the markers the
## checks walk were found. A failed control means the measurement is broken, not the map.
static func _sanity_controls(grid: Dictionary, findings: Array[Dictionary]) -> void:
	var core_point := Vector2(12.0, 12.0)  # the LoopPath core's centre, RoomSouthEast
	var in_solid := false
	for aabb in grid["solids"]:
		if _point_inside_solid(core_point, aabb):
			in_solid = true
			break
	if not in_solid:
		findings.append(
			_finding(KIND_SCENE_FIX, "sanity", "the control point (12, 12) is not inside a solid")
		)
	var corner := _cell_of(Vector2(-27.0, -27.0))
	if (
		corner.x < 0
		or grid["walkable"][_cell_index(corner.x, corner.y)] != 1
		or grid["ring_cell"][_cell_index(corner.x, corner.y)] != 1
	):
		findings.append(
			_finding(
				KIND_SCENE_FIX, "sanity", "the control point (-27, -27) is not walkable ring floor"
			)
		)
	if (grid["doors"] as Array).size() < 4:
		findings.append(_finding(KIND_SCENE_FIX, "sanity", "fewer than 4 door markers were found"))
	if (grid["rooms"] as Array).size() < 4:
		findings.append(_finding(KIND_SCENE_FIX, "sanity", "fewer than 4 rooms were found"))
	if (grid["volumes"] as Array).size() < 1:
		findings.append(_finding(KIND_SCENE_FIX, "sanity", "no spawn volume was found"))
	if (grid["camps"] as Array).size() < 1:
		findings.append(_finding(KIND_SCENE_FIX, "sanity", "no camp point was found"))


## The door-skips: for every DoorMarker, a walk from the ring floor outside its door to
## the room it opens into, with the door gap cell and the room's tagged escape opening
## blocked. A room reached this way is reached without its door through no tagged
## opening — a skip, and a scene fix. The same walk with the escape opening left open
## observes which rooms the ungated escape reaches without the door: that is the
## economy's question (the escape gaps are ungated while the doors are priced), filed
## as an issue, not a scene change.
static func _door_skips(grid: Dictionary, findings: Array[Dictionary]) -> void:
	var rooms: Array = grid["rooms"]
	var doors: Array = grid["doors"]
	var room_of: PackedInt32Array = grid["room_of"]
	var walkable: PackedByteArray = grid["walkable"]
	var escape_reachable: Array[String] = []
	var walked := 0
	var skips := 0
	for door_found in doors:
		var door := door_found as Node3D
		var room: Node = door.get_node_or_null(door.get(&"opens_to"))
		if room == null or not rooms.has(room):
			findings.append(
				_finding(
					KIND_SCENE_FIX, "door-skip", str(door.name) + " opens to no room of the map"
				)
			)
			continue
		var room_index := rooms.find(room)
		var door_point := Vector2(door.global_position.x, door.global_position.z)
		var gap := _cells_in_rect(door_point, DOOR_GAP_HALF_WIDTH_M, DOOR_GAP_HALF_DEPTH_M)
		var escape := _escape_cells(room)
		var seeds := _seeds_near_point(grid, door_point, SEED_TO_DOOR_M, true)
		# The skip walk: door gap and tagged escape opening blocked.
		var blocked := PackedByteArray()
		blocked.resize(walkable.size())
		for i in walkable.size():
			blocked[i] = 1 if (gap[i] == 1 or escape[i] == 1) else 0
		# Surviving-seed guard (the _camp_roosts' shape): seeds in the blocked openings do not count.
		var surviving := seeds.filter(func(cell: int) -> bool: return blocked[cell] == 0)
		if surviving.is_empty():
			findings.append(
				_finding(
					KIND_SCENE_FIX,
					"door-skip",
					"%s: no ring-floor seed for its skip walk" % door.name
				)
			)
			continue
		var result := _flood(grid, surviving, blocked)
		var visited: PackedByteArray = result["visited"]
		var came_from: PackedInt32Array = result["came_from"]
		var skip_cell := -1
		for i in visited.size():
			if visited[i] == 1 and room_of[i] == room_index:
				skip_cell = i
				break
		if skip_cell >= 0:
			skips += 1
			var route := _route_points(came_from, skip_cell)
			var text := "%s: %s is reached from the ring without its door, e.g. %s"
			findings.append(
				_finding(
					KIND_SCENE_FIX, "door-skip", text % [door.name, room.name, _points_text(route)]
				)
			)
		# The escape observation: the tagged opening left open.
		walked += 1
		var open_blocked := PackedByteArray()
		open_blocked.resize(walkable.size())
		for i in walkable.size():
			open_blocked[i] = 1 if gap[i] == 1 else 0
		var open_result := _flood(grid, surviving, open_blocked)
		var open_visited: PackedByteArray = open_result["visited"]
		for i in open_visited.size():
			if open_visited[i] == 1 and room_of[i] == room_index:
				escape_reachable.append(str(room.name))
				break
	if not escape_reachable.is_empty():
		var text := (
			str(escape_reachable.size())
			+ " of "
			+ str(rooms.size())
			+ " camp rooms are reachable from the ring without their priced door, "
			+ "through their tagged escape gap ("
			+ ", ".join(escape_reachable)
			+ "). The escape gaps are ungated while the economy is door-gated: "
			+ "a design question for the spawn director and economy (#7, #8), not a scene fix."
		)
		findings.append(_finding(KIND_DESIGN_QUESTION, "door-skip", text))
	print(
		(
			(
				"map_sweep: door-skips: %d doors walked from the ring, %d reached their room "
				% [walked, skips]
			)
			+ "through no tagged opening"
		)
	)


## The walkable ring-floor cells within `reach` of `point`, optionally ring-only
## (`ring_only` true skips cells that are also a room's floor).
static func _seeds_near_point(
	grid: Dictionary, point: Vector2, reach: float, ring_only: bool
) -> Array[int]:
	var seeds: Array[int] = []
	var walkable: PackedByteArray = grid["walkable"]
	var ring_cell: PackedByteArray = grid["ring_cell"]
	for iz in GRID_CELLS:
		for ix in GRID_CELLS:
			var index := _cell_index(ix, iz)
			if walkable[index] != 1:
				continue
			if ring_only and ring_cell[index] != 1:
				continue
			if _cell_centre(ix, iz).distance_to(point) <= reach:
				seeds.append(index)
	return seeds


## The ring walk: a loop along the ring band's centre line, sampled every CELL_M, is
## walkable ring floor everywhere and clear for the body; and a flood from the loop may
## only leave the ring band through a tagged opening — a ring-to-room transition at no
## door or escape gap within TAGGED_OPENING_REACH_M is an out-of-bounds leak, and two
## rooms touching with no tagged opening between them is one too.
static func _ring_walk(grid: Dictionary, findings: Array[Dictionary]) -> void:
	var centre_line := _ring_centre_line(grid)
	if centre_line.is_empty():
		findings.append(
			_finding(
				KIND_SCENE_FIX, "ring", "the ring segments do not name one centre line per side"
			)
		)
		return
	var walkable: PackedByteArray = grid["walkable"]
	var body_ok: PackedByteArray = grid["body_ok"]
	var ring_cell: PackedByteArray = grid["ring_cell"]
	var room_of: PackedInt32Array = grid["room_of"]
	var rooms: Array = grid["rooms"]
	# Sample the rectangle through the four centre lines, every CELL_M, closing the loop.
	var samples: Array[Vector2] = []
	for i in centre_line.size():
		var from: Vector2 = centre_line[i]
		var to: Vector2 = centre_line[(i + 1) % centre_line.size()]
		var steps := int(ceil(from.distance_to(to) / CELL_M))
		for s in steps:
			samples.append(from.lerp(to, float(s) / float(steps)))
	samples.append(centre_line[0])
	var off_floor := 0
	var body_blocked := 0
	var seeds: Array[int] = []
	for sample in samples:
		var cell := _cell_of(sample)
		if cell.x < 0:
			findings.append(
				_finding(KIND_SCENE_FIX, "ring", "the ring walk leaves the grid at " + str(sample))
			)
			continue
		var index := _cell_index(cell.x, cell.y)
		if walkable[index] != 1 or ring_cell[index] != 1:
			off_floor += 1
			findings.append(
				_finding(
					KIND_SCENE_FIX,
					"ring",
					"the ring walk steps off the ring floor at " + str(sample)
				)
			)
			continue
		if body_ok[index] != 1:
			body_blocked += 1
			findings.append(
				_finding(
					KIND_SCENE_FIX,
					"ring",
					"the ring walk is not clear for the 0.8 m capsule at " + str(sample)
				)
			)
		seeds.append(index)
	# The flood from the loop: every ring-to-room crossing must sit at a tagged opening.
	var blocked := PackedByteArray()
	blocked.resize(walkable.size())
	var result := _flood(grid, seeds, blocked)
	var visited: PackedByteArray = result["visited"]
	var tagged_points: Array[Vector2] = []
	for door_found in grid["doors"]:
		var dp: Vector3 = (door_found as Node3D).global_position
		tagged_points.append(Vector2(dp.x, dp.z))
	for room in rooms:
		var route: Node = room.get_node_or_null("EmergencyRoute")
		if route == null:
			continue
		for waypoint in route.get_children():
			var wp: Vector3 = waypoint.global_position
			tagged_points.append(Vector2(wp.x, wp.z))
	var leaks := 0
	var room_touches := 0
	var crossings := 0
	for index in visited.size():
		if visited[index] != 1:
			continue
		for neighbour in _neighbours(index):
			if neighbour < index or visited[neighbour] != 1:
				continue  # each adjacent pair is examined once
			var room_a := room_of[index]
			var room_b := room_of[neighbour]
			if room_a >= 0 and room_b >= 0 and room_a != room_b:
				room_touches += 1
				var touch_mid := _midpoint(index, neighbour)
				findings.append(
					_finding(
						KIND_SCENE_FIX,
						"ring",
						(
							"%s and %s touch with no tagged opening between them at %s"
							% [rooms[room_a].name, rooms[room_b].name, touch_mid]
						)
					)
				)
				continue
			if (room_a >= 0) == (room_b >= 0):
				continue  # ring-to-ring or inside one room: no crossing
			crossings += 1
			var mid := _midpoint(index, neighbour)
			var nearest := INF
			for tagged in tagged_points:
				nearest = minf(nearest, mid.distance_to(tagged))
			if nearest > TAGGED_OPENING_REACH_M:
				leaks += 1
				var which := str(rooms[room_a].name) if room_a >= 0 else str(rooms[room_b].name)
				var text := "the ring walk leaks into %s at %s," % [which, mid]
				text += " no door or escape gap within %s m" % TAGGED_OPENING_REACH_M
				findings.append(_finding(KIND_SCENE_FIX, "ring", text))
	if off_floor == 0 and body_blocked == 0 and leaks == 0 and room_touches == 0:
		print(
			(
				"map_sweep: ring walk: %d samples on the ring floor, %d tagged crossings, no leak"
				% [samples.size(), crossings]
			)
		)


## The midpoint of two adjacent cells, where their walk crosses the line between them.
static func _midpoint(index: int, next: int) -> Vector2:
	return (
		(
			_cell_centre(index % GRID_CELLS, index / GRID_CELLS)
			+ _cell_centre(next % GRID_CELLS, next / GRID_CELLS)
		)
		* 0.5
	)


## The ring band's centre-line corners for `map`, exposed so the capture tour films the
## exact loop the sweep walks without duplicating the geometry or hard-coding positions.
static func ring_centre_corners(map: Node3D) -> Array[Vector2]:
	var grid := _build_grid(map)
	if grid.is_empty():
		return []
	return _ring_centre_line(grid)


## The ring band's centre-line corners: each segment's centre across its thin axis, so
## the north and south lines run east-west and the east and west lines run north-south.
## The rectangle through them is the loop a runner on the ring follows.
static func _ring_centre_line(grid: Dictionary) -> Array[Vector2]:
	var north_z := INF
	var south_z := -INF
	var west_x := INF
	var east_x := -INF
	var sides := {"north": false, "south": false, "west": false, "east": false}
	for aabb in grid["ring_floors"]:
		var centre_x: float = (aabb.position.x + aabb.end.x) * 0.5
		var centre_z: float = (aabb.position.z + aabb.end.z) * 0.5
		if aabb.size.x >= aabb.size.z:
			if centre_z < 0.0:
				north_z = minf(north_z, centre_z)
				sides["north"] = true
			else:
				south_z = maxf(south_z, centre_z)
				sides["south"] = true
		else:
			if centre_x < 0.0:
				west_x = minf(west_x, centre_x)
				sides["west"] = true
			else:
				east_x = maxf(east_x, centre_x)
				sides["east"] = true
	if not sides["north"] or not sides["south"] or not sides["west"] or not sides["east"]:
		return []
	var corners: Array[Vector2] = [
		Vector2(west_x, north_z),
		Vector2(east_x, north_z),
		Vector2(east_x, south_z),
		Vector2(west_x, south_z),
	]
	return corners


## The camp roosts: a camp point is a roost when the horde cannot reach it. The walk
## seeds on every door gap cell of the camp's room (the horde arrives through the priced
## door) and floods the walkable grid; a camp point no flood reaches is a roost. The
## camp point's own cell must stand and be clear for the 0.8 m capsule (the pinned
## player radius). A camp the horde reaches only as a point, never with a body, is an
## advisory: the zombie's capsule radius is not pinned anywhere yet, so the honest
## report is the point result plus the body result, not a fix.
static func _camp_roosts(grid: Dictionary, findings: Array[Dictionary]) -> void:
	var rooms: Array = grid["rooms"]
	var walkable: PackedByteArray = grid["walkable"]
	var body_ok: PackedByteArray = grid["body_ok"]
	for camp_found in grid["camps"]:
		var camp := camp_found as Node3D
		var room: Node = camp.get_parent()
		if not rooms.has(room):
			findings.append(
				_finding(
					KIND_SCENE_FIX, "roost", str(camp.get_path()) + " stands outside every room"
				)
			)
			continue
		var room_index := rooms.find(room)
		var camp_point := Vector2(camp.global_position.x, camp.global_position.z)
		var cell := _nearest_walkable_cell(grid, camp_point, CAMP_CELL_REACH_M, true)
		if cell.x < 0:
			var nearest_body := _nearest_walkable_cell(grid, camp_point, INF, true)
			var detail := "none within " + str(CAMP_CELL_REACH_M) + " m"
			if nearest_body.x >= 0:
				detail = (
					"the nearest is %.2f m away"
					% _cell_centre(nearest_body.x, nearest_body.y).distance_to(camp_point)
				)
			findings.append(
				_finding(
					KIND_SCENE_FIX,
					"roost",
					(
						"%s has no walkable, body-clear cell within %s m of its camp point: %s"
						% [room.name, CAMP_CELL_REACH_M, detail]
					)
				)
			)
			continue
		var camp_index := _cell_index(cell.x, cell.y)
		if body_ok[camp_index] != 1:
			findings.append(
				_finding(
					KIND_SCENE_FIX,
					"roost",
					str(room.name) + "'s camp point stands where the 0.8 m capsule clips a solid"
				)
			)
			continue
		# The horde's walk: every door gap cell of the room, flooded.
		var seeds: Array[int] = []
		for door_found in MARKERS.door_markers(room):
			var door := door_found as Node3D
			var dp := Vector2(door.global_position.x, door.global_position.z)
			var gap := _cells_in_rect(dp, DOOR_GAP_HALF_WIDTH_M, DOOR_GAP_HALF_DEPTH_M)
			for i in gap.size():
				if gap[i] == 1 and walkable[i] == 1:
					seeds.append(i)
		if seeds.is_empty():
			findings.append(
				_finding(
					KIND_SCENE_FIX,
					"roost",
					str(room.name) + " has no walkable door gap cell to seed the horde's walk"
				)
			)
			continue
		var blocked := PackedByteArray()
		blocked.resize(walkable.size())
		var result := _flood(grid, seeds, blocked)
		var visited: PackedByteArray = result["visited"]
		if visited[camp_index] != 1:
			findings.append(
				_finding(
					KIND_SCENE_FIX,
					"roost",
					(
						"%s is a roost: the horde cannot reach it from any door of %s"
						% [camp.name, room.name]
					)
				)
			)
			continue
		# The body walk: the same seeds over the body-clear cells.
		var body_blocked := PackedByteArray()
		body_blocked.resize(walkable.size())
		for i in walkable.size():
			body_blocked[i] = 1 if body_ok[i] != 1 else 0
		var body_result := _flood(grid, seeds, body_blocked)
		var body_visited: PackedByteArray = body_result["visited"]
		if body_visited[camp_index] != 1:
			var text := "%s is reached by the horde only as a point path" % camp.name
			text += ", never with a 0.8 m body (the zombie capsule is not pinned yet)"
			findings.append(_finding(KIND_ADVISORY, "roost", text))
	print(
		(
			"map_sweep: roosts: %d camp points, the horde's reach checked point and body"
			% (grid["camps"] as Array).size()
		)
	)


## The nearest cell to `point` within `reach` that is walkable and body-clear.
## Vector2i(-1, -1) when there is none.
static func _nearest_walkable_cell(
	grid: Dictionary, point: Vector2, reach: float, body: bool
) -> Vector2i:
	var walkable: PackedByteArray = grid["walkable"]
	var body_ok: PackedByteArray = grid["body_ok"]
	var best := Vector2i(-1, -1)
	var best_distance := INF
	for iz in GRID_CELLS:
		for ix in GRID_CELLS:
			var index := _cell_index(ix, iz)
			if walkable[index] != 1 or (body and body_ok[index] != 1):
				continue
			var centre := _cell_centre(ix, iz)
			var distance := centre.distance_to(point)
			if distance <= reach and distance < best_distance:
				best_distance = distance
				best = Vector2i(ix, iz)
	return best


## The route bodies: every room's HiddenRoute and EmergencyRoute polylines, sampled at
## the tests' 0.25 m step, each exact sample point checked with the tests' own
## walkability criterion (on the ring or the room floor, never strictly inside a solid)
## and with the pinned body radius: a sample whose exact point stands less than 0.4 m
## from a solid is point-walkable but not body-walkable — reported honestly, not fixed
## (the Task 5 carry: the NW route hugs the north wall's face and the arena stub's face,
## the SE end stands 0.25 m off its baffle; the props task owns them). The world-AABB
## measurement is conservative for rotated blocks: a rotated segment's box is wider than
## the segment, so a tight reading near a chamfer or an arc may overstate the touch.
## Vacuous-pass controls: a renamed or emptied route is a finding; the sweep walks >= 1 route.
static func _route_bodies(grid: Dictionary, findings: Array[Dictionary]) -> void:
	var room_floors: Array = grid["room_floors"]
	var ring_floors: Array = grid["ring_floors"]
	var solids: Array = grid["solids"]
	var route_names := ["HiddenRoute", "EmergencyRoute"]
	var tight_routes := 0
	var walked_routes := 0
	for i in grid["rooms"].size():
		var room: Node = grid["rooms"][i]
		var room_floor: AABB = room_floors[i]
		for route_name in route_names:
			var label := str(room.name) + "/" + str(route_name)
			var route: Node = room.get_node_or_null(route_name)
			if route == null:
				findings.append(_finding(KIND_SCENE_FIX, "routes", label + " carries no route"))
				continue
			var points: Array[Vector2] = []
			for waypoint in route.get_children():
				var wp: Vector3 = waypoint.global_position
				points.append(Vector2(wp.x, wp.z))
			if points.size() < 2:
				findings.append(
					_finding(KIND_SCENE_FIX, "routes", label + " has fewer than 2 waypoints")
				)
				continue
			walked_routes += 1
			var samples := _sample_polyline(points)
			var off_floor := 0
			var first_off := Vector2.ZERO
			var tight := 0
			var worst := INF
			var worst_point := Vector2.ZERO
			for sample in samples:
				var on_floor := _point_in_aabb(sample, room_floor)
				if not on_floor:
					for ring in ring_floors:
						if _point_in_aabb(sample, ring):
							on_floor = true
							break
				var in_solid := false
				for aabb in solids:
					if _point_inside_solid(sample, aabb):
						in_solid = true
						break
				if not on_floor or in_solid:
					off_floor += 1
					if off_floor == 1:
						first_off = sample
					continue
				var clearance := _nearest_solid_distance(sample, solids)
				if clearance < BODY_RADIUS_M - TOLERANCE_M:
					tight += 1
					if clearance < worst:
						worst = clearance
						worst_point = sample
			if off_floor > 0:
				findings.append(
					_finding(
						KIND_SCENE_FIX,
						"routes",
						(
							"%s: %d samples stand off the walkable floor, first at %s"
							% [label, off_floor, first_off]
						)
					)
				)
			if tight > 0:
				tight_routes += 1
				findings.append(
					_finding(
						KIND_ADVISORY,
						"routes",
						(
							(
								"%s: %d of %d samples are point-walkable but not body-walkable"
								% [label, tight, samples.size()]
							)
							+ " for the 0.8 m capsule; the worst is "
							+ str(worst_point)
							+ " at %.2f m clearance (world-AABB measurement," % worst
							+ " conservative for rotated blocks)"
						)
					)
				)
	if walked_routes == 0:
		findings.append(_finding(KIND_SCENE_FIX, "routes", "the sweep walked no routes at all"))
	if tight_routes == 0:
		print("map_sweep: routes: %d walked, every sample clear for the capsule" % walked_routes)


## A point inside the box's footprint, ends included (the choke test's containment).
static func _point_in_aabb(point: Vector2, aabb: AABB) -> bool:
	return (
		point.x >= aabb.position.x
		and point.x <= aabb.end.x
		and point.y >= aabb.position.z
		and point.y <= aabb.end.z
	)


## Samples along the polyline through `points` at the tests' 0.25 m step, endpoints
## included (the choke and landmark tests' sampler).
static func _sample_polyline(points: Array[Vector2]) -> Array[Vector2]:
	var samples: Array[Vector2] = []
	for i in range(points.size() - 1):
		var from: Vector2 = points[i]
		var to: Vector2 = points[i + 1]
		var steps := int(ceil(from.distance_to(to) / CELL_M))
		for s in steps:
			samples.append(from.lerp(to, float(s) / float(steps)))
	if points.size() > 0:
		samples.append(points[points.size() - 1])
	return samples


## The shortest distance from the point to any solid's footprint (INF when there are
## none): the clearance a body-walkability failure reports.
static func _nearest_solid_distance(point: Vector2, solids: Array) -> float:
	var nearest := INF
	for aabb in solids:
		nearest = minf(nearest, _distance_to_box(point, aabb))
	return nearest


## The spawn volumes pairwise: two volumes' boxes overlapping means the spawn director
## would drop the dead into another zone's space (the Task 4 review's deferred minor —
## the sweep's volume scan closes it).
static func _volume_overlap(grid: Dictionary, findings: Array[Dictionary]) -> void:
	var volumes: Array = grid["volumes"]
	var boxes: Array[AABB] = []
	for volume_found in volumes:
		var aabb := MARKERS.world_aabb(volume_found as Node3D)
		if aabb.size == Vector3.ZERO:
			findings.append(
				_finding(
					KIND_SCENE_FIX,
					"volumes",
					str((volume_found as Node3D).name) + " has no measurable box"
				)
			)
			continue
		boxes.append(aabb)
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			if boxes[i].intersects(boxes[j]):
				findings.append(
					_finding(
						KIND_SCENE_FIX,
						"volumes",
						"the spawn volumes %s and %s overlap" % [volumes[i].name, volumes[j].name]
					)
				)
	print("map_sweep: volumes: %d volumes checked pairwise for overlap" % boxes.size())


static func _points_text(points: Array[Vector2]) -> String:
	var parts: Array[String] = []
	for point in points:
		parts.append(str(point))
	return " -> ".join(parts)
