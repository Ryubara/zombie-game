# Health, regen and the downed state: damage reduces health and resets the 4.0 s regen delay,
# after which health climbs at 50 hp/s to the maximum of 100; at zero health the player is
# downed -- a 1.0 m/s crawl, fire and interact blocked -- and the solo self-revive 3 s hold
# works exactly once per run, the second down being death. Damage cancels a running interact,
# and going downed clears a running reload and interact whatever the cancel window says: the
# downed state owns the body (ruling F1).
extends GdUnitTestSuite

const EPS := 0.001
## One physics tick at the pinned test rate.
const TICK := 1.0 / 60.0

var body: CharacterBody3D
var movement: PlayerMovement
var combat: PlayerCombat
var interact: PlayerInteract
var health: PlayerHealth
var damaged_amounts: Array[float] = []
var downed_count := [0]
var revived_count := [0]
var died_count := [0]
var fire_blocked_count := [0]
var reload_cancelled_count := [0]
var interact_cancelled_count := [0]


func before_test() -> void:
	body = CharacterBody3D.new()
	add_child(body)
	# The engine indexes new bodies on their next step; wait two frames before hand-driven
	# steps (kit `engines/godot/test-speed.md`).
	await get_tree().physics_frame
	await get_tree().physics_frame
	movement = PlayerMovement.new(body)
	combat = PlayerCombat.new(body, movement)
	# The spread cone is seeded so a recorded run is deterministic (kit: seeded randomness).
	combat.rng.seed = 12345
	interact = PlayerInteract.new(body, movement)
	health = PlayerHealth.new(movement, combat, interact)
	damaged_amounts.clear()
	downed_count[0] = 0
	revived_count[0] = 0
	died_count[0] = 0
	fire_blocked_count[0] = 0
	reload_cancelled_count[0] = 0
	interact_cancelled_count[0] = 0
	health.damaged.connect(func(amount: float) -> void: damaged_amounts.append(amount))
	health.downed.connect(func() -> void: downed_count[0] += 1)
	health.revived.connect(func() -> void: revived_count[0] += 1)
	health.died.connect(func() -> void: died_count[0] += 1)
	combat.fire_blocked.connect(func() -> void: fire_blocked_count[0] += 1)
	combat.reload_cancelled.connect(func() -> void: reload_cancelled_count[0] += 1)
	interact.interact_cancelled.connect(func() -> void: interact_cancelled_count[0] += 1)


func test_damage_reduces_health_and_resets_the_regen_delay() -> void:
	assert_float(health.health).is_equal_approx(Player.MAX_HEALTH, EPS)
	health.damage(30.0)
	assert_float(health.health).is_equal_approx(70.0, EPS)
	assert_int(damaged_amounts.size()).is_equal(1)
	assert_float(damaged_amounts[0]).is_equal_approx(30.0, EPS)
	# Three seconds of the pinned 4.0 s delay: nothing has regenerated yet.
	health.tick(3.0)
	assert_float(health.health).is_equal_approx(70.0, EPS)
	# A second hit resets the delay: 3.9 s after it, still nothing.
	health.damage(20.0)
	assert_float(health.health).is_equal_approx(50.0, EPS)
	health.tick(3.9)
	assert_float(health.health).is_equal_approx(50.0, EPS)


func test_after_the_delay_health_climbs_to_full_and_stops_there() -> void:
	health.damage(50.0)
	# The delay itself heals nothing.
	health.tick(Player.REGEN_DELAY)
	assert_float(health.health).is_equal_approx(50.0, EPS)
	# One clean second past the delay: the pinned 50 hp/s lands health at the maximum.
	health.tick(1.0)
	assert_float(health.health).is_equal_approx(Player.MAX_HEALTH, EPS)
	# Further clean time never overfills past the maximum.
	health.tick(5.0)
	assert_float(health.health).is_equal_approx(Player.MAX_HEALTH, EPS)


