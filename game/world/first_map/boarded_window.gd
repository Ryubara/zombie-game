extends Node3D
## A boarded window of the first map (docs/design/map.md, Doors and Spawns): an opening in
## a room's wall where the dead enter — "zombies only enter where a window or board
## exists" — and the micro economy the repair treadmill runs on: the player boards the
## window for the table's board row (numbers.md: a boarded window repaired 10 per board)
## and the spawn director's window route gates to this node, its zone open from run start
## (no purchase; the maintainer's session-9 ruling on #33). Like the other markers it
## carries the map's data, not the systems' logic: the economy pays from its
## `board_placed` signal (the round runner wires it) and the player's interact scan reads
## it duck-typed, as the door economy reads the doors.
##
## Found by `map_markers.gd`'s collectors; no `class_name`.

## Emitted each time a board is placed, carrying the window's new board count. The round
## runner pays the table's board row from it.
signal board_placed(board_count: int)

## The window's board capacity: the figure the scene carries, the number of boards a full
## repair cycle places (numbers.md pins the per-board payout, not the count; the count is
## this lane's ledgered figure — enough that round 1's kills plus the boards reach the
## first door's 500, docs/design/map.md: early doors are affordable within about one round
## of farming).
@export var boards_max: int = 0
## The room node the window opens into, read by the spawn director's zone rule like a
## door's `opens_to`.
@export var opens_to: NodePath

## The boards standing now: 0 at a fresh run — the window starts open, the player boards
## it (docs/design/index.md, The loop: "boards the one open window to slow the first
## round").
var boards := 0


func _init() -> void:
	# The player's interact scan finds the map's windows by this group, as the rig's
	# damage entry finds the zombies by theirs.
	add_to_group(&"boarded_windows")


func _ready() -> void:
	_sync_board_visuals()


## Places one board: false when the window already stands at its capacity (nothing to
## repair, nothing paid). A placed board announces the new count through `board_placed`.
func place_board() -> bool:
	if boards >= boards_max:
		return false
	boards += 1
	_sync_board_visuals()
	board_placed.emit(boards)
	return true


## The scene's `Board*` children stand for the window's boards: each visible board is one
## placed, in tree order. The visuals carry no collision — the navmesh keeps parsing the
## window gap walkable; the boards are the blockout's telling of the repair, not a barrier
## the dead collide with.
func _sync_board_visuals() -> void:
	var placed := 0
	for child in get_children():
		if str(child.name).begins_with("Board"):
			child.visible = placed < boards
			placed += 1
