"""The SMG view model (issue #36, lane 2 of the weapon-view-model design).

A blocky-proto kiting SMG drawn at its real 0.62 m with chunky cross-sections: a Grey receiver over a Black
trigger group, a DarkGrey barrel shroud with its bore disc standing at the muzzle, the class accent's DarkGrey
mass (the magazine housing and a straight magazine with a Black base plate), a stubby DarkGrey tube stock with a
Black butt pad, a DarkGrey ejection-port frame on the receiver's right, and the two placeholder hands (the
library's shared helper) — the right on the grip, the left on the magazine. It is original work in the style
reference's family: Grey/DarkGrey/Black with the DarkGrey mass as the class accent (docs/design/weapon-styles.md).

Drawn in convenient coordinates (the bore axis at z = 0.045, the muzzle along -X); `hold` shifts the finished
drawing so the grip's centre, where the middle finger wraps, lands at the origin.

    <pinned blender> --background --python game/tools/weapons/build_viewmodels.py -- --only smg
"""

import viewmodel_lib as lib

BORE_Z = 0.045  # the barrel's axis height
MUZZLE_X = -0.37  # the bore disc's open end; nothing stands further forward
HOLD = (0.05, 0.0, -0.038)  # the grip's centre: the origin and the hold point


def body(b):
    """Everything that stays: the receiver, the shroud and bore, the DarkGrey magazine mass, the grip and guard,
    the tube stock, the sights, the ejection-port frame and the two hands."""
    # The receiver: the Grey mass, with the shroud and bore standing out of its face.
    b.box((-0.07, 0.0, 0.05), (0.30, 0.042, 0.05), "Grey", bevel=0.01)
    b.cyl((-0.22, 0.0, BORE_Z), (-0.33, 0.0, BORE_Z), 0.013, "DarkGrey", segs=10)
    b.cyl((-0.33, 0.0, BORE_Z), (MUZZLE_X, 0.0, BORE_Z), 0.0075, "Black", segs=8)  # the bore disc, flush
    # The accent's DarkGrey mass: the magazine housing under the receiver's front and the straight magazine
    # hanging from it, with a Black base plate under its foot.
    b.box((-0.155, 0.0, -0.01), (0.036, 0.036, 0.08), "DarkGrey")
    b.box((-0.155, 0.0, -0.075), (0.03, 0.028, 0.06), "DarkGrey")
    b.box((-0.155, 0.0, -0.107), (0.034, 0.032, 0.008), "Black", detail=True)
    # The grip: raked back under the receiver, with the squared trigger guard and trigger ahead of it.
    b.prism([(0.0, 0.025), (0.04, 0.025), (0.07, -0.09), (0.03, -0.09)], -0.016, 0.016, "Black")
    b.box((-0.028, 0.0, 0.0), (0.01, 0.014, 0.05), "Black", bevel=lib.SMALL_BEVEL)
    b.box((-0.005, 0.0, -0.024), (0.055, 0.014, 0.01), "Black", bevel=lib.SMALL_BEVEL)
    b.box((-0.014, 0.0, 0.004), (0.007, 0.01, 0.045), "Black", detail=True)
    # The stock: a stubby DarkGrey tube off the receiver's rear with a Black butt pad at its end.
    b.cyl((0.08, 0.0, 0.055), (0.24, 0.0, 0.055), 0.014, "DarkGrey", segs=10)
    b.box((0.25, 0.0, 0.045), (0.02, 0.04, 0.08), "Black")
    # The sights and the ejection-port frame on the receiver's right, where the case leaves.
    b.box((-0.315, 0.0, 0.064), (0.006, 0.006, 0.012), "Black", detail=True)
    b.box((0.06, 0.0, 0.08), (0.012, 0.03, 0.01), "Black", detail=True)
    b.box((0.0, 0.021, 0.055), (0.04, 0.005, 0.016), "DarkGrey", detail=True)
    # The two hands: the right on the grip, the left wrapping the magazine housing.
    lib.placeholder_hand(
        b,
        palm_centre=(0.045, 0.032, -0.05),
        palm_size=(0.06, 0.034, 0.07),
        wrist=(0.06, 0.04, -0.10),
        elbow=(0.11, 0.085, -0.19),
        band_centre=(0.018, 0.008, -0.05),
    )
    lib.placeholder_hand(
        b,
        palm_centre=(-0.155, 0.032, -0.035),
        palm_size=(0.055, 0.034, 0.07),
        wrist=(-0.16, 0.045, -0.09),
        elbow=(-0.13, 0.09, -0.185),
        band_centre=(-0.155, 0.008, -0.04),
        band_size=(0.052, 0.05, 0.02),
    )


SPEC = {
    "build": body,
    "hold": HOLD,
    "muzzle": (MUZZLE_X, 0.0, BORE_Z),  # the centre of the bore disc's open end
    "eject": (0.0, 0.024, 0.055),  # the centre of the ejection port, on the gun's right
}
