# First Map Blockout Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-
plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Block out the first map from `docs/design/map.md`: the exterior ring with rooms in, the three kiting
geometries, chokes with second escapes, tagged spawn volumes, priced doors and landmarks — proven by captures and
structural tests, before any props land.

**Architecture:** One blockout scene `game/world/first_map/first_map.tscn` grown from the prototype level's parts and
materials, composed of tagged marker nodes (`SpawnVolume`, `DoorMarker`, `Landmark`, `CampPoint`) that the later systems
(spawn director #7, economy #8, HUD #9) read. Geometry stays blockout: `ProtoBlock`-style mesh instances with the
prototype grid materials.

**Tech Stack:** Godot 4.7.2, GDScript 2, gdUnit4 structural tests, `gds capture frames` for the visual proofs.

**Spec:** `docs/design/map.md` (the plan), `docs/design/numbers.md` (door price bands, spawn bounds),
`docs/design/index.md` (the loop).

## Global Constraints

- Godot 4.7.2 pinned binary; run Godot only through the kit: `gds godot`, `gds capture frames`. Never the Godot program
    directly. Captures go to the scratch folder `C:/Users/Noah/Desktop/pi-workspace/scratch/zombie-game/map-blockout/`
    (create it; a `SCRATCH.md` naming issue #10 goes beside it).
- Test command (from the worktree root): `uv run --project C:/Users/Noah/Desktop/pi-workspace/repos/gdstudio/python gds
    godot -- --headless --path game -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests -rd reports -c
    --ignoreHeadlessMode`; the run must end with no `leaked at exit` or `still in use` line.
- TDD where a test is possible (structure, tags, price bands); captures are the proof where geometry is the deliverable.
    One commit per task; title `area: Verb the rest`, ≤ 72 chars, no trailing period; trailer `Co-Authored-By:
    qwen4-35b-a3b <noreply@anthropic.com>` and no other email.
- Original-work rule: no Call of Duty names, layouts copied as-is, or assets. Room and door names are ours.
- Pinned values (from the spec; use verbatim): ring path width ≥ 6 m; chokes 2–3 zombies wide = 1.2–1.8 m clear; spawn
    volumes outside every walkable area, pathing search bound ~13 m; first doors priced 500–750 (one round of farming),
    later doors up to 1,200; every campable room has a second escape; out-of-bounds is a volume, never visible walls.
- Follow the repo's `AGENTS.md` and the kit's level-designer page rules (`C:/Users/Noah/Desktop/pi-
    workspace/repos/gdstudio/.claude/agents/level-designer.md` is the source of truth).

## Review Focus

- A camp that is truly safe: standing at any camp point must still allow a horde to arrive from an unseen route (the
    hidden-spawn-route rule).
- The ring must be one continuous loop — a gap reads as a dead end and kills cross-floor kiting.
- Spawn volumes that leak into walkable space: a volume overlapping the floor spawns zombies inside camps.
- Door prices that strand the player: no door may be priced above what one round of farming earns (750) at the point it
    is the only way forward.
- Landmark occlusion: from each camp point, at least one landmark must actually be visible, not merely placed.

---

### Task 1: The ring and the rooms

**Files:**

- Create: `game/world/first_map/first_map.tscn`, `game/world/first_map/map_markers.gd`
- Test: `game/tests/world/test_first_map_structure.gd`

**Interfaces:**

- Produces: `map_markers.gd` with `class_name`-free helper nodes: `SpawnVolume` (Area3D, exports `gates_to: NodePath`),
    `DoorMarker` (Node3D, exports `cost: int`, `opens_to: NodePath`), `Landmark` (Node3D), `CampPoint` (Node3D); scene
    root `FirstMap` with the ring loop and at least four rooms, each room reachable only through a `DoorMarker`.

- [ ] **Step 1: Write the failing tests** — the scene loads; every `DoorMarker` has a cost in 500–1,200 and an
    `opens_to`; every room node is reachable from the ring only via a `DoorMarker`; the ring is a closed loop (a graph
    walk from any ring segment returns to it without crossing a door).
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement** the blockout: ring ≥ 6 m wide, four rooms off it, markers tagged.
- [ ] **Step 4: Run the tests, verify they pass; full suite once.**
- [ ] **Step 5: Commit** `world: Block out the first map ring and rooms`.

### Task 2: The three kiting geometries

**Files:**

- Modify: `game/world/first_map/first_map.tscn`
- Test: capture (no structural test possible for geometry quality)

**Interfaces:**

- Produces: named sub-scenes or node groups `CircleArena` (open area, rounded corners radius ≥ 4 m), `LoopPath` (a
    corridor loop ≥ 40 m long), `CrescentGaps` (short gaps ≤ 3 m wide letting the player slip out of a pinch).

- [ ] **Step 1: Build** the three geometries inside the ring's rooms, each connected to the loop graph.
- [ ] **Step 2: Capture proof** — `gds capture frames` walks a circle in the CircleArena, one lap of the LoopPath and
    one reverse-kite slip through a CrescentGap; the captures land in the scratch folder and each shows the geometry
    read cleanly (no wall clipping the path).
- [ ] **Step 3: Commit** `world: Add the circle, loop and crescent kiting geometries`.

### Task 3: Chokes and second escapes

**Files:**

- Modify: `game/world/first_map/first_map.tscn`
- Test: `game/tests/world/test_first_map_chokes.gd`

**Interfaces:**

- Produces: every room tagged `CampRoom` carries ≥ 2 exits (a `DoorMarker` exit and an emergency bypass node group
    `EmergencyRoute`).

- [ ] **Step 1: Write the failing test** — every `CampRoom` node has ≥ 2 distinct exit paths to the ring graph
    (structural check over the scene graph); every choke corridor in the scene measures 1.2–1.8 m clear width (named
    choke nodes export their width; the test asserts the band).
- [ ] **Step 2: Run it, verify it fails.**
- [ ] **Step 3: Implement** the chokes and bypasses.
- [ ] **Step 4: Run the test, verify it passes; full suite once.**
- [ ] **Step 5: Commit** `world: Add the chokes with their second escapes`.

### Task 4: Spawn volumes and gating

**Files:**

- Modify: `game/world/first_map/first_map.tscn`
- Test: `game/tests/world/test_first_map_spawns.gd`

**Interfaces:**

- Consumes: Task 1's `SpawnVolume`/`DoorMarker`.
- Produces: ≥ 8 `SpawnVolume` nodes, one per ring segment, each with `gates_to` a `DoorMarker`; no volume overlaps
    walkable space (each volume's AABB misses every floor/wall collision AABB by ≥ 0.5 m).

- [ ] **Step 1: Write the failing tests** — every spawn volume gates to a door; every volume's AABB is disjoint from the
    walkable AABBs; the pathing search bound (13 m) from each volume to its gated door's inner side holds (distance
    check).
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement** the volumes.
- [ ] **Step 4: Run the tests, verify they pass; full suite once.**
- [ ] **Step 5: Commit** `world: Tag and gate the spawn volumes`.

### Task 5: Landmarks and the hidden route

**Files:**

- Modify: `game/world/first_map/first_map.tscn`
- Test: capture + one structural test

**Interfaces:**

- Produces: ≥ 6 `Landmark` nodes visible from ≥ 2 `CampPoint`s each (structural visibility test using ray casts in the
    test scene); one hidden spawn route per camp area (a geometry-hidden corridor, asserted by the capture sweep).

- [ ] **Step 1: Write the failing test** — from every `CampPoint`, a ray cast toward each landmark's position is
    unobstructed for at least one landmark per camp.
- [ ] **Step 2: Run it, verify it fails; place landmarks until it passes.**
- [ ] **Step 3: Capture sweep** — frames from every camp point show the landmark set and the hidden route reads as a
    route, not a wall.
- [ ] **Step 4: Commit** `world: Add the landmarks and the hidden camp routes`.

### Task 6: The review sweep

**Files:**

- Create: `game/tools/probes/map_sweep.gd` (a headless probe scene)
- Test: the probe's own output

**Interfaces:**

- Produces: a probe that walks every `DoorMarker`'s opens_to for door-skips (a route reaching a room without the door),
    walks the ring for out-of-bounds leaks, and scans camp points for roosts (positions unreachable by zombies); prints
    a findings list.

- [ ] **Step 1: Implement** the probe and run it headless via `gds godot`.
- [ ] **Step 2: Fix every finding it raises in the scene** (re-run until zero findings); file any finding that is a
    design question, not a fix, as a GitHub issue against zombie-game.
- [ ] **Step 3: Capture the final sweep** and commit `world: Prove the first-map blockout with the sweep probe`.
