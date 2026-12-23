"""Part helpers for the first-person weapon view models (used by build_viewmodels.py).

Not run on its own. One Blender unit is one metre; a weapon is drawn at its real length with chunky cross-sections
(about 1.6 to 2 times real across), the muzzle along -X, up +Z, the gun's right side +Y, and the whole model is
shifted so its hold point (the grip's centre, where the middle finger wraps) sits at the origin. Every model is one
mesh object joined from separate closed parts (never welded), flat shaded, in one material whose colour is a swatch
of the palette atlas: a face's cell is `floor(uv.x * 4) + 4 * floor(uv.y * 4)` in the exported glb.

The numbers are this game's style reference (docs/design/weapon-styles.md): a 12 mm chamfer on the main masses,
5 mm on small seen parts, none on detail. The style is blocky-proto and the code is original; Deadnight is a
patterns reference only.
"""

import bmesh
import bpy
from mathutils import Matrix, Vector

GRID = 4  # swatches per side of the palette atlas
SWATCH_PX = 8  # pixels per swatch side: the atlas is 32 x 32

BEVEL = 0.012  # metres: the chamfer on the main masses (slide, receiver, hands)
SMALL_BEVEL = 0.005  # the chamfer on small seen parts (grip frame, guard bars)
ROUGHNESS = 0.5
METALLIC = 0.25

# The weapon family palette (sRGB): the neutral Grey/DarkGrey/Black/Wood family the style reference pins, one
# accent per class (Olive the rifle's, Red the shotgun's, Tan the pistol's furniture) and the placeholder
# hands' Skin. Cells 8 to 15 stay free; a new cell is appended here and pinned in the style reference.
PALETTE = {
    "Grey": "#7e828b",  # 0: slides, receivers, frame steels
    "DarkGrey": "#3e4147",  # 1: barrels, ports, the SMG's mass
    "Black": "#262626",  # 2: grips, triggers, sights, screws
    "Wood": "#8c6b3f",  # 3: furniture on the classic classes
    "Skin": "#c79263",  # 4: the placeholder hands
    "Olive": "#5d6636",  # 5: the assault rifle's accent
    "Red": "#8e3a33",  # 6: the shotgun's pump accent
    "Tan": "#a08657",  # 7: the pistol's grip panels and magazine base
}
MATERIAL = "Viewmodel"


def hex_rgb(h):
    return tuple(int(h[i : i + 2], 16) / 255 for i in (1, 3, 5))


def cell_uv(colour):
    """UV of the centre of a palette swatch in Blender image space (v = 0 at the bottom); the glTF export flips v,
    so a face lands on cell `floor(u * 4) + 4 * floor(v * 4)` in the exported glb."""
    i = list(PALETTE).index(colour)
    col, row = i % GRID, i // GRID  # row counted from the top of the image
    return Vector(((col + 0.5) / GRID, 1.0 - (row + 0.5) / GRID))


def palette_image(path):
    """Write the palette atlas PNG (sRGB, 32 x 32) and return the Blender image to embed in the glb."""
    size = GRID * SWATCH_PX
    img = bpy.data.images.new("viewmodel_palette", size, size, alpha=False)
    px = [0.0] * (size * size * 4)
    for i, h in enumerate(PALETTE.values()):
        r, g, b = hex_rgb(h)
        col, row = i % GRID, i // GRID
        for y in range(SWATCH_PX):
            for x in range(SWATCH_PX):
                py = size - 1 - (row * SWATCH_PX + y)  # Blender's pixel rows start at the bottom
                k = (py * size + col * SWATCH_PX + x) * 4
                px[k : k + 4] = [r, g, b, 1.0]
    img.pixels = px
    img.filepath_raw = str(path)
    img.file_format = "PNG"
    img.save()
    return img


def weapon_material(img):
    """The one weapon material: the palette atlas sampled unfiltered, roughness 0.5, metallic 0.25."""
    m = bpy.data.materials.get(MATERIAL) or bpy.data.materials.new(MATERIAL)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = ROUGHNESS
    bsdf.inputs["Metallic"].default_value = METALLIC
    tex = nt.nodes.get("Palette") or nt.nodes.new("ShaderNodeTexImage")
    tex.name = "Palette"
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def _chamfer(bm, width):
    """One-segment chamfer on the edges that turn (kit rule: chamfer only what is big and seen)."""
    edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle() > 0.05]
    if edges and width > 0.0:
        bmesh.ops.bevel(bm, geom=edges, offset=width, segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)


