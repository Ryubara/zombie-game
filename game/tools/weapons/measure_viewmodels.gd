## Measures every committed view-model .glb: triangles, world bounds, the palette
## cells its UVs land on, and the `Muzzle` / `Eject` socket nodes (issue #35's
## contract, docs/design/weapon-styles.md). It parses the GLB's own JSON and binary
## chunks -- no Blender, no import -- so the GdUnit suite
## (`tests/assets/test_viewmodel_assets.gd`) can gate every committed model in CI
## with nothing but the file. Run it standalone from the repository root:
##   gds godot -- --headless --path game -s res://tools/weapons/measure_viewmodels.gd
## It prints one row per model and exits 1 when a model is missing its sockets.
extends SceneTree

const PALETTE_GRID := 4
const UV_EPS := 1e-4

const CHUNK_JSON := 0x4E4F534A
const CHUNK_BIN := 0x004E4942

const TYPE_COMPONENTS := {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


## Parses one .glb and returns {tris, min, max, cells, sockets}; sockets maps each
## named empty to its world position. glTF is Y-up like Godot, so the file's coordinates
## are Godot's already: the Blender-side (x, y, z) -> (x, z, -y) turn happened at export.
static func measure(path: String) -> Dictionary:
	var data := _read_all(path)
	if data.is_empty() or data.size() < 12:
		return {}
	var offset := 12
	var json_text := ""
	var binary := PackedByteArray()
	while offset + 8 <= data.size():
		var length := _u32(data, offset)
		var kind := _u32(data, offset + 4)
		if kind == CHUNK_JSON:
			json_text = data.slice(offset + 8, offset + 8 + length).get_string_from_utf8()
		elif kind == CHUNK_BIN:
			binary = data.slice(offset + 8, offset + 8 + length)
		offset += 8 + length
	var parsed: Variant = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var glb: Dictionary = parsed
	var result := {
		"tris": 0, "min": Vector3.INF, "max": Vector3(-INF, -INF, -INF), "cells": {}, "sockets": {}
	}
	_walk_node(glb, -1, Basis.IDENTITY, Vector3.ZERO, result, binary)
	return result


static func _walk_node(
	glb: Dictionary,
	index: int,
	parent_basis: Basis,
	parent_origin: Vector3,
	result: Dictionary,
	binary: PackedByteArray
) -> void:
	var nodes: Array = glb["nodes"]
	if index >= 0:
		var node: Dictionary = nodes[index]
		var basis := parent_basis
		var origin := parent_origin
		if node.has("rotation"):
			basis = parent_basis * _quaternion_basis(node["rotation"])
		if node.has("translation"):
			origin = parent_origin + parent_basis * _to_vector3(node["translation"])
		if node.has("scale"):
			basis = basis * _scale_basis(node["scale"])
		if node.has("mesh"):
			_measure_mesh(glb, node["mesh"], basis, origin, result, binary)
		if node.has("name") and not node.has("mesh"):
			result["sockets"][node["name"]] = origin
		var children: Array = node.get("children", [])
		for child in children:
			_walk_node(glb, child, basis, origin, result, binary)
	else:
		var scene_nodes: Array = glb["scenes"][glb.get("scene", 0)]["nodes"]
		for scene_root in scene_nodes:
			_walk_node(glb, scene_root, Basis.IDENTITY, Vector3.ZERO, result, binary)


static func _measure_mesh(
	glb: Dictionary,
	mesh_index: int,
	basis: Basis,
	origin: Vector3,
	result: Dictionary,
	binary: PackedByteArray
) -> void:
	var mesh: Dictionary = glb["meshes"][mesh_index]
	for primitive in mesh["primitives"]:
		var accessors: Array = glb["accessors"]
		var position: Dictionary = accessors[primitive["attributes"]["POSITION"]]
		var min_b: Vector3 = _to_vector3(position["min"])
		var max_b: Vector3 = _to_vector3(position["max"])
		for corner in _box_corners(min_b, max_b):
			var world := origin + basis * corner
			result["min"] = Vector3(
				minf(result["min"].x, world.x),
				minf(result["min"].y, world.y),
				minf(result["min"].z, world.z)
			)
			result["max"] = Vector3(
				maxf(result["max"].x, world.x),
				maxf(result["max"].y, world.y),
				maxf(result["max"].z, world.z)
			)
		if primitive.has("indices"):
			result["tris"] += int(accessors[primitive["indices"]]["count"]) / 3
		else:
			result["tris"] += int(position["count"]) / 3
		if primitive["attributes"].has("TEXCOORD_0"):
			var uvs: Array = _accessor_values(glb, binary, primitive["attributes"]["TEXCOORD_0"])
			for i in range(0, uvs.size(), 2):
				var cell := _palette_cell(Vector2(uvs[i], uvs[i + 1]))
				result["cells"][cell] = int(result["cells"].get(cell, 0)) + 1


static func _palette_cell(uv: Vector2) -> int:
	return (
		int(floor(uv.x * PALETTE_GRID + UV_EPS))
		+ PALETTE_GRID * int(floor(uv.y * PALETTE_GRID + UV_EPS))
	)


static func _accessor_values(
	glb: Dictionary, binary: PackedByteArray, accessor_index: int
) -> Array:
	var accessor: Dictionary = glb["accessors"][accessor_index]
	var view: Dictionary = glb["bufferViews"][accessor["bufferView"]]
	var components: int = TYPE_COMPONENTS[accessor["type"]]
	var start := int(view.get("byteOffset", 0)) + int(accessor.get("byteOffset", 0))
	var stride := int(view.get("byteStride", 4 * components))
	var out: Array = []
	for i in int(accessor["count"]):
		for c in components:
			out.append(_scalar(binary, start + i * stride, c, accessor["componentType"]))
	# Vec2 pairs read flat; the caller steps by two.
	return out


static func _scalar(binary: PackedByteArray, at: int, component: int, comp_type: int) -> float:
	match comp_type:
		5126:
			return binary.decode_float(at + component * 4)
		5123:
			return binary.decode_u16(at + component * 2)
		5125:
			return binary.decode_u32(at + component * 4)
		_:
			return float(binary.decode_s32(at + component * 4))


static func _read_all(path: String) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	return file.get_buffer(file.get_length())


static func _u32(data: PackedByteArray, at: int) -> int:
	return data.decode_u32(at)


static func _to_vector3(array: Array) -> Vector3:
	return Vector3(array[0], array[1], array[2])


static func _quaternion_basis(rotation: Array) -> Basis:
	var q := Quaternion(rotation[0], rotation[1], rotation[2], rotation[3])
	return Basis(q)


static func _scale_basis(scale: Array) -> Basis:
	return Basis(
		Vector3(scale[0], 0.0, 0.0), Vector3(0.0, scale[1], 0.0), Vector3(0.0, 0.0, scale[2])
	)


static func _box_corners(minimum: Vector3, maximum: Vector3) -> Array[Vector3]:
	var corners: Array[Vector3] = []
	for x in [minimum.x, maximum.x]:
		for y in [minimum.y, maximum.y]:
			for z in [minimum.z, maximum.z]:
				corners.append(Vector3(x, y, z))
	return corners


func _initialize() -> void:
	var base_dir := "res://assets/weapons"
	var failed := false
	for dir_path: String in _glb_dirs(base_dir):
		var da := DirAccess.open(dir_path)
		if da == null:
			continue
		for file_name in da.get_files():
			if not file_name.ends_with(".glb"):
				continue
			var path: String = dir_path.path_join(file_name)
			var measured := measure(path)
			var sockets: Dictionary = measured.get("sockets", {})
			print(
				(
					"%-28s tris %4d  cells %s  bounds %s..%s  Muzzle %s  Eject %s"
					% [
						path,
						measured["tris"],
						str(measured["cells"].keys()),
						measured["min"],
						measured["max"],
						sockets.has("Muzzle"),
						sockets.has("Eject")
					]
				)
			)
			if not sockets.has("Muzzle") or not sockets.has("Eject"):
				failed = true
	quit(1 if failed else 0)


static func _glb_dirs(base: String) -> Array[String]:
	var out: Array[String] = []
	var stack: Array[String] = [base]
	while not stack.is_empty():
		var dir_path: String = stack.pop_back()
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		out.append(dir_path)
		for sub in dir.get_directories():
			stack.append(dir_path.path_join(sub))
	return out
