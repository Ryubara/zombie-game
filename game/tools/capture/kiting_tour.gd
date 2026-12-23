## Walks one of the first map's three kiting geometries at eye height and records it.
##
## The phase is pinned by the thin subclasses `kiting_circle.gd`, `kiting_loop.gd` and
## `kiting_slip.gd`, each run through its wrapper scene: "circle" circles the CircleArena
## in RoomNorthWest, "loop" runs one lap of the LoopPath corridor in RoomSouthEast, "slip"
## reverse-kites out of the CrescentGaps ring in RoomSouthWest through its door-facing
## gap. Run each through the kit (frames land where --out says), e.g.
## `gds capture frames --project game --scene res://tools/capture/kiting_circle.tscn`
## `--seconds 4 --fps 10 --name kiting-circle --out <scratch>/map-blockout/kiting-circle`
## and likewise for kiting_loop.tscn and kiting_slip.tscn. It lives in tools/, which
## the export leaves out, and nothing in the game refers to it.
extends Node

## The camera's eye height in metres: the blockout has no player body yet, so the walk is
## filmed where a standing player's eye would be.
const EYE_M := 1.7

## Which walk to film; the phase-pinned subclass scripts set it at instantiation.
var phase := "circle"

var _path: Array[Vector3] = []
var _frame := 0


func _ready() -> void:
	_path = _build_path()
	_show_step(0)


func _process(_delta: float) -> void:
	# The frame written is the one the last call set up, so the step is chosen a frame ahead.
	_frame += 1
	_show_step(_frame)


func _show_step(step: int) -> void:
	if step >= _path.size():
		get_tree().quit()
		return
	var camera: Camera3D = $Camera
	var point := _path[step]
	camera.position = Vector3(point.x, EYE_M, point.z)
	# Look where the walk goes next; the last step looks along its own direction.
	var ahead := _path[mini(step + 1, _path.size() - 1)]
	var look := Vector3(ahead.x, EYE_M, ahead.z)
	if look.distance_to(camera.position) < 0.01:
		look = camera.position + Vector3(0.0, 0.0, 1.0)
	camera.look_at(look)


## The arena walk: one full circle of the open area, 6 m from its centre (the walls' inner
## faces stand 8 m out on the axes and round off from there).
func _circle_path() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in 24:
		var angle := TAU * float(i) / 24.0
		points.append(Vector3(-12.0 + 6.0 * cos(angle), 0.0, -12.0 + 6.0 * sin(angle)))
	return points


## The loop lap: one circuit of the corridor around the LoopPath core, on its centre line
## (2 m off the core's faces, the corridor's middle between core and room wall).
func _loop_path() -> Array[Vector3]:
	var points: Array[Vector3] = []
	var corners: Array[Vector2] = [
		Vector2(12.0, 21.0),
		Vector2(3.0, 21.0),
		Vector2(3.0, 3.0),
		Vector2(21.0, 3.0),
		Vector2(21.0, 21.0),
	]
	for i in corners.size():
		var from := corners[i]
		var to := corners[(i + 1) % corners.size()]
		var steps := int(round(from.distance_to(to) / 2.0))
		for s in steps:
			var point := from.lerp(to, float(s) / float(steps))
			points.append(Vector3(point.x, 0.0, point.y))
	return points


## The reverse-kite slip: from inside the crescent ring, straight out through its gap that
## faces the room's door (+z), ending a step inside the room's door strip.
func _slip_path() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for z in [13.0, 14.5, 16.0, 17.5, 19.0, 20.5, 22.0]:
		points.append(Vector3(-12.0, 0.0, z))
	return points


func _build_path() -> Array[Vector3]:
	match phase:
		"circle":
			return _circle_path()
		"loop":
			return _loop_path()
		"slip":
			return _slip_path()
	return []
