extends RefCounted
## All measurements are in imported scene coordinates, before audition adjustments.

static func vec(v: Vector3) -> Array:
	return [snappedf(v.x, 0.000001), snappedf(v.y, 0.000001), snappedf(v.z, 0.000001)]

static func glb_warnings(path: String) -> Array:
	var warnings: Array = []
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ["file_unreadable"]
	if file.get_length() < 20 or file.get_32() != 0x46546C67 or file.get_32() != 2:
		return ["invalid_glb_header"]
	var declared_length = file.get_32()
	var json_length = file.get_32()
	var chunk_type = file.get_32()
	if declared_length != file.get_length() or json_length > file.get_length() - 20 or chunk_type != 0x4E4F534A:
		return ["invalid_glb_structure"]
	var doc = JSON.parse_string(file.get_buffer(json_length).get_string_from_utf8())
	if not doc is Dictionary:
		return ["invalid_glb_json"]
	for image in doc.get("images", []):
		var uri: String = image.get("uri", "")
		if not uri.is_empty() and not uri.begins_with("data:"):
			if uri.contains("://"):
				warnings.append("external_texture_uri: " + uri)
			elif not FileAccess.file_exists(path.get_base_dir().path_join(uri.uri_decode())):
				warnings.append("missing_texture: " + uri)
		if uri.is_empty() and not image.has("bufferView"):
			warnings.append("image_has_no_data")
	for mesh in doc.get("meshes", []):
		for primitive in mesh.get("primitives", []):
			if not primitive.has("material"):
				warnings.append("primitive_has_no_material")
	var materials = doc.get("materials", [])
	for mesh in doc.get("meshes", []):
		for primitive in mesh.get("primitives", []):
			var material_index = int(primitive.get("material", -1))
			if material_index >= materials.size():
				warnings.append("invalid_material_reference")
			elif material_index >= 0:
				var material = materials[material_index]
				var textured = material.get("pbrMetallicRoughness", {}).has("baseColorTexture") or material.has("normalTexture")
				if textured and not primitive.get("attributes", {}).has("TEXCOORD_0"):
					warnings.append("textured_material_without_uv0")
	for extension in doc.get("extensionsRequired", []):
		warnings.append("required_extension_review: " + str(extension))
	var unique: Array = []
	for warning in warnings:
		if not unique.has(warning): unique.append(warning)
	return unique

static func collect(node: Node, parent_transform: Transform3D, state: Dictionary) -> void:
	var current = parent_transform
	if node is Node3D:
		current = parent_transform * node.transform
	if node is MeshInstance3D and node.mesh != null:
		var bounds: AABB = current * node.mesh.get_aabb()
		state["bounds"] = bounds if not state["has_bounds"] else state["bounds"].merge(bounds)
		state["has_bounds"] = true
		state["mesh_instances"] += 1
		state["surfaces"] += node.mesh.get_surface_count()
		for i in range(node.mesh.get_surface_count()):
			var material = node.get_active_material(i)
			if material == null:
				state["unassigned_surfaces"] += 1
			elif material is StandardMaterial3D:
				state["materials"].append({"mesh": node.name, "surface": i, "name": material.resource_name,
					"base_color_texture_loaded": material.albedo_texture != null,
					"metallic": snappedf(material.metallic,0.000001), "roughness": snappedf(material.roughness,0.000001)})
	for child in node.get_children(): collect(child, current, state)

static func load_asset(path: String) -> Dictionary:
	var warnings = glb_warnings(path)
	if warnings.has("invalid_glb_header") or warnings.has("invalid_glb_structure") or warnings.has("invalid_glb_json") or warnings.has("file_unreadable"):
		return {"node": null, "report": {"ok": false, "error": str(warnings), "warnings": warnings}}
	var document = GLTFDocument.new()
	var gltf_state = GLTFState.new()
	var code = document.append_from_file(path, gltf_state)
	if code != OK:
		return {"node": null, "report": {"ok": false, "error": "GLB import failed (%s): %s" % [code, path], "warnings": warnings}}
	var instance = document.generate_scene(gltf_state)
	if instance == null:
		return {"node": null, "report": {"ok": false, "error": "GLB has no scene", "warnings": warnings}}
	var measured = {"has_bounds": false, "bounds": AABB(), "mesh_instances": 0, "surfaces": 0, "unassigned_surfaces": 0, "materials": []}
	collect(instance, Transform3D.IDENTITY, measured)
	var bounds: AABB = measured["bounds"]
	if not measured["has_bounds"]: warnings.append("no_mesh_bounds")
	if bounds.size.max_axis_index() >= 0 and (bounds.size[bounds.size.max_axis_index()] > 10.0 or bounds.size[bounds.size.max_axis_index()] < 0.01):
		warnings.append("scale_outside_slot_range")
	if absf(bounds.position.y) > 0.05: warnings.append("pivot_not_on_ground")
	var center = bounds.get_center()
	if Vector2(center.x, center.z).length() > 0.05: warnings.append("pivot_off_center_xz")
	if measured["unassigned_surfaces"] > 0: warnings.append("unassigned_material_surfaces")
	return {"node": instance, "report": {
		"ok": true, "path": path, "bounds": {"min": vec(bounds.position), "max": vec(bounds.end), "size": vec(bounds.size)},
		"pivot": {"origin": [0,0,0], "bounds_center": vec(center), "bottom_offset_y": snappedf(bounds.position.y,0.000001)},
		"mesh_instances": measured["mesh_instances"], "surfaces": measured["surfaces"],
		"unassigned_surfaces": measured["unassigned_surfaces"], "materials": measured["materials"], "warnings": warnings,
		"unit_assumption": "One Godot unit interpreted as one meter; source units unverified.",
		"scope": "Static imported mesh bounds; animation poses, shader displacement and visual fidelity require review."}}
