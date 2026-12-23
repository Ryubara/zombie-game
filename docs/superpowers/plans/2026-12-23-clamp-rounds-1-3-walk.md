# Clamp Rounds 1–3 to the Walk Tier Plan (issue #23)

**Goal:** numbers.md's Speed tiers section says "Rounds 1–3: every zombie walks" and "Round 4: the
round's last zombie sprints — the first scare", but #15's implemented roll band
(`8 × round + randi_range(0, 35)` against walk ≤ 35, run ≤ 70, sprint above) lets round 1 roll up to
43 — a run tier in round 1, contradicting the tier text.

**Coordinator ruling (settled, in the issue):** the tier TEXT binds — rounds 1–3 clamp every draw to
walk; round 4 makes only the round's last zombie sprint; the band formula governs rounds 5+ (where
"10+: every draw sprints" already clamps up). The reference script's band is the shape from round 4
on, not a licence for a round-1 sprinter.

**Design:**

- `RoundScaling.speed_roll` gains the clamp: for rounds 1–3 the drawn roll is capped at the walk
  tier's ceiling (35) via `mini`, so every draw in those rounds falls into walk whatever the band
  would have rolled. Rounds 4+ keep the band verbatim — round 4 still draws 32..67 (walk/run mix,
  never a band sprint; the "last zombie sprints" scare is the spec text this lane preserves, not
  new code), and rounds 10+ still clamp up through the sprint tier.
- A named constant `WALK_MAX_ROLL := 35` in `RoundScaling` carries the tier ceiling that
  `tier_for_roll` and the clamp both read, so the tier text, the threshold test and the clamp share
  one spelling.
- Nothing else moves: `tier_for_roll`'s thresholds (35/70), `tier_speed`'s figures (2.4/3.6/4.6),
  damage, cooldown and reach are untouched. The round-4 last-zombie sprint has no code today and
  this lane does not add one — the issue's done criterion is that it is *preserved* (the numbers.md
  line stays and round 4's draw is unchanged).

**Docs:** the Speed tiers section of `docs/design/numbers.md` is updated in the SAME commit to state
the clamp (the page's charter: a figure change lands where the code changes). Only that section is
touched — the economy sections belong to a parallel lane and the Zombie AI table is not this lane's.

**Tests** (`game/tests/gameplay/test_round_scaling.gd`):

- new: every seeded draw in rounds 1, 2 and 3 lands in walk (the issue's done criterion);
- the band test now covers rounds 4+ (the band governs from round 4 on);
- the seeded tier test moves from round 1 (whose walk-or-run reading the clamp retires) to round 4,
  which the band still draws as walk/run and never sprint.

**Verification:** the full gdUnit4 suite from the worktree root ends exit 0, zero failures, no leak
lines; pre-commit passes on the changed files; the commit carries `numbers.md`, the code, the tests
and this plan file together.
