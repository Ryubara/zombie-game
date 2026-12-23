# The arena fixture's floor: bakes the navmesh from the arena's static colliders when the scene
# enters the tree. The crowds lesson (kit docs/engines/godot/crowds.md) is that a crowd must be
# given its floor: the region parses the floor and walls it walks on, never an assumed flat lot.
extends Node3D

# The navmesh settings the zombie's agent expects: its own radius and height, on quarter-metre
# cells like the crowds spike measured.
const CELL_SIZE := 0.25
const AGENT_RADIUS := 0.4
const AGENT_HEIGHT := 1.8


func _ready() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.cell_size = CELL_SIZE
	nav_mesh.cell_height = CELL_SIZE
	nav_mesh.agent_radius = AGENT_RADIUS
	nav_mesh.agent_height = AGENT_HEIGHT
	nav_mesh.agent_max_climb = 0.5
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav_mesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	$NavigationRegion3D.navigation_mesh = nav_mesh
