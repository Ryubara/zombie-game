# Weapon styles: the view models

<!-- new section: issue #35's capability lane; the design it implements is
     specs/2026-12-23-weapon-viewmodels-design.md -->

How this game's first-person weapon view models are drawn, measured and gated. The design and the maintainer's
rulings are in the [weapon view-model design spec](../superpowers/specs/2026-12-23-weapon-viewmodels-design.md);
this page is the style table every model is built against, in the kit's
[measure-the-style](https://ryubara.github.io/gdstudio/tools/blender/modelling/#measure-the-style) discipline:
numbers written down before the next model, so the next agent follows numbers instead of an impression.

Deadnight's weapon set is the **patterns reference only** (workspace rule): its measured bands below are ceilings
we adapted, and its structure (part-based parametric builders, a measure-verify loop) is the pattern. No Deadnight
code, meshes or style tables are copied; every hex, budget and position on this page is our own.

![The five view models at their drawn size against 10 cm rulers, sockets marked (red Muzzle, green Eject)](images/weapon_viewmodels.png)

## Axes, origin and the hold

One Blender unit is one metre. A gun is drawn with its muzzle along **-X**, up **+Z**, thin across **Y**, the gun's
right side **+Y**; the glTF export turns that into Godot's Y-up space ((x, y, z) arrives as (x, z, -y)). Cross-sections
are drawn chunky (1.6 to 2 times real across) at the weapon's real length, so the placement lane seats the model
1:1 or at one scale rather than rescaling proportions.

The **origin is the hold point**: the centre of the grip where the middle finger wraps. The generator draws each
weapon in convenient coordinates and shifts the finished drawing so the spec's `hold` point lands at (0, 0, 0);
the measure gate pins the bounds, so a model whose hold drifted fails CI. Two-hand blocky placeholder hands
(Skin boxes and forearm cylinders, no fingers, no rig) ride in the same file at the grip.

## The budgets

Triangle ceilings per class — Deadnight's near figures for the kit guns as our ceilings (their M249 at 1,324 for
the LMG band); our models may sit lower and the gate fails at the ceiling, not the target.

| Class | Tris ceiling | Drawn length (gun, m) | In-game read at hip (m) | Placement scale | Accent cell |
| --- | --- | --- | --- | --- | --- |
| Pistol | 990 | 0.21 | 0.42 | 2.0 | Tan |
| SMG | 1,006 | 0.62 | 0.62 | 1.0 | DarkGrey mass |
| Assault rifle | 1,120 | 0.80 | 0.80 | 1.0 | Olive furniture |
| Shotgun | 1,264 | 0.90 | 0.90 | 1.0 | Red pump |
| LMG | 1,324 | 0.95 | 0.95 | 1.0 | Black feed |

