## Films the first map's review sweep: the ring loop the sweep walks, each door from the
## ring outside it, and each camp room's escape route — the paths the sweep probe
## (tools/probes/map_sweep.gd) checks, from the player's eye. The run also executes the
## sweep and prints its findings, so the capture folder's godot.log holds the verdict
## beside the frames. The shots are read from the map instance's markers and from the
## probe's own ring geometry, so the tour never hard-codes a position. Run it through
## the kit, e.g. `gds capture frames --project game --scene
## res://tools/capture/map_sweep_tour.tscn` `--seconds 12 --fps 10 --name map-sweep
## --out <scratch>/map-blockout/map-sweep` and read the sheet. It lives in tools/, which
## the export leaves out, and nothing in the game refers to it.
extends Node

## The camera's eye height in metres, the same standing-player height the kiting and
## hidden-route tours film at.
const EYE_M := 1.7
## Metres between the camera's steps along the ring loop.
const RING_STEP_M := 4.0
## Metres between the camera's steps along an escape route.
const ROUTE_STEP_M := 1.5
## Frames each static door view is held, so the sheet shows every door clearly.
const DOOR_HOLD_FRAMES := 3
## Metres the door view stands off the door, on the ring side of it.
const DOOR_VIEW_OFF_M := 2.5

const MARKERS := preload("res://world/first_map/map_markers.gd")
const SWEEP := preload("res://tools/probes/map_sweep.gd")

## The shots in filming order: each is {"pos": Vector3, "look": Vector3}, at eye height.
var _shots: Array[Dictionary] = []
var _frame := 0
var _built := false


func _ready() -> void:
	# The markers' collision needs a physics tick before the sweep measures the scene.
	await get_tree().physics_frame
	_build_shots()
	_built = true
	if not _shots.is_empty():
		print("map_sweep_tour: %d shots" % _shots.size())
		_show_shot(0)


func _process(_delta: float) -> void:
	# The frame written is the one the last call set up, so the shot is chosen a frame ahead.
	if not _built:
		return
	_frame += 1
	_show_shot(_frame)


func _show_shot(step: int) -> void:
	if step >= _shots.size():
		get_tree().quit()
		return
	var shot: Dictionary = _shots[step]
	var camera: Camera3D = $Camera
	camera.position = shot["pos"]
	camera.look_at(shot["look"])


## Runs the sweep and prints its verdict beside the frames it films.
func _print_sweep(map: Node3D) -> void:
	var findings := SWEEP.sweep(map)
	var counts := SWEEP.count_kinds(findings)
	for finding in findings:
		print("map_sweep_tour: FINDING [%s] %s" % [finding["kind"], finding["text"]])
	print(
		(
			"map_sweep_tour: summary: %d scene-fix, %d design-question, %d advisory findings"
			% [counts["scene-fix"], counts["design-question"], counts["advisory"]]
		)
	)


## Walks a polyline at eye height in ROUTE_STEP_M steps, looking where it goes; the last
## step looks back along the route so a route ending at a wall does not close its sweep
## on the wall's face.
func _walk_polyline(points: Array[Vector3]) -> Array[Vector3]:
	var samples: Array[Vector3] = []
	for i in range(points.size() - 1):
		var steps := int(ceil(points[i].distance_to(points[i + 1]) / ROUTE_STEP_M))
		for s in steps:
			samples.append(points[i].lerp(points[i + 1], float(s) / float(steps)))
	if not points.is_empty():
		samples.append(points[points.size() - 1])
	return samples


func _build_shots() -> void:
	var map := $Map as Node3D
	_print_sweep(map)
	# Pass 1: the ring loop, walked at eye height, looking where the loop goes.
	var corners := SWEEP.ring_centre_corners(map)
	var ring_samples: Array[Vector3] = []
	for i in range(corners.size()):
		var from := corners[i]
		var to := corners[(i + 1) % corners.size()]
		var steps := int(ceil(from.distance_to(to) / RING_STEP_M))
		for s in steps:
			var p := from.lerp(to, float(s) / float(steps))
			ring_samples.append(Vector3(p.x, EYE_M, p.y))
	for i in range(ring_samples.size()):
		var look := ring_samples[mini(i + 1, ring_samples.size() - 1)]
		if look.distance_to(ring_samples[i]) < 0.01:
			look = ring_samples[i - 1]
		_shots.append({"pos": ring_samples[i], "look": look})
	# Pass 2: each door from the ring outside it, looking at the door it opens.
	for door in MARKERS.door_markers(map):
		var room := door.get_node_or_null(door.get(&"opens_to")) as Node3D
		if room == null:
			continue
		var floor_box := MARKERS.world_aabb(room.get_node("Floor"))
		var room_centre := Vector2(
			(floor_box.position.x + floor_box.end.x) * 0.5,
			(floor_box.position.z + floor_box.end.z) * 0.5
		)
		var door_pos := Vector2(door.global_position.x, door.global_position.z)
		var outward := (door_pos - room_centre).normalized()
		var eye := Vector3(
			door_pos.x + outward.x * DOOR_VIEW_OFF_M,
			EYE_M,
			door_pos.y + outward.y * DOOR_VIEW_OFF_M
		)
		var target := Vector3(door_pos.x, EYE_M, door_pos.y)
		for _hold in DOOR_HOLD_FRAMES:
			_shots.append({"pos": eye, "look": target})
	# Pass 3: each camp room's escape route, walked from its mouth to its landing.
	for room in map.get_node("Rooms").get_children():
		var route := room.get_node_or_null("EmergencyRoute")
		if route == null:
			continue
		var points: Array[Vector3] = []
		for waypoint in route.get_children():
			var p: Vector3 = waypoint.global_position
			points.append(Vector3(p.x, EYE_M, p.z))
		var samples := _walk_polyline(points)
		for i in range(samples.size()):
			var look := samples[mini(i + 1, samples.size() - 1)]
			if look.distance_to(samples[i]) < 0.01 and i > 0:
				look = samples[i - 1]
			_shots.append({"pos": samples[i], "look": look})