class Builder:
    """Collects the parts of one view model, joins them into a single flat-shaded mesh and folds every face's UVs
    onto its colour's palette swatch. `hold` shifts the finished drawing so the given point lands at the origin."""

    def __init__(self, name, material, hold=(0.0, 0.0, 0.0)):
        self.name = name
        self.material = material
        self.hold = Vector(hold)
        self.bm = bmesh.new()
        self.face_uv = []  # per face of the joined bmesh: the colour's swatch UV

    # --- part primitives ------------------------------------------------------------------------------------------

    def _part(self, bm, colour, bevel=0.0):
        """Chamfer a part, fold it into the model bmesh and remember its swatch; `bm` is consumed."""
        _chamfer(bm, bevel)
        start = len(self.bm.faces)
        tmp = bpy.data.meshes.new("tmp_part")
        bm.to_mesh(tmp)
        bm.free()
        self.bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
        uv = cell_uv(colour)
        self.face_uv.extend([uv] * (len(self.bm.faces) - start))

    def box(self, centre, size, colour, bevel=BEVEL, detail=False):
        """An axis-aligned box from centre and full size; `detail` parts stay sharp (screws, bores, sights)."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
        bmesh.ops.translate(bm, vec=Vector(centre), verts=bm.verts)
        self._part(bm, colour, 0.0 if detail else bevel)

    def cyl(self, p0, p1, radius, colour, segs=12):
        """A capped cylinder from p0 to p1 (any axis); round parts run 8 to 16 sides and stay sharp."""
        p0, p1 = Vector(p0), Vector(p1)
        axis = p1 - p0
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=radius, radius2=radius, depth=axis.length)
        rot = axis.to_track_quat("Z", "Y").to_matrix().to_4x4()
        bmesh.ops.transform(bm, matrix=rot @ Matrix.Translation((0.0, 0.0, axis.length / 2)), verts=bm.verts)
        bmesh.ops.translate(bm, vec=p0, verts=bm.verts)
        self._part(bm, colour, 0.0)

    def prism(self, points_xz, y0, y1, colour, bevel=SMALL_BEVEL):
        """An (x, z) polygon extruded across y0 to y1: grips, frames and anything flat-sided."""
        bm = bmesh.new()
        verts = [bm.verts.new((x, y0, z)) for x, z in points_xz]
        face = bm.faces.new(verts)
        res = bmesh.ops.extrude_face_region(bm, geom=[face])
        moved = [v for v in res["geom"] if isinstance(v, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, vec=(0.0, y1 - y0, 0.0), verts=moved)
        bmesh.ops.delete(bm, geom=[face], context="FACES_ONLY")
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self._part(bm, colour, bevel)

    # --- finish -----------------------------------------------------------------------------------------------------

    def finish(self):
        """Build the joined mesh object (flat shaded, one material, UVs folded) and return it, unparented empties
        parent to it. Call once, after every part."""
        for v in self.bm.verts:
            v.co -= self.hold  # the hold point lands at the origin
        uv_layer = self.bm.loops.layers.uv.new("UVMap")
        for face, uv in zip(self.bm.faces, self.face_uv):
            face.smooth = False
            for loop in face.loops:
                loop[uv_layer].uv = uv
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        obj = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(obj)
        obj.data.materials.append(self.material)
        return obj


def placeholder_hand(b, palm_centre, palm_size, wrist, elbow, band_centre=None, band_size=(0.022, 0.05, 0.022)):
    """One blocky placeholder hand, the same on every view model: a Skin palm box on the grip or furniture, an
    optional Skin finger band across it, a Skin forearm cylinder to `elbow` and a DarkGrey cuff at the wrist.
    No fingers, no rig (the design's builder decision: a floating weapon in first person reads broken)."""
    b.box(palm_centre, palm_size, "Skin", bevel=BEVEL)
    if band_centre is not None:
        b.box(band_centre, band_size, "Skin", bevel=SMALL_BEVEL)
    wrist, elbow = Vector(wrist), Vector(elbow)
    b.cyl(wrist, elbow, 0.023, "Skin", segs=8)
    b.cyl(wrist, wrist + (elbow - wrist) * 0.3, 0.026, "DarkGrey", segs=8)


def add_empty(name, location, rotation=(0.0, 0.0, 0.0), parent=None, size=0.04):
    """A socket empty (a `Muzzle` or an `Eject`): the model's contract, read by gameplay code, never an offset
    typed in code. Empties are not exported as meshes; the glTF exporter keeps them as nodes."""
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "ARROWS"
    e.empty_display_size = size
    bpy.context.scene.collection.objects.link(e)
    if parent is not None:
        e.parent = parent
    e.location = Vector(location)
    e.rotation_euler = rotation
    return e


def export_glb(objects, path):
    """Export the selected objects and their children (the socket empties ride along as nodes) as one
    self-contained GLB, Y-up, transforms applied."""
    selected = []

    def walk(o):
        selected.append(o)
        for c in o.children:
            walk(c)

    for o in objects:
        walk(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in selected:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
