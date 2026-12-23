## Measures every committed view-model .glb against the style reference
## (docs/design/weapon-styles.md, issue #35's gate extended to the roster by
## issue #36): the triangle ceiling, the palette cells the class pins, the drawn
## bounds and the `Muzzle` / `Eject` socket positions the build pins, plus a
## clean import in Godot with the muzzle socket pointing down the barrel.
## Measurements come from `tools/weapons/measure_viewmodels.gd`, which parses
## the glb itself (no Blender here). A new model adds one line to MODELS.
extends GdUnitTestSuite

const MEASURE := preload("res://tools/weapons/measure_viewmodels.gd")
const WEAPONS_DIR := "res://assets/weapons"
const TOL_BOUNDS := 0.003
const TOL_SOCKET := 0.002
## What each committed model must stay inside: the triangle ceiling from the style
## reference's budget table, the palette cells its class pins (viewmodel_lib.PALETTE's
## indices), the drawn bounds and the socket positions, all in Godot space as the
## measure script reports them.
const MODELS := {
	"res://assets/weapons/pistol/pistol.glb":
	{
		"max_tris": 990,
		"cells": [0, 1, 2, 4, 7],
		"min": Vector3(-0.201, -0.168, -0.101),
		"max": Vector3(0.09, 0.108, 0.118),
		"muzzle": Vector3(-0.201, 0.075, 0.0),
		"eject": Vector3(-0.075, 0.082, -0.022),
	},
	"res://assets/weapons/smg/smg.glb":
	{
		"max_tris": 1006,
		"cells": [0, 1, 2, 4],
		"min": Vector3(-0.42, -0.1658, -0.1108),
		"max": Vector3(0.21, 0.123, 0.021),
		"muzzle": Vector3(-0.42, 0.083, 0.0),
		"eject": Vector3(-0.05, 0.093, -0.024),
	},
	"res://assets/weapons/rifle/rifle.glb":
	{
		"max_tris": 1120,
		"cells": [0, 1, 2, 4, 5],
		"min": Vector3(-0.575, -0.1656, -0.1111),
		"max": Vector3(0.2225, 0.13, 0.021),
		"muzzle": Vector3(-0.575, 0.083, 0.0),
		"eject": Vector3(-0.045, 0.093, -0.024),
	},
	"res://assets/weapons/shotgun/shotgun.glb":
	{
		"max_tris": 1264,
		"cells": [0, 1, 2, 3, 4, 6],
		"min": Vector3(-0.595, -0.1686, -0.111),
		"max": Vector3(0.2875, 0.115, 0.022),
		"muzzle": Vector3(-0.595, 0.09, 0.0),
		"eject": Vector3(-0.055, 0.095, -0.024),
	},
	"res://assets/weapons/lmg/lmg.glb":
	{
		"max_tris": 1324,
		"cells": [0, 1, 2, 4],
		"min": Vector3(-0.65, -0.1691, -0.111),
		"max": Vector3(0.3025, 0.1425, 0.0557),
		"muzzle": Vector3(-0.65, 0.085, 0.0),
		"eject": Vector3(-0.15, 0.095, -0.026),
	},
}


func test_every_committed_glb_passes_the_measure_gate() -> void:
	var seen := 0
	for dir_path: String in MEASURE._glb_dirs(WEAPONS_DIR):
		var dir := DirAccess.open(dir_path)
		assert_that(dir).is_not_null()
		for file_name in dir.get_files():
			if not file_name.ends_with(".glb"):
				continue
			var path := dir_path.path_join(file_name)
			seen += 1
			var pin: Dictionary = MODELS.get(path, {})
			assert_dict(pin).is_not_empty()
			var measured := MEASURE.measure(path)
			assert_int(measured["tris"]).is_less_equal(pin["max_tris"])
			for cell in measured["cells"].keys():
				assert_that(pin["cells"]).contains(cell)
			assert_float((measured["min"] - pin["min"]).length()).is_less(TOL_BOUNDS)
			assert_float((measured["max"] - pin["max"]).length()).is_less(TOL_BOUNDS)
			assert_float((measured["sockets"]["Muzzle"] - pin["muzzle"]).length()).is_less(
				TOL_SOCKET
			)
			assert_float((measured["sockets"]["Eject"] - pin["eject"]).length()).is_less(TOL_SOCKET)
			assert_that(FileAccess.file_exists(path + ".import")).is_true()
	assert_int(seen).is_equal(MODELS.size())


func test_every_model_imports_cleanly_and_points_its_muzzle_down_the_barrel() -> void:
	for path: String in MODELS:
		var scene: PackedScene = load(path)
		assert_that(scene).is_not_null()
		var node := scene.instantiate()
		add_child(node)
		var muzzle: Node3D = node.find_child("Muzzle", true, false)
		var eject: Node3D = node.find_child("Eject", true, false)
		assert_that(muzzle).is_not_null()
		assert_that(eject).is_not_null()
		var pin: Dictionary = MODELS[path]
		assert_float((muzzle.global_position - pin["muzzle"]).length()).is_less(TOL_SOCKET)
		# The muzzle's -Z is Godot's forward: it must point along the barrel (-X in the model's space), so
		# the empty's +Z axis stands along +X. Every model in the table shares the convention.
		var forward := muzzle.global_transform.basis.z.dot(Vector3(1.0, 0.0, 0.0))
		assert_float(absf(forward - 1.0)).is_less(0.001)
		node.queue_free()