func test_health_at_zero_downs_the_player_and_blocks_fire_and_interact() -> void:
	health.damage(100.0)
	assert_float(health.health).is_equal_approx(0.0, EPS)
	assert_bool(health.is_downed).is_true()
	assert_int(downed_count[0]).is_equal(1)
	# Fire is blocked while downed.
	assert_bool(combat.fire()).is_false()
	assert_int(fire_blocked_count[0]).is_equal(1)
	# Interact is blocked while downed: the hold never starts.
	interact.begin_interact(&"open_door", Player.INTERACT_HOLD_PRICED, 0)
	assert_bool(interact.is_interacting).is_false()
	# The body crawls at the pinned 1.0 m/s -- the crawl replaces walk, sprint and aim alike.
	movement.is_sprinting = true
	movement.move_direction(Vector3(1, 0, 0), TICK)
	assert_float(movement.current_speed()).is_equal_approx(Player.CRAWL_SPEED, EPS)
	assert_vector(body.velocity).is_equal(Vector3(Player.CRAWL_SPEED, 0.0, 0.0))
	# No regen runs while downed.
	health.tick(10.0)
	assert_float(health.health).is_equal_approx(0.0, EPS)


func test_the_solo_self_revive_hold_works_exactly_once_and_the_second_down_is_death() -> void:
	# The hold reads the pinned 3 s (maintainer decision, 2026-12-23).
	assert_float(Player.SELF_REVIVE_HOLD).is_equal_approx(3.0, EPS)
	# The hold is not available while the player stands.
	assert_bool(health.begin_self_revive()).is_false()
	health.damage(100.0)
	assert_bool(health.is_downed).is_true()
	# The 3 s hold starts only while downed, and a second begin while it runs is refused.
	assert_bool(health.begin_self_revive()).is_true()
	assert_bool(health.begin_self_revive()).is_false()
	health.tick(Player.SELF_REVIVE_HOLD - TICK)
	assert_int(revived_count[0]).is_equal(0)
	assert_bool(health.is_downed).is_true()
	# The hold runs out: the player is up at full health and the crawl is off.
	health.tick(TICK)
	assert_int(revived_count[0]).is_equal(1)
	assert_bool(health.is_downed).is_false()
	assert_float(health.health).is_equal_approx(Player.MAX_HEALTH, EPS)
	movement.move_direction(Vector3(1, 0, 0), TICK)
	assert_float(movement.current_speed()).is_equal_approx(Player.WALK_SPEED, EPS)
	# The second down: no hold to run -- the revive was this run's only one -- and the run
	# ends in death.
	health.damage(100.0)
	assert_int(died_count[0]).is_equal(1)
	assert_bool(health.begin_self_revive()).is_false()
	health.tick(Player.SELF_REVIVE_HOLD)
	assert_int(revived_count[0]).is_equal(1)
	assert_bool(health.is_downed).is_true()


func test_damage_cancels_a_running_interact_hold() -> void:
	interact.begin_interact(&"revive", Player.INTERACT_HOLD_REVIVE, 0)
	interact.tick(0.5)
	# Non-lethal damage cancels the hold (the downed state is not involved yet).
	health.damage(25.0)
	assert_bool(interact.is_interacting).is_false()
	assert_int(interact_cancelled_count[0]).is_equal(1)
	assert_bool(health.is_downed).is_false()


func test_going_downed_clears_a_running_reload_and_interact() -> void:
	# F1: the downed state owns the body -- both running states clear on the way down.
	combat.fire()
	assert_bool(combat.reload()).is_true()
	interact.begin_interact(&"board_window", Player.INTERACT_HOLD_COMMON, 0)
	health.damage(100.0)
	assert_bool(health.is_downed).is_true()
	assert_bool(combat.is_reloading).is_false()
	assert_int(reload_cancelled_count[0]).is_equal(1)
	assert_bool(interact.is_interacting).is_false()
	assert_int(interact_cancelled_count[0]).is_equal(1)
	# The crawl is on and the movement unblocks with it.
	assert_bool(movement.is_crawling).is_true()
	assert_bool(movement.move_blocked).is_false()


func test_going_downed_clears_a_reload_past_the_cancel_window() -> void:
	# The pinned 0.3 s window guards the player's own cancel; the downed state is not bound
	# by it -- it owns the body and clears the reload whatever the window says.
	combat.fire()
	assert_bool(combat.reload()).is_true()
	combat.tick(Player.RELOAD_CANCEL_WINDOW + 0.1)
	assert_bool(combat.cancel_reload()).is_false()
	assert_bool(combat.is_reloading).is_true()
	health.damage(100.0)
	assert_bool(combat.is_reloading).is_false()
	assert_int(reload_cancelled_count[0]).is_equal(1)
