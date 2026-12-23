"""Builds the first-person weapon view models as .glb files, one per spec module in `specs/`.

Not run by hand from the shell alone: it runs inside the pinned Blender, from the repository root,

    C:/Users/Noah/Desktop/pi-workspace/tools/blender-5.2.3/blender-5.2.3-windows-x64/blender.exe \
        --background --python game/tools/weapons/build_viewmodels.py -- --only pistol

(`gds tool path blender` names the same pinned binary). Every spec is drawn by `specs/<id>.py` through
`viewmodel_lib`'s part primitives, exported to `game/assets/weapons/<id>/<id>.glb` with its `Muzzle` and `Eject`
socket empties, and the shared palette atlas lands at `game/assets/weapons/viewmodel_palette.png`. Every committed
.glb is then gated by the measure script (`tools/weapons/measure_viewmodels.gd`, run by
`tests/assets/test_viewmodel_assets.gd`): triangles, palette cells, bounds and the sockets.

Style: docs/design/weapon-styles.md. The model is blocky-proto; the code is original (Deadnight is a patterns
reference only).
"""

import argparse
import importlib.util
import math
import sys
from pathlib import Path

# The kit's layout check reads every folder under the project: the spec modules importing the library must
# not leave a __pycache__ beside them.
sys.dont_write_bytecode = True

import bpy

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parent.parent / "assets" / "weapons"  # game/assets/weapons

sys.path.insert(0, str(HERE))
import viewmodel_lib as lib


def load_spec(path):
    name = path.stem
    spec = importlib.util.spec_from_file_location(f"viewmodel_spec_{name}", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return name, module.SPEC


def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)
    for image in list(bpy.data.images):
        bpy.data.images.remove(image)
    for material in list(bpy.data.materials):
        bpy.data.materials.remove(material)


def build(name, spec):
    clear_scene()
    palette = ASSETS / "viewmodel_palette.png"
    ASSETS.mkdir(parents=True, exist_ok=True)
    image = lib.palette_image(palette)
    material = lib.weapon_material(image)

    hold = spec.get("hold", (0.0, 0.0, 0.0))
    builder = lib.Builder(name, material, hold=lib.Vector(hold))
    spec["build"](builder)
    weapon = builder.finish()

    # The sockets are the model's contract (issue #31's tracers consume them), pinned in the spec in drawing
    # coordinates and shifted with the geometry so they land with the hold point at the origin. `Muzzle` is turned
    # a quarter turn about Z so its local +Y runs out of the barrel (the kit's convention: in Godot the empty's
    # -Z points down the barrel); `Eject` keeps the weapon's own axes.
    muzzle = lib.Vector(spec["muzzle"]) - lib.Vector(hold)
    lib.add_empty("Muzzle", muzzle, (0.0, 0.0, math.pi / 2), parent=weapon)
    if "eject" in spec:
        eject = lib.Vector(spec["eject"]) - lib.Vector(hold)
        lib.add_empty("Eject", eject, parent=weapon)

    out_dir = ASSETS / name
    out_dir.mkdir(parents=True, exist_ok=True)
    out = out_dir / f"{name}.glb"
    lib.export_glb([weapon], out)
    print(f"[viewmodels] built {name}: {out} ({out.stat().st_size} bytes)")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", action="append", default=None, help="spec id to build (default: every spec)")
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    args = parser.parse_args(argv)

    specs = sorted(p for p in (HERE / "specs").glob("*.py") if not p.stem.startswith("_"))
    if args.only:
        wanted = set(args.only)
        specs = [p for p in specs if p.stem in wanted]
        missing = wanted - {p.stem for p in specs}
        if missing:
            raise SystemExit(f"no spec for {sorted(missing)}")
    for path in specs:
        name, spec = load_spec(path)
        build(name, spec)


main()
