class_name PointsLedger
extends RefCounted
## The points authority of the round economy (docs/design/numbers.md, The economy): the
## points table and the wall-weapon roster costs as data traced verbatim to the page, the
## run's balance, and the operations -- award, spend, can_afford and the points source the
## player's interact state consults -- that the round runner (#8) builds the economy on.
##
## It is pure currency: it holds no scene references and never touches the director, the map
## or the player rig, so the orchestrator unit-tests it on its own. Deduction lives only in
## `spend` -- the points source vouches and never deducts -- because a completed priced
## interact emits `interact_completed(action, cost)` and whoever wired the economy pays from
## there (player_interact.gd's contract).
##
## The points table separates a limb kill (50) from a torso kill (60), but the zombie's hit
## event carries only a headshot flag (#15/#22's event surface), so this ledger carries the
## limb row as data while the round runner awards the torso value to every non-headshot kill
## until a limb-carrying event lands (ledgered in the plan). The board row is live: the map's
## boarded windows place their boards through the player's repair hold and the round runner
## pays this row from their `board_placed` signal (issue #33).

## Emitted whenever the balance moves, carrying the new balance.
signal points_changed(balance: int)

## The points table, verbatim from docs/design/numbers.md (The economy -> Earning): "a
## non-lethal hit 10, a limb kill 50, a torso kill 60, a headshot 100, a melee kill 130, a
## boarded window repaired 10 per board." The melee row is data-only for now: the player
## has no melee attack yet.
const POINTS_TABLE := {
	"hit": 10,
	"limb_kill": 50,
	"torso_kill": 60,
	"headshot_kill": 100,
	"melee_kill": 130,
	"board_repair": 10,
}

## The wall-buy costs, verbatim from docs/design/numbers.md (Weapon roster and costs):
## pistol 500, SMG 1,000, assault rifle 1,200, shotgun 1,500, LMG 2,000.
const ROSTER_COSTS := {
	&"pistol": 500,
	&"smg": 1000,
	&"ar": 1200,
	&"shotgun": 1500,
	&"lmg": 2000,
}

## The fraction of points a co-op revive pays (docs/design/numbers.md, The player -> Downed:
## "co-op revive pays 5% of points to the reviver"). Data-only: there is no co-op yet, so no
## live event consumes it.
const COOP_REVIVE_FRACTION := 0.05

## The run's points balance. It starts at zero -- every run opens with the free pistol (the
## roster's opener), not with points.
var balance := 0


## Adds `amount` points to the balance (a landed hit, a kill, a boarded window repaired) and
## announces the new balance.
func award(amount: int) -> void:
	balance += amount
	points_changed.emit(balance)


## Deducts `cost` from the balance. Returns false and leaves the balance untouched when the
## balance cannot cover it; a non-positive cost is always payable and moves nothing.
func spend(cost: int) -> bool:
	if cost <= 0:
		return true
	if balance < cost:
		return false
	balance -= cost
	points_changed.emit(balance)
	return true


## Whether the balance covers `cost` -- the question the player's interact state asks before
## a priced hold completes. Never moves the balance.
func can_afford(cost: int) -> bool:
	return balance >= cost


## The wall-buy cost of `weapon_class` from the roster table.
func weapon_cost(weapon_class: StringName) -> int:
	return ROSTER_COSTS[weapon_class]


## The ammo refill cost of `weapon_class`: half the weapon's price (the reference convention,
## numbers.md The economy -> Spending).
func ammo_refill_cost(weapon_class: StringName) -> int:
	return weapon_cost(weapon_class) / 2


## The points a co-op revive pays: `COOP_REVIVE_FRACTION` of `points` (numbers.md, The player
## -> Downed). Data-only until a co-op lane exists.
func coop_revive_cost(points: int) -> int:
	return int(points * COOP_REVIVE_FRACTION)


## The callable the player's interact state consults as its priced confirm: a
## `(cost: int) -> bool` bound to `can_afford`. It only vouches -- the deduction rides
## `interact_completed`, which the round runner wires to `spend`.
func points_source() -> Callable:
	return can_afford
