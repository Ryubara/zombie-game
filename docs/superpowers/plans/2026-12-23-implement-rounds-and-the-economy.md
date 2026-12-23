# Rounds and the Economy Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-
> plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement rounds and the economy of kit lane issue Ryubara/zombie-game#8 per `docs/design/numbers.md`
(The economy, The player) and `docs/design/index.md` (session shape): the round ladder driven end to end (health,
count and speed are the only escalating axes — the ladder math is #7's `SpawnDirector`/`RoundScaling`, this lane
drives it), the points table as data (hit 10, limb 50, torso 60, headshot 100, melee 130, board repair 10), spending
on wall weapons at the roster prices (pistol 500, SMG 1000, AR 1200, shotgun 1500, LMG 2000) with half-price ammo
refills, door purchases as priced edges (write `DoorMarker.bought`, open the zone), the downed/self-revive run rules
(#18's 3 s hold and once-per-run revive are landed; this lane wires the end-of-run flow and the co-op 5% rule as
data), the end-of-run flow, and the director + economy + round runner wired into the main scene so the first map is
the playable level. Plus the balance simulator's PINNED PLAN with its CI-gate contract (ledgered deviation: the plan
lands, the simulator and gate implementation ride a follow-up).

**Architecture:** Two new scripts and one scene edit.

- `game/gameplay/economy/points_ledger.gd` (`class_name PointsLedger extends RefCounted`): the pure points authority.
    - The points table and the roster costs as data constants traced verbatim to numbers.md; the balance; `award`,
      `spend`, `can_afford`, `weapon_cost`, `ammo_refill_cost` (half the weapon price); the `points_source()` Callable
      `(cost) -> bool` the player's interact state consults; the co-op revive 5% rule as data.
    - No scene references — it never touches the director or the player, so it is unit-testable on its own.
