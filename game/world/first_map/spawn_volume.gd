extends Area3D
## A volume of the first map where the dead arrive: it sits outside every walkable area and
## opens with the door its `gates_to` names (the spawn director, #7, reads it; pathing from a
## volume searches a bounded distance, ~13 m, before giving up). Found by `map_markers.gd`'s
## collectors; no `class_name`.

## The DoorMarker whose opening gates this volume.
@export var gates_to: NodePath
