class_name SpawnDirector
extends Node
## The round spawn director of docs/design/numbers.md (Spawning): the alive cap, the
## per-round count curve and the spawn-delay decay, as pure statics beside the round
## lifecycle the node grows on top of them. The pinned figures live here verbatim; the
## numbers page is their source, and a change to one lands here in the same commit.

## The simultaneously-alive cap: 24 solo, +6 per extra player.
const ALIVE_CAP_BASE := 24
## The cap's step per extra player.
const ALIVE_CAP_PER_EXTRA_PLAYER := 6
## The spawn delay at round 1, in seconds.
const DELAY_ROUND_ONE := 2.0
## The delay's decay per round: each round multiplies the previous round's delay.
const DELAY_DECAY := 0.95
## The delay's floor, in seconds.
const DELAY_FLOOR := 0.08
## The base pool's ramp in rounds 1–4: ×0.2/0.4/0.6/0.8.
const RAMP_FACTORS := [0.2, 0.4, 0.6, 0.8]
## The growth curve's coefficient: the page's solo anchors are exactly 24 + 0.09 × round²
## (33 at round 10, 60 at 20, 105 at 30), so the per-player curve scales that shape by the
## base pool: floor(base × (1 + 0.09 × round² / 24)). Rounds 5–9 carry the same curve — the
## page pins no figure there (this lane's reading, in the plan's decisions); it hits every
## anchor and stays monotone from the round-4 ramp value.
const GROWTH_COEFFICIENT := 0.09
## The growth curve's anchor: the base pool the page's anchors are measured against.
const GROWTH_ANCHOR := 24.0


## The simultaneously-alive cap for `player_count` players: 24 + 6 × (players − 1).
static func alive_cap_for_players(player_count: int) -> int:
	return ALIVE_CAP_BASE + ALIVE_CAP_PER_EXTRA_PLAYER * (player_count - 1)


## The round's zombie count: the base pool ramped ×0.2/0.4/0.6/0.8 in rounds 1–4, the
## growth curve from round 5 on, always floored. A round under 1 is a caller error: it
## pushes and yields 0.
static func count_for_round(round_number: int, player_count: int = 1) -> int:
	if round_number < 1:
		push_error("SpawnDirector.count_for_round: round %d is under 1" % round_number)
		return 0
	var base := alive_cap_for_players(player_count)
	if round_number <= RAMP_FACTORS.size():
		return floori(base * RAMP_FACTORS[round_number - 1])
	return floori(base * (1.0 + GROWTH_COEFFICIENT * round_number * round_number / GROWTH_ANCHOR))


## The round's spawn delay in seconds: 2 × 0.95^(round − 1), floored at 0.08 s. The floor
## bites at round 64, where the curve falls to ≈0.079 s.
static func spawn_delay_for_round(round_number: int) -> float:
	return maxf(DELAY_FLOOR, DELAY_ROUND_ONE * pow(DELAY_DECAY, round_number - 1))
