# The issue's done criterion (Ryubara/zombie-game#33): round 1 played to completion on the
# REAL first map from a FRESH run state — no harness door-opening. The maintainer's ruling
# (session 9) is that no door is open at the start: the dead arrive through the boarded
# window's route in RoomSouthWest (the room the player spawns facing), the player boards the
# window for the table's board row, and the kills plus the boards fund the first door (500)
# — and no door opens without a purchase. The test prints `window_route_proof:` lines the
# session report quotes.
extends GdUnitTestSuite

const MAP_SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")
## The window route's spawn volume: the one zone open from run start (the boarded window
## gates it; no purchase opens it).
const WINDOW_VOLUME := "SpawnVolumeSouthWestWindow"
## The player's stand: inside RoomSouthWest, 2 m inside the boarded window's wall line —
## within the repair reach the player's interact scan reads.
const PLAYER_AT := Vector3(-19.0, 0.9, 21.5)
## A generous cap: the seeded draws land well within it; the cap only keeps a stuck rule
## from hanging the suite.
const TICK_CAP := 40
## The first door's cost (numbers.md's band floor, and RoomNorthWest's door price).
const FIRST_DOOR_COST := 500


var map: Node3D
var player: Player
var director: SpawnDirector
var ledger: PointsLedger
var runner: RoundRunner
## The starting room's boarded window, found by its scene path.
var window: Node3D
## The map's first-priced door (the 500 one), found by its cost.
var first_door: Node3D


func before_test() -> void:
	map = auto_free(load(MAP_SCENE).instantiate())
	add_child(map)
	await get_tree().physics_frame
	# A camera that looks straight down from the player's stand: its view cone never
	# reaches the outdoor window volume, so no candidate is refused for sight.
	var camera := Camera3D.new()
	camera.position = PLAYER_AT + Vector3(0.0, 0.7, 0.0)
	camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	camera.fov = 60.0
	camera.current = true
	map.add_child(camera)
	player = Player.new()
	player.position = PLAYER_AT
	map.add_child(player)
	# The engine indexes the new body on its next step; settle before the rig is read.
	await get_tree().physics_frame
	# The test drives the interact state by hand: the rig's own physics step must not
	# double-drive the hold it steps.
	player.set_physics_process(false)
	director = SpawnDirector.new()
	map.add_child(director)
	# The test drives tick(); the node's own _process must not double-drive it.
	director.set_process(false)
	director.map_root = map
	director.player = player
	director.rng.seed = 33
	# NO open_door call anywhere in this test: the fresh run state. The window route is
	# the only zone open at run start (the maintainer's session-9 ruling).
	ledger = PointsLedger.new()
	runner = RoundRunner.new()
	map.add_child(runner)
	runner.director = director
	runner.ledger = ledger
	runner.player = player
	# A zero beat makes the round transition synchronous for the proof.
	runner.round_beat_seconds = 0.0
	window = map.get_node_or_null("Rooms/RoomSouthWest/BoardedWindow")
	for door in MARKERS.door_markers(map):
		if int(door.get(&"cost")) == FIRST_DOOR_COST:
			first_door = door


## One board-repair hold, driven the way the player's input layer drives it: the hold
## starts at the common duration and runs to completion in one step.
func _repair_one_board() -> void:
	player.interact.begin_interact(&"board_repair", Player.INTERACT_HOLD_COMMON, 0)
	player.interact.tick(Player.INTERACT_HOLD_COMMON)


