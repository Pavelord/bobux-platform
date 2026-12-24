extends RefCounted
## Model and avatar creation start with intent, not a second gallery.
## Every route remains local until the user explicitly opens Publish.
const Drafts = preload("res://scripts/creation_hub/creator_drafts.gd")
const CAPTURE := "bobux.studio.primitive.v1"
const MUTED := Color("#b2b8c5")
const INK := Color("#f4f6fb")
const EDGE := Color("#353941")
const CARD := Color("#20232b")
const BASE := Color("#18191f")
const PRIMARY := Color("#335fff")

static func panel(color: Color, edge := EDGE, radius := 10, padding := 0) -> StyleBoxFlat:
	var p := StyleBoxFlat.new()
	p.bg_color = color
	p.border_color = edge
	p.set_border_width_all(1)
	p.set_corner_radius_all(radius)
	p.set_content_margin_all(padding)
	return p

static func label(parent: Control, title: String, px := 14, color := INK) -> Label:
	var l := Label.new()
	l.text = title
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

static func style_button(b: Button, primary := false) -> void:
	var bg := PRIMARY if primary else Color("#2a2e39")
	for pair in [["normal", bg], ["pressed", bg.darkened(.17)], ["hover", bg.lightened(.11)], ["disabled", BASE]]:
		var s := panel(pair[1], pair[1] if primary else Color("#434957"), 7, 7)
		s.content_margin_left = 12
		s.content_margin_right = 12
		b.add_theme_stylebox_override(pair[0], s)
	b.add_theme_font_size_override("font_size", 14)
	for field in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(field, INK)
	b.add_theme_color_override("font_disabled_color", Color("#8991a5"))

static func action(parent: Control, id: String, title: String, callback: Callable, primary := false) -> Button:
	var btn := Button.new()
	btn.name = id
	btn.text = title
	btn.custom_minimum_size.y = 38
	style_button(btn, primary)
	if callback.is_valid(): btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn

static func _header(host: Control, root: VBoxContainer, avatar: bool) -> void:
	root.name = "AvatarSource" if avatar else "ModelSource"
	var nav := HFlowContainer.new()
	root.add_child(nav)
	action(nav, "BackToDevelop", "‹  Develop", host._show_studio_start_page)
	var section := "Avatar Items" if avatar else "Models"
	action(nav, "BrowseLocalDrafts", "My Creations  /  " + section, host._show_my_creations_page.bind(section))
	label(root, "01   SOURCE          02   FIT          03   REVIEW" if avatar else "01   SOURCE          02   EDIT          03   REVIEW", 12, Color("#94b5ff"))
	label(root, "Create Avatar Item" if avatar else "Create Model", 30)
	label(root, "Choose an item type. Accessories use a 3D model. Classic clothing uses a 2D template." if avatar else "Choose a starting point. Your original stays intact. Save a draft to use the result in Studio.", 15, MUTED)

static func _grid(root: VBoxContainer) -> GridContainer:
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	root.add_child(grid)
	var adapt := func():
		var cols := 3 if root.size.x >= 854 else (2 if root.size.x >= 600 else 1)
		if grid.columns != cols: grid.columns = cols
	root.resized.connect(adapt)
	adapt.call()
	return grid

static func _card(grid: Control, shape: String, title: String, body: String, id: String, caption: String, callback: Callable) -> void:
	var panel_node := PanelContainer.new()
	panel_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_node.add_theme_stylebox_override("panel", panel(CARD, EDGE, 12, 16))
	grid.add_child(panel_node)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel_node.add_child(column)
	var illustration := Control.new()
	illustration.custom_minimum_size.y = 112
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	illustration.draw.connect(_illustrate.bind(illustration, shape))
	illustration.resized.connect(illustration.queue_redraw)
	column.add_child(illustration)
	label(column, title, 20)
	var description := label(column, body, 14, MUTED)
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	description.custom_minimum_size.y = 57
	action(column, id, caption, callback, true)

static func _illustrate(c: Control, shape: String) -> void:
	# Hand-built line art on the same small construction grid.
	var mid := c.size * .5
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#161922"))
	for i in range(-5, 6):
		for j in range(-2, 3):
			c.draw_circle(mid + Vector2(i, j) * 20.0, 1.15, Color("#374158"))
	c.draw_set_transform(mid)
	var outline := Color("#bcd2ff")
	var fill := Color("#4476fc")
	if shape in ["shirt", "pants", "hat"]:
		var pts := PackedVector2Array()
		match shape:
			"shirt":
				pts = PackedVector2Array([Vector2(-12,-34),Vector2(-39,-21),Vector2(-31,0),Vector2(-21,-6),Vector2(-21,32),Vector2(21,32),Vector2(21,-6),Vector2(31,0),Vector2(39,-21),Vector2(12,-34),Vector2(8,-25),Vector2(-8,-25)])
			"pants":
				pts = PackedVector2Array([Vector2(-22,-34),Vector2(-30,34),Vector2(-8,34),Vector2(0,-4),Vector2(8,34),Vector2(30,34),Vector2(22,-34)])
			"hat":
				c.draw_arc(Vector2(0,7), 27, 0, PI, 32, outline, 2, true)
				pts = PackedVector2Array([Vector2(-41,1),Vector2(-25,-6),Vector2(-18,-31),Vector2(18,-31),Vector2(25,-6),Vector2(41,1),Vector2(41,6),Vector2(-41,6)])
		c.draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		c.draw_polyline(pts, outline, 2, true)
		if shape == "pants": c.draw_line(Vector2(-22,-24),Vector2(22,-24),outline,2)
		if shape == "hat": c.draw_line(Vector2(-25,-6),Vector2(25,-6),outline,2)
		if shape == "shirt": c.draw_circle(Vector2(10,-6),4,outline)
		return
	if shape == "import":
		c.draw_rect(Rect2(-28,-26,56,62), fill)
		c.draw_rect(Rect2(-28,-26,56,62), outline,false,2)
		c.draw_line(Vector2(0,-39),Vector2(0,12),outline,4)
		c.draw_polyline(PackedVector2Array([Vector2(-14,0),Vector2(0,14),Vector2(14,0)]),outline,4,true)
		return
	if shape == "studio":
		c.draw_rect(Rect2(-59,-39,118,78), outline,false,2)
		c.draw_rect(Rect2(34,-38,24,76), Color("#334675"))
		for i in range(5): c.draw_line(Vector2(38,-26+i*9),Vector2(54,-26+i*9),outline,1.4)
		c.draw_set_transform(mid+Vector2(-12,0),0,Vector2(.75,.75))
	var v := [Vector2(0,-35),Vector2(34,-18),Vector2(34,18),Vector2(0,35),Vector2(-34,18),Vector2(-34,-18)]
	for face in [[5,0,1,Color("#80a8ff")],[1,2,3,Color("#304eb0")],[3,4,5,fill]]:
		var pts := PackedVector2Array([v[face[0]],v[face[1]],v[face[2]],Vector2.ZERO])
		c.draw_colored_polygon(pts, face[3])
		pts.append(pts[0])
		c.draw_polyline(pts,outline,1.5,true)

