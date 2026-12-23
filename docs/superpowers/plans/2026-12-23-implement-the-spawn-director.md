# Spawn Director Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-
plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the spawn director of kit lane issue Ryubara/zombie-game#7 per `docs/design/numbers.md`
(Spawning + Speed tiers) and `docs/design/map.md` (Spawns): the 24 + 6×(players−1) alive cap, the 2 s round-1 spawn
delay decaying ×0.95 per round to the 0.08 s floor, the reserve pool that keeps the round's count exact, and spawn
points chosen from the scene's tagged `SpawnVolume` nodes within the player's zone — never inside a player's line of
sight, never inside a camp loop.

**Architecture:** One `SpawnDirector` node (`game/gameplay/spawn/spawn_director.gd`, `class_name SpawnDirector`).
Pure round math (alive cap, per-round count, delay curve) as static functions on it; the round lifecycle (pool,
cadence, cap, completion) and the spawn-point rules (gated volumes, zone preference, view-cone refusal, camp-loop
refusal) on the node. It preloads `Zombie`'s scene and calls `setup(round, rng)` — the zombie lane (#15) owns speed
tiers; it preloads `world/first_map/map_markers.gd`'s collectors to find tagged volumes, doors and camp points (same
dependency rank; the layout check allows it, and `map_markers.gd` names the spawn director as a reader). The rounds/
economy lane (#8) drives it through `start_round(n)` / `round_complete` with `player_count` and `open_door(door)` as
data. The main-scene hookup belongs to the runtime wiring lane (#12); this lane does not edit `main.tscn` or the
player rig.

**Tech Stack:** Godot 4.7.2, GDScript 2, gdUnit4, `PhysicsDirectSpaceState3D` raycasts for line of sight.

**Spec:** `docs/design/numbers.md` (Spawning, Speed tiers), `docs/design/map.md` (Spawns, Chokepoints).

## Global Constraints

- Godot 4.7.2 pinned binary; run Godot only through the kit: `gds godot`. Never the Godot program directly.
- Test command (from the worktree root): `uv run --project C:/Users/Noah/Desktop/pi-workspace/zombie-game/repos/
  gdstudio/python gds godot -- --headless --path game -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests
  -rd reports -c --ignoreHeadlessMode`; the run must end exit 0 with zero errors/failures and no `leaked at exit`
  or `still in use` line.
- TDD: for every task write the failing test first, watch it fail, implement, watch it pass. One commit per task;
  title `area: Verb the rest`, ≤ 72 chars, no trailing period; trailer `Co-Authored-By: qwen4-35b-a3b
  <noreply@anthropic.com>` and no other trailer. Pre-commit on changed files (`uvx pre-commit run --files ...`).
- Original-work rule: no Call of Duty names, assets or copy.
- Pinned values (from the spec; use verbatim): alive cap `24 + 6 × (players − 1)`; delay `2 × 0.95^(round − 1)` s,
  floor `0.08` s; count-per-round base pool `24 + 6 × (players − 1)` ramped ×0.2/0.4/0.6/0.8 in rounds 1–4, anchored
  at 33 (round 10), 60 (round 20), 105 (round 30) — the page's solo anchors are exactly `24 + 0.09 × round²`, so the
  growth curve is `base × (1 + 0.09 × round² / 24)`, floored; speed roll `8 × round + randi_range(0, 35)` with tiers
  walk ≤ 35, run ≤ 70, sprint > 70 (owned by #15's `RoundScaling`; the director only passes the round to
  `Zombie.setup`).
- Coordinator carries (binding):
    - EmergencyRoute tags and escape gaps are NEVER consumed as spawn points (coordinator ruling on #14, 2026-12-23;
    escape gaps are exit-only for zombies; #20 lands player re-entry gating). Spawns come only from DoorMarker-gated
    `SpawnVolume` nodes.
    - A clean round-driven interface for lane #8: `start_round(n)`, `round_complete` signal, round number and player
    count as data, not internals.
    - Map-sweep probe CI wiring: this lane does NOT wire it (ledger below, Task 5).
- Hard rules from the spec: never spawn inside a player's line of sight (view cone + unobstructed ray); never spawn
  inside a camp loop; a zone opens when its door opens.
- Do not edit `main.tscn`, the player rig, or any other lane's files beyond what a task names.
- `game/addons/gdUnit4` is untracked/git-excluded: never commit or delete it.
- New scripts get their Godot-written `.uid` files committed (run the import after adding a script).

## Review Focus

- Delay curve at rounds 1, 10, 64: 2.0, ≈1.2605, 0.08 (the floor bites at round 64: 2 × 0.95^63 ≈ 0.0790).
- Reserve pool exactness: total spawns per round == the round's count; a kill pulls the next; `round_complete` fires
  once, when pool and field are both empty.
- The alive cap throttles without eating the pool: a capped round spawns the rest as kills free slots.
- View-cone refusal: a candidate in the cone with clear line of sight is refused; the same candidate behind a wall
  is allowed (line of sight, not merely direction); a candidate behind the camera is allowed.
- Camp-loop refusal: a volume inside a camp point's room footprint is refused; the map's volumes (outside the ring)
  are never refused by it.
- The stuck rule's `respawn_requested` is answered with a replacement from the pool, and never double-counts a
  zombie that died the same frame.

## Decisions carried into the code (documented at the definition)

- **Rounds 5–9 count:** the numbers page pins rounds 1–4 (×0.2/0.4/0.6/0.8 ramp) and the round-10+ growth anchors
  (33/60/105 at 10/20/30) but no round 5–9 figure. The growth curve `floor(base × (1 + 0.09 × round² / 24))`
  carries rounds 5–9 (solo: 26, 27, 28, 29, 31): it hits every pinned anchor, is monotone from the round-4 value
  (19), and invents no new figure. Recorded in the report as this lane's reading of the page's gap.
- **Delay semantics:** the round's delay is the cadence between spawn attempts *and* the wait before the round's
  first spawn (round 1's first zombie lands 2 s after `start_round`).
- **"Player's zone":** a zone is the room whose floor holds the player; candidate volumes whose gated door opens to
  that room are preferred, and when the player stands in no room (the ring) or no zone volume is open, every
  open-gated volume is a candidate. Gating is the door economy's (#8): `open_door(door)` marks a door open; no open
  door, no spawn.
- **Camp loop proxy:** a camp point's room floor footprint (the room the marker stands in, measured with
  `map_markers.world_aabb`) is the camp loop's extent; a spawn point inside it is refused. The proxy is a superset
  of the kiting loop — conservative, scene-derived, no invented radius.
- **View cone:** the current `Camera3D` (`get_viewport().get_camera_3d()`), half-angle = the larger of the vertical
  and horizontal fov half-angles (conservative), plus a `WORLD`-layer raycast: a cone candidate with an unobstructed
  ray is refused; an obstructed one is not in line of sight and is allowed. With no current camera the cone check is
  skipped with a one-shot warning (no player view exists to violate).

---

### Task 1: The director's numbers (pure math)

**Files:**

- Create: `game/gameplay/spawn/spawn_director.gd` (statics first; the node body grows in Tasks 2–3)
- Test: `game/tests/gameplay/test_spawn_numbers.gd`

**Interfaces:**

- `SpawnDirector.alive_cap_for_players(players: int) -> int` — `24 + 6 × (players − 1)`.
- `SpawnDirector.count_for_round(round_number: int, player_count: int = 1) -> int` — the count curve above; floors
  at 1 for any round ≥ 1; `push_error` + 0 for a round < 1.
- `SpawnDirector.spawn_delay_for_round(round_number: int) -> float` — `max(0.08, 2 × 0.95^(round − 1))`.

**Steps:**

- [ ] Write `test_spawn_numbers.gd` failing: cap at 1/2/4 players (24/30/42); count anchors solo (round 1 ∈ 4..6 —
  pinned 4; 10 = 33; 20 = 60; 30 = 105) and 2-player scaling (round 1 = 6, round 10 = 41); ramp rounds 1–4 (4, 9,
  14, 19); delay curve at rounds 1 (2.0 exact), 10 (between 1.260 and 1.261), 64 (0.08 exact floor) and the
  monotone decay round 63 > round 64.
- [ ] Watch it fail; implement the statics; watch it pass.
- [ ] Run the import (uid files), pre-commit on changed files, full suite, commit
  `gameplay: Add the spawn director numbers`.

### Task 2: Round lifecycle and the reserve pool

**Files:**

- Modify: `game/gameplay/spawn/spawn_director.gd`
- Test: `game/tests/gameplay/test_spawn_director_rounds.gd` (fixture: `zombie_arena` + in-code gated volumes)

**Interfaces:**

- Signals: `round_complete(round_number: int)`, `zombie_spawned(zombie: Zombie)`.
- Data in: `player: Node3D` (the chase target), `map_root: Node3D` (marker collection root), `player_count: int`,
  `rng: RandomNumberGenerator`, `open_door(door: Node3D)`.
- `start_round(round_number: int)`: fills the pool with `count_for_round`, arms the delay; `push_error` and ignores
  while a round runs or on a round < 1.
- `tick(delta: float)`: the cadence; `_process` delegates to it (tests drive it with `set_process(false)`).
- `alive_count` / `pool_remaining` getters; a kill (`died`) pulls the next at cadence; the stuck rule's
  `respawn_requested` answers with an immediate replacement from the pool and never double-counts a death; the
  round ends once when pool and field are both empty.

**Steps:**

- [ ] Write the failing tests: a round 1 solo run spawns exactly 4, `round_complete` fires once with the round
  number when the 4th dies; a capped round (round 5, count 26, cap 24) holds the field at 24 and pulls the rest as
  kills land, total spawns exact; a 2-player round 1 spawns 6; a stuck `respawn_requested` is replaced from the pool
  without touching the kill accounting; `start_round` while running is refused.
- [ ] Watch them fail; implement; watch them pass.
- [ ] Import (uid), pre-commit, full suite, commit `gameplay: Add the spawn director round pool`.

### Task 3: Spawn points — gated volumes, zone, view cone, camp loop

**Files:**

- Modify: `game/gameplay/spawn/spawn_director.gd`
- Test: `game/tests/gameplay/test_spawn_points.gd` (in-code fixture scenes: floor, camera, volumes, wall, camp)

**Interfaces:**

- Candidates: `SpawnVolume` nodes under `map_root` whose `gates_to` door is open (`open_door`), point sampled inside
  the volume's `world_aabb` footprint at its floor level.
- Zone preference: volumes whose gated door's `opens_to` room holds the player first; every open volume otherwise.
- Refusals: a point in the current camera's view cone with an unobstructed `WORLD`-layer ray (log the refusal); a
  point inside a camp point's room footprint. EmergencyRoute tags are never read (coordinator ruling, #14).
- `spawn_events: Array[Dictionary]` records every landed spawn (`position`, `volume`); `log_spawns: bool` prints a
  line per spawn (the headless proof reads it).

**Steps:**

- [ ] Write the failing tests: with the camera facing a clear volume, every spawn lands in the volume behind the
  camera and the in-cone candidate is logged as refused; the same in-cone candidate with a wall between camera and
  volume is allowed (line of sight, not direction); a volume inside a camp point's room is never picked; a volume
  whose door is not open is never picked; with the player inside a room, that room's volumes are preferred over
  another open room's.
- [ ] Watch them fail; implement; watch them pass.
- [ ] Import (uid), pre-commit, full suite, commit `gameplay: Add the spawn director point rules`.

### Task 4: The headless proof on the first map

**Files:**

- Test: `game/tests/gameplay/test_spawn_director_first_map.gd`

**Steps:**

- [ ] Write the proof: instantiate `world/first_map/first_map.tscn`, open all four doors, put the player stub and a
  current camera (fov 60, facing the north volumes) on the map, run round 1 to its four spawns through `tick`, then
  re-check every recorded spawn event independently: in-cone AND unobstructed ⇒ violation. Assert zero violations
  and exactly 4 spawns; print the counts (spawn events, in-cone candidates seen, refusals) for the report.
- [ ] Watch it pass against the implemented director; pre-commit; full suite; commit
  `tests: Add the first-map spawn proof`.

### Task 5: Ledger and report

**Steps:**

- [ ] Ledger the map-sweep CI decision (no wiring this lane; reason below), the rounds 5–9 count reading, the
  round-1 speed-band observation on #15's lane, and any deviations, into
  `C:/Users/Noah/Desktop/pi-workspace/zombie-game/scratch/zombie-game/session7/spawn-report.md` with the per-task
  summary, the delay-curve test values, the spawn-event counts and the ruling list.
- [ ] Full suite green; final `gds check layout game`; report status.

**Map-sweep CI ledger (why this lane does not wire the probe):** wiring `tools/probes/map_sweep.gd` into CI per the
coordinator carry means promoting its body-walkability findings from advisory to scene-fix, which fails on the
current blockout (the NW hidden route hugs wall faces and the SE route end stands 0.25 m off its baffle — the #14
ruling note assigns those to the props task). Promoting the kind and repairing the pinned route waypoints are two
lanes' work (world/props and CI), not this gameplay lane's; wiring the sweep as-is (advisory stays advisory) would
add a CI job that cannot fail on the findings the carry is about. Carried: the CI lane promotes the kind together
with the props lane's waypoint fixes.

## Verification

- [ ] `uvx pre-commit run --files <changed>` clean on every commit.
- [ ] `gds check layout game` clean.
- [ ] Full gdUnit4 suite from the worktree root: exit 0, zero errors/failures, no `leaked at exit` /
  `still in use` lines.
- [ ] The headless proof's printed counts land in the session report.
