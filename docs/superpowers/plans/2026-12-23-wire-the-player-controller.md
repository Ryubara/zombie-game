# Wire the Player Controller into the Runtime — Implementation Plan

> **For agentic workers:** implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for
> tracking. Issue: Ryubara/zombie-game#12.

**Goal:** make the rig in `main.tscn` playable: wire the input actions to the controller's state
setters, run the four ticks plus `move_direction` every physics step on a clamped non-negative
delta, give zombie hits a damage entry into `health.damage`, and add the standard mouse-look source
that drives `PlayerCamera` (GLUED, until now with no look source).

**Architecture:** the #16 controller library (`game/gameplay/player/`) stays the single owner of
every state; this issue only adds the wiring layer on `Player` (`player.gd`) — input reads, the
per-frame step, the damage entry, and the look source — plus the input map in `project.godot` and
one group membership line on `Zombie`. No state logic moves.

**Tech Stack:** Godot 4.7.2, GDScript 2, gdUnit4 tests, Phantom Camera addon.

**Spec:** `docs/design/controller.md`, `docs/design/numbers.md`, issue #12, the #16 plan
(`2026-12-22-player-controller.md`). DESIGN CONFIRM is settled (task brief): self-revive is the
3 s PRE-revive hold landed in #18, restores Full health, uncancellable; downed players are ignored
by zombie targeting; post-revive the player is immediately vulnerable. Not re-litigated here.

## Global Constraints

- Godot 4.7.2 pinned binary, run only through the kit: `gds godot`.
- Test command (from the worktree root): `uv run --project
  C:/Users/Noah/Desktop/pi-workspace/zombie-game/repos/gdstudio/python gds godot -- --headless
  --path game -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests -rd reports -c
  --ignoreHeadlessMode`; the run must end exit 0 with zero errors/failures and no `leaked at
  exit` or `still in use` line.
- TDD per task where a test can be written first; one commit per task; title `area: Verb the
  rest`, <= 72 chars, no trailing period; the single trailer
  `Co-Authored-By: qwen4-35b-a3b <noreply@anthropic.com>` and nothing after it.
- `game/addons/gdUnit4` is untracked and git-excluded: never commit or delete it.
- Never push, never open or edit a PR, never merge.

## The carries from issue #12 (non-negotiable)

- **(a)** The `is_sprinting` getter/setter do NOT round-trip while exhausted: the getter reports
  the *active* sprint, the setter is the *hold*. The wiring assigns the hold from input every
  frame (`movement.is_sprinting = Input.is_action_pressed(&"sprint")`) and never reads the
  getter to compute the next hold. Pinned by a test.
- **(b)** A reload started while already sprinting runs to completion: the sprint-cancel only
  fires on the `sprint_started` transition, and an already-active sprint holds never re-fires it.
  Pinned by a test.
- **(c)** Pin the untested compositions as deliberate tests: aim+sprint 3.84 m/s
  (4.0 x 1.6 x 0.6), crawl under aim (1.0 m/s whatever the aim hold says), and the fov tween's
  mid-flight interruption (a second aim change kills the running tween and retargets from the
  current fov).

## Rulings this plan makes (no pinned figure exists for them)

- **R1 — fire is edge-triggered.** `WeaponData` pins no fire rate, and no number pins one; the
  wiring fires once per press (`just_pressed`). Full-auto rates are a numbers-page decision for
  the feel work, not this issue.
- **R2 — reload press cancels.** Pressing reload while a reload runs inside the 0.3 s window
  cancels it (`cancel_reload()`, window-limited); outside the window the press is refused by the
  state, not by the wiring.
- **R3 — interact press starts the common hold.** No interactable system exists yet (#7/#8 own
  those); while standing, a press starts `begin_interact(&"common", INTERACT_HOLD_COMMON, 0)`;
  while downed it starts the settled self-revive (`begin_self_revive()`). Real interactables
  replace the common hold when they land.
- **R4 — delta clamp.** `clampf(delta, 0.0, 0.1)`: the non-negative floor is the issue's
  requirement (a negative delta would grow the sprint budget); 0.1 s is a spike cap, not a pinned
  figure.
- **R5 — look split.** Yaw turns the `Player` body (`rotate_y`), pitch turns the `PlayerCamera`
  node itself (GLUED follow copies position only, so the camera keeps its own rotation), clamped
  to +/- 85 degrees. Sensitivity 0.2 degrees per pixel of mouse motion, tuned later by feel. The
  entry point takes degrees so the touch layer's `look_turned` (same convention: x right, y down)
  can drive the same path when it is instantiated.
