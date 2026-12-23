"""The shotgun view model (issue #36, lane 2 of the weapon-view-model design).

A blocky-proto pump shotgun drawn at its real 0.90 m with chunky cross-sections: a Grey receiver, a DarkGrey
barrel over a DarkGrey magazine tube with the bore disc at the muzzle, the class accent's Red pump riding the
tube, a Wood buttstock with a Black pad, a Black grip, trigger group and sights, a DarkGrey ejection-port frame
on the receiver's right, and the two placeholder hands (the library's shared helper) — the right on the grip,
the left on the pump. It is original work in the style reference's family: Grey/DarkGrey/Black/Wood with the
Red pump as the class accent (docs/design/weapon-styles.md).

Drawn in convenient coordinates (the bore axis at z = 0.05, the muzzle along -X); `hold` shifts the finished
drawing so the grip's centre, where the middle finger wraps, lands at the origin.

    <pinned blender> --background --python game/tools/weapons/build_viewmodels.py -- --only shotgun
"""

import viewmodel_lib as lib

BORE_Z = 0.05  # the barrel's axis height
MUZZLE_X = -0.56  # the bore disc's open end; nothing stands further forward
HOLD = (0.035, 0.0, -0.04)  # the grip's centre: the origin and the hold point


def body(b):
    """Everything that stays: the receiver, the barrel, tube and bore, the Red pump, the Wood stock, the grip
    and guard, the sights, the ejection-port frame and the two hands."""
    # The receiver: the Grey mass, with the barrel and bore standing out of its face.
    b.box((-0.08, 0.0, 0.05), (0.30, 0.04, 0.05), "Grey", bevel=0.01)
    b.cyl((-0.23, 0.0, BORE_Z), (-0.50, 0.0, BORE_Z), 0.013, "DarkGrey", segs=12)
    b.cyl((-0.50, 0.0, BORE_Z), (MUZZLE_X, 0.0, BORE_Z), 0.008, "Black", segs=8)  # the bore disc, flush
    # The DarkGrey magazine tube under the barrel, with the accent's Red pump riding it.
    b.cyl((-0.23, 0.0, 0.018), (-0.48, 0.0, 0.018), 0.009, "DarkGrey", segs=8)
    b.box((-0.38, 0.0, 0.018), (0.13, 0.044, 0.044), "Red")
    # The Wood buttstock off the receiver's rear with a Black pad at its end.
    b.box((0.19, 0.0, 0.015), (0.24, 0.036, 0.07), "Wood")
    b.box((0.315, 0.0, 0.01), (0.015, 0.034, 0.075), "Black")
    # The grip: raked back under the receiver, with the squared trigger guard and trigger ahead of it.
    b.prism([(0.0, 0.025), (0.04, 0.025), (0.075, -0.095), (0.035, -0.095)], -0.016, 0.016, "Black")
    b.box((-0.028, 0.0, 0.0), (0.01, 0.014, 0.05), "Black", bevel=lib.SMALL_BEVEL)
    b.box((-0.005, 0.0, -0.024), (0.055, 0.014, 0.01), "Black", bevel=lib.SMALL_BEVEL)
    b.box((-0.014, 0.0, 0.004), (0.007, 0.01, 0.045), "Black", detail=True)
    # The bead sight and the ejection-port frame on the receiver's right, where the hull leaves.
    b.box((-0.545, 0.0, 0.066), (0.006, 0.006, 0.008), "Black", detail=True)
    b.box((-0.02, 0.0205, 0.055), (0.045, 0.005, 0.018), "DarkGrey", detail=True)
    # The two hands: the right on the grip, the left wrapping the pump.
    lib.placeholder_hand(
        b,
        palm_centre=(0.045, 0.032, -0.055),
        palm_size=(0.06, 0.034, 0.07),
        wrist=(0.06, 0.042, -0.105),
        elbow=(0.11, 0.085, -0.195),
        band_centre=(0.018, 0.008, -0.058),
    )
    lib.placeholder_hand(
        b,
        palm_centre=(-0.38, 0.032, -0.02),
        palm_size=(0.07, 0.034, 0.06),
        wrist=(-0.37, 0.045, -0.075),
        elbow=(-0.32, 0.09, -0.17),
        band_centre=(-0.38, 0.008, -0.015),
        band_size=(0.024, 0.05, 0.06),
    )


SPEC = {
    "build": body,
    "hold": HOLD,
    "muzzle": (MUZZLE_X, 0.0, BORE_Z),  # the centre of the bore disc's open end
    "eject": (-0.02, 0.024, 0.055),  # the centre of the ejection port, on the gun's right
}
