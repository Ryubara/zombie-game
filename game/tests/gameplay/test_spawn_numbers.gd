# The spawn director's numbers from docs/design/numbers.md (Spawning): the alive cap, the
# per-round count curve and the spawn-delay decay. Pure statics — no nodes, no real time.
extends GdUnitTestSuite

# The pinned figures, verbatim from the numbers page: the cap base and its per-player step,
# the round-1 delay, the decay and the floor.
const CAP_BASE := 24
const CAP_PER_EXTRA_PLAYER := 6
const DELAY_ROUND_ONE := 2.0
const DELAY_FLOOR := 0.08


func test_the_alive_cap_is_the_pinned_one_per_player() -> void:
	# 24 solo, +6 per extra player.
	assert_int(SpawnDirector.alive_cap_for_players(1)).is_equal(CAP_BASE)
	assert_int(SpawnDirector.alive_cap_for_players(2)).is_equal(CAP_BASE + CAP_PER_EXTRA_PLAYER)
	assert_int(SpawnDirector.alive_cap_for_players(4)).is_equal(CAP_BASE + 3 * CAP_PER_EXTRA_PLAYER)


func test_the_count_curve_hits_the_pages_anchors() -> void:
	# The page's solo reference points: round 1 ≈ 4–6 (the ramp's floor is 4), round 10 = 33,
	# round 20 = 60, round 30 = 105. The anchors are exactly 24 + 0.09 × round².
	assert_int(SpawnDirector.count_for_round(1)).is_equal(4)
	assert_int(SpawnDirector.count_for_round(10)).is_equal(33)
	assert_int(SpawnDirector.count_for_round(20)).is_equal(60)
	assert_int(SpawnDirector.count_for_round(30)).is_equal(105)


func test_rounds_one_to_four_follow_the_ramp() -> void:
	# The base pool ramped ×0.2/0.4/0.6/0.8 in rounds 1–4, floored: 4, 9, 14, 19 solo.
	assert_int(SpawnDirector.count_for_round(2)).is_equal(9)
	assert_int(SpawnDirector.count_for_round(3)).is_equal(14)
	assert_int(SpawnDirector.count_for_round(4)).is_equal(19)


func test_the_count_scales_per_player() -> void:
	# The base pool is per-player scaled: 24 + 6 × (players − 1); round 1 solo 4, two players
	# 6 (floor of 30 × 0.2); round 10 two players 41 (floor of 30 × 1.375).
	assert_int(SpawnDirector.count_for_round(1, 2)).is_equal(6)
	assert_int(SpawnDirector.count_for_round(10, 2)).is_equal(41)


func test_the_count_is_monotone_across_the_ramp_handoff() -> void:
	# Rounds 5–9 carry the growth curve (the page pins no figure there; this lane's reading,
	# in the plan's decisions): monotone from the round-4 value to the round-10 anchor.
	var previous := SpawnDirector.count_for_round(4)
	for round_number in range(5, 11):
		var count := SpawnDirector.count_for_round(round_number)
		assert_int(count).is_greater_equal(previous)
		previous = count
	assert_int(previous).is_equal(33)


func test_the_delay_curve_at_rounds_one_ten_and_sixty_four() -> void:
	# 2 s at round 1, ×0.95 per round, floor 0.08 s: round 10 is 2 × 0.95^9 ≈ 1.2605 s and
	# round 64 is 2 × 0.95^63 ≈ 0.0790 s, under the floor — the floor bites exactly there.
	assert_float(SpawnDirector.spawn_delay_for_round(1)).is_equal(DELAY_ROUND_ONE)
	assert_float(SpawnDirector.spawn_delay_for_round(10)).is_between(1.260, 1.261)
	assert_float(SpawnDirector.spawn_delay_for_round(64)).is_equal(DELAY_FLOOR)


func test_the_delay_decays_monotonically_to_the_floor() -> void:
	# Round 63 still sits above the floor (2 × 0.95^62 ≈ 0.0832) and every step down holds.
	assert_float(SpawnDirector.spawn_delay_for_round(63)).is_greater(DELAY_FLOOR)
	var previous := SpawnDirector.spawn_delay_for_round(1)
	for round_number in range(2, 65):
		var delay := SpawnDirector.spawn_delay_for_round(round_number)
		assert_that(delay).is_less_equal(previous)
		previous = delay
	assert_float(previous).is_equal(DELAY_FLOOR)
