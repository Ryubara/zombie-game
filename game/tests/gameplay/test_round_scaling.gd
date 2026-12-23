# The round scaling math from docs/design/numbers.md: the health curve per round, the speed roll
# and the tiers it falls into, and the speed of each tier. Pure functions — no nodes, no real time.
extends GdUnitTestSuite

# The decision line: a sprinting zombie is slower than a sprinting player (docs/design/numbers.md).
const PLAYER_SPRINT_SPEED := 6.4


func test_health_follows_the_pinned_curve() -> void:
	# Linear 150 + 100 × (round − 1) through round 9, then floor(950 × 1.1^(round − 9)).
	assert_int(RoundScaling.health_for_round(1)).is_equal(150)
	assert_int(RoundScaling.health_for_round(5)).is_equal(550)
	assert_int(RoundScaling.health_for_round(9)).is_equal(950)
	# The handoff: 950 at round 9, then floor(950 × 1.1) = 1045 at round 10, no off-by-one.
	assert_int(RoundScaling.health_for_round(10)).is_equal(1045)
	assert_int(RoundScaling.health_for_round(20)).is_equal(2710)


func test_a_seeded_roll_lands_in_the_round_band() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	# The band (8 × round + randi_range(0, 35)) governs round 4 on; every draw stays inside it.
	for round_number in [4, 5, 10, 20]:
		for _draw in 50:
			var roll := RoundScaling.speed_roll(round_number, rng)
			assert_int(roll).is_between(8 * round_number, 8 * round_number + 35)


func test_rounds_one_to_three_clamp_every_draw_to_walk() -> void:
	# The tier text binds (numbers.md Speed tiers, issue #23): rounds 1–3 can never produce a
	# run or sprint tier, whatever the band would have rolled.
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	for round_number in [1, 2, 3]:
		for _draw in 100:
			var roll := RoundScaling.speed_roll(round_number, rng)
			assert_str(String(RoundScaling.tier_for_roll(roll))).is_equal("walk")


func test_the_tier_thresholds_are_the_documented_ones() -> void:
	# Walk up to 35, run up to 70, sprint above 70.
	assert_str(String(RoundScaling.tier_for_roll(0))).is_equal("walk")
	assert_str(String(RoundScaling.tier_for_roll(35))).is_equal("walk")
	assert_str(String(RoundScaling.tier_for_roll(36))).is_equal("run")
	assert_str(String(RoundScaling.tier_for_roll(70))).is_equal("run")
	assert_str(String(RoundScaling.tier_for_roll(71))).is_equal("sprint")


func test_a_seeded_roll_maps_to_its_documented_tier() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Round 4 draws land in 32..67, so a seeded draw is walk or run, never sprint (the round's
	# last-zombie sprint is the spec text; the band itself never sprints in round 4).
	for _draw in 100:
		var roll := RoundScaling.speed_roll(4, rng)
		var tier := String(RoundScaling.tier_for_roll(roll))
		assert_that(["walk", "run"]).contains(tier)


func test_tier_speeds_are_the_pinned_ones() -> void:
	assert_float(RoundScaling.tier_speed(&"walk")).is_equal(2.4)
	assert_float(RoundScaling.tier_speed(&"run")).is_equal(3.6)
	assert_float(RoundScaling.tier_speed(&"sprint")).is_equal(4.6)


func test_a_sprinting_zombie_is_never_faster_than_a_sprinting_player() -> void:
	assert_float(RoundScaling.tier_speed(&"sprint")).is_less(PLAYER_SPRINT_SPEED)