static func _choose_file(host: Control, root: VBoxContainer) -> void:
	# Keep the page in place if the native picker is cancelled. Creating a
	# new default block before a file is chosen is not an import.
	var owner := Drafts.root("models")
	var chosen := func(path: String):
		if not is_instance_valid(host) or not is_instance_valid(root) or not root.is_visible_in_tree() or owner != Drafts.root("models"): return
		if not path.strip_edges().is_empty(): host._create_model_workspace(path)
	var filters := PackedStringArray(["*.glb,*.gltf,*.fbx,*.obj;3D model files;model/gltf-binary,model/gltf+json,text/plain"])
	if host._show_system_open_file_dialog("Import Model", filters, chosen): return
	var dialog := FileDialog.new()
	dialog.name = "ChooseSourceModel"
	host._configure_user_file_dialog(dialog, filters)
	root.add_child(dialog)
	dialog.file_selected.connect(func(path: String):
		chosen.call(path)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_clamped(Vector2i(760,520), .88)

static func models(host: Control, root: VBoxContainer) -> void:
	_header(host, root, false)
	var grid := _grid(root)
	_card(grid, "studio", "Studio selection", "Select parts or a model. In Toolbox, open My Models and save the selection.", "BuildInStudio", "Open Studio", host._open_develop_studio.bind("", "", "res://scenes/place_editor/studio.tscn", "library"))
	_card(grid, "import", "3D file", "Import a GLB, glTF, OBJ or FBX file from this device. Review before saving.", "StartImportedModel", "Choose a 3D file…", _choose_file.bind(host, root))
	_card(grid, "block", "Basic shapes", "Build with blocks, spheres and cylinders. Move, rotate and scale each part.", "StartPrimitiveModel", "Start building", host._create_model_workspace.bind("", {}))
	var ids := PackedStringArray()
	var picker := OptionButton.new()
	picker.name = "StudioSelections"
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.custom_minimum_size = Vector2(192, 38)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	style_button(picker)
	for item in Drafts.list_local("models", true):
		if item.get("source_format") != CAPTURE: continue
		ids.append(item.draft_id)
		picker.add_item("%s   ·   %d parts" % [item.name, item.part_count])
	if ids.is_empty():
		picker.free()
		label(root, "No saved selections yet. Studio captures opaque blocks, spheres and cylinders without textures or scripts.", 14, MUTED)
		return
	label(root, "Saved Studio selections", 18)
	var row := HFlowContainer.new()
	root.add_child(row)
	row.add_child(picker)
	var owner := Drafts.root("models")
	var status := label(root, "Start a new model from a saved selection. The original draft will not be overwritten.", 14, MUTED)
	action(row, "UseStudioSelection", "Use a copy", func():
		if picker.selected < 0 or picker.selected >= ids.size() or owner != Drafts.root("models"): return
		var document := Drafts.read("models", ids[picker.selected])
		if document.get("source_format") != CAPTURE or document.get("source_model_loaded", false):
			status.text = "This selection is no longer available. Go back and choose another source."
			return
		for field in ["draft_id", "cloud_model_id", "source_format", "preview_thumbnail", "_modified"]:
			document.erase(field)
		document.name = str(document.name).left(72) + " (copy)"
		document["derived_from_selection"] = true
		host._create_model_workspace("", document))

static func avatars(host: Control, root: VBoxContainer) -> void:
	_header(host, root, true)
	var grid := _grid(root)
	_card(grid, "hat", "Rigid accessory", "Choose a saved 3D model. Fit it to a body slot on the Bobux mannequin.", "StartRigidAccessory", "Fit a model", host._show_avatar_item_creator_page.bind({"item_kind":"model"}))
	_card(grid, "shirt", "Classic shirt", "Try a shirt template on the torso and arms. Check the front, sides and back.", "StartClassicShirt", "Choose shirt", host._show_avatar_item_creator_page.bind({"item_kind":"shirt"}))
	_card(grid, "pants", "Classic pants", "Use a separate pants template. Check the waistband and both legs.", "StartClassicPants", "Choose pants", host._show_avatar_item_creator_page.bind({"item_kind":"pants"}))
	label(root, "Local Bobux drafts only. This preview does not check marketplace eligibility or upload your work.", 14, MUTED)