- `game/gameplay/rounds/round_runner.gd` (`class_name RoundRunner extends Node`): the session orchestrator. It holds
  the `SpawnDirector`, the `PointsLedger` and the `Player`; wires the round loop (`start_round` → `round_complete` →
  round-end beat → next round), the zombie award wiring (each landed spawn's `hit_registered` pays the table), the
  interact deduction (`points_source` + `interact_completed` → `spend`), the purchases (buy a wall weapon, refill
  ammo, buy a door — spend, then apply the effect), the end-of-run flow (`PlayerHealth.died` → run over), and the
  per-round point counts the report prints.
- `game/main.tscn`: the Level becomes `first_map.tscn` (the only map with tagged spawn volumes and doors); the
  `SpawnDirector` and `RoundRunner` are wired (the runner builds the ledger); the player spawns on the exterior ring
  south of the RoomSouthWest door, facing it (coordinator ruling, 2026-12-23); the Player node joins the `Player`
  group (the #25 escape gate's recognised group — placeholder until #25 lands, ledgered).

**Tech Stack:** Godot 4.7.2, GDScript 2, gdUnit4.

**Spec:** `docs/design/numbers.md` (The economy, The player), `docs/design/index.md` (session shape),
`docs/design/map.md` (Doors, Spawns).

## Global Constraints

- Godot 4.7.2 pinned binary; run Godot only through the kit: `gds godot`. Never the Godot program directly.
- Test command (from the worktree root): `uv run --project C:/Users/Noah/Desktop/pi-workspace/zombie-game/repos/
  gdstudio/python gds godot -- --headless --path game -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests
  -rd reports -c --ignoreHeadlessMode`; the run must end exit 0 with zero errors/failures and no `leaked at exit`
  or `still in use` line.
- TDD: for every task write the failing test first, watch it fail, implement, watch it pass. One commit per task;
  title `area: Verb the rest`, ≤ 72 chars, no trailing period; trailer `Co-Authored-By: qwen4-35b-a3b
  <noreply@anthropic.com>` and no other trailer, nothing after it. Pre-commit on changed files
  (`uvx pre-commit run --files ...`). `game/addons/gdUnit4` is never committed or deleted.
- Original-work rule: no Call of Duty names, assets or copy.
- Pinned values (from the spec; use verbatim): points table — non-lethal hit 10, limb kill 50, torso kill 60,
  headshot 100, melee kill 130, boarded window repaired 10 per board; wall-buy costs — pistol 500, SMG 1,000, AR
  1,200, shotgun 1,500, LMG 2,000; ammo refill = half the weapon's price; co-op revive pays 5% of the reviver's
  points; door costs are the map's `DoorMarker.cost` (first map: 500/600/700/750), not this lane's to set.
- Coordinator carries (binding):
    - **Main-scene wiring is option (A), full wiring** (coordinator ruling, 2026-12-23): the Level becomes
      `first_map.tscn`; the player spawns on the exterior ring south of the south door facing the door.
    - **Player spawn:** exterior RING south of the RoomSouthWest door (`(-12, 0.9, 26)`, yaw 0, facing −Z toward the
      door at `(-12, 0, 23.5)`) — one transform; ledgered with cost-if-wrong.
    - **Test surgery:** the player-physics tests are made spawn-relative surgically — every pinned assertion (speeds,
      budget, damage routing) stays exactly as pinned; only positions are rebased onto the new spawn. Never weaken an
      assertion to make it pass; if one genuinely cannot survive first_map geometry, stop and ask.
    - **Sequencing vs #25:** #25 (the map lane) edits `main.tscn` and `door_marker.gd` and has NOT landed on main as
      of this plan. This lane adds the `bought` export and the `Player` group as a verbatim placeholder for #25; any
      later main merge resolves `main.tscn`/`door_marker.gd` conflicts in favour of #25's side.
- Cross-lane rule: `docs/design/numbers.md` is shared — this lane ADDS rows only, never rewords another lane's
  (Speed tiers = #23, Zombie AI turn-rate = #22). The economy figures it lands are already on the page; the only page
  change this lane may make is the balance-simulator pinned-plan reference, and only as an addition.
- Hard stops: never push, no PR, no merge to main, no subagents. Commit locally only.

## Decisions and ledger

- **The killing blow's limb is not on the hit event.** `Zombie.hit_registered(damage, headshot)` carries only the
  headshot flag (#15/#22's event surface); the points table separates a limb kill (50) from a torso kill (60). This
  lane awards the headshot kill 100 and every other kill the torso value 60, and ledger the limb/torso split as
  riding the weapon lane that knows the struck limb (it calls `take_hit(damage, limb)`); the table carries the limb
  row as data regardless. Cost-if-wrong: one award branch in `RoundRunner` once a limb-carrying event exists.
- **Melee kill 130 and board repair 10 are data-only.** The player has no melee attack and the map has no boarded
  windows yet, so those two rows live in the table traced to the page but no live event pays them this lane. They
  wire when the melee and boarding systems land.
- **The in-game buy trigger is deferred.** The "real interactable" (proximity detection that starts a priced hold at
  a door or wall-buy spot) is the wiring lane's R3 carry, not landed. This lane lands the economy and the
  `points_source`/`interact_completed` plumbing it plugs into, proves every purchase headlessly through the API, and
  ledger the in-game trigger. The first map also carries no wall-buy spots — those are props/map work.
- **Co-op revive 5% is data.** There is no co-op yet; the rule is a data constant traced to the page, not wired.
- **The round-end beat duration is unpinned.** numbers.md pins no inter-round pause. This lane uses a named
  `ROUND_BEAT_SECONDS` constant (2.0 s) as a design choice; cost-if-wrong is one constant. The headless proof sets
  the beat to 0 for a deterministic transition.
- **The balance simulator lands as a PINNED PLAN.** The issue accepts "the balance simulator (or its pinned plan)";
  this lane commits the design doc with the CI gate's exact contract and ledger the deviation (the simulator and the
  gate implementation ride a follow-up). See Task 7.

## Tasks

### Task 1 — the plan (docs)

- [ ] Commit this plan first, title `docs: Add the rounds and economy plan`.

### Task 2 — the points ledger (`gameplay: Add the points ledger`)

- [ ] `game/gameplay/economy/points_ledger.gd`: `class_name PointsLedger extends RefCounted`.
    - `POINTS_TABLE`: a const Dictionary traced verbatim to numbers.md (The economy → Earning): `hit` 10,
      `limb_kill` 50, `torso_kill` 60, `headshot_kill` 100, `melee_kill` 130, `board_repair` 10.
    - `ROSTER_COSTS`: a const Dictionary traced to numbers.md (Weapon roster and costs): `pistol` 500, `smg` 1000,
      `ar` 1200, `shotgun` 1500, `lmg` 2000.
    - `COOP_REVIVE_FRACTION := 0.05` (numbers.md, The player → Downed), data-only.
    - `balance: int` (starts at 0), `signal points_changed(balance: int)`.
    - `award(amount: int)`, `spend(cost: int) -> bool` (false and unchanged when unaffordable),
      `can_afford(cost) -> bool`.
    - `weapon_cost(class: StringName) -> int`, `ammo_refill_cost(class: StringName) -> int` (half the weapon price,
      reference convention), `coop_revive_cost(points: int) -> int`.
    - `points_source() -> Callable` returning a `(cost: int) -> bool` bound to `can_afford` (the interact state's
      priced-confirm vouch; it never deducts — deduction rides `interact_completed`).
- [ ] Test `game/tests/gameplay/test_points_ledger.gd`: the table and roster cost every row verbatim against the
  page; award accrues; spend deducts and refuses when short (balance unchanged); ammo refill is exactly half the
  weapon price for all five classes; the points source vouches without deducting; the co-op revive is 5%.

### Task 3 — the round runner (`gameplay: Add the round runner`)

- [ ] `game/gameplay/rounds/round_runner.gd`: `class_name RoundRunner extends Node`.
    - Injected: `director: SpawnDirector`, `ledger: PointsLedger`, `player: Player` (set before `begin`).
    - `begin()`: connects the director's `round_complete` and `zombie_spawned`, the player's `health.died` and
      `interact`, then `start_round(1)`.
    - Round loop: `round_complete(n)` → `round_ended(n)` → after `round_beat_seconds` → `start_round(n+1)` →
      `round_started(n+1)`. `ROUND_BEAT_SECONDS := 2.0` (ledgered design choice); `round_beat_seconds` is a property
      so the headless proof sets 0.
    - Award wiring: each `zombie_spawned` connects its `hit_registered` — a landed hit on a surviving zombie pays
      `hit` (10); the same hit on a zombie whose health hit zero pays the kill value (`headshot_kill` 100 on the
      head, `torso_kill` 60 otherwise — ledgered limb split). Per-round points accrue into `points_this_round`,
      rolled into `points_by_round: Dictionary` at `round_ended`.
    - Interact deduction: `player.interact.points_source = ledger.points_source()`; `interact_completed(action, cost)`
      → `ledger.spend(cost)` (0 for a common/revive hold, so those are no-ops).
    - Purchases (spend via the ledger, then apply): `buy_weapon(class)` (equip the `WeaponData` factory on the combat
      state, full mag + reserve), `refill_ammo(class)` (reserve to full), `buy_door(door)` (write `door.bought =
      true`, `director.open_door(door)`). Each returns false and changes nothing when unaffordable.
    - End-of-run: `player.health.died` → stop the loop, `run_ended(round_number)`; the report carries the counts.
- [ ] Test `game/tests/gameplay/test_round_runner.gd`: the round loop advances on `round_complete` with the beat; a
  landed hit pays 10, a torso kill 60, a headshot kill 100; per-round points roll up; a purchase spends and applies
  (weapon equipped, door `bought` + opened); an unaffordable purchase changes nothing; `health.died` ends the run.

### Task 4 — the door's `bought` flag (`world: Add the door bought flag`)

- [ ] `game/world/first_map/door_marker.gd`: add `@export var bought: bool = false` verbatim from the #25 branch
  (`world-fix-up-the-first-map-s-deferred-minors`, 8b07c2f) — the economy (#8) writes it on purchase; the escape gate
  (#25) reads it. Placeholder for #25; the later main merge resolves in #25's favour.
- [ ] The ledger/runner tests already cover the write; no new test beyond Task 3's door purchase.

### Task 5 — the main-scene wiring (`world: Wire the rounds and economy into the main scene`)

- [ ] `game/main.tscn`: the Level instance becomes `res://world/first_map/first_map.tscn`; add the `SpawnDirector`
  and `RoundRunner` nodes (the RoundRunner builds the ledger); the player position becomes `(-12, 0.9, 26)` (yaw 0,
  facing −Z at the RoomSouthWest door); the Player node joins `groups=["Player"]` (placeholder for #25).
- [ ] Test surgery (spawn-relative, assertions pinned): `test_player_zombie_damage.gd` places its zombie relative to
  the player (`player.global_position + Vector3(0, -0.9, 1.2)`); `test_main_scene.gd`'s level test keeps its
  assertion and its name updates to the first map. The movement/look/rig/aim tests need no change (the ring spawn has
  clearance and the pinned forward is −Z).
- [ ] Test `game/tests/test_main_scene.gd` still green; the player-physics suite green on first_map geometry.

### Task 6 — the headless round-loop proof (`tests: Add the headless round-loop proof`)

- [ ] `game/tests/gameplay/test_rounds_headless.gd`: the issue's done-bar on the real first map — rounds 1 → 10 with
  kills paying points, a wall weapon (SMG 1000) bought by round 3 at the documented pace, and the round-end beat
  between rounds. The harness builds the first-map stage (the pattern `test_spawn_director_first_map` uses), sets the
  beat to 0, drives the director's cadence and the kills, and prints the counts (rounds played, points per round)
  for the session report.
- [ ] The proof prints `rounds_proof:` lines the report quotes.

### Task 7 — the balance simulator pinned plan (`docs: Add the balance simulator pinned plan`)

- [ ] `docs/design/balance-simulator.md`: the PINNED PLAN — what the simulator models (the round ladder, the points
  table, the roster costs, the door economy, the pace anchors "a wall weapon by round 3, the big upgrade by round
  15–20"), the CI gate's exact contract (a check that fails when a tuned number in code drifts from numbers.md
  without the page changing in the same commit — the inputs it reads, the outputs it prints, the exit code), and the
  ledgered deviation (this lane lands the plan; the simulator and gate ride a follow-up). numbers.md gains one ADDED
  row pointing at the plan (never rewording another lane's rows).

### Task 8 — the report (scratch, not committed to the repo)

- [ ] Write `C:/Users/Noah/Desktop/pi-workspace/zombie-game/scratch/zombie-game/session7/rounds-report.md`: status,
  commit range base..head, the one-line test summary, the counts (rounds played, points per round), the ledgered
  deviations, and the concerns.

## Review Focus

- The points table and roster costs are data traced verbatim to numbers.md; a test fails if any figure drifts.
- The award wiring pays the table: hit 10, torso kill 60, headshot kill 100; the limb/torso and melee/board ledger
  rows are honest.
- The round loop advances 1 → 10 with the beat; the headless proof buys a wall weapon by round 3.
- The main scene is first_map; the player spawn is the ring south of the south door; the player-physics assertions
  are unchanged (only positions rebased).
- `DoorMarker.bought` and the `Player` group are verbatim placeholders for #25.
