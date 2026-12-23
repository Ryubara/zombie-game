# Weapon view models — design (2026-12-23)

**Status:** draft awaiting the maintainer's approval; the implementing lane commits this file into the repo
(`docs/superpowers/specs/`) by path as its first commit. The three builder-check questions are answered
(maintainer, session 9) and folded in below.
**Origin:** the maintainer's playtest direction (2026-12-23): "take influence from Dead Night's 3D weapon models
and train our agents to design weapons like that" — confirmed as first-person view models, capability-first.

## Intent and why

The game is first person but renders no weapon at all: fire is a silent, invisible ray (#31 will add tracer/
impact feedback, but the gun itself does not exist). The maintainer wants the roster's weapons visible in
Deadnight's style — and wants the *agents* able to design weapons like that repeatedly, not a one-off.

Deadnight is the patterns reference for this: their entire weapon set (`game/assets/weapons/`) is drawn by
parametric Python scripts (`tools/blender/build_weapons.py` + `weaponlib.py`), never by hand, under measured
constraints — triangle budgets, fixed palette cells, bevel sizes, origin percentages, hold points, moving parts —
with measurement and capture-render tooling verifying every model (`docs/research/weapon-models.md`,
`docs/design/style.md#weapons`). That discipline is what "trains an agent": a generator + a style table + a
measure-verify loop any agent can run.

**Workspace constraint (AGENTS.md): Deadnight is a reference for patterns, never a source of copied content.**
We study their measurements and structure; we write our own generator and our own models. No ported code, no
imported meshes, no copied style tables verbatim — our numbers are our own, informed by theirs.

## Goals

1. A **weapon-style reference** for zombie-game: measured constraints (tri budgets, palette, bevels, origins,
   proportions) adapted to first-person view models, written in our docs.
2. A **parametric generator** in the repo's tooling (pinned Blender 5.2.3 from the shared `tools/`): part-based
   builders producing `.glb` view models, plus a **measure script** (tris, bounds, palette cells, origin) and a
   **capture-render** for side-by-side review — Deadnight's verify loop, our implementation.
