"""The LMG view model (issue #36, lane 2 of the weapon-view-model design).

A blocky-proto squad automatic drawn at its real 0.95 m with chunky cross-sections: a Grey receiver, a DarkGrey
barrel and tube stock with the bore disc at the muzzle, the class accent's Black feed cover on the receiver's
top over a DarkGrey ammo box hung on its right, a DarkGrey handguard and stub bipod, a Black grip, trigger group
and sights, a DarkGrey ejection-port frame on the receiver's right, and the two placeholder hands (the library's
shared helper) — the right on the grip, the left on the handguard. It is original work in the style
reference's family: Grey/DarkGrey/Black with the Black feed as the class accent (docs/design/weapon-styles.md).

The class has no Deadnight near figure to adapt: the style reference pins 1,324 tris as the ceiling (Deadnight's
measured M249 band, the reference's LMG figure) and the drawn length at 0.95 m.

Drawn in convenient coordinates (the bore axis at z = 0.045, the muzzle along -X); `hold` shifts the finished
drawing so the grip's centre, where the middle finger wraps, lands at the origin.

    <pinned blender> --background --python game/tools/weapons/build_viewmodels.py -- --only lmg
"""

import viewmodel_lib as lib

BORE_Z = 0.045  # the barrel's axis height
MUZZLE_X = -0.60  # the bore disc's open end; nothing stands further forward
HOLD = (0.05, 0.0, -0.04)  # the grip's centre: the origin and the hold point


def body(b):
    """Everything that stays: the receiver, the barrel, handguard and bore, the Black feed cover and its ammo
    box, the tube stock, the bipod, the grip and guard, the sights, the ejection-port frame and the two hands."""
    # The receiver: the Grey mass, with the barrel, handguard and bore standing out of its face.
    b.box((-0.06, 0.0, 0.05), (0.36, 0.046, 0.06), "Grey", bevel=0.01)
    b.cyl((-0.24, 0.0, BORE_Z), (-0.53, 0.0, BORE_Z), 0.012, "DarkGrey", segs=10)
    b.cyl((-0.53, 0.0, BORE_Z), (MUZZLE_X, 0.0, BORE_Z), 0.008, "Black", segs=8)  # the bore disc, flush
    b.box((-0.35, 0.0, 0.045), (0.12, 0.04, 0.04), "DarkGrey")
    # The accent's Black feed cover on the receiver's top, with the DarkGrey ammo box hung on its right.
    b.box((-0.03, 0.0, 0.09), (0.17, 0.05, 0.025), "Black")
    b.box((0.05, 0.048, -0.01), (0.10, 0.055, 0.08), "DarkGrey")
    # The tube stock off the receiver's rear with a Black pad at its end.
    b.cyl((0.12, 0.0, 0.045), (0.33, 0.0, 0.045), 0.015, "DarkGrey", segs=10)
    b.box((0.345, 0.0, 0.04), (0.015, 0.038, 0.08), "Black")
    # The stub bipod folded out under the barrel's front.
    b.cyl((-0.46, 0.012, 0.033), (-0.50, 0.05, -0.09), 0.006, "DarkGrey", segs=8)
    b.cyl((-0.46, -0.012, 0.033), (-0.50, -0.05, -0.09), 0.006, "DarkGrey", segs=8)
    # The grip: raked back under the receiver, with the squared trigger guard and trigger ahead of it.
    b.prism([(0.01, 0.02), (0.05, 0.02), (0.085, -0.095), (0.045, -0.095)], -0.016, 0.016, "Black")
    b.box((-0.018, 0.0, 0.0), (0.01, 0.014, 0.05), "Black", bevel=lib.SMALL_BEVEL)
    b.box((0.005, 0.0, -0.024), (0.055, 0.014, 0.01), "Black", bevel=lib.SMALL_BEVEL)
    b.box((-0.004, 0.0, 0.004), (0.007, 0.01, 0.045), "Black", detail=True)
    # The sights and the ejection-port frame on the receiver's right, where the case leaves.
    b.box((-0.50, 0.0, 0.064), (0.007, 0.007, 0.014), "Black", detail=True)
    b.box((0.10, 0.0, 0.088), (0.012, 0.03, 0.012), "Black", detail=True)
    b.box((-0.10, 0.0235, 0.055), (0.05, 0.005, 0.02), "DarkGrey", detail=True)
    # The two hands: the right on the grip, the left wrapping the handguard.
    lib.placeholder_hand(
        b,
        palm_centre=(0.05, 0.032, -0.055),
        palm_size=(0.06, 0.034, 0.07),
        wrist=(0.065, 0.042, -0.105),
        elbow=(0.12, 0.085, -0.195),
        band_centre=(0.028, 0.008, -0.058),
    )
    lib.placeholder_hand(
        b,
        palm_centre=(-0.35, 0.032, -0.02),
        palm_size=(0.07, 0.034, 0.06),
        wrist=(-0.34, 0.045, -0.075),
        elbow=(-0.29, 0.09, -0.17),
        band_centre=(-0.35, 0.008, -0.015),
        band_size=(0.024, 0.05, 0.06),
    )


SPEC = {
    "build": body,
    "hold": HOLD,
    "muzzle": (MUZZLE_X, 0.0, BORE_Z),  # the centre of the bore disc's open end
    "eject": (-0.10, 0.026, 0.055),  # the centre of the ejection port, on the gun's right
}
