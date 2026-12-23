# On the clock: the round-end beat defers in seconds, not ticks.
# The session orchestrator of issue #8 on the real first map: the round loop advances on the
# director's round_complete with the round-end beat, the points table pays from the zombies'
# landed hits, the ledger spends on purchases and on completed priced interacts, and the
# player's last down ends the run. The stage is the first map with a real Player rig; the
# director's cadence is driven by hand so the accounting is frame-independent.
extends GdUnitTestSuite

const MAP_SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")
## The ring-south stand: outside every room, so the zone rule leaves every open volume a
## candidate and the spawn cadence is the director's alone.
const PLAYER_AT := Vector3(0.0, 0.9, 27.0)
## A generous cap: the seeded draws land well within it; the cap only keeps a stuck rule from
## hanging the suite.
const TICK_CAP := 60

var map: Node3D
var player: Player
var director: SpawnDirector
var ledger: PointsLedger
var runner: RoundRunner


func before_test() -> void:
	map = auto_free(load(MAP_SCENE).instantiate())
	add_child(map)
	await get_tree().physics_frame
	# A camera that looks straight down: its view cone never reaches the outdoor spawn
	# volumes, so no candidate is refused for sight and the cadence stays deterministic.
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.6, 27.0)
	camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	camera.fov = 60.0
	camera.current = true
	map.add_child(camera)
	player = Player.new()
	player.position = PLAYER_AT
	map.add_child(player)
	# The engine indexes the new body on its next step; settle before the rig is read.
	await get_tree().physics_frame
	director = SpawnDirector.new()
	map.add_child(director)
	# The test drives tick(); the node's own _process must not double-drive it.
	director.set_process(false)
	director.map_root = map
	director.player = player
	director.rng.seed = 8
	# The economy opens every door for these tests; the buy-door test re-checks the flag.
	for door in MARKERS.door_markers(map):
		director.open_door(door)
	ledger = PointsLedger.new()
	runner = RoundRunner.new()
	map.add_child(runner)
	runner.director = director
	runner.ledger = ledger
	runner.player = player
	# A zero beat makes the round transition synchronous for the proof.
	runner.round_beat_seconds = 0.0


## Drives the director's cadence until `count` zombies have landed (or the cap bites).
func _land_zombies(count: int) -> Array[Zombie]:
	var landed: Array[Zombie] = []
	director.zombie_spawned.connect(func(zombie: Zombie) -> void: landed.append(zombie))
	var ticks := 0
	while landed.size() < count and ticks < TICK_CAP:
		director.tick(SpawnDirector.spawn_delay_for_round(director.round_number))
		ticks += 1
	return landed


func test_the_round_loop_advances_on_round_complete() -> void:
	var started: Array[int] = []
	var ended: Array[int] = []
	runner.round_started.connect(func(round_number: int) -> void: started.append(round_number))
	runner.round_ended.connect(func(round_number: int) -> void: ended.append(round_number))
	runner.begin()
	assert_int(runner.current_round).is_equal(1)
	assert_int(started.size()).is_equal(1)
	assert_int(started[0]).is_equal(1)
	# Land and kill every zombie of round 1: the round ends and round 2 starts at once.
	var zombies := _land_zombies(SpawnDirector.count_for_round(1, 1))
	assert_int(zombies.size()).is_equal(SpawnDirector.count_for_round(1, 1))
	for zombie in zombies:
		zombie.take_hit(zombie.health, &"torso")
	assert_int(ended.size()).is_equal(1)
	assert_int(ended[0]).is_equal(1)
	assert_int(runner.current_round).is_equal(2)
	assert_int(started.size()).is_equal(2)
	assert_int(started[1]).is_equal(2)
	# The round's kills paid the table and rolled up under the round.
	assert_int(ledger.balance).is_equal(
		SpawnDirector.count_for_round(1, 1) * PointsLedger.POINTS_TABLE["torso_kill"]
	)
	assert_int(runner.points_by_round[1]).is_equal(
		SpawnDirector.count_for_round(1, 1) * PointsLedger.POINTS_TABLE["torso_kill"]
	)


func test_the_round_end_beat_defers_the_next_round() -> void:
	runner.round_beat_seconds = 0.05
	var started: Array[int] = []
	var ended: Array[int] = []
	runner.round_started.connect(func(round_number: int) -> void: started.append(round_number))
	runner.round_ended.connect(func(round_number: int) -> void: ended.append(round_number))
	runner.begin()
	var zombies := _land_zombies(SpawnDirector.count_for_round(1, 1))
	for zombie in zombies:
		zombie.take_hit(zombie.health, &"torso")
	# The beat fired the round's end, but the next round waits out the pause...
	assert_int(ended.size()).is_equal(1)
	assert_int(started.size()).is_equal(1)
	# ...and starts once the beat elapses. The beat is a wall-time timer, so the wait is one
	# longer real-time timer rather than a frame count (kit `engines/godot/test-speed.md`).
	await get_tree().create_timer(0.1).timeout
	assert_int(started.size()).is_equal(2)
	assert_int(started[1]).is_equal(2)


