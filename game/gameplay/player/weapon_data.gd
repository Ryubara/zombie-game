class_name WeaponData
extends Resource
## One weapon class's tuned figures (docs/design/numbers.md). The five classes -- pistol, smg,
## ar, shotgun, lmg -- are data, not classes: each is a `WeaponData` the static factory below
## builds. Magazine sizes are the pinned norms; reserves are 4x the magazine.
##
## The figures are adapted from deadnight's `WeaponDef` .tres values (studied for design
## reference, never copied): the pistol is a straight carry, the smg sits between deadnight's
## mp5 and tommy, the ar is interpolated -- the weakest-sourced row -- the shotgun is the
## pump_870 near-exact, and the lmg is the m249 with the reload eased. The coordinator
## approved the table on 2026-12-23 under the maintainer's delegation. Recoil is a feel-level
## starting shape (deadnight has no recoil pattern to port); expect playtest tuning.

## Rounds the magazine holds.
@export var mag_size: int
## Rounds carried outside the magazine: the pinned 4x the magazine.
@export var reserve: int
## Base reload time in seconds (the approved per-weapon table).
@export var reload_base: float
## Base hip spread in degrees (the approved per-weapon table).
@export var spread_base_deg: float
## The deterministic camera-recoil pattern, read in order and wrapping. Each entry is
## Vector2(x = yaw kick in degrees, y = pitch kick in degrees, positive y kicks up).
@export var recoil: Array[Vector2]


## The pistol: the opener, every run starts with one free.
static func pistol() -> WeaponData:
	return _new_with_mag(10, 1.0, 0.6, [Vector2(0.0, 0.8)])


## The SMG: kiting fuel.
static func smg() -> WeaponData:
	return _new_with_mag(24, 1.9, 1.6, [Vector2(0.0, 0.5)])


## The assault rifle: the all-rounder.
static func ar() -> WeaponData:
	return _new_with_mag(24, 2.0, 1.0, [Vector2(0.0, 0.7)])


## The shotgun: chokepoint clearing.
static func shotgun() -> WeaponData:
	return _new_with_mag(6, 2.0, 5.0, [Vector2(0.0, 1.5)])


## The LMG: pinned-down suppression.
static func lmg() -> WeaponData:
	return _new_with_mag(60, 4.0, 2.6, [Vector2(0.0, 0.6)])


## A weapon with the given magazine size, the pinned 4x reserve, and the class's approved
## figures from the table above.
static func _new_with_mag(
	magazine: int, reload_seconds: float, spread_deg: float, recoil_pattern: Array[Vector2]
) -> WeaponData:
	var weapon := WeaponData.new()
	weapon.mag_size = magazine
	weapon.reserve = magazine * 4
	weapon.reload_base = reload_seconds
	weapon.spread_base_deg = spread_deg
	weapon.recoil = recoil_pattern
	return weapon
