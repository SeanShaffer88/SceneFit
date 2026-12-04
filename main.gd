extends Control

const Probe = preload("res://asset_probe.gd")
const Store = preload("res://shortlist_store.gd")
var data_directory = OS.get_environment("SCENEFIT_DATA_DIR") if not OS.get_environment("SCENEFIT_DATA_DIR").is_empty() else ProjectSettings.globalize_path("res://data")
var CATALOG = data_directory.path_join("catalog.json")
var SHORTLIST = data_directory.path_join("shortlist.json")
var assets: Array = []
var filtered: Array = []
var selected: Dictionary = {}
var report: Dictionary = {}
var baseline: Dictionary = {}
var current_model: Node3D
var slot: Node3D
var viewport: SubViewport
var list: ItemList
var info: RichTextLabel
var search: LineEdit
var status: Label
var note: LineEdit
var fit: CheckButton
var scale_input: SpinBox
var baseline_label: Label
var shortlist_label: Label
var fixture_mode = false
var shortlist_mode = false
var library_root = ""
var library_dialog: FileDialog
var catalog_worker: Thread
var asset_worker: Thread
var queued_asset: Dictionary = {}
var loading_asset: Dictionary = {}
var load_generation = 0
var worker_generation = 0
var loading_controls: Array[Control] = []
var page_scroll: ScrollContainer

func _ready() -> void:
	var args = OS.get_cmdline_user_args()
	if args.has("--inspect"):
		var index = args.find("--inspect")
		if index + 1 >= args.size():
			get_tree().quit(2)
			return
		var loaded = Probe.load_asset(args[index + 1])
		print("SCENEFIT_JSON:" + JSON.stringify(loaded.report))
		if loaded.node != null: loaded.node.free()
		get_tree().quit(0 if loaded.report.ok else 1)
		return
	load_catalog()
	build_ui()
	build_stage()
	fixture_mode = assets.is_empty()
	filter_assets("")
	if args.has("--verify-visual"):
		await verify_visual()
		return
	if args.has("--verify-ui") or args.has("--verify-fixtures"):
		await get_tree().process_frame
		await get_tree().process_frame
		await verify_ui(args.has("--verify-fixtures"))

func load_catalog() -> void:
	if FileAccess.file_exists(CATALOG):
		var data = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
		if data is Dictionary:
			assets = data.get("assets", [])
			library_root = data.get("library_root", "")

func _process(_delta: float) -> void:
	if catalog_worker != null and not catalog_worker.is_alive():
		var result = catalog_worker.wait_to_finish()
		catalog_worker = null
		if result.code == 0:
			load_catalog()
			fixture_mode = false
			shortlist_mode = false
			filter_assets(search.text)
			status.text = "Indexed %d GLBs from %s" % [assets.size(), library_root]
		else:
			status.text = "Library could not be indexed; previous index preserved. " + str(result.output).left(250)
	if asset_worker != null and not asset_worker.is_alive():
		var loaded = asset_worker.wait_to_finish()
		asset_worker = null
		if worker_generation == load_generation:
			finish_asset(loading_asset, loaded)
		elif loaded.node != null:
			loaded.node.free()
	if asset_worker == null and not queued_asset.is_empty():
		loading_asset = queued_asset
		queued_asset = {}
		worker_generation = load_generation
		asset_worker = Thread.new()
		var code = asset_worker.start(func(): return Probe.load_asset(loading_asset.path))
		if code != OK:
			asset_worker = null
			set_loading(false)
			status.text = "Could not start model loading: %s" % code

func _exit_tree() -> void:
	if asset_worker != null:
		var result = asset_worker.wait_to_finish()
		if result.node != null: result.node.free()
	if catalog_worker != null: catalog_worker.wait_to_finish()

func choose_library() -> void:
	library_dialog.popup_centered_ratio(0.7)