func test_the_award_wiring_pays_the_points_table() -> void:
	runner.begin()
	var zombies := _land_zombies(3)
	assert_int(zombies.size()).is_equal(3)
	# A hit on a standing zombie pays the non-lethal hit (10).
	var survivor := zombies[0]
	survivor.take_hit(1, &"torso")
	assert_int(ledger.balance).is_equal(PointsLedger.POINTS_TABLE["hit"])
	# A torso kill pays the torso value (60) -- the limb row waits for a limb event.
	var torso := zombies[1]
	torso.take_hit(torso.health, &"torso")
	assert_int(ledger.balance).is_equal(
		PointsLedger.POINTS_TABLE["hit"] + PointsLedger.POINTS_TABLE["torso_kill"]
	)
	# A headshot kill pays the headshot value (100).
	var head := zombies[2]
	head.take_hit(head.health, &"head")
	assert_int(ledger.balance).is_equal(
		(
			PointsLedger.POINTS_TABLE["hit"]
			+ PointsLedger.POINTS_TABLE["torso_kill"]
			+ PointsLedger.POINTS_TABLE["headshot_kill"]
		)
	)


func test_buy_weapon_spends_the_roster_cost_and_equips() -> void:
	runner.begin()
	ledger.award(PointsLedger.ROSTER_COSTS[&"smg"])
	assert_bool(runner.buy_weapon(&"smg")).is_true()
	assert_int(ledger.balance).is_equal(0)
	assert_int(player.combat.weapon.mag_size).is_equal(WeaponData.smg().mag_size)
	assert_int(player.combat.rounds_in_mag).is_equal(WeaponData.smg().mag_size)
	assert_int(player.combat.reserve_ammo).is_equal(WeaponData.smg().reserve)


func test_refill_ammo_spends_half_and_fills_the_reserve() -> void:
	runner.begin()
	ledger.award(ledger.ammo_refill_cost(&"lmg"))
	player.combat.reserve_ammo = 0
	assert_bool(runner.refill_ammo(&"lmg")).is_true()
	assert_int(player.combat.reserve_ammo).is_equal(WeaponData.lmg().reserve)
	# The refill spent its half-price cost: nothing left.
	assert_int(ledger.balance).is_equal(0)


func test_buy_door_spends_the_maps_cost_and_writes_bought() -> void:
	runner.begin()
	var door: Node3D = MARKERS.door_markers(map)[0]
	var cost: int = door.get(&"cost")
	ledger.award(cost)
	assert_bool(runner.buy_door(door)).is_true()
	assert_int(ledger.balance).is_equal(0)
	assert_bool(door.get(&"bought")).is_true()


func test_an_unaffordable_purchase_changes_nothing() -> void:
	runner.begin()
	ledger.award(100)
	assert_bool(runner.buy_weapon(&"smg")).is_false()
	assert_bool(runner.buy_door(MARKERS.door_markers(map)[0])).is_false()
	assert_bool(runner.refill_ammo(&"lmg")).is_false()
	# The balance is untouched and no weapon was equipped or door opened.
	assert_int(ledger.balance).is_equal(100)
	assert_int(player.combat.weapon.mag_size).is_equal(WeaponData.pistol().mag_size)


func test_the_player_last_down_ends_the_run() -> void:
	var ended: Array[int] = []
	runner.run_ended.connect(func(round_number: int) -> void: ended.append(round_number))
	runner.begin()
	# The first down leaves the run's only self-revive; completing it spends the revive.
	player.health.damage(Player.MAX_HEALTH)
	assert_bool(player.health.is_downed).is_true()
	assert_bool(player.health.begin_self_revive()).is_true()
	player.health.tick(Player.SELF_REVIVE_HOLD)
	assert_bool(player.health.is_downed).is_false()
	assert_int(ended.size()).is_equal(0)
	# The second down has no revive left: the run ends on the round it fell on.
	player.health.damage(Player.MAX_HEALTH)
	assert_int(ended.size()).is_equal(1)
	assert_int(ended[0]).is_equal(1)
	assert_bool(runner.run_active).is_false()


func test_a_completed_priced_interact_deducts_from_the_ledger() -> void:
	runner.begin()
	ledger.award(700)
	# The rig's priced confirm vouches against the real ledger, and the completion pays it.
	player.interact.begin_interact(&"open_door", Player.INTERACT_HOLD_PRICED, 700)
	player.interact.tick(Player.INTERACT_HOLD_PRICED)
	assert_int(ledger.balance).is_equal(0)
	# A cost the ledger cannot cover is refused: no completion, no deduction.
	player.interact.begin_interact(&"open_door", Player.INTERACT_HOLD_PRICED, 700)
	player.interact.tick(Player.INTERACT_HOLD_PRICED)
	assert_int(ledger.balance).is_equal(0)
