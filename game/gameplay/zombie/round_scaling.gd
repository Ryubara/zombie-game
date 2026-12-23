# The round scaling math of docs/design/numbers.md, pure and shared: health per round, the speed
# roll a spawn draws, the tier that roll falls into, and the speed of each tier. The zombie agent
# (zombie.gd) consumes these; nothing here touches nodes or time.
class_name RoundScaling

## The walk tier's roll ceiling: a roll at or below it falls into walk (numbers.md Speed tiers).
## Rounds 1–3 clamp every draw to it — the tier text binds over the band shape (issue #23).
const WALK_MAX_ROLL := 35


# Health is linear for rounds 1–9 (150 + 100 × (round − 1), up to 950), then compounds ×1.1 per
# round from there: floor(950 × 1.1^(round − 9)).
static func health_for_round(round_number: int) -> int:
	if round_number <= 9:
		return 150 + 100 * (round_number - 1)
	return floori(950.0 * pow(1.1, round_number - 9))


# Every spawn draws a speed roll: 8 × round + randi_range(0, 35). The band governs round 4 on;
# in rounds 1–3 the tier text binds (numbers.md Speed tiers) and the draw clamps to walk, so a
# round-1 sprinter is impossible whatever the band would have rolled (issue #23).
static func speed_roll(round_number: int, rng: RandomNumberGenerator) -> int:
	var roll := 8 * round_number + rng.randi_range(0, 35)
	if round_number <= 3:
		return mini(roll, WALK_MAX_ROLL)
	return roll


# The tier falls out of the roll: walk up to WALK_MAX_ROLL, run up to 70, sprint above 70.
static func tier_for_roll(roll: int) -> StringName:
	if roll <= WALK_MAX_ROLL:
		return &"walk"
	if roll <= 70:
		return &"run"
	return &"sprint"


# The speed of a tier in m/s. Sprint stays below the player's 6.4 sprint: escaping is always
# possible if the player noticed in time (docs/design/numbers.md).
static func tier_speed(tier: StringName) -> float:
	match tier:
		&"walk":
			return 2.4
		&"run":
			return 3.6
		&"sprint":
			return 4.6
	return 0.0