func index_library(folder: String) -> void:
	if catalog_worker != null:
		status.text = "A library is already being indexed."
		return
	var python = OS.get_environment("SCENEFIT_PYTHON")
	if python.is_empty(): python = "C:/Python315/python.exe" if FileAccess.file_exists("C:/Python315/python.exe") else "python.exe"
	var script = ProjectSettings.globalize_path("res://scenefit.py")
	catalog_worker = Thread.new()
	var code = catalog_worker.start(func():
		var output: Array = []
		var exit_code = OS.execute(python, [script, "catalog", "--library", folder], output, true, false)
		return {"code": exit_code, "output": "\n".join(output)})
	if code != OK:
		catalog_worker = null
		status.text = "Could not start indexing: %s" % code
	else:
		status.text = "Indexing %s... The source library is read-only." % folder

func label(text: String, size = 16) -> Label:
	var item = Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", size)
	return item

func button(text: String, callback: Callable) -> Button:
	var item = Button.new()
	item.text = text
	item.pressed.connect(callback)
	return item

func build_ui() -> void:
	page_scroll = ScrollContainer.new()
	page_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(page_scroll)
	var margin = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]: margin.add_theme_constant_override("margin_" + side, 16)
	page_scroll.add_child(margin)
	var root = VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	root.add_child(label("SceneFit  /  Asset audition", 26))
	root.add_child(label("One slot · fixed camera and light · 1 m grid · cyan 1.8 m height cue · RGB origin axes", 14))
	var body = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)
	var browser = VBoxContainer.new()
	browser.custom_minimum_size.x = 315
	body.add_child(browser)
	var library_buttons = HBoxContainer.new()
	library_buttons.add_child(button("Choose library...", choose_library))
	library_buttons.add_child(button("Refresh", func():
		if library_root.is_empty(): choose_library()
		else: index_library(library_root)))
	browser.add_child(library_buttons)
	library_dialog = FileDialog.new()
	library_dialog.access = FileDialog.ACCESS_FILESYSTEM
	library_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	library_dialog.title = "Choose a library containing Catalog/files.csv and Catalog/packs.json"
	library_dialog.dir_selected.connect(index_library)
	add_child(library_dialog)
	search = LineEdit.new()
	search.placeholder_text = "Filter model, pack or category…"
	search.text_changed.connect(filter_assets)
	browser.add_child(search)
	var modes = HBoxContainer.new()
	modes.add_child(button("Catalog", func(): fixture_mode = false; shortlist_mode = false; filter_assets(search.text)))
	modes.add_child(button("Test fixtures", func(): fixture_mode = true; shortlist_mode = false; filter_assets(search.text)))
	modes.add_child(button("Shortlist", func(): fixture_mode = false; shortlist_mode = true; filter_assets(search.text)))
	browser.add_child(modes)
	list = ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.item_selected.connect(select_index)
	browser.add_child(list)
	shortlist_label = label("", 13)
	browser.add_child(shortlist_label)
	update_shortlist_count()
	var audition = VBoxContainer.new()
	audition.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(audition)
	var stage_panel = SubViewportContainer.new()
	stage_panel.stretch = true
	stage_panel.custom_minimum_size = Vector2(400,260)
	stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audition.add_child(stage_panel)
	viewport = SubViewport.new()
	viewport.size = Vector2i(800,400)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	stage_panel.add_child(viewport)
	var controls = HBoxContainer.new()
	audition.add_child(controls)
	fit = CheckButton.new()
	fit.text = "Fit to 2 m (preview only)"
	fit.toggled.connect(func(_on): apply_preview())
	controls.add_child(fit)
	controls.add_child(label("Scale"))
	scale_input = SpinBox.new()
	scale_input.min_value = 0.001
	scale_input.max_value = 1000
	scale_input.step = 0.001
	scale_input.value = 1.0
	scale_input.custom_minimum_size.x = 120
	scale_input.value_changed.connect(func(_v): apply_preview())
	controls.add_child(scale_input)
	controls.add_child(button("Reset", func(): fit.button_pressed = false; scale_input.value = 1.0; apply_preview()))
	var compare = HBoxContainer.new()
	audition.add_child(compare)
	compare.add_child(button("Pin baseline", pin_baseline))
	baseline_label = label("Select an asset to compare bounds and pivot.", 13)
	baseline_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	baseline_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	compare.add_child(baseline_label)
	info = RichTextLabel.new()
	info.custom_minimum_size.y = 205
	info.selection_enabled = true
	info.bbcode_enabled = false
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	audition.add_child(info)
	var save_row = HBoxContainer.new()
	audition.add_child(save_row)
	note = LineEdit.new()
	note.placeholder_text = "Shortlist note (e.g. rescale to 0.01, check texture)"
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_row.add_child(note)
	save_row.add_child(button("Save shortlist", save_selected))
	save_row.add_child(button("Remove", remove_selected))
	loading_controls = [note, fit, scale_input]
	for row in [controls, compare, save_row]:
		for child in row.get_children():
			if child is Button and not loading_controls.has(child): loading_controls.append(child)
	status = label("Select a GLB. Catalog is read-only; shortlist is saved in SceneFit/data.", 13)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status)
	root.add_child(label("License/source are recorded metadata, not legal clearance. Missing records show unknown.", 13))
	if assets.is_empty(): status.text = "Try the original test fixtures, or choose your asset library above. Python and Godot paths: SceneFit CLI.cmd doctor."

