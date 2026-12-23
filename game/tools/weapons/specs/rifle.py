"""The assault rifle view model (issue #36, lane 2 of the weapon-view-model design).

A blocky-proto all-rounder drawn at its real 0.80 m with chunky cross-sections: a Grey receiver, a DarkGrey
barrel with its bore disc at the muzzle, the class accent's Olive furniture (the handguard over the barrel and
the buttstock), a DarkGrey straight magazine, a Black grip, trigger group and sights, a DarkGrey ejection-port
frame on the receiver's right, and the two placeholder hands (the library's shared helper) — the right on the
grip, the left on the handguard. It is original work in the style reference's family: Grey/DarkGrey/Black with
the Olive furniture as the class accent (docs/design/weapon-styles.md).

Drawn in convenient coordinates (the bore axis at z = 0.045, the muzzle along -X); `hold` shifts the finished
drawing so the grip's centre, where the middle finger wraps, lands at the origin.

    <pinned blender> --background --python game/tools/weapons/build_viewmodels.py -- --only rifle
"""

import viewmodel_lib as lib

BORE_Z = 0.045  # the barrel's axis height
MUZZLE_X = -0.50  # the bore disc's open end; nothing stands further forward
HOLD = (0.075, 0.0, -0.038)  # the grip's centre: the origin and the hold point


def body(b):
    """Everything that stays: the receiver, the barrel and bore, the Olive furniture, the magazine, the grip and
    guard, the sights, the ejection-port frame and the two hands."""
    # The receiver: the Grey mass, with the barrel and bore standing out of its face.
    b.box((-0.05, 0.0, 0.05), (0.34, 0.042, 0.055), "Grey", bevel=0.01)
    b.cyl((-0.22, 0.0, BORE_Z), (-0.44, 0.0, BORE_Z), 0.011, "DarkGrey", segs=10)
    b.cyl((-0.44, 0.0, BORE_Z), (MUZZLE_X, 0.0, BORE_Z), 0.007, "Black", segs=8)  # the bore disc, flush
    # The accent's Olive furniture: the handguard over the barrel's front and the buttstock off the rear.
    b.box((-0.33, 0.0, 0.045), (0.18, 0.042, 0.05), "Olive")
    b.box((0.20, 0.0, 0.035), (0.17, 0.038, 0.075), "Olive")
    b.box((0.29, 0.0, 0.03), (0.015, 0.036, 0.08), "Black")  # the butt pad
    # The DarkGrey magazine hanging from the receiver ahead of the grip.
    b.box((-0.04, 0.0, -0.04), (0.042, 0.034, 0.12), "DarkGrey")
    # The grip: raked back under the receiver, with the squared trigger guard and trigger ahead of it.
    b.prism([(0.04, 0.025), (0.08, 0.025), (0.11, -0.09), (0.07, -0.09)], -0.016, 0.016, "Black")
    b.box((0.012, 0.0, 0.0), (0.01, 0.014, 0.05), "Black", bevel=lib.SMALL_BEVEL)
    b.box((0.035, 0.0, -0.024), (0.055, 0.014, 0.01), "Black", bevel=lib.SMALL_BEVEL)
    b.box((0.026, 0.0, 0.004), (0.007, 0.01, 0.045), "Black", detail=True)
    # The sights and the ejection-port frame on the receiver's right, where the case leaves.
    b.box((-0.425, 0.0, 0.078), (0.008, 0.008, 0.016), "Black", detail=True)
    b.box((0.09, 0.0, 0.085), (0.014, 0.032, 0.014), "Black", detail=True)
    b.box((0.03, 0.021, 0.055), (0.045, 0.005, 0.018), "DarkGrey", detail=True)
    # The two hands: the right on the grip, the left wrapping the handguard.
    lib.placeholder_hand(
        b,
        palm_centre=(0.085, 0.032, -0.052),
        palm_size=(0.06, 0.034, 0.07),
        wrist=(0.10, 0.042, -0.10),
        elbow=(0.15, 0.085, -0.19),
        band_centre=(0.058, 0.008, -0.055),
    )
    lib.placeholder_hand(
        b,
        palm_centre=(-0.33, 0.032, -0.015),
        palm_size=(0.07, 0.034, 0.06),
        wrist=(-0.33, 0.045, -0.07),
        elbow=(-0.28, 0.09, -0.17),
        band_centre=(-0.33, 0.008, -0.01),
        band_size=(0.024, 0.05, 0.06),
    )


SPEC = {
    "build": body,
    "hold": HOLD,
    "muzzle": (MUZZLE_X, 0.0, BORE_Z),  # the centre of the bore disc's open end
    "eject": (0.03, 0.024, 0.055),  # the centre of the ejection port, on the gun's right
}
