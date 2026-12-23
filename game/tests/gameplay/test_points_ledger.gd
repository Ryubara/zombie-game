# The points authority of the economy (issue #8): the points table and the roster costs as
# data traced verbatim to docs/design/numbers.md (The economy), the balance, and the
# award / spend / vouch operations the round runner and the player's interact state ride on.
# The ledger never touches the scene -- it is the pure currency the orchestrator spends.
extends GdUnitTestSuite

const EPS := 0.001


func test_the_points_table_is_the_paged_ladder_verbatim() -> void:
	# numbers.md, The economy -> Earning: "a non-lethal hit 10, a limb kill 50, a torso kill
	# 60, a headshot 100, a melee kill 130, a boarded window repaired 10 per board."
	assert_int(PointsLedger.POINTS_TABLE["hit"]).is_equal(10)
	assert_int(PointsLedger.POINTS_TABLE["limb_kill"]).is_equal(50)
	assert_int(PointsLedger.POINTS_TABLE["torso_kill"]).is_equal(60)
	assert_int(PointsLedger.POINTS_TABLE["headshot_kill"]).is_equal(100)
	assert_int(PointsLedger.POINTS_TABLE["melee_kill"]).is_equal(130)
	assert_int(PointsLedger.POINTS_TABLE["board_repair"]).is_equal(10)


func test_the_roster_costs_are_the_paged_prices_verbatim() -> void:
	# numbers.md, Weapon roster and costs: pistol 500, SMG 1,000, AR 1,200, shotgun 1,500,
	# LMG 2,000 -- "Our roster sits inside those bands".
	assert_int(PointsLedger.ROSTER_COSTS[&"pistol"]).is_equal(500)
	assert_int(PointsLedger.ROSTER_COSTS[&"smg"]).is_equal(1000)
	assert_int(PointsLedger.ROSTER_COSTS[&"ar"]).is_equal(1200)
	assert_int(PointsLedger.ROSTER_COSTS[&"shotgun"]).is_equal(1500)
	assert_int(PointsLedger.ROSTER_COSTS[&"lmg"]).is_equal(2000)


func test_award_accrues_and_announces_the_new_balance() -> void:
	var ledger := PointsLedger.new()
	var seen: Array[int] = []
	ledger.points_changed.connect(func(new_balance: int) -> void: seen.append(new_balance))
	ledger.award(PointsLedger.POINTS_TABLE["torso_kill"])
	ledger.award(PointsLedger.POINTS_TABLE["headshot_kill"])
	assert_int(ledger.balance).is_equal(160)
	assert_int(seen.size()).is_equal(2)
	assert_int(seen[0]).is_equal(60)
	assert_int(seen[1]).is_equal(160)


func test_spend_deducts_and_refuses_when_the_balance_is_short() -> void:
	var ledger := PointsLedger.new()
	ledger.award(1000)
	assert_bool(ledger.spend(PointsLedger.ROSTER_COSTS[&"smg"])).is_true()
	assert_int(ledger.balance).is_equal(0)
	# A cost over the balance is refused: false, and the balance is unchanged.
	ledger.award(500)
	assert_bool(ledger.spend(PointsLedger.ROSTER_COSTS[&"lmg"])).is_false()
	assert_int(ledger.balance).is_equal(500)


func test_a_zero_cost_spend_is_a_no_op_that_still_vouches() -> void:
	var ledger := PointsLedger.new()
	# A common or revive hold costs nothing: it is always payable and moves nothing.
	assert_bool(ledger.spend(0)).is_true()
	assert_int(ledger.balance).is_equal(0)


func test_can_afford_reads_the_balance_without_moving_it() -> void:
	var ledger := PointsLedger.new()
	ledger.award(750)
	assert_bool(ledger.can_afford(750)).is_true()
	assert_bool(ledger.can_afford(751)).is_false()
	assert_int(ledger.balance).is_equal(750)


func test_the_ammo_refill_is_half_the_weapon_price_for_every_class() -> void:
	var ledger := PointsLedger.new()
	# numbers.md, The economy -> Spending: "ammo refills half the weapon price".
	for weapon_class in PointsLedger.ROSTER_COSTS:
		var price: int = PointsLedger.ROSTER_COSTS[weapon_class]
		assert_int(ledger.ammo_refill_cost(weapon_class)).is_equal(price / 2)
	assert_int(ledger.ammo_refill_cost(&"smg")).is_equal(500)
	assert_int(ledger.ammo_refill_cost(&"lmg")).is_equal(1000)


func test_the_points_source_vouches_without_deducting() -> void:
	var ledger := PointsLedger.new()
	ledger.award(1000)
	var source: Callable = ledger.points_source()
	# The interact state's priced confirm: it answers whether the cost is payable...
	assert_bool(source.call(750)).is_true()
	assert_bool(source.call(1500)).is_false()
	# ...and vouching never moves the balance (the deduction rides interact_completed).
	assert_int(ledger.balance).is_equal(1000)


func test_the_coop_revive_pays_five_percent() -> void:
	var ledger := PointsLedger.new()
	# numbers.md, The player -> Downed: "co-op revive pays 5% of points to the reviver".
	assert_float(PointsLedger.COOP_REVIVE_FRACTION).is_equal_approx(0.05, EPS)
	assert_int(ledger.coop_revive_cost(1000)).is_equal(50)