The scale column is the placement lane's starting point for the hip read (the model only reads the camera; the
view-model camera layer and the poses are that lane's work), **marked for correction**. The pistol is the proof
the capability lane landed: 686 tris against its 990 ceiling; issue #36's lane added the four below, each
measured at [The four, measured](#the-four-measured). The LMG ceiling stands on the same pattern: Deadnight's
measured M249 band (1,324) is the one figure the class has to lean on, and the class role (the squad automatic:
the biggest, heaviest read of the five) is why it sits above every other class rather than near the rifle.

## The palette

One 4 x 4 atlas of 8 px swatches (`game/assets/weapons/viewmodel_palette.png`, embedded in every glb; Godot
extracts a copy beside each model). A face's cell is `floor(uv.x * 4) + 4 * floor(uv.y * 4)` in the exported glb
(the kit's formula; glTF flips V against Blender). Every face of every model folds onto the centre of one swatch:
the colour is flat, no texel density. The atlas imports lossless, no mipmaps, Detect 3D off; the material is the
single `Viewmodel` one: roughness 0.5, metallic 0.25, Closest sampling. New cells are appended so no older swatch
moves and no model has to be rebuilt.

| Cell | Name | Hex | Used by |
| --- | --- | --- | --- |
| 0 | Grey | `#7e828b` | slides, receivers, frame steels — every gun |
| 1 | DarkGrey | `#3e4147` | barrels, ports, the SMG's mass |
| 2 | Black | `#262626` | grips, triggers, sights, screws, the LMG's feed |
| 3 | Wood | `#8c6b3f` | furniture on the classic classes |
| 4 | Skin | `#c79263` | the placeholder hands |
| 5 | Olive | `#5d6636` | the assault rifle's furniture |
| 6 | Red | `#8e3a33` | the shotgun's pump |
| 7 | Tan | `#a08657` | the pistol's grip panels and magazine base |
| 8-15 | free | | appended as a class needs |

The neutral mass (Grey/DarkGrey/Black, 47-80% of a gun's area) carries the class; the accent cell is one per class
as the table pins. **The accent picks are pinned** — the builder's calls inside that family, made and confirmed
with issue #36's four models (SMG the DarkGrey mass, rifle the Olive furniture, shotgun the Red pump, LMG the
Black feed); no cell outside the family was needed. The read lengths above remain the builder's calls,
**marked for correction** (the placement lane's).

## Bevels and parts

One-segment chamfers on the edges that turn (kit rule: chamfer only what is big and seen; a chamfered box costs 44
triangles against 12): **12 mm** on the main masses (slide, receiver, palms), **5 mm** on small seen parts (grip
frame, guard bars, finger bands), **none** on detail (screws, bores, sights, serrations, panels). Round parts are
cylinders of 8 to 16 sides and stay sharp. Every model is one mesh joined from separate closed parts, never welded,
100% flat shaded.

## Attachment points: `Muzzle` and `Eject`

Every firearm ships two named empties under its root, placed by the builder in the spec, never offsets typed in
game code — they are the contract issue #31's tracers and case effects consume (maintainer ruling, design spec Q3):

- **`Muzzle`** at the centre of the barrel's open end, within 1 cm of the bounds' front face along the barrel and
  with nothing standing further forward. In Blender it is turned a quarter turn about Z (`rotation_euler =
  (0, 0, pi/2)`) so its local +Y runs out of the barrel; in Godot its **-Z points down the barrel**.
- **`Eject`** at the centre of the ejection port on the gun's right side, keeping the weapon's own axes: its -Z in
  Godot points out of the port.

The measure gate proves both on every committed model: the sockets exist at their pinned positions, and the
imported scene's `Muzzle` points along the barrel.

## The verify loop

From the repository root, with the pinned Blender (`gds tool path blender` names the same binary):

```text
<blender> --background --python game/tools/weapons/build_viewmodels.py -- --only <id>
<blender> --background --python game/tools/weapons/render_viewmodels.py -- --out <png>
gds godot -- --headless --path game -s res://tools/weapons/measure_viewmodels.gd
```

The measure script parses each committed `.glb` itself (triangles, world bounds, palette cells, sockets — no
Blender, no import) and `tests/assets/test_viewmodel_assets.gd` gates every file it finds under
`game/assets/weapons/` against this page's pins in CI: budget, cells, bounds, socket positions, a clean Godot
import and the muzzle's direction. A new weapon is a spec module plus one line in the gate's table.

## The pistol, measured

The proof model (`game/assets/weapons/pistol/pistol.glb`), measured by the gate:

| Figure | Value |
| --- | --- |
| Triangles | 686 (ceiling 990) |
| Cells used | 0 Grey, 1 DarkGrey, 2 Black, 4 Skin, 7 Tan |
| Bounds (Godot, m) | (-0.201, -0.168, -0.101) .. (0.090, 0.108, 0.118) |
| `Muzzle` | (-0.201, 0.075, 0.0), -Z down the barrel |
| `Eject` | (-0.075, 0.082, -0.022) |
| Hold | (0.025, 0, -0.03) in drawing space, shifted to the origin |

## The four, measured

Issue #36's four models, measured by the same gate (the numbers the gate's MODELS table pins; Godot space, metres):

| Figure | SMG | Assault rifle | Shotgun | LMG |
| --- | --- | --- | --- | --- |
| Triangles | 742 (ceiling 1,006) | 738 (1,120) | 718 (1,264) | 830 (1,324) |
| Cells used | 0, 1, 2, 4 | 0, 1, 2, 4, 5 | 0, 1, 2, 3, 4, 6 | 0, 1, 2, 4 |
| Bounds | (-0.42, -0.1658, -0.1108) .. (0.21, 0.123, 0.021) | (-0.575, -0.1656, -0.1111) .. (0.2225, 0.13, 0.021) | (-0.595, -0.1686, -0.111) .. (0.2875, 0.115, 0.022) | (-0.65, -0.1691, -0.111) .. (0.3025, 0.1425, 0.0557) |
| `Muzzle` | (-0.42, 0.083, 0.0) | (-0.575, 0.083, 0.0) | (-0.595, 0.09, 0.0) | (-0.65, 0.085, 0.0) |
| `Eject` | (-0.05, 0.093, -0.024) | (-0.045, 0.093, -0.024) | (-0.055, 0.095, -0.024) | (-0.15, 0.095, -0.026) |
| Hold (drawing space) | (0.05, 0, -0.038) | (0.075, 0, -0.038) | (0.035, 0, -0.04) | (0.05, 0, -0.04) |

Every model keeps the pistol's shape language: the muzzle's -Z points down the barrel, `Eject` sits on the gun's
right (+Y in Blender) at its ejection port, nothing stands further forward than the `Muzzle`, and the two
placeholder hands are the library's shared `placeholder_hand` (palm box, finger band, forearm, cuff) — the right
on the grip, the left on the SMG's magazine or the long gun's furniture.
