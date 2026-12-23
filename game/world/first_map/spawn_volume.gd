extends Area3D
## A volume of the first map where the dead arrive: it sits outside every walkable area and
## opens with the gate its `gates_to` names — a DoorMarker (the zone opens when the door is
## bought) or a BoardedWindow (the window route is open from run start, the maintainer's
## session-9 ruling on #33; the spawn director, #7, reads it; pathing from a volume searches
## a bounded distance, ~13 m, before giving up). Found by `map_markers.gd`'s collectors;
## no `class_name`.

## The DoorMarker or BoardedWindow whose opening gates this volume.
@export var gates_to: NodePath
