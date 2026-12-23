# The first map's boarded windows (docs/design/map.md, Doors and Spawns; the maintainer's
# session-9 ruling on Ryubara/zombie-game#33): "zombies only enter where a window or board
# exists", and no door is open at the start — so the starting room carries a boarded window
# whose route volume is a spawn candidate from run start, no door is bought at a fresh
# instantiate, and the board data caps at the scene's figure with the placed signal
# carrying the count.
extends GdUnitTestSuite

const SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")

var _map: Node3D


func before_test() -> void:
	_map = auto_free(load(SCENE).instantiate() as Node3D)
	add_child(_map)
	await get_tree().process_frame


## The map carries at least one boarded window, it stands in a camp room and opens to
## that room (the zone rule reads `opens_to` like a door's), it starts unboarded — the
## window is the opening the player boards — and no door is bought at a fresh instantiate:
## the ruling's "no door is open at the start".
func test_the_map_carries_a_boarded_window_in_a_camp_room_and_no_door_is_bought() -> void:
	var windows := MARKERS.boarded_windows(_map)
	(
		assert_int(windows.size())
		. override_failure_message("the map carries no boarded window")
		. is_greater(0)
	)
	for found in windows:
		var window := found as Node3D
		var label := str(window.name)
		var room: Node = window.get_parent()
		(
			assert_bool(room != null and room.is_in_group("CampRoom"))
			. override_failure_message(label + " must stand in a camp room")
			. is_true()
		)
		var opens_to: Node = window.get_node_or_null(window.get(&"opens_to"))
		(
			assert_bool(opens_to == room)
			. override_failure_message(label + " must open to its own room")
			. is_true()
		)
		(
			assert_int(window.get(&"boards_max"))
			. override_failure_message(label + " carries no boards")
			. is_greater(0)
		)
		(
			assert_int(window.get(&"boards"))
			. override_failure_message(label + " must start unboarded")
			. is_equal(0)
		)
	for door in MARKERS.door_markers(_map):
		(
			assert_bool(door.get(&"bought"))
			. override_failure_message(str(door.name) + " is bought at a fresh run")
			. is_false()
		)


## The window route: at least one spawn volume gates to the boarded window, so the zone
## is open from run start without a purchase (the spawn director reads the window as an
## always-open gate). The volume's clearance and search-bound pins are asserted by
## test_first_map_spawns.gd over every spawn volume, this one included.
func test_a_spawn_volume_gates_to_the_boarded_window() -> void:
	var windows := MARKERS.boarded_windows(_map)
	assert_int(windows.size()).is_greater(0)
	var volumes := MARKERS.spawn_volumes(_map)
	var gated := 0
	for found in volumes:
		var volume := found as Node
		var gate: Node = volume.get_node_or_null(volume.get(&"gates_to"))
		if gate != null and windows.has(gate):
			gated += 1
	(
		assert_int(gated)
		. override_failure_message("no spawn volume gates to a boarded window")
		. is_greater(0)
	)


## The board data: `place_board` adds one board per call and reports it through
## `board_placed` with the new count, and refuses (false, no signal) once the window
## stands at its scene figure.
func test_place_board_caps_at_the_scene_figure_and_announces_the_count() -> void:
	var windows := MARKERS.boarded_windows(_map)
	assert_int(windows.size()).is_greater(0)
	var window: Node3D = windows[0]
	var counts: Array[int] = []
	window.connect(&"board_placed", func(count: int) -> void: counts.append(count))
	var boards_max: int = window.get(&"boards_max")
	for _board in range(boards_max):
		assert_bool(window.call(&"place_board")).is_true()
	var expected: Array[int] = []
	for n in range(1, boards_max + 1):
		expected.append(n)
	assert_array(counts).is_equal(expected)
	assert_int(window.get(&"boards")).is_equal(boards_max)
	assert_bool(window.call(&"place_board")).is_false()
	assert_int(counts.size()).is_equal(boards_max)
	assert_int(window.get(&"boards")).is_equal(boards_max)
