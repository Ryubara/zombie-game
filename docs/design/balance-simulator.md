# Balance simulator

A PINNED PLAN (issue Ryubara/zombie-game#8, 2026-12-23): the balance simulator and its CI gate are not built yet —
this page pins what they will model, where every input lives, and the exact contract the gate checks. The deviation
is ledgered: the issue accepts "the balance simulator (or its pinned plan)", and this lane lands the plan while the
simulator and the gate ride a follow-up lane.

## What the simulator models

One simulated solo run against the first map, per round, from round 1 up the ladder:

- **The round ladder** — the per-round zombie count and spawn cadence exactly as
  `game/gameplay/spawn/spawn_director.gd` computes them (`count_for_round`, `spawn_delay_for_round`, the alive
  cap): health, count and speed are the only escalating axes (the ladder math is #7's; the simulator reads it,
  never re-derives it).
- **The points table** — `game/gameplay/economy/points_ledger.gd` `POINTS_TABLE`, traced to
  [Numbers → The economy → Earning](numbers.md#earning): hit 10, limb kill 50, torso kill 60, headshot 100,
  melee kill 130, board repair 10. The simulator applies the table to a modeled kill mix (a headshot fraction
  and a torso fraction of the round's kills), not to a fixed per-round figure.
- **The roster costs** — `ROSTER_COSTS` in the same file, traced to
  [Numbers → Weapon roster and costs](numbers.md#weapon-roster-and-costs): pistol 500, SMG 1,000, AR 1,200,
  shotgun 1,500, LMG 2,000; the ammo refill is half the weapon's price (the reference convention).
- **The door economy** — the first map's `DoorMarker.cost` prices (500/600/700/750), traced to
  [Map → Doors and pacing](map.md#doors-and-pacing): the simulator spends doors on the kiting-geometry order
  the map page describes and counts what is left of the round's earnings.
- **Player survivability** — the [Numbers → The player](numbers.md#the-player) figures the ladder pressures:
  100 base health, the 50-per-hit reference shape, the regen and sprint budgets, the once-per-run self-revive.
  The simulator's survival model is a modeled time-to-down per round as the horde's count and speed cross the
  player's kiting speed.
- **The pace anchors** — the reference pacing the page commits to
  ([Numbers → Spending](numbers.md#spending), [Pacing targets](numbers.md#pacing-targets)): a wall weapon by
  round 3, the big upgrade by round 15–20, and a solo run able to reach round 15–20 in one sitting on the
  prototype scale. The headless proof (`test_rounds_headless.gd`) proves the round-3 anchor mechanically; the
  simulator projects the round-15–20 anchors the proof cannot reach in a test.

Its output is a per-round table — count, kill mix, points earned, spend plan, balance, survival margin — printed
next to the same table recomputed from the pinned constants, so a tuning pass is a diff, not a debate.

## The CI gate's contract

The gate is a check that fails when a tuned number in the code drifts from `docs/design/numbers.md` without the
page changing in the same commit. Its exact contract, pinned here so the follow-up lane cannot redesign it:

- **Inputs it reads.** The pinned figures' two homes: the page (`docs/design/numbers.md` — the rounds table,
  the economy's earning table and the roster costs, the player's figures) and the code that carries them
  verbatim (`points_ledger.gd` `POINTS_TABLE` and `ROSTER_COSTS`, `spawn_director.gd` the ladder constants,
  `weapon_data.gd` the per-weapon table, `player.gd` the pinned controller constants). Each code figure is
  matched to the page row it is traced to, by the value and the trace comment.
- **What it compares.** Every pinned figure in code against the page row it cites. Two failure kinds:
  (1) a code figure no longer matches the page — the code was tuned without the page; (2) a page figure changed
  in the commit while no code figure changed with it and the commit touches neither the simulator's tolerance
  list nor this page — the page moved without the code.
- **Outputs it prints.** One line per mismatch: the page row, the code location, the page value, the code
  value. On success, one summary line: the count of figures checked.
- **Exit code.** 0 when every figure matches, 1 on any mismatch. The gate runs in CI on every pull request
  that touches `docs/design/numbers.md`, any of the four code files above, or the gate itself.

The gate checks drift, not taste: it never decides a figure is wrong, only that page and code disagree.

## Ledger

- The simulator and the gate are a follow-up lane; this page is the contract they are built against (#8).
- The kill mix, the spend plan order and the survival model are the simulator's own modeling choices — they
  live in the follow-up lane's plan, not here; the figures they read are pinned above.
