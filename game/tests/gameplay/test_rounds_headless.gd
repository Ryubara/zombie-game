# On the clock: the round-end beat defers in seconds, not ticks.
# The issue's done-bar on the real first map (Ryubara/zombie-game#8): a solo round loop
# played headlessly from round 1 to round 10 — every round's zombies landed and killed, the
# points table paying from the landed hits, a wall weapon (the SMG at its roster price) bought
# before round 3 at the documented pace, and the round-end beat observed between the first two
# rounds. The stage is the pattern test_round_runner.gd uses: the first map, a real Player rig
# on the ring, the director's cadence driven by hand. The test prints `rounds_proof:` lines the
# session report quotes.
extends GdUnitTestSuite

const MAP_SCENE := "res://world/first_map/first_map.tscn"
const MARKERS := preload("res://world/first_map/map_markers.gd")
## The ring-south stand: outside every room, so the zone rule leaves every open volume a
## candidate and the spawn cadence is the director's alone.
const PLAYER_AT := Vector3(0.0, 0.9, 27.0)
## A generous cap: the seeded draws land well within it; the cap only keeps a stuck rule from
## hanging the suite.
const TICK_CAP := 200
## The rounds the proof plays: the issue's 1 -> 10 milestone.
const ROUNDS_PLAYED := 10
## The wall weapon the pace anchor buys, and its roster price (numbers.md).
const WALL_WEAPON := &"smg"
## The beat the first transition waits out, long enough to observe and short enough to be
## quick (the runner's own test pins the deferral semantics; this proof shows it live).
const BEAT_SECONDS := 0.05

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
	# The economy opens every door: the proof drives the round ladder and the purchase
	# pace, not the door gating (test_round_runner covers the door write).
	for door in MARKERS.door_markers(map):
		director.open_door(door)
	ledger = PointsLedger.new()
	runner = RoundRunner.new()
	map.add_child(runner)
	runner.director = director
	runner.ledger = ledger
	runner.player = player


## Plays one round to its end: lands the round's zombies as the cadence allows and pays each
## one as it lands — a non-lethal hit, then the killing blow (round 1 pays every kill as a
## headshot, the rest the torso kill; the limb row waits for a limb-carrying event, ledgered
## in the plan). Landing and paying interleave because the alive cap is the round's own gate:
## a round larger than the cap only lands its next zombie as a kill frees the slot.
func _play_round(round_number: int, headshot_kill: bool) -> void:
	var count := SpawnDirector.count_for_round(round_number, 1)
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
		if headshot_kill:
			zombie.take_hit(zombie.health, &"head")
		else:
			zombie.take_hit(zombie.health, &"torso")
		landed += 1
	director.zombie_spawned.disconnect(collector)
	(
		assert_int(landed)
		. override_failure_message("round %d paid %d of %d zombies" % [round_number, landed, count])
		. is_equal(count)
	)


## The points the proof's kill policy pays for one round: a chip hit plus the kill value,
## per zombie.
func _round_points(round_number: int) -> int:
	var table := PointsLedger.POINTS_TABLE
	var per_zombie: int = (
		int(table["hit"])
		+ (int(table["headshot_kill"]) if round_number == 1 else int(table["torso_kill"]))
	)
	return SpawnDirector.count_for_round(round_number, 1) * per_zombie


