"""Renders the committed view models side by side for review: one orthographic side view at the drawn size, a
0.10 m ruler under each model and a marker on every socket (red `Muzzle`, green `Eject`).

Not run by hand from the shell alone: it runs inside the pinned Blender, from the repository root,

    C:/Users/Noah/Desktop/pi-workspace/tools/blender-5.2.3/blender-5.2.3-windows-x64/blender.exe \
        --background --python game/tools/weapons/render_viewmodels.py -- --out <png>

(`gds tool path blender` names the same pinned binary). With `--only pistol` it renders one model. The review
image is proof, never a game asset; the numbers behind it are the measure script's
(`tools/weapons/measure_viewmodels.gd`).
"""

import argparse
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parent.parent / "assets" / "weapons"  # game/assets/weapons

RULER_M = 0.10  # the ruler bar under each model: 10 cm, so the drawn size reads against it
MARKER_R = 0.007


def _emission(name, rgb):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for node in list(nt.nodes):
        nt.nodes.remove(node)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = (*rgb, 1.0)
    emit.inputs["Strength"].default_value = 1.0
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    return m


def _box(name, centre, size, material):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(centre), verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def _sphere(name, centre, material):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=MARKER_R)
    bmesh.ops.translate(bm, vec=Vector(centre), verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def world_bounds(objects):
    """The joined world-space bounds of the objects' meshes (the empties carry no geometry)."""
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for o in objects:
        if o.type != "MESH":
            continue
        for corner in o.bound_box:
            p = o.matrix_world @ Vector(corner)
            mins = Vector(map(min, mins, p))
            maxs = Vector(map(max, maxs, p))
    return mins, maxs


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=Path("side_by_side.png"))
    parser.add_argument("--only", action="append", default=None)
    parser.add_argument("--width", type=int, default=1600)
    parser.add_argument("--height", type=int, default=560)
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    args = parser.parse_args(argv)

    bpy.ops.wm.read_factory_settings(use_empty=True)

    glbs = sorted(ASSETS.glob("*/*.glb"))
    if args.only:
        wanted = set(args.only)
        glbs = [p for p in glbs if p.parent.name in wanted]
    if not glbs:
        raise SystemExit("no view models to render")

    muzzle_mat = _emission("MuzzleMark", (1.0, 0.15, 0.15))
    eject_mat = _emission("EjectMark", (0.15, 0.9, 0.3))
    ruler_mat = _emission("Ruler", (0.85, 0.85, 0.85))

    cursor = 0.0
    z_min = 1e9
    z_max = -1e9
    for glb in glbs:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(glb.resolve()))
        nodes = [o for o in bpy.data.objects if o not in before]
        root = next(o for o in nodes if o.type == "MESH")
        mins, maxs = world_bounds(nodes)
        # Stand the model at the cursor: shift its root (the sockets are its children and ride along). The
        # shift is one delta applied to both bounds -- recomputing it from the moved `mins` would zero it.
        delta = cursor - mins.x
        root.location.x += delta
        bpy.context.view_layer.update()  # the sockets' world matrices follow the shift before the markers read them
        mins.x += delta
        maxs.x += delta
        for socket in nodes:
            if socket.type == "EMPTY":
                # The importer suffixes repeated names (Muzzle.001), so match on the socket's base name.
                mat = muzzle_mat if socket.name.startswith("Muzzle") else eject_mat
                _sphere(f"{glb.stem}_{socket.name}_mark", socket.matrix_world.translation, mat)
        ruler_z = mins.z - 0.03
        _box(f"{glb.stem}_ruler", ((mins.x + maxs.x) / 2, 0.0, ruler_z), (RULER_M, 0.004, 0.004), ruler_mat)
        cursor = maxs.x + 0.14
        z_min = min(z_min, mins.z, ruler_z)
        z_max = max(z_max, maxs.z)

    # The side view: an orthographic camera on the gun's right (+Y), looking along -Y, framed on the whole row.
    cam_data = bpy.data.cameras.new("Review")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(cursor + 0.1, (z_max - z_min + 0.12) * args.width / args.height)
    cam = bpy.data.objects.new("Review", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = (cursor / 2, 1.5, (z_min + z_max) / 2)
    cam.rotation_euler = (1.5707963, 0.0, 3.1415927)  # on the gun's right (+Y), looking along -Y, +Z up
    bpy.context.scene.camera = cam

    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 6.0
    sun = bpy.data.objects.new("Sun", sun_data)
    bpy.context.scene.collection.objects.link(sun)
    sun.rotation_euler = (0.9, 0.35, 0.5)

    world = bpy.data.worlds.new("Review")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.22, 0.22, 0.24, 1.0)
    bpy.context.scene.world = world

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = args.width
    scene.render.resolution_y = args.height
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(args.out.resolve())
    args.out.resolve().parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.render.render(write_still=True)
    print(f"[viewmodels] rendered {args.out.resolve()}")


main()
