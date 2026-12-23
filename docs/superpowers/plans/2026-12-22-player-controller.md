# Player Controller Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-
plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the player controller from `docs/design/controller.md` on the prototype level: movement, sprint,
fire, aim, reload and interact as one state machine.

**Architecture:** One `Player` CharacterBody3D instanced into `main.tscn`, scripted by focused files under
`game/gameplay/player/` (movement, combat, interact), each owning one responsibility and communicating by signals. The
existing PhantomCameraHost follows a player-attached PhantomCamera3D; `ViewCamera` stays for the menu look.

**Tech Stack:** Godot 4.7.2, GDScript 2, gdUnit4 tests, Phantom Camera addon (already in `game/addons/`).

**Spec:** `docs/design/controller.md` (conventions), `docs/design/numbers.md` (every value), `docs/design/index.md`
(session shape).

## Global Constraints

- Godot 4.7.2 pinned binary; run Godot only through the kit: `gds godot`, `gds capture`. Never the Godot program
    directly.
- Test command (from the worktree root): `uv run --project C:/Users/Noah/Desktop/pi-workspace/repos/gdstudio/python gds
    godot -- --headless --path game -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests -rd reports -c
    --ignoreHeadlessMode`; the run must end with no `leaked at exit` or `still in use` line.
- TDD: for every task write the failing test first, watch it fail, implement, watch it pass. One commit per task; title
    `area: Verb the rest`, ≤ 72 chars, no trailing period; trailer `Co-Authored-By: qwen4-35b-a3b
    <noreply@anthropic.com>` and no other email.
- Original-work rule: no Call of Duty names, assets or copy. Class names: `pistol`, `smg`, `ar`, `shotgun`, `lmg`.
- Pinned values (from the spec; use verbatim): walk 4.0 m/s; sprint 6.4 m/s; sprint budget 5.0 s, recharge 1.0× after
    release; weapon move factors pistol/smg 1.0, ar 0.95, lmg 0.8; ADS move factor 0.6; base camera fov 60, ADS fov 48;
    sprint-out tax 0.25 s; health 100, regen delay 4.0 s then 50 hp/s; melee-free (the player has no melee in this
    issue); interact holds: common 0.4 s, priced 0.5 s, revive 1.5 s; self-revive 3 s (shortened from 10 s by
    maintainer decision, 2026-12-23), once per solo run.