func material(color: Color) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat

func box(parent: Node, size: Vector3, position_: Vector3, color: Color) -> void:
	var mesh = MeshInstance3D.new()
	var shape = BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.position = position_
	mesh.material_override = material(color)
	parent.add_child(mesh)

func build_stage() -> void:
	var world = Node3D.new()
	viewport.add_child(world)
	var camera = Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(5,3.6,6)
	camera.look_at(Vector3(0,0.8,0))
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7.5
	camera.far = 500
	var light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50,-30,0)
	light.light_energy = 1.15
	world.add_child(light)
	var env = WorldEnvironment.new()
	var environment_ = Environment.new()
	environment_.background_mode = Environment.BG_COLOR
	environment_.background_color = Color("171e29")
	environment_.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment_.ambient_light_color = Color("c0c9d8")
	environment_.ambient_light_energy = 0.65
	env.environment = environment_
	world.add_child(env)
	box(world, Vector3(12,0.04,12),Vector3(0,-0.03,0),Color("303943"))
	for i in range(-6,7):
		box(world,Vector3(12,0.004,0.012),Vector3(0,0,i),Color("59616b"))
		box(world,Vector3(0.012,0.004,12),Vector3(i,0,0),Color("59616b"))
	box(world,Vector3(1,0.015,0.025),Vector3(0.5,0.015,0),Color("ef6666"))
	box(world,Vector3(0.025,1,0.025),Vector3(0,0.5,0),Color("7fde87"))
	box(world,Vector3(0.025,0.015,1),Vector3(0,0.015,0.5),Color("6c9fff"))
	box(world,Vector3(0.06,1.8,0.06),Vector3(-2,0.9,0),Color("62d8de"))
	for height in [0.0,1.0,1.8]:
		box(world,Vector3(0.3,0.025,0.04),Vector3(-2,height,0),Color("62d8de"))
	slot = Node3D.new()
	world.add_child(slot)

func filter_assets(query: String) -> void:
	filtered = []
	list.clear()
	var source = assets
	if shortlist_mode:
		source = []
		for item in read_shortlist().items: source.append(item.asset)
	if fixture_mode:
		source = []
		for name_ in ["unit-cube", "huge-cube", "missing-texture"]:
			var path = ProjectSettings.globalize_path("res://fixtures/" + name_ + ".glb")
			if FileAccess.file_exists(path): source.append({"id": path, "path": path, "name": name_, "pack": "Original test fixture", "recorded_license": "unknown", "recorded_source": "unknown", "evidence": []})
	for asset in source:
		var haystack = str(asset.get("name", "")) + " " + str(asset.get("pack", "")) + " " + str(asset.get("category", ""))
		if query.is_empty() or query.to_lower() in haystack.to_lower():
			filtered.append(asset)
			list.add_item(str(asset.name) + "  ·  " + str(asset.pack))
	if status != null: status.text = "%d GLBs match. Select to audition at the same origin." % filtered.size()

func select_index(index: int) -> void:
	if index < 0 or index >= filtered.size(): return
	queued_asset = filtered[index].duplicate(true)
	load_generation += 1
	set_loading(true)
	status.text = "Loading %s... You can select another candidate while this finishes." % queued_asset.name

