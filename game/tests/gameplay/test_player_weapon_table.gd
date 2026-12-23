# The approved per-weapon numbers table (docs/design/numbers.md, coordinator-approved
# 2026-12-23): every class factory pins its magazine, the 4x reserve, reload base, hip spread
# base and recoil pattern verbatim -- a changed figure fails here, not in a playtest.
extends GdUnitTestSuite


func test_pistol_pins_its_approved_figures() -> void:
	var weapon := WeaponData.pistol()
	assert_int(weapon.mag_size).is_equal(10)
	assert_int(weapon.reserve).is_equal(40)
	assert_float(weapon.reload_base).is_equal(1.0)
	assert_float(weapon.spread_base_deg).is_equal(0.6)
	assert_int(weapon.recoil.size()).is_equal(1)
	assert_vector(weapon.recoil[0]).is_equal(Vector2(0.0, 0.8))


func test_smg_pins_its_approved_figures() -> void:
	var weapon := WeaponData.smg()
	assert_int(weapon.mag_size).is_equal(24)
	assert_int(weapon.reserve).is_equal(96)
	assert_float(weapon.reload_base).is_equal(1.9)
	assert_float(weapon.spread_base_deg).is_equal(1.6)
	assert_int(weapon.recoil.size()).is_equal(1)
	assert_vector(weapon.recoil[0]).is_equal(Vector2(0.0, 0.5))


func test_ar_pins_its_approved_figures() -> void:
	var weapon := WeaponData.ar()
	assert_int(weapon.mag_size).is_equal(24)
	assert_int(weapon.reserve).is_equal(96)
	assert_float(weapon.reload_base).is_equal(2.0)
	assert_float(weapon.spread_base_deg).is_equal(1.0)
	assert_int(weapon.recoil.size()).is_equal(1)
	assert_vector(weapon.recoil[0]).is_equal(Vector2(0.0, 0.7))


func test_shotgun_pins_its_approved_figures() -> void:
	var weapon := WeaponData.shotgun()
	assert_int(weapon.mag_size).is_equal(6)
	assert_int(weapon.reserve).is_equal(24)
	assert_float(weapon.reload_base).is_equal(2.0)
	assert_float(weapon.spread_base_deg).is_equal(5.0)
	assert_int(weapon.recoil.size()).is_equal(1)
	assert_vector(weapon.recoil[0]).is_equal(Vector2(0.0, 1.5))


func test_lmg_pins_its_approved_figures() -> void:
	var weapon := WeaponData.lmg()
	assert_int(weapon.mag_size).is_equal(60)
	assert_int(weapon.reserve).is_equal(240)
	assert_float(weapon.reload_base).is_equal(4.0)
	assert_float(weapon.spread_base_deg).is_equal(2.6)
	assert_int(weapon.recoil.size()).is_equal(1)
	assert_vector(weapon.recoil[0]).is_equal(Vector2(0.0, 0.6))
