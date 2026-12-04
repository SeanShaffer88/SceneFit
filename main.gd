extends Control

const Probe = preload("res://asset_probe.gd")
const CATALOG = "res://data/catalog.json"
const SHORTLIST = "res://data/shortlist.json"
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
	filter_assets("")
	if args.has("--verify-ui") or args.has("--verify-fixtures"):
		await get_tree().process_frame
		await get_tree().process_frame
		verify_ui(args.has("--verify-fixtures"))

func load_catalog() -> void:
	if FileAccess.file_exists(CATALOG):
		var data = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
		if data is Dictionary: assets = data.get("assets", [])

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
	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]: margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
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
	status = label("Select a GLB. Catalog is read-only; shortlist is saved in SceneFit/data.", 13)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status)
	root.add_child(label("License/source are recorded metadata, not legal clearance. Missing records show unknown.", 13))
	if assets.is_empty(): status.text = "Catalog missing. Run Launch SceneFit.cmd to build the local index."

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
		if query.to_lower() in haystack.to_lower():
			filtered.append(asset)
			list.add_item(str(asset.name) + "  ·  " + str(asset.pack))
	if status != null: status.text = "%d GLBs match. Select to audition at the same origin." % filtered.size()

func select_index(index: int) -> void:
	if index < 0 or index >= filtered.size(): return
	selected = filtered[index]
	if current_model != null:
		current_model.free()
		current_model = null
	var loaded = Probe.load_asset(selected.path)
	report = loaded.report
	current_model = loaded.node
	if current_model != null: slot.add_child(current_model)
	fit.set_pressed_no_signal(false)
	scale_input.set_value_no_signal(1.0)
	apply_preview()
	note.text = ""
	for item in read_shortlist().items:
		if item.asset.id == selected.id: note.text = item.get("note", "")
	show_info()

func show_info() -> void:
	var text = str(selected.get("name", "")) + "\n"
	if report.get("ok",false):
		text += "Raw bounds (m): %s  |  min %s  |  max %s\n" % [report.bounds.size,report.bounds.min,report.bounds.max]
		text += "Pivot: origin [0,0,0]  |  center %s  |  bottom Y %s\n" % [report.pivot.bounds_center, report.pivot.bottom_offset_y]
		text += "Meshes: %s  |  surfaces: %s  |  warnings: %s\n" % [report.mesh_instances,report.surfaces, str(report.warnings) if not report.warnings.is_empty() else "none detected"]
		text += "Materials: %s\n" % str(report.get("materials",[]))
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
	if FileAccess.file_exists(SHORTLIST):
		var data = JSON.parse_string(FileAccess.get_file_as_string(SHORTLIST))
		if data is Dictionary and data.get("items") is Array: return data
	return {"schema_version": 1, "items": []}

func write_shortlist(data: Dictionary) -> bool:
	var path = ProjectSettings.globalize_path(SHORTLIST)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file = FileAccess.open(path + ".tmp",FileAccess.WRITE)
	if file == null:
		status.text = "Shortlist could not be written: %s" % FileAccess.get_open_error()
		return false
	file.store_string(JSON.stringify(data,"  ",true) + "\n")
	file.close()
	var code = DirAccess.rename_absolute(path + ".tmp",path)
	if code != OK:
		status.text = "Shortlist replacement failed: %s" % code
		return false
	update_shortlist_count()
	return true

func save_selected() -> void:
	if selected.is_empty(): return
	var data = read_shortlist()
	data.items = data.items.filter(func(item): return item.asset.id != selected.id)
	data.items.append({"asset": selected, "note": note.text})
	data.items.sort_custom(func(a,b): return a.asset.id < b.asset.id)
	if write_shortlist(data): status.text = "Saved to " + ProjectSettings.globalize_path(SHORTLIST)

func remove_selected() -> void:
	if selected.is_empty(): return
	var data = read_shortlist()
	data.items = data.items.filter(func(item): return item.asset.id != selected.id)
	if write_shortlist(data): status.text = "Removed from local shortlist."

func update_shortlist_count() -> void:
	shortlist_label.text = "%d saved in data/shortlist.json" % read_shortlist().items.size()

func verify_ui(fixtures_only = false) -> void:
	# Preserve any developer shortlist exactly. Test real UI callbacks with disposable data.
	var had_shortlist = FileAccess.file_exists(SHORTLIST)
	var original = FileAccess.get_file_as_bytes(SHORTLIST) if had_shortlist else PackedByteArray()
	if info.get_global_rect().end.x > size.x + 1 or status.get_global_rect().end.y > size.y + 1:
		fail_verify("layout exceeds viewport: window %s, info %s, status %s" % [size,info.get_global_rect(),status.get_global_rect()]); return
	fixture_mode = fixtures_only
	filter_assets("unit-cube" if fixtures_only else "box-small")
	if filtered.is_empty(): fail_verify("catalog filter"); return
	select_index(0)
	if not report.get("ok",false): fail_verify("catalog import"); return
	pin_baseline()
	fixture_mode = true
	filter_assets("huge-cube")
	if filtered.is_empty(): fail_verify("fixture filter"); return
	select_index(0)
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
	if not found: fail_verify("shortlist persistence"); return
	print("SCENEFIT_UI_OK: filter, model import, baseline, swap, fit, shortlist save/read/remove")
	get_tree().quit(0)

func fail_verify(message: String) -> void:
	push_error("SceneFit verification failed: " + message)
	get_tree().quit(2)