func set_loading(busy: bool) -> void:
	for control in loading_controls:
		if control is BaseButton: control.disabled = busy
		elif control is LineEdit: control.editable = not busy
		elif control is SpinBox: control.editable = not busy

func wait_for_model() -> void:
	while asset_worker != null or not queued_asset.is_empty(): await get_tree().process_frame

func finish_asset(asset: Dictionary, loaded: Dictionary) -> void:
	selected = asset
	if current_model != null:
		current_model.free()
		current_model = null
	report = loaded.report
	current_model = loaded.node
	if current_model != null: slot.add_child(current_model)
	fit.set_pressed_no_signal(false)
	scale_input.set_value_no_signal(1.0)
	apply_preview()
	note.text = ""
	for item in read_shortlist().items:
		if Store.key(item.asset) == Store.key(selected): note.text = item.get("note", "")
	set_loading(false)
	show_info()

func show_info() -> void:
	var text = str(selected.get("name", "")) + "\n"
	if report.get("ok",false):
		text += "Raw bounds (m): %s  |  min %s  |  max %s\n" % [report.bounds.size,report.bounds.min,report.bounds.max]
		text += "Pivot: origin [0,0,0]  |  center %s  |  bottom Y %s\n" % [report.pivot.bounds_center, report.pivot.bottom_offset_y]
		text += "Meshes: %s  |  surfaces: %s  |  warnings: %s\n" % [report.mesh_instances,report.surfaces, str(report.warnings) if not report.warnings.is_empty() else "none detected"]
		for imported in report.get("materials",[]):
			text += "Material %s: color texture %s | metallic %.2f | roughness %.2f\n" % [imported.name if not imported.name.is_empty() else "unnamed", "loaded" if imported.base_color_texture_loaded else "none", imported.metallic, imported.roughness]
	else:
		text += "Import failed: %s\nWarnings: %s\n" % [report.get("error","unknown"),report.get("warnings",[])]
	text += "Recorded license: %s\nRecorded source: %s\nEvidence: %s\nPath: %s\n" % [selected.get("recorded_license","unknown"), selected.get("recorded_source","unknown"),selected.get("evidence",[]),selected.path]
	text += "One Godot unit = assumed 1 m. Static mesh bounds only; textures, shaders and animations need visual review."
	info.text = text
	if not baseline.is_empty() and report.get("ok", false):
		var current_size = Vector3(report.bounds.size[0],report.bounds.size[1],report.bounds.size[2])
		var previous_size = Vector3(baseline.report.bounds.size[0],baseline.report.bounds.size[1],baseline.report.bounds.size[2])
		var ratio = current_size[current_size.max_axis_index()] / maxf(previous_size[previous_size.max_axis_index()],0.000001)
		baseline_label.text = "vs %s: largest dimension ×%.4f · bottom Y Δ%.4f m" % [baseline.name,ratio,report.pivot.bottom_offset_y-baseline.report.pivot.bottom_offset_y]

func apply_preview() -> void:
	slot.transform = Transform3D.IDENTITY
	if current_model == null or not report.get("ok",false): return
	var factor = float(scale_input.value)
	if fit.button_pressed:
		var raw = report.bounds.size
		factor *= 2.0 / maxf(maxf(raw[0],raw[1]),maxf(raw[2],0.000001))
		var center = report.pivot.bounds_center
		slot.position = Vector3(-center[0],-report.bounds.min[1],-center[2]) * factor
	slot.scale = Vector3.ONE * factor
	if status != null: status.text = "Preview scale ×%.6f | raw measurements remain unchanged | %s" % [factor,"centered and grounded" if fit.button_pressed else "original pivot"]

func pin_baseline() -> void:
	if report.get("ok",false):
		baseline = {"name": selected.name, "report": report.duplicate(true)}
		show_info()

func read_shortlist() -> Dictionary:
	var result = Store.read_from(SHORTLIST)
	if result.ok: return result.data
	return {"schema_version": 1, "items": [], "read_error": result.error}

