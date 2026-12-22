class_name WeaponData
extends Resource
## One weapon class's tuned figures (docs/design/numbers.md). The five classes -- pistol, smg,
## ar, shotgun, lmg -- are data, not classes: each is a `WeaponData` the static factory below
## builds. Magazine sizes are the pinned norms; reserves are 4x the magazine.
##
## PLACEHOLDERS -- a maintainer numbers pass owns the real table (numbers.md defers the
## per-weapon figures to the weapon system's own issue): `reload_base`, `spread_base_deg` and
## the `recoil` pattern are obvious stand-ins here, not sourced design values.

## Rounds the magazine holds.
@export var mag_size: int
## Rounds carried outside the magazine: the pinned 4x the magazine.
@export var reserve: int
## Base reload time in seconds. Placeholder until the numbers pass.
@export var reload_base: float
## Base hip spread in degrees. Placeholder until the numbers pass.
@export var spread_base_deg: float
## The deterministic camera-recoil pattern, read in order and wrapping. Each entry is
## Vector2(x = yaw kick in degrees, y = pitch kick in degrees, positive y kicks up).
## Placeholder until the numbers pass.
@export var recoil: Array[Vector2]


## The pistol: the opener, every run starts with one free.
static func pistol() -> WeaponData:
	return _new_with_mag(10)


## The SMG: kiting fuel.
static func smg() -> WeaponData:
	return _new_with_mag(24)


## The assault rifle: the all-rounder.
static func ar() -> WeaponData:
	return _new_with_mag(24)


## The shotgun: chokepoint clearing.
static func shotgun() -> WeaponData:
	return _new_with_mag(6)


## The LMG: pinned-down suppression.
static func lmg() -> WeaponData:
	return _new_with_mag(60)


## A weapon with the given magazine size, the pinned 4x reserve and the placeholder figures.
static func _new_with_mag(magazine: int) -> WeaponData:
	var weapon := WeaponData.new()
	weapon.mag_size = magazine
	weapon.reserve = magazine * 4
	weapon.reload_base = 2.0
	weapon.spread_base_deg = 0.0
	weapon.recoil = [Vector2(0.0, 0.5)]
	return weapon