3. **Five first-person view models**, one per roster class (numbers.md's Weapon roster): pistol, SMG, assault
   rifle, shotgun, LMG — each within its budget, in the palette, with defined hold points.
4. **In-game placement:** the equipped weapon's view model attached to the rendering camera, with a hip pose and
   an ADS pose (controller.md's aim-down-sights moves the view: tighter spread, narrowed fov — the model should
   read the same way). Recoil/kick signposting pairs with #31's tracer lane.
5. The capability is **reusable**: a future weapon (the wall-weapon rotation, a specialist gun) is a new builder
   entry + measure pass, not a new process.

## Non-goals

- World/dropped weapon models (the wall buy shows a price prompt, not a prop) — v1 is view models only.
- Hand/arm rigging beyond simple placeholder hands (see the builder-left decisions below).
- Reload/fire animations for the view model — v1 is static poses; animation is a later lane if the maintainer
  wants it (the reload *mechanic* already exists; only the visual would be new).
- Final art quality: the style is deliberately blocky-proto, matching the map's prototype materials.
- Third-person weapons (the game has no player body mesh; #28's rig work owns the camera question).

## Anti-goals

- Hand-modelling in the Blender GUI (not agent-repeatable, not measurable).
- Copying Deadnight code/meshes/style tables (workspace rule above).
- Letting the view models change any gameplay figure (spread, damage, recoil are numbers.md's; the model only
  reads them).

## Constraints

- Pinned Blender 5.2.3 + the Blender MCP server live in the shared `tools/` (read-only; the repo gets its own
  scripts under `game/tools/` or `tools/` per the kit's layout rules).
- Godot 4.7 import: `.glb` + `.import` settings; new assets must pass the kit's layout/conventions checks.
- Triangle budgets follow Deadnight's measured bands as a ceiling (their near figures: pistol ~990, SMG ~1,006,
  rifle ~1,120, shotgun ~1,264; our models may sit lower). Palette cells: their Grey/DarkGrey/Black/Wood family
  plus one accent per class — our own selection within that family.
- The view model does NOT attach to the rendering camera directly: it lives on a **dedicated view-model
  camera layer** (maintainer's ruling, Q1 — no wall clipping). That camera follows the active view transform
  with a shorter near plane and clears depth before the world pass. The active view itself is ambiguous until
  **#28** (the rig yaw bug) lands, so placement is sequenced after #28 — not worked around.
- First-person scale: the model's in-game size is a hold decision (Deadnight measures "in the game" size via
  hold files; ours pins it in the style reference).

## Approaches considered

1. **Parametric generator + style reference + measure-verify loop (Deadnight's pattern, our code) — PICKED.**
   Agents build weapons from parts with pinned budgets; the measure script gates every model; the capture render
   makes review visual. Trades: setup cost (generator library) up front; payoff is every future weapon is cheap
   and reviewable — exactly the "train the agents" ask.
2. **Hand-modelling via the Blender MCP.** Rejected: not repeatable across agents, no measurement discipline,
   every weapon re-litigates its shape; it also drifts from the maintainer's intent (agents designing, not
   clicking).
3. **Porting Deadnight's `build_weapons.py`/`weaponlib.py` wholesale.** Rejected by the workspace rule
   (patterns reference only) — and their builders target third-person soldier holds; a first-person view-model
   placement layer is new work anyway.

## The parts the maintainer decided

- First-person view models (not world models, not third-person) — their words.
- Deadnight as the style influence; agents as the designers — their words.
- Capability-first ("both"): the reference + generator land with or before the five models.
- **Wall clipping (builder Q1): not acceptable** — "we don't want the guns to clip through walls." The
  placement lane builds the standard fix: a dedicated view-model camera on its own render layer (shorter
  near plane, clear-depth) instead of accepting clipping for proto v1.
- **Fire/recoil signposting boundary (builder Q2): option (a)** — the view model rides the camera and the
  landed `recoil` signal carries the kick for free; the placement lane does **poses only** and adds no
  kick/muzzle-flash hooks of its own (that stays #31's scope, no duplicated work).
- **Attachment sockets (builder Q3): pin them now** — every model ships named `Muzzle` (and `Eject`) empties
  as the contract #31's tracers/impacts consume. The style reference gains an attachment-point section and
  lane 1 (capability) lands before or with #31.

## What is left to the builder (calls made here, marked for correction)

- **Hands:** simple two-hand blocky meshes in the palette (Deadnight's soldiers have hands; a floating weapon in
  first person reads broken). Minimal boxes/cylinders, no fingers, no rig.
- **ADS pose:** a pinned offset/rotation per class in the style reference; the view model tweens hip→ADS with
  the camera fov tween (player.gd already owns the fov tween timing).
- **Accent palette:** one accent cell per class (e.g. pistol wood, SMG dark-grey, AR olive-ish, shotgun red
  pump, LMG black feed) — the builder picks within Deadnight's family; the style reference pins the choices.
- **File layout:** generators + measure under the repo's tooling folder per kit layout rules; `.glb` assets under
  `game/assets/weapons/` mirroring Deadnight's asset organization pattern.
- **Attachment sockets:** every model ships named `Muzzle` (and `Eject`) empties at builder-pinned positions
  (maintainer's ruling, Q3); the style reference pins the convention, #31 consumes it.
- **Lanes:** (1) capability — style reference (incl. the attachment-point section) + generator + measure +
  capture, one pistol model as the proof, `Muzzle`/`Eject` pinned in the same lane; (2) the remaining four
  models; (3) placement (view-model camera layer per Q1) + ADS posing — **poses only** per Q2 — sequenced
  after #28 lands (the active view is its subject) and coordinated with #9's HUD (the crosshair sits over
  the view model).

## Done criteria (suggested, per lane)

- Capability: headless-measurable gate — every committed `.glb` passes the measure script's budget/palette/
  origin checks in CI; the capture render shows all five side by side at in-game size.
- Placement: headless test asserting the equipped view model renders on the dedicated view-model layer
  (per Q1 — and does not clip at wall-hugging ranges), switches pose on
  aim, and hides on run end; a capture pass showing hip + ADS frames.