func test_round_1_plays_to_completion_from_a_fresh_run_on_the_window_route() -> void:
	# The fresh state: the starting room carries its boarded window, and no door is
	# bought — the ruling's "no door is open at the start".
	(
		assert_object(window)
		. override_failure_message("the starting room carries no boarded window")
		. is_not_null()
	)
	if window == null:
		return
	for door in MARKERS.door_markers(map):
		(
			assert_bool(door.get(&"bought"))
			. override_failure_message(str(door.name) + " is bought at a fresh run")
			. is_false()
		)
	(
		assert_object(first_door)
		. override_failure_message("no %d door on the map" % FIRST_DOOR_COST)
		. is_not_null()
	)
	# The first door cannot be bought at zero points, and a failed buy opens nothing.
	assert_bool(runner.buy_door(first_door)).is_false()
	assert_bool(first_door.get(&"bought")).is_false()
	runner.begin()
	assert_int(runner.current_round).is_equal(1)
	# The loop's telling, in order: the player boards the one open window before the
	# fight — each completed hold places one board and the ledger pays the table's board
	# row — then the round's four zombies land through the window route alone.
	var boards_max: int = window.get(&"boards_max")
	assert_int(boards_max).is_greater(0)
	assert_int(window.get(&"boards")).is_equal(0)
	var board_pay := int(PointsLedger.POINTS_TABLE["board_repair"])
	for _board in range(boards_max):
		var balance_before: int = ledger.balance
		_repair_one_board()
		assert_int(ledger.balance).is_equal(balance_before + board_pay)
	assert_int(window.get(&"boards")).is_equal(boards_max)
	# A full window pays nothing more: the repair hold completes with no board to place.
	var balance_boards: int = ledger.balance
	assert_int(balance_boards).is_equal(boards_max * board_pay)
	_repair_one_board()
	assert_int(ledger.balance).is_equal(balance_boards)
	assert_int(window.get(&"boards")).is_equal(boards_max)
	print(
		(
			"window_route_proof: %d boards repaired for %d; a full window pays nothing"
			% [boards_max, balance_boards]
		)
	)
	# The dead arrive: with every door shut the director's only open candidate is the
	# volume the boarded window gates, and every spawn lands from it.
	var count := SpawnDirector.count_for_round(1, 1)
	var pending: Array[Zombie] = []
	var collector := func(zombie: Zombie) -> void: pending.append(zombie)
	director.zombie_spawned.connect(collector)
	var landed := 0
	var ticks := 0
	while landed < count and ticks < TICK_CAP:
		if pending.is_empty():
			director.tick(SpawnDirector.spawn_delay_for_round(director.round_number))
			ticks += 1
			continue
		var zombie: Zombie = pending.pop_front()
		zombie.take_hit(1, &"torso")
		zombie.take_hit(zombie.health, &"head")
		landed += 1
	director.zombie_spawned.disconnect(collector)
	(
		assert_int(landed)
		. override_failure_message("round 1 landed %d of %d zombies" % [landed, count])
		. is_equal(count)
	)
	assert_int(director.spawn_events.size()).is_equal(count)
	for event in director.spawn_events:
		(
			assert_str(str(event["volume"]))
			. override_failure_message("a spawn landed outside the window route")
			. is_equal(WINDOW_VOLUME)
		)
	print("window_route_proof: all %d round-1 spawns landed via %s" % [count, WINDOW_VOLUME])
	# The kills paid the table: a chip hit plus a headshot kill, per zombie, on top of
	# the boards' pay.
	var kills_pay := count * (
		int(PointsLedger.POINTS_TABLE["hit"]) + int(PointsLedger.POINTS_TABLE["headshot_kill"])
	)
	assert_int(ledger.balance).is_equal(balance_boards + kills_pay)
	# The round's accounting closes on kills plus boards.
	assert_int(runner.points_by_round.get(1, -1)).is_equal(balance_boards + kills_pay)
	# The first door is now purchasable: the buy spends the price, writes the bought
	# flag and opens the zone — and it is the only door that opens, because it is the
	# only one paid for.
	assert_bool(ledger.can_afford(FIRST_DOOR_COST)).is_true()
	assert_bool(runner.buy_door(first_door)).is_true()
	assert_int(ledger.balance).is_equal(balance_boards + kills_pay - FIRST_DOOR_COST)
	assert_bool(first_door.get(&"bought")).is_true()
	for door in MARKERS.door_markers(map):
		if door != first_door:
			(
				assert_bool(door.get(&"bought"))
				. override_failure_message(str(door.name) + " opened without a purchase")
				. is_false()
			)
	print(
		(
			(
				"window_route_proof: round 1 paid %d (%d boards + %d kills); the %d door was "
				% [balance_boards + kills_pay, balance_boards, kills_pay, FIRST_DOOR_COST]
			)
			+ "bought and is the only door opened"
		)
	)