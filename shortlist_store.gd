extends RefCounted
## Invalid or unreadable existing data is never treated as a new shortlist.

static func key(asset: Dictionary) -> String:
	return str(asset.path).replace("\\", "/").simplify_path().to_lower()

static func validate(data: Variant) -> String:
	if not data is Dictionary or typeof(data.get("schema_version")) not in [TYPE_INT, TYPE_FLOAT] or data.get("schema_version") != 1 or not data.get("items") is Array:
		return "Expected shortlist schema_version 1 and an items array."
	var ids: Array = []
	for item in data.items:
		if not item is Dictionary or not item.get("asset") is Dictionary:
			return "Each shortlist item must contain an asset."
		for key in ["id", "path", "name", "pack"]:
			if not item.asset.get(key) is String or item.asset[key].is_empty():
				return "Asset field '%s' must be a nonempty string." % key
		if item.has("note") and not item.note is String: return "Shortlist notes must be strings."
		var identity = key(item.asset)
		if ids.has(identity): return "Duplicate shortlist asset path."
		ids.append(identity)
	return ""

static func read_from(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"ok": true, "data": {"schema_version": 1, "items": []}}
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null: return {"ok": false, "error": "Cannot read shortlist: %s" % FileAccess.get_open_error()}
	var json = JSON.new()
	var code = json.parse(file.get_as_text().trim_prefix("\uFEFF"))
	if code != OK: return {"ok": false, "error": "Invalid shortlist JSON on line %d. Original file preserved." % json.get_error_line()}
	var error = validate(json.data)
	if not error.is_empty(): return {"ok": false, "error": error + " Original file preserved."}
	return {"ok": true, "data": json.data}

static func write_text(path: String, text: String) -> Error:
	return write_bytes(path, text.to_utf8_buffer())

static func write_bytes(path: String, bytes: PackedByteArray) -> Error:
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.flush()
	return file.get_error()

static func save_to(path: String, data: Dictionary) -> Dictionary:
	var error = validate(data)
	if not error.is_empty(): return {"ok": false, "error": error}
	var previous = read_from(path)
	if not previous.ok: return previous
	var code = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if code != OK: return {"ok": false, "error": "Cannot create shortlist folder: %s" % code}
	if FileAccess.file_exists(path):
		code = write_bytes(path + ".bak.tmp", FileAccess.get_file_as_bytes(path))
		if code == OK: code = DirAccess.rename_absolute(path + ".bak.tmp", path + ".bak")
		if code != OK: return {"ok": false, "error": "Backup could not be saved; shortlist unchanged: %s" % code}
	code = write_text(path + ".tmp", JSON.stringify(data, "  ", true) + "\n")
	if code == OK: code = DirAccess.rename_absolute(path + ".tmp", path)
	if code != OK: return {"ok": false, "error": "Shortlist replacement failed: %s" % code}
	return {"ok": true}