func write_shortlist(data: Dictionary) -> bool:
	if data.has("read_error"):
		status.text = data.read_error + " Repair it or restore shortlist.json.bak before saving."
		return false
	var result = Store.save_to(SHORTLIST, data)
	if not result.ok:
		status.text = result.error
		return false
	update_shortlist_count()
	if shortlist_mode: filter_assets(search.text)
	return true

func save_selected() -> void:
	if selected.is_empty(): return
	var data = read_shortlist()
	data.items = data.items.filter(func(item): return Store.key(item.asset) != Store.key(selected))
	data.items.append({"asset": selected, "note": note.text})
	data.items.sort_custom(func(a,b): return a.asset.id < b.asset.id)
	if write_shortlist(data): status.text = "Saved to " + ProjectSettings.globalize_path(SHORTLIST)

func remove_selected() -> void:
	if selected.is_empty(): return
	var data = read_shortlist()
	data.items = data.items.filter(func(item): return Store.key(item.asset) != Store.key(selected))
	if write_shortlist(data): status.text = "Removed from local shortlist."

func update_shortlist_count() -> void:
	var data = read_shortlist()
	shortlist_label.text = "Shortlist needs repair; original preserved" if data.has("read_error") else "%d saved in data/shortlist.json" % data.items.size()

func verify_ui(fixtures_only = false) -> void:
	# Preserve any developer shortlist exactly. Test real UI callbacks with disposable data.
	var had_shortlist = FileAccess.file_exists(SHORTLIST)
	var original = FileAccess.get_file_as_bytes(SHORTLIST) if had_shortlist else PackedByteArray()
	var had_backup = FileAccess.file_exists(SHORTLIST + ".bak")
	var original_backup = FileAccess.get_file_as_bytes(SHORTLIST + ".bak") if had_backup else PackedByteArray()
	if info.get_global_rect().end.x > size.x + 1 or status.get_global_rect().end.y > size.y + 1:
		fail_verify("layout exceeds viewport: window %s, info %s, status %s" % [size,info.get_global_rect(),status.get_global_rect()]); return
	fixture_mode = fixtures_only
	filter_assets("unit-cube" if fixtures_only else "box-small")
	if filtered.is_empty(): fail_verify("catalog filter"); return
	select_index(0)
	await wait_for_model()
	if not report.get("ok",false): fail_verify("catalog import"); return
	pin_baseline()
	# Queue a second selection while the first result is pending. Only the latest may appear.
	fixture_mode = true
	filter_assets("")
	select_index(1)
	_process(0.0)
	select_index(0)
	await wait_for_model()
	if selected.name != "unit-cube" or slot.get_child_count() != 1:
		fail_verify("latest model selection: %s, children %d, queued %s, thread %s" % [selected.name,slot.get_child_count(),queued_asset,asset_worker]); return
	fixture_mode = true
	filter_assets("huge-cube")
	if filtered.is_empty(): fail_verify("fixture filter"); return
	select_index(0)
	await wait_for_model()
	if report.bounds.size != [100.0,100.0,100.0]: fail_verify("fixture swap"); return
	fit.button_pressed = true
	if not is_equal_approx(slot.scale.x,0.02): fail_verify("fit preview"); return
	note.text = "SceneFit automated smoke check"
	save_selected()
	var saved = read_shortlist()
	var found = saved.items.any(func(item): return item.asset.id == selected.id and item.note == note.text)
	remove_selected()
	if had_shortlist:
		var file = FileAccess.open(SHORTLIST,FileAccess.WRITE)
		file.store_buffer(original)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SHORTLIST))
	if had_backup:
		var backup = FileAccess.open(SHORTLIST + ".bak", FileAccess.WRITE)
		backup.store_buffer(original_backup)
		backup.close()
	else:
		DirAccess.remove_absolute(SHORTLIST + ".bak")
	if not found: fail_verify("shortlist persistence"); return
	var catalog_before = FileAccess.get_file_as_bytes(CATALOG) if FileAccess.file_exists(CATALOG) else PackedByteArray()
	index_library(ProjectSettings.globalize_path("res://fixtures/no-such-library"))
	while catalog_worker != null: await get_tree().process_frame
	var catalog_after = FileAccess.get_file_as_bytes(CATALOG) if FileAccess.file_exists(CATALOG) else PackedByteArray()
	if catalog_before != catalog_after: fail_verify("failed indexing replaced catalog"); return
	print("SCENEFIT_UI_OK: filter, model import, baseline, swap, fit, shortlist save/read/remove")
	get_tree().quit(0)

