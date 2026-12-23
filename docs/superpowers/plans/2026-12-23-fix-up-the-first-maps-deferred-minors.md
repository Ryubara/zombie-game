# First Map Deferred-Minors Fix Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-
plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Land the eight scoped items of issue Ryubara/zombie-game#20 — the deferred minors of the first-map blockout
(#10) plus the #14 ruling's implementation — so the map's proof tools can no longer pass green on a vacuous reading,
the escape gaps carry the coordinator's exit-only ruling, and the geometry the sweep proves is clean.

**Architecture:** No new geometry beyond the re-entry gates the #14 ruling demands. The fixes are scene nudges
(NW waypoints, spawn-volume y-span), test-honesty changes (`_room_floor`, `_rooms()`, `_solid_aabbs()`), proof-tool
guards (sweep probe), one shared eye-height constant, and the escape-gap gate (an `Area3D` per gap that cancels
player re-entry while the room's door is unbought; zombies are untouched).

**Tech Stack:** Godot 4.7.2, GDScript 2, gdUnit4 structural tests, the sweep probe `game/tools/probes/map_sweep.gd`.

**Spec:** `docs/design/map.md`; issue #20's scope list; issue #14's coordinator ruling (comment, 2026-12-23);
the #10 lane's ledger (scratch side, read-only reference).

## Global Constraints

- Work only in the worktree `world-fix-up-the-first-map-s-deferred-minors` (fresh from main `acabfe1`).
- Test command (from the worktree root):
    `uv run --project C:/Users/Noah/Desktop/pi-workspace/zombie-game/repos/gdstudio/python gds godot --
    --headless --path game -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests -rd reports -c
    --ignoreHeadlessMode`; must end exit 0, zero errors/failures, no `leaked at exit` / `still in use` line.
- Re-run the sweep probe after the geometry nudges: `gds godot -- --headless --path game -s res://tools/probes/map_sweep.gd`.
- `game/addons/gdUnit4` is untracked/git-excluded: never commit or delete it.
- Commit titles `area: Verb the rest` (≤ 72 chars, verbs per AGENTS.md); every commit ends with the single trailer
    `Co-Authored-By: qwen4-35b-a3b <noreply@anthropic.com>` and nothing after it. Code commits carry a `Docs: none`
    line or ship the doc change. `uvx pre-commit run --files ...` on every changed file before committing.
- Never push, never open or edit a PR, never merge. Commit locally only.
- Report to `C:/Users/Noah/Desktop/pi-workspace/zombie-game/scratch/zombie-game/session7/mapfix-report.md`.

## Review Focus

- No vacuous pass may survive: a room without a floor, a renamed route, or a missing seed must fail its check.
- The #14 gate blocks player re-entry only: exit stays open, zombies keep both directions, the door purchase opens it.
- The NW nudges must not break any walkability, hiddenness or escape-gap assertion (the suite is the proof).

---

### Task 1: NW waypoint nudges off the wall faces

**Files:**

- Modify: `game/world/first_map/first_map.tscn` (RoomNorthWest/HiddenRoute Waypoint2–4)

- [ ] North leg z=-23 -> -22 and west leg x=-21 -> -22 (the corridor centres: 1.0 m clear each side, per the
      supervisor's ruling on issue #20's figures — see Rulings carried).
- [ ] Re-run the sweep probe; the NW route's worst clearance leaves 0.00 m; report the findings list (advisories for
      body-walkability stay — the props/capsule task owns them).
- [ ] Commit `world: Update the NW hidden-route waypoints off the wall faces`.

### Task 2: The `_room_floor` zero-box assertion and the CampRoom iteration

**Files:**

- Modify: `game/tests/world/test_first_map_structure.gd`, `game/tests/world/test_first_map_landmarks.gd`

- [ ] `_room_floor` asserts a Floor* child exists (a room without one FAILS; no vacuous empty AABB into walkable sets).
- [ ] The per-room behaviour and hidden-route loops iterate the `CampRoom` group, not every `Rooms` child
      (spurious-fail risk when a non-camp room lands); the structure test's walkable sets keep every `Rooms` child.
- [ ] Commit `tests: Fix the vacuous room-floor check and iterate the CampRoom group`.

### Task 3: The sweep probe's two vacuous-pass guards

**Files:**

- Modify: `game/tools/probes/map_sweep.gd`

- [ ] `_door_skips`: a door with no ring-floor seed inside its reach is a scene-fix finding, not a silent skip
      (mirror `_camp_roosts`' surviving-seed guard).
- [ ] `_route_bodies`: every room's `HiddenRoute` and `EmergencyRoute` must be found with >= 2 waypoints; a missing
      or degenerate route is a finding, and a sweep that walked zero routes fails the run (>= 1-route control).
- [ ] Commit `world: Fix the sweep probe's two vacuous-pass gaps`.

### Task 4: The #14 escape-gap gate

**Files:**

- Create: `game/world/first_map/escape_gate.gd`
- Modify: `game/world/first_map/first_map.tscn` (one `EscapeGate` per room), `game/world/first_map/door_marker.gd`
  (`bought`), `game/main.tscn` (Player group), `game/tests/world/test_first_map_escape_gates.gd` (new),
  `docs/design/map.md` (the ruling's line)
- [ ] Mechanism (design call within the ruling): an `Area3D` per escape gap, layer SENSORS, mask characters — it
      senses but never physically blocks, so zombies keep both directions. While the room's door is unbought
      (`DoorMarker.bought`, set by the economy #8), a body in the `Player` group crossing into the room has its
      inward motion stopped at the gap's outer face; outward motion is never touched. The spawn director (#7) never
      spawns through the tagged gaps — carried, not this task's.
- [ ] Tests: gate blocks player entry when the door is closed, allows exit, opens on `bought`, ignores a non-player
      (zombie) body, and the gap stays a physical opening (the EmergencyRoute walkability is unchanged; the gate adds
      no collision on any character layer).
- [ ] Commit `world: Add the escape-gap player re-entry gate`.

### Task 5: Eye-height alignment

**Files:**

- Modify: `game/world/first_map/map_markers.gd` (shared `PLAYER_EYE_M`), `game/tests/world/test_first_map_landmarks.gd`,
  `game/tools/capture/kiting_tour.gd`, `game/tools/capture/hidden_route_tour.gd`, `game/tools/capture/map_sweep_tour.gd`

- [ ] One spelling: the landmark test's rays and the capture tours' cameras cast/film at the same standing-player eye
      height, so the sweep covers what the test asserts.
- [ ] Commit `world: Align the eye height the map tests and tours share`.

### Task 6: Spawn-volume y-span honest margins

**Files:**

- Modify: `game/world/first_map/first_map.tscn` (eight volumes, y 2 -> 2.5)

- [ ] The volume boxes sit 0.5 m above the ring's top (y 0): the y-span no longer rests on the z-gap alone; a 0.1 m
      floor raise cannot eat the clearance. The pathing bound and the clearance test must still pass.
- [ ] Commit `world: Raise the spawn volumes to honest y margins`.

### Task 7: Narrow the solid set to the ring floor segments

**Files:**

- Modify: `game/tests/world/test_first_map_chokes.gd`, `game/tests/world/test_first_map_landmarks.gd`,
  `game/tools/probes/map_sweep.gd`

- [ ] `_solid_aabbs()` (both tests) and the probe's solid set exclude a Ring child only when it is a floor segment
      (its top face sits at floor level); anything else standing under Ring is solid. Today's behaviour is unchanged
      (all four Ring children are floors); the narrowing bites when Ring gains children.
- [ ] A test proves a Ring child standing above floor level counts as a solid.
- [ ] Commit `tests: Narrow the solid set to the ring floor segments`.

## Rulings carried

- #14 (coordinator, 2026-12-23): escape gaps are exit-only for zombies — players leave through a gap but cannot
  re-enter without the priced door; zombies exit (and roam) through gaps the same way. The gaps stay physical.
- Issue #20's "~" waypoint numbers are approximate; the binding requirement is ">= 0.75 m clearance each side".
  Ruling (supervisor, this lane): the NW north leg goes to z=-22 (the 2 m corridor's centre, 1.0 m each side), not
  the ledger's ~-22.75 — that figure cannot satisfy the >=0.75 m-each-side requirement it was written with, and the
  centre-line matches the west leg. Cost if wrong: a one-line revert. The WP2 choke-corner clearance stays with the
  props/capsule task.
