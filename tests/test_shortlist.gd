extends SceneTree

const Store = preload("res://shortlist_store.gd")
var failures: Array = []

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func _initialize() -> void:
	var folder = ProjectSettings.globalize_path("res://verification/store-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var path = folder.path_join("shortlist.json")
	var first = {"schema_version": 1, "items": [{"asset": {"id": "one", "path": "one.glb", "name": "one", "pack": "fixture"}, "note": "first"}]}
	var second = first.duplicate(true)
	second.items[0].note = "second"
	check(Store.read_from(path).ok, "missing shortlist should initialize")
	check(Store.save_to(path, first).ok, "initial save")
	var original = FileAccess.get_file_as_bytes(path)
	check(Store.save_to(path, second).ok, "replacement save")
	check(FileAccess.get_file_as_bytes(path + ".bak") == original, "backup preserves previous bytes")
	var formatted = PackedByteArray([239,187,191]) + (" \r\n" + JSON.stringify(first, "\t") + "\r\n").to_utf8_buffer()
	Store.write_bytes(path, formatted)
	check(Store.read_from(path).ok, "UTF-8 BOM is supported")
	check(Store.save_to(path, second).ok, "replace formatted JSON")
	check(FileAccess.get_file_as_bytes(path + ".bak") == formatted, "BOM and whitespace backup bytes preserved")
	var two_libraries = first.duplicate(true)
	var other = first.items[0].duplicate(true)
	other.asset.path = "another-library/one.glb"
	two_libraries.items.append(other)
	check(Store.validate(two_libraries).is_empty(), "same catalog id in two libraries must remain distinct")
	for malformed in ["{broken", "[]", '{"schema_version":true,"items":[]}', '{"schema_version":1,"items":[{}]}', '{"schema_version":1,"items":[{"asset":{"id":"x"}}]}']:
		Store.write_text(path, malformed)
		var before = FileAccess.get_file_as_bytes(path)
		var backup_before = FileAccess.get_file_as_bytes(path + ".bak")
		check(not Store.read_from(path).ok, "malformed shortlist must report an error")
		check(not Store.save_to(path, first).ok, "malformed shortlist must block saving")
		check(FileAccess.get_file_as_bytes(path) == before, "malformed bytes preserved")
		check(FileAccess.get_file_as_bytes(path + ".bak") == backup_before, "last valid backup preserved")
	if failures.is_empty():
		print("SCENEFIT_STORE_OK")
		quit(0)
	else:
		printerr(JSON.stringify(failures))
		quit(2)
