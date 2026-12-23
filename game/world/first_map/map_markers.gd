extends Node3D
## The first map's marker nodes, the ones the later systems read: the spawn director (#7), the
## door economy (#8) and the HUD (#9) find them here, by their script. No `class_name`: the
## markers are found by `map_markers.gd`'s collectors, not by a global registry.
##
## The five kinds live beside this file, one script each: `SpawnVolume` (an `Area3D` with
## `gates_to`, naming a door or a boarded window), `DoorMarker` (a `Node3D` with `cost` and
## `opens_to`), `BoardedWindow` (a `Node3D` with `boards`, `boards_max`, `opens_to` and a
## `board_placed` signal), `Landmark` and `CampPoint` (plain `Node3D`s). A scene node can only
## carry the primary class of a script file, so each kind needs its own file; this one holds
## the helpers that read them.

## The standing player's eye height in metres: the map's visibility tests cast their rays
## at it and the capture tours film at it, so the sweep covers what the tests assert. The
## player capsule stands 1.8 m (main.tscn), so the eye sits near the top of the head.
const PLAYER_EYE_M := 1.7
## A floor block's top face sits at floor level, y 0 (the ring and room floors are 1 m
## blocks centred on y -0.5), within this tolerance.
const FLOOR_TOP_TOLERANCE_M := 0.01

## The BoardedWindow marker's script, loaded once: the collector and the gate check below
## both read it.
const BOARDED_WINDOW_SCRIPT := preload("res://world/first_map/boarded_window.gd")


## True when the node is a floor block: its measured box's top face is at floor level.
## The map's solid sets exclude a Ring child only when it is one — anything else
## standing under Ring is wall or prop geometry, solid and not walkable (issue #20's
## narrowing of the whole-Ring-subtree exclusion).
static func is_floor_block(node: Node3D) -> bool:
	return world_aabb(node).end.y <= FLOOR_TOP_TOLERANCE_M


## The world-space axis-aligned box of a marker or block: its mesh, or its collision shapes
## when it has no mesh (a spawn volume is a shape only). Only box-shaped collisions are
## measured; anything else fails loudly: `push_error` plus a zero-sized sentinel box, which
## callers must never read as a real (empty) footprint — a shape-less node measured here
## would otherwise pass every intersection test vacuously.
static func world_aabb(node: Node3D) -> AABB:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh:
			return mesh_instance.global_transform * mesh_instance.mesh.get_aabb()
	for child in node.get_children():
		if child is CollisionShape3D:
			var shape := (child as CollisionShape3D).shape
			if shape is BoxShape3D:
				var size: Vector3 = (shape as BoxShape3D).size
				return child.global_transform * AABB(-size / 2.0, size)
	push_error(
		"map_markers.world_aabb: %s has no mesh and no BoxShape3D collision child" % str(node.name)
	)
	return AABB()


## Every DoorMarker under `root`, in tree order.
static func door_markers(root: Node) -> Array[Node]:
	return _with_script(root, preload("res://world/first_map/door_marker.gd"))


## Every SpawnVolume under `root`, in tree order.
static func spawn_volumes(root: Node) -> Array[Node]:
	return _with_script(root, preload("res://world/first_map/spawn_volume.gd"))


## Every Landmark under `root`, in tree order.
static func landmarks(root: Node) -> Array[Node]:
	return _with_script(root, preload("res://world/first_map/landmark.gd"))


## Every CampPoint under `root`, in tree order.
static func camp_points(root: Node) -> Array[Node]:
	return _with_script(root, preload("res://world/first_map/camp_point.gd"))


## Every BoardedWindow under `root`, in tree order.
static func boarded_windows(root: Node) -> Array[Node]:
	return _with_script(root, BOARDED_WINDOW_SCRIPT)


## True when the node is one of the map's boarded windows: the spawn director reads the
## window route as an always-open gate, so it must tell a window from a priced door.
static func is_boarded_window(node: Node) -> bool:
	return node != null and node.get_script() == BOARDED_WINDOW_SCRIPT


static func _with_script(root: Node, script: Script) -> Array[Node]:
	var found: Array[Node] = []
	var every: Array[Node] = [root]
	every.append_array(root.find_children("*", "Node", true, false))
	for node in every:
		if node.get_script() == script:
			found.append(node)
	return found
