extends Node3D
## A priced door of the first map: the only edges between the rooms and the ring that cost
## points to open. The economy (#8) reads `cost`; `opens_to` names the room the door opens
## into, so a purchase reads as new kiting geometry on the shared loop.
## Found by `map_markers.gd`'s collectors; no `class_name`.

## What opening this door costs in round points (the band: first doors 500-750, later doors
## up to 1,200).
@export var cost: int = 0
## The room node the door opens into.
@export var opens_to: NodePath
## Whether the economy (#8) has bought this door open: it sets this on purchase. While the
## door is unbought, the room's escape gap gates player re-entry at the gap (issue #14's
## ruling); the marker itself carries no logic — the gate reads this and the economy writes it.
@export var bought: bool = false
