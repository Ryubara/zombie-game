"""The pistol view model: the roster's opener, and this lane's proof (issue #35).

A blocky-proto slide pistol drawn at its real 0.21 m with chunky cross-sections (about 1.7 times real across): a
Grey slide over a Black frame, a DarkGrey barrel standing 4 mm proud of the slide's face with its bore disc at the
muzzle, a squared trigger guard, a raked Black grip with Tan side panels and a Tan magazine base, a DarkGrey
ejection-port frame on the slide's right, and the two placeholder hands (Skin boxes and forearms, no fingers, no
rig) in a two-handed grip. It is original work in the style reference's family: Grey/DarkGrey/Black with a Tan
accent (docs/design/weapon-styles.md).

Drawn in convenient coordinates (the bore axis at z = 0.045, the muzzle along -X); `hold` shifts the finished
drawing so the grip's centre, where the middle finger wraps, lands at the origin.

    <pinned blender> --background --python game/tools/weapons/build_viewmodels.py -- --only pistol
"""

import viewmodel_lib as lib

BORE_Z = 0.045  # the barrel's axis height
MUZZLE_X = -0.176  # the barrel's open end; nothing stands further forward
HOLD = (0.025, 0.0, -0.03)  # the grip's centre: the origin and the hold point


def _grip_prism(b, colour, inset, y0, y1, bevel):
    """The grip's (x, z) outline, shrunk by `inset` on every side, extruded across y0 to y1."""
    pts = [(-0.005, 0.03), (0.045, 0.03), (0.078, -0.09), (0.028, -0.09)]
    cx = sum(x for x, _ in pts) / 4
    cz = sum(z for _, z in pts) / 4
    shrunk = [(cx + (x - cx) * (1 - inset), cz + (z - cz) * (1 - inset)) for x, z in pts]
    b.prism(shrunk, y0, y1, colour, bevel=bevel)


def _hand(b, side, wrist, elbow, band_x, band_z):
    """One placeholder hand: a Skin palm box on the grip's `side` (+1 right, -1 left), a finger band across the
    grip's front, a Skin forearm cylinder to `elbow` and a DarkGrey cuff at the wrist. No fingers, no rig."""
    s = side
    palm_centre = (0.03, s * 0.03, band_z + 0.025)
    b.box(palm_centre, (0.06, 0.034, 0.07), "Skin", bevel=lib.BEVEL)
    b.box((band_x, s * 0.008, band_z), (0.022, 0.05, 0.022), "Skin", bevel=lib.SMALL_BEVEL)
    b.cyl(wrist, elbow, 0.023, "Skin", segs=8)
    cuff_end = tuple(wrist[i] + (elbow[i] - wrist[i]) * 0.3 for i in range(3))
    b.cyl(wrist, cuff_end, 0.026, "DarkGrey", segs=8)


def body(b):
    """Everything that stays: the slide, the frame, the grip and its furniture, the guard, the sights, the
    ejection-port frame and the two hands."""
    # The slide: the big Grey mass over the frame, with the bore standing 4 mm proud at its face.
    b.box((-0.075, 0.0, 0.05), (0.19, 0.038, 0.04), "Grey", bevel=0.01)
    b.cyl((-0.15, 0.0, BORE_Z), (-0.172, 0.0, BORE_Z), 0.0105, "DarkGrey", segs=10)
    b.cyl((-0.172, 0.0, BORE_Z), (MUZZLE_X, 0.0, BORE_Z), 0.006, "Black", segs=8)  # the bore disc, flush
    # The frame: the dust cover under the slide's front, meeting the grip.
    b.box((-0.115, 0.0, 0.024), (0.1, 0.032, 0.016), "Black", bevel=lib.SMALL_BEVEL)
    # The grip: raked back, with Tan side panels and a Tan magazine base under its flared foot.
    _grip_prism(b, "Black", 0.0, -0.016, 0.016, lib.SMALL_BEVEL)
    _grip_prism(b, "Tan", 0.18, 0.016, 0.02, 0.0)
    _grip_prism(b, "Tan", 0.18, -0.02, -0.016, 0.0)
    b.box((0.058, 0.0, -0.099), (0.068, 0.036, 0.014), "Tan", bevel=0.0)
    # The trigger guard: squared, deep enough for a finger, with the trigger inside it.
    b.box((-0.048, 0.0, 0.004), (0.01, 0.014, 0.056), "Black", bevel=lib.SMALL_BEVEL)
    b.box((-0.018, 0.0, -0.028), (0.07, 0.014, 0.01), "Black", bevel=lib.SMALL_BEVEL)
    b.box((-0.03, 0.0, 0.0055), (0.007, 0.01, 0.049), "Black", bevel=0.0)
    # The ejection-port frame on the slide's right, where the case leaves.
    b.box((-0.05, 0.0195, 0.052), (0.034, 0.005, 0.018), "DarkGrey", bevel=0.0)
    # The sights and the slide's rear serrations.
    b.box((-0.16, 0.0, 0.074), (0.007, 0.006, 0.008), "Black", bevel=0.0)
    b.box((0.01, 0.0, 0.074), (0.01, 0.026, 0.008), "Black", bevel=0.0)
    for x in (0.002, -0.01):
        for y in (0.0195, -0.0195):
            b.box((x, y, 0.05), (0.005, 0.003, 0.028), "DarkGrey", bevel=0.0)
    # The two hands in a two-handed grip: the right on the grip's right, the left wrapping under and over it.
    _hand(b, 1, (0.042, 0.038, -0.072), (0.095, 0.08, -0.165), 0.008, -0.048)
    _hand(b, -1, (0.036, -0.04, -0.082), (0.08, -0.098, -0.185), 0.006, -0.064)


SPEC = {
    "build": body,
    "hold": HOLD,
    "muzzle": (MUZZLE_X, 0.0, BORE_Z),  # the centre of the barrel's open end
    "eject": (-0.05, 0.022, 0.052),  # the centre of the ejection port, on the gun's right
}
