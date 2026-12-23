extends Area3D
## The player re-entry gate of one camp room's escape gap (issue #14's ruling, implemented
## under #20): the gap stays a physical opening — this area senses characters but never
## physically blocks, so zombies keep both directions. While the room's door is unbought
## (`DoorMarker.bought`, set by the economy #8), a `Player`-group body crossing inward has
## its inward motion stopped at the gap's outer face; outward motion is never touched, and
## a bought door carries the player through the gap both ways. The scene places one gate
## per camp room; like the markers beside it, no `class_name`.

## The group the player rig carries (main.tscn): only a body in it is gated.
const PLAYER_GROUP := "Player"
## The player capsule's radius — main.tscn's Resource_capsule, the value the choke test
## pins: a stopped body keeps its capsule surface off the gap's outer face by this much.
const PLAYER_CAPSULE_RADIUS_M := 0.4
## The sensing box reaches this far past the gap's outer face (the ring side), so a body
## stopped at the face still overlaps the area and stays gated.
const OUTWARD_EXTENSION_M := 0.5

const MARKERS := preload("res://world/first_map/map_markers.gd")
const DOOR_MARKER := preload("res://world/first_map/door_marker.gd")

## The room's DoorMarker whose purchase opens this gate.
@export var door: NodePath

var _door: Node3D
var _inward := Vector3.ZERO
var _box_size := Vector3.ZERO


func _ready() -> void:
	_door = get_node_or_null(door) as Node3D
	if _door == null or _door.get_script() != DOOR_MARKER:
		push_error("escape_gate: %s has no DoorMarker at %s" % [name, door])
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	var box := shape_node.shape as BoxShape3D if shape_node != null else null
	if box == null:
		push_error("escape_gate: %s has no BoxShape3D sensing shape" % name)
	else:
		_box_size = box.size
		_inward = _inward_axis()


## The gate is open once the economy has bought the door. The check runs every physics
## step: the player's own movement step re-sets its velocity from input each frame, so a
## one-shot signal could not hold a body at the face.
func _physics_process(_delta: float) -> void:
	if _inward == Vector3.ZERO or _door == null or bool(_door.get("bought")):
		return
	for body in get_overlapping_bodies():
		if not body is CharacterBody3D or not body.is_in_group(PLAYER_GROUP):
			continue
		_stop_inward_crossing(body as CharacterBody3D)


## A body moving inward past the stop plane is clamped back to it: its capsule surface at
## the gap's outer face. Outward (or still) motion is never touched — a body leaving the
## room passes freely — and a body whose centre is past the wall's room-side face is in
## the room, not crossing, so it is left alone however it got there.
func _stop_inward_crossing(body: CharacterBody3D) -> void:
	if body.velocity.dot(_inward) <= 0.0:
		return
	var signed := (body.global_position - global_position).dot(_inward)
	var stop := _stop_plane_offset()
	var inner := _box_along_half()
	if signed <= stop or signed > inner:
		return
	body.global_position -= _inward * (signed - stop)


## The inward axis: the XZ unit vector from the gate toward the room's floor centre,
## snapped to its dominant axis. Every first-map gap sits in an axis-aligned wall, so the
## snap recovers the wall normal exactly; the diagonal's smaller leg is the gap's offset
## along the wall, not a crossing direction. Zero when there is no floor to aim at.
func _inward_axis() -> Vector3:
	var room: Node = get_parent()
	var to_room := Vector3.ZERO
	for node in room.get_children():
		if node is MeshInstance3D and str(node.name).begins_with("Floor"):
			to_room = MARKERS.world_aabb(node as MeshInstance3D).get_center() - global_position
			break
	to_room.y = 0.0
	if to_room.length_squared() < 0.0001:
		push_error("escape_gate: %s has no room floor to aim its inward axis at" % name)
		return Vector3.ZERO
	if absf(to_room.x) >= absf(to_room.z):
		return Vector3.RIGHT * signf(to_room.x)
	return Vector3.FORWARD * signf(to_room.z)


## The stop plane's offset along the inward axis, from the gate's centre: the gap's outer
## face (where the sensing box's outward extension ends) less the capsule radius.
func _stop_plane_offset() -> float:
	return -_box_along_half() + OUTWARD_EXTENSION_M - PLAYER_CAPSULE_RADIUS_M


## The sensing box's half-extent along the axis-aligned `_inward`; the box ends exactly
## at the wall's room-side face, so that offset is also the inner face's.
func _box_along_half() -> float:
	var extent := _box_size.x if absf(_inward.x) >= 0.5 else _box_size.z
	return extent * 0.5