func test_the_solo_round_loop_plays_rounds_1_to_10_on_the_first_map() -> void:
	var started: Array[int] = []
	var ended: Array[int] = []
	var run_ends := [0]
	runner.round_started.connect(func(round_number: int) -> void: started.append(round_number))
	runner.round_ended.connect(func(round_number: int) -> void: ended.append(round_number))
	runner.run_ended.connect(func(_round_number: int) -> void: run_ends[0] += 1)
	# The beat is on for the first transition so the proof observes it live, then off: the
	# remaining rounds turn over synchronously and the accounting stays frame-independent.
	runner.round_beat_seconds = BEAT_SECONDS
	runner.begin()
	assert_int(runner.current_round).is_equal(1)
	# Round 1: play it out; the round ends on the beat, not at once.
	_play_round(1, true)
	assert_int(ended.size()).is_equal(1)
	assert_int(ended[0]).is_equal(1)
	assert_int(started.size()).is_equal(1)
	# The beat elapsed: round 2 starts on its own, and the beat switches off for the rest.
	await get_tree().create_timer(BEAT_SECONDS * 2.0).timeout
	assert_int(started.size()).is_equal(2)
	assert_int(started[1]).is_equal(2)
	runner.round_beat_seconds = 0.0
	print("rounds_proof: the beat deferred round 1 -> 2 by %.2f s" % BEAT_SECONDS)
	# Round 2: play it out; the round ends and round 3 starts at once.
	_play_round(2, false)
	assert_int(ended.size()).is_equal(2)
	assert_int(ended[1]).is_equal(2)
	assert_int(started.size()).is_equal(3)
	assert_int(started[2]).is_equal(3)
	# The pace anchor: the wall weapon is bought before round 3 at the documented pace —
	# rounds 1-2 paid chip hits plus headshot/torso kills (440 + 630), past the SMG's
	# 1,000 roster cost.
	var balance_before_buy: int = _round_points(1) + _round_points(2)
	assert_int(ledger.balance).is_equal(balance_before_buy)
	assert_int(balance_before_buy).is_greater_equal(PointsLedger.ROSTER_COSTS[WALL_WEAPON])
	# The purchase: the ledger spends the roster price and the SMG is equipped at full mag.
	assert_bool(runner.buy_weapon(WALL_WEAPON)).is_true()
	assert_int(ledger.balance).is_equal(balance_before_buy - PointsLedger.ROSTER_COSTS[WALL_WEAPON])
	assert_int(player.combat.weapon.mag_size).is_equal(WeaponData.smg().mag_size)
	assert_int(player.combat.rounds_in_mag).is_equal(WeaponData.smg().mag_size)
	print(
		(
			"rounds_proof: the %s was bought before round 3 for %d, %d left"
			% [WALL_WEAPON, PointsLedger.ROSTER_COSTS[WALL_WEAPON], ledger.balance]
		)
	)
	# Rounds 3 -> 10: play each out; the ledger rolls the round's points up as it ends.
	for round_number in range(3, ROUNDS_PLAYED + 1):
		_play_round(round_number, false)
		assert_int(ended.size()).is_equal(round_number)
		assert_int(ended[round_number - 1]).is_equal(round_number)
		assert_int(runner.points_by_round[round_number]).is_equal(_round_points(round_number))
		print(
			(
				"rounds_proof: round %d paid %d (%d zombies)"
				% [
					round_number,
					runner.points_by_round[round_number],
					SpawnDirector.count_for_round(round_number, 1)
				]
			)
		)
	# The ladder ran its course: rounds 1-10 all started and ended in order, and the run
	# is still live — the proof ends it the way a run ends, on the player's last down.
	for i in range(ROUNDS_PLAYED):
		assert_int(started[i]).is_equal(i + 1)
		assert_int(ended[i]).is_equal(i + 1)
	# End-of-run: the run's only self-revive is spent, then the second down ends the run.
	player.health.damage(Player.MAX_HEALTH)
	assert_bool(player.health.is_downed).is_true()
	assert_bool(player.health.begin_self_revive()).is_true()
	player.health.tick(Player.SELF_REVIVE_HOLD)
	player.health.damage(Player.MAX_HEALTH)
	assert_int(run_ends[0]).is_equal(1)
	assert_bool(runner.run_active).is_false()
	# The accounting closes: what the ledger holds plus the weapon's price is exactly what
	# the ten rounds paid.
	var paid_zombies := 0
	var expected_total := 0
	for round_number in range(1, ROUNDS_PLAYED + 1):
		paid_zombies += SpawnDirector.count_for_round(round_number, 1)
		expected_total += _round_points(round_number)
	assert_int(ledger.balance + PointsLedger.ROSTER_COSTS[WALL_WEAPON]).is_equal(expected_total)
	print(
		(
			"rounds_proof: %d rounds played, %d zombies paid, %d points earned"
			% [ROUNDS_PLAYED, paid_zombies, expected_total]
		)
	)