- The player carries one weapon at a time; this issue implements the five classes' data (mag size, reserve, reload base,
    spread, recoil) but not wall-buy (issue #8).
- Follow the repo's `AGENTS.md` and the kit's godot-engineer page rules (`C:/Users/Noah/Desktop/pi-
    workspace/repos/gdstudio/.claude/agents/godot-engineer.md` is the source of truth).

## Review Focus

- Sprint at budget zero mid-kite: the player must drop to walk, never stop dead, and the tax must apply on the next
    sprint.
- First-shot contract under movement: a settled shot always hits the crosshair; a sprayed one must not — spread is
    behaviour-punishing, never luck.
- Reload cancel vs sprint: cancelling a reload must restore fire immediately; sprint must cancel a reload.
- Interact on a priced door with insufficient points: no deduction, no partial state.
- Downed during reload/interact: both states clear; the downed state owns the body.

---

### Task 1: Player rig in the main scene

**Files:**

- Create: `game/gameplay/player/player.gd`
- Modify: `game/main.tscn`
- Test: `game/tests/gameplay/test_player_rig.gd`

**Interfaces:**

- Produces: scene path `res://main.tscn` node `Player` (CharacterBody3D, script `player.gd`), child `PlayerCamera`
    (PhantomCamera3D, follow target = the Player, priority above `ViewCamera`), child `CollisionShape3D` (capsule r 0.4,
    h 1.8), `@onready var body: CharacterBody3D`.

- [ ] **Step 1: Write the failing test** — `test_player_rig.gd`: `scene_runner("res://main.tscn")`, assert a `Player`
    node exists and is a CharacterBody3D with a capsule shape, assert the host's active pcam is `PlayerCamera` after 8
    idle frames.
- [ ] **Step 2: Run it, verify it fails** (no Player node).
- [ ] **Step 3: Implement** — add `player.gd` (empty state machine skeleton with the pinned constants as `const`s) and
    instance `Player` into `main.tscn` at the level's spawn point with the camera rig.
- [ ] **Step 4: Run the test, verify it passes; run the full suite once.**
- [ ] **Step 5: Commit** `gameplay: Add the player rig to the main scene`.

### Task 2: Walk, sprint and the sprint budget

**Files:**

- Create: `game/gameplay/player/player_movement.gd`
- Modify: `game/gameplay/player/player.gd`
- Test: `game/tests/gameplay/test_player_movement.gd`

**Interfaces:**

- Consumes: Task 1's `Player` node.
- Produces: `player_movement.gd` with `func move_direction(dir: Vector3, delta: float) -> void`, signals
    `sprint_started`, `sprint_ended`, `speed_changed(new_speed: float)`; state flags `is_sprinting`, `sprint_budget:
    float`; `func current_speed() -> float`.

- [ ] **Step 1: Write the failing tests** — walk moves at 4.0 m/s in the input direction; holding sprint reaches 6.4
    m/s; sprinting drains `sprint_budget` at 1.0/s and at zero the speed drops to walk; releasing sprint recharges at
    1.0×; `sprint_started`/`sprint_ended` fire once each per transition.
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement** the movement state per the pinned values; weapon factor multiplies the base
    (`current_speed() = base * factor * (sprint ? 1.6 : 1.0)` with factor from the equipped class, default pistol 1.0).
- [ ] **Step 4: Run the tests, verify they pass; full suite once.**
- [ ] **Step 5: Commit** `gameplay: Add walk, sprint and the sprint budget`.

### Task 3: Fire, hip spread and deterministic recoil

**Files:**

- Create: `game/gameplay/player/player_combat.gd`, `game/gameplay/player/weapon_data.gd`
- Modify: `game/gameplay/player/player.gd`
- Test: `game/tests/gameplay/test_player_combat.gd`

**Interfaces:**

- Produces: `weapon_data.gd` with `class WeaponData` (`class_name: Pistol/Smg/Ar/Shotgun/Lmg` are NOT classes; one
    `WeaponData` resource per class holding `mag_size`, `reserve`, `reload_base`, `spread_base_deg`, `recoil:
    Array[Vector2]`); `player_combat.gd` with `func fire() -> bool`, signal `shot_fired(origin: Vector3, direction:
    Vector3)`, `func current_spread_deg() -> float`.
- Spread rule: settled first shot 0°; each shot past the 5th in a burst adds 0.4° while moving or firing; recovery
    2.0°/s; firing while sprinting is blocked (signal `fire_blocked`).
- Recoil: camera kick reads `recoil` in order (visual only), never alters the ray.

- [ ] **Step 1: Write the failing tests** — first shot from settled state has 0 spread and the ray hits the crosshair
    point; the 6th shot of a burst has ≥ 2.0° spread; spread recovers to 0 after 1 s settled; `fire()` returns false
    while sprinting; two identical burst sequences produce identical recoil arrays.
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement** combat + weapon data (five classes, mag sizes from the numbers page norms: shotgun 6, pistol
    10, smg 24, ar 24, lmg 60; reserves 4× mag).
- [ ] **Step 4: Run the tests, verify they pass; full suite once.**
- [ ] **Step 5: Commit** `gameplay: Add fire with hip spread and deterministic recoil`.

### Task 4: Aiming down sights

**Files:**

- Modify: `game/gameplay/player/player.gd`, `game/gameplay/player/player_movement.gd`,
    `game/gameplay/player/player_combat.gd`
- Test: `game/tests/gameplay/test_player_aim.gd`

**Interfaces:**

- Produces: `is_aiming` flag; ADS multiplies spread by 0.25, move speed by 0.6, tweens the camera fov 60 → 48 over 0.15
    s and back.

- [ ] **Step 1: Write the failing tests** — aiming sets `is_aiming`; spread in ADS is 0.25× hip for the same state; move
    speed while aiming+walking is 2.4 m/s; fov tweens to 48 and back.
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests, verify they pass; full suite once.**
- [ ] **Step 5: Commit** `gameplay: Add aiming down sights`.

### Task 5: Reload — tactical, empty, cancel

**Files:**

- Modify: `game/gameplay/player/player_combat.gd`
- Test: `game/tests/gameplay/test_player_reload.gd`

**Interfaces:**

- Produces: signals `reload_started(duration: float)`, `reload_finished`, `reload_cancelled`; `is_reloading`; tactical
    duration = `reload_base`, empty = `reload_base * 1.4`; cancel window 0.3 s from start; sprint cancels a reload;
    auto-reload fires when the mag empties.

- [ ] **Step 1: Write the failing tests** — tactical vs empty durations differ by the 1.4 factor; cancel inside 0.3 s
    restores fire immediately; cancel after the window is refused; sprinting cancels; firing the last round starts a
    reload automatically.
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests, verify they pass; full suite once.**
- [ ] **Step 5: Commit** `gameplay: Add tactical and empty reloads with a cancel window`.

### Task 6: Interact holds and priced confirm

**Files:**

- Create: `game/gameplay/player/player_interact.gd`
- Modify: `game/gameplay/player/player.gd`
- Test: `game/tests/gameplay/test_player_interact.gd`

**Interfaces:**

- Consumes: a points source injected as `var points_source: Callable` (test double; issue #8 wires the real one).
- Produces: `func begin_interact(action: StringName, hold: float, cost: int) -> void`, `func cancel_interact() -> void`,
    signals `interact_completed(action: StringName, cost: int)`, `interact_cancelled`; movement blocked while held;
    damage cancels (exposed as `func notify_damage()`).

- [ ] **Step 1: Write the failing tests** — a 0.4 s hold completes only after the hold; a priced interact with
    insufficient points completes with `cost` reported as refused (no deduction) — the double records calls; damage mid-
    hold cancels; movement input while held produces no velocity.
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests, verify they pass; full suite once.**
- [ ] **Step 5: Commit** `gameplay: Add interact holds with the priced confirm`.

### Task 7: Health, regen and the downed state

**Files:**

- Create: `game/gameplay/player/player_health.gd`
- Modify: `game/gameplay/player/player.gd`
- Test: `game/tests/gameplay/test_player_health.gd`

**Interfaces:**

- Produces: `health: float`, signals `damaged(amount: float)`, `downed`, `revived`, `died`; regen after 4.0 s without
    damage at 50 hp/s to 100; health ≤ 0 → `is_downed` (crawl 1.0 m/s, fire and interact blocked); solo self-revive: one
    3 s hold per run (shortened from 10 s by maintainer decision, 2026-12-23), then `died`.

- [ ] **Step 1: Write the failing tests** — damage reduces health and delays regen; after 4.0 s clean, health climbs to
    100; at 0 the player is downed and blocked from fire; the self-revive hold works exactly once and the second down is
    death.
- [ ] **Step 2: Run them, verify they fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests, verify they pass; full suite once.**
- [ ] **Step 5: Commit** `gameplay: Add health, regen and the downed state`.
