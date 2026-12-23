## Films the first map's landmark views and its hidden spawn routes at eye height.
##
## One sweep, two passes: every CampPoint looks at the landmarks it can actually see
## (Task 5's visibility contract, filmed), then every room's HiddenRoute is walked from
## its door mouth to its end, looking where the route goes — the proof that a hidden
## route reads as a route and not as a wall. The shots are read from the map instance's
## markers, so the tour never hard-codes a position. Run it through the kit, e.g.
## `gds capture frames --project game --scene res://tools/capture/hidden_route_tour.tscn`
## `--seconds 14 --fps 10 --name hidden-routes --out <scratch>/map-blockout/hidden-routes`
## and read the sheet. It lives in tools/, which the export leaves out, and nothing in
## the game refers to it.
extends Node

## The camera's eye height in metres: the blockout has no player body yet, so the sweep is
## filmed where a standing player's eye would be (the kiting tours' height).
const EYE_M := 1.7
## Frames each camp-point landmark view is held, so the sheet shows every view clearly.
const HOLD_FRAMES := 8
## Metres between the camera's steps along a hidden route's polyline.
const ROUTE_STEP_M := 1.5

const MARKERS := preload("res://world/first_map/map_markers.gd")

## The shots in filming order: each is {"pos": Vector3, "look": Vector3}, at eye height.
var _shots: Array[Dictionary] = []
var _frame := 0
var _built := false


func _ready() -> void:
	# The markers' collision needs a physics tick before a ray can be cast at it.
	await get_tree().physics_frame
	_build_shots()
	_built = true
	if not _shots.is_empty():
		print("hidden_route_tour: %d shots" % _shots.size())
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


## True when nothing solid stands between the two eye-height points, the same cast the
## landmark test uses: every block carries collision, so any hit is an obstruction.
func _line_is_clear(map: Node3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := map.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _build_shots() -> void:
	var map := $Map as Node3D
	# Pass 1: every camp point looks at each landmark it can see, in tree order.
	for camp in MARKERS.camp_points(map):
		var eye: Vector3 = camp.global_position + Vector3(0.0, EYE_M, 0.0)
		for landmark in MARKERS.landmarks(map):
			var target: Vector3 = landmark.global_position + Vector3(0.0, EYE_M, 0.0)
			if not _line_is_clear(map, eye, target):
				continue
			for _hold in HOLD_FRAMES:
				_shots.append({"pos": eye, "look": target})
	# Pass 2: walk every hidden route from its mouth to its end, looking ahead.
	for room in map.get_node("Rooms").get_children():
		var route := room.get_node_or_null("HiddenRoute")
		if route == null:
			continue
		var points: Array[Vector3] = []
		for waypoint in route.get_children():
			var p: Vector3 = waypoint.global_position
			points.append(Vector3(p.x, EYE_M, p.z))
		var samples: Array[Vector3] = []
		for i in range(points.size() - 1):
			var steps := int(ceil(points[i].distance_to(points[i + 1]) / ROUTE_STEP_M))
			for s in steps:
				samples.append(points[i].lerp(points[i + 1], float(s) / float(steps)))
		if points.size() > 0:
			samples.append(points[points.size() - 1])
		for i in range(samples.size()):
			var look := samples[mini(i + 1, samples.size() - 1)]
			if look.distance_to(samples[i]) < 0.01:
				# The last step looks back along the route: a route that ends at a
				# baffle would otherwise close its sweep on the baffle's face.
				look = samples[i - 1]
			_shots.append({"pos": samples[i], "look": look})
