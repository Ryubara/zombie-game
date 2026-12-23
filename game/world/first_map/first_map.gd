extends Node3D
## The first map's navigation: bakes the walkable navmesh from the map's static colliders
## when the scene enters the tree — the crowds lesson (kit docs/engines/godot/crowds.md,
## height: a crowd off physics must be given its floor) that the test arena's fixture
## already carries: the region parses the floors, the ring, the spawn-approach aprons and
## the walls it walks between, never an assumed flat lot. A runtime bake keeps the mesh
## and the geometry in step; the whole map bakes in ~40 ms.
##
## The agent sizes are whole multiples of the 0.25 m cell so the baker ceils nothing
## (crowds.md gotchas): the zombie's steering agent is 0.4 m, but the baker ceils that to
## 0.5 m and 1.8 m to 2.0 m anyway, so the bake asks for the values it would round to.
## The 0.5 m erosion leaves the map's 1.5 m chokes and 2 m door gaps walkable.

# The navmesh settings the zombie's agent expects: quarter-metre cells like the crowds
# spike measured, on the sizes the baker would ceil the agent to regardless.
const CELL_SIZE := 0.25
const AGENT_RADIUS := 0.5
const AGENT_HEIGHT := 2.0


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