- **R6 — damage entry by group.** `Zombie` joins the `zombies` group in `_init`; `Player` connects
  every group member's `hit_landed` (existing at `_ready`, future ones via `node_added`) and
  routes hits aimed at itself to `health.damage`. The spawner (#7) needs no new wiring.
- **R7 — no jump/crouch/prone actions.** The library exposes neither: movement has no jump, and
  the crawl is the health state's, never an input. Only the actions the library can serve are
  defined.

## Input map (project.godot)

| Action | Keys / buttons | Drives |
| --- | --- | --- |
| `move_forward` / `move_back` / `move_left` / `move_right` | W / S / A / D | `move_direction` (player-yaw basis) |
| `sprint` | Shift | `movement.is_sprinting` hold (pure assign, carry (a)) |
| `aim` | Right mouse | `Player.is_aiming` (propagates to movement + fov tween) |
| `fire` | Left mouse | `combat.fire()` on press (R1) |
| `reload` | R | `combat.reload()` / cancel inside the window (R2) |
| `interact` | E | self-revive when downed, else the common hold (R3) |

---

### Task 1: Input actions wired to the state setters

**Files:**

- Modify: `game/project.godot` (the `[input]` map above)
- Modify: `game/gameplay/player/player.gd` (`_physics_process` -> `_step`, `_read_input`,
  `_move_direction`, `MAX_DELTA`)
- Test: `game/tests/gameplay/test_player_input_wiring.gd`

**Interfaces:**

- Produces: `Player._step(delta)` — one full step (input read, `move_direction`,
  `combat.tick`, `interact.tick`, `health.tick`) on a clamped, non-negative delta; the input map
  actions above exist in `InputMap`.
- The step order is fixed: read input (setters), then `move_direction`, then the three ticks.

- [ ] **Step 1: Write the failing tests** — `test_player_input_wiring.gd` on the main scene:
  all nine actions exist in `InputMap`; `move_forward` pressed moves the body toward its forward;
  `sprint` held reaches 6.4 m/s; `aim` held sets `is_aiming`; `fire` press drops the magazine by
  one; `reload` press starts and a second press inside the window cancels; the exhausted-hold
  contract of carry (a) (getter false while the hold and budget are exhausted; the hold pattern
  stays correct); carry (b) reload-during-active-sprint runs to completion; carry (c) aim+sprint
  is 3.84 m/s, crawl under aim is 1.0 m/s, and the fov tween retargets when aim flips
  mid-flight; a negative `_step` delta leaves the sprint budget untouched (R4).
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement** — the `[input]` map in `project.godot` and the wiring in `player.gd`
  per the rulings above; every constant used is already pinned in `player.gd`.
- [ ] **Step 4: Run the tests, verify they pass; run the full suite once.**
- [ ] **Step 5: Commit** `gameplay: Add the input wiring to the player controller states`.

### Task 2: The zombie damage entry

**Files:**

- Modify: `game/gameplay/zombie/zombie.gd` (join the `zombies` group in `_init`, R6)
- Modify: `game/gameplay/zombie/zombie_melee.gd` (the cone check becomes the yaw cone numbers.md
  names: judged on the horizontal plane. The 3D bearing it used to judge made every swing on a
  hip-height player origin fail the cone inside the reach -- discovered by this issue's tests.)
- Modify: `game/gameplay/player/player.gd` (`take_damage`, the group watch, `_on_zombie_hit`)
- Test: `game/tests/gameplay/test_player_zombie_damage.gd`

**Interfaces:**

- Produces: `Player.take_damage(amount: float) -> void` — the rig's damage entry, routing to
  `health.damage`; a `Zombie` in the `zombies` group within melee reach lands its swing damage on
  the player it targets, and a downed player takes nothing more (targeting ignores the downed).

- [ ] **Step 1: Write the failing tests** — a zombie targeting the player inside reach drops the
  player's health by `ZombieMelee.DAMAGE` per landed swing; after the player is downed, further
  swings change nothing.
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement** per R6.
- [ ] **Step 4: Run the tests, verify they pass; run the full suite once.**
- [ ] **Step 5: Commit** `gameplay: Add the zombie damage entry to the player rig`.

### Task 3: The camera-look source

**Files:**

- Modify: `game/gameplay/player/player.gd` (`turn_look`, `_unhandled_input`, `LOOK_SENSITIVITY`,
  `PITCH_LIMIT_DEG`)
- Test: `game/tests/gameplay/test_player_look.gd`

**Interfaces:**

- Consumes: nothing new — `PlayerCamera` stays GLUED; its own rotation carries the pitch (R5).
- Produces: `Player.turn_look(degrees: Vector2) -> void` — yaw on the body, pitch on the rig
  camera, clamped; `InputEventMouseMotion` feeds it through the sensitivity constant.

- [ ] **Step 1: Write the failing tests** — turning right yaws the body negative around Y;
  turning down pitches the camera to the clamp and no further; up stays within the clamp; a
  mouse-motion event routes through `_unhandled_input` at the pinned sensitivity.
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement** per R5.
- [ ] **Step 4: Run the tests, verify they pass; run the full suite green (exit 0, no leaks).**
- [ ] **Step 5: Commit** `gameplay: Add the mouse-look source to the player camera`.

## Review Focus

- Carry (a): no read-modify-write of `is_sprinting` anywhere in the wiring.
- Carry (b): the reload-during-sprint test must fail if the cancel path ever fires on a hold
  assignment instead of the transition.
- The step never lets a negative or huge delta reach the ticks (R4).
- The look source never touches the fov (player.gd's tween owns the lens; the wiring must not
  fight it).