func click_for_test(control: Control, point = Vector2.INF) -> void:
	await get_tree().process_frame
	var at = control.get_global_rect().get_center() if point == Vector2.INF else point
	for pressed_ in [true, false]:
		var event = InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed_
		get_viewport().push_input(event, true)
	await get_tree().process_frame

func type_for_test(text: String) -> void:
	for character in text:
		var event = InputEventKey.new()
		event.unicode = character.unicode_at(0)
		event.pressed = true
		get_viewport().push_input(event, true)
	await get_tree().process_frame

func capture_visual(name_: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var folder = OS.get_environment("SCENEFIT_VISUAL_DIR")
	if folder.is_empty(): folder = ProjectSettings.globalize_path("res://verification/visual")
	DirAccess.make_dir_recursive_absolute(folder)
	var code = get_viewport().get_texture().get_image().save_png(folder.path_join(name_ + ".png"))
	if code != OK: fail_verify("render capture failed: %s" % code)

func verify_visual() -> void:
	if DisplayServer.get_name() == "headless": fail_verify("visual test requires a renderer"); return
	await get_tree().process_frame
	await get_tree().process_frame
	var test_library = OS.get_environment("SCENEFIT_TEST_LIBRARY")
	if not test_library.is_empty():
		library_dialog.current_dir = test_library
		choose_library()
		await capture_visual("library-picker")
		library_dialog.hide()
		index_library(test_library)
		while catalog_worker != null: await get_tree().process_frame
		filter_assets("box-small")
		if filtered.is_empty(): fail_verify("library picker indexing result"); return
		select_index(0)
		await wait_for_model()
		fit.button_pressed = true
		await capture_visual("catalog-box-fitted")
	fixture_mode = true
	search.text = ""
	filter_assets("")
	await click_for_test(search)
	if not search.has_focus(): fail_verify("filter mouse focus"); return
	await type_for_test("unit-cube")
	if filtered.size() != 1: fail_verify("filter keyboard input"); return
	await click_for_test(list, list.global_position + list.get_item_rect(0).get_center())
	await wait_for_model()
	if selected.get("name") != "unit-cube": fail_verify("model list mouse selection"); return
	await capture_visual("unit-cube-1280x800")
	await click_for_test(baseline_label.get_parent().get_child(0))
	if baseline.is_empty(): fail_verify("baseline mouse click"); return
	search.text = "huge-cube"
	filter_assets(search.text)
	await click_for_test(list, list.global_position + list.get_item_rect(0).get_center())
	await wait_for_model()
	await click_for_test(fit)
	if not fit.button_pressed or not is_equal_approx(slot.scale.x, 0.02):
		await capture_visual("fit-click-failed")
		fail_verify("fit mouse click: pressed %s disabled %s scale %s rect %s" % [fit.button_pressed, fit.disabled, slot.scale.x,fit.get_global_rect()]); return
	await capture_visual("huge-cube-fitted")
	search.text = "missing-texture"
	filter_assets(search.text)
	select_index(0)
	await wait_for_model()
	await capture_visual("missing-texture")
	get_window().size = Vector2i(1000,720)
	await capture_visual("window-1000x720")
	get_window().size = Vector2i(1600,1000)
	get_window().content_scale_factor = 1.5
	await capture_visual("scale-150-percent")
	page_scroll.ensure_control_visible(note)
	await capture_visual("scale-150-percent-scrolled")
	if not get_viewport_rect().intersects(note.get_global_rect()): fail_verify("scaled shortlist controls unreachable"); return
	print("SCENEFIT_VISUAL_OK: rendered fixtures, mouse focus/selection/baseline/fit, typed filter, resize, 150% application scaling")
	get_tree().quit(0)

func fail_verify(message: String) -> void:
	push_error("SceneFit verification failed: " + message)
	get_tree().quit(2)
