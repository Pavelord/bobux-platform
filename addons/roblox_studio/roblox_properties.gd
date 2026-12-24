@tool
class_name RobloxProperties
extends RefCounted

## Roblox-style Properties panel content builder for Bobux Studio.
##
## Produces a categorized, collapsible property list for the currently selected
## node — the same layout Roblox Studio uses (Data / Behavior / Appearance
## sections), so users coming from Roblox find familiar controls.
##
## The panel is rebuilt for each selection via `build_into(container, node,
## studio)`. Studio is the editor node that owns the block-editing callbacks
## (`_rebuild_block_material`, `_update_block_collision`, `_refresh_explorer`,
## `_commit_editor_history`); we route value changes back through those so the
## existing save/load + gizmo pipeline keeps working.

const ROBLOX_CLASS_META := "roblox_class"
const RigScale := preload("res://addons/roblox_studio/studio_rig_scale.gd")
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const CollisionGroups = preload("res://addons/roblox_runtime/roblox_collision_groups.gd")
const FaceTexture := preload("res://addons/roblox_runtime/roblox_face_texture.gd")
const DEFAULT_BLOCK_DAMAGE := 25.0

const MATERIAL_OPTIONS := ["Plastic", "SmoothPlastic", "Neon", "Wood", "WoodPlanks", "Marble", "Basalt", "Slate", "CrackedLava", "Concrete", "Limestone", "Granite", "Pavement", "Brick", "Pebble", "Cobblestone", "Rock", "Sandstone", "CorrodedMetal", "DiamondPlate", "Foil", "Metal", "Grass", "LeafyGrass", "Sand", "Fabric", "Snow", "Mud", "Ground", "Asphalt", "Salt", "Ice", "Glacier", "Glass", "ForceField", "Water", "Cardboard", "Carpet", "CeramicTiles", "ClayRoofTiles", "RoofShingles", "Leather", "Plaster", "Rubber"]
const SHAPE_OPTIONS := ["Box", "Sphere", "Cylinder", "Wedge", "CornerWedge", "Truss", "Water", "Spawn", "Checkpoint", "Teleport"]
const SCRIPT_TYPES := ["Script", "LocalScript", "ModuleScript"]

var _studio: Node = null
var _target: Node = null
var _updating: bool = false
var _filter_text: String = ""
var _collapsed_sections := {}
var _expanded_vectors := {}


func set_filter_text(value: String) -> void:
	_filter_text = value.strip_edges().to_lower()

func build_selection_into(container: VBoxContainer, nodes: Array, studio: Node) -> void:
	_studio = studio
	_target = nodes[0]
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	var registry = preload("res://addons/roblox_studio/studio_property_commands.gd")
	var sections := {}
	for key in registry.keys(nodes):
		var category := "Data"
		if key in ["BrickColor","Color","Color3","Texture","ResampleMode","ZIndex","Material","Reflectance","Transparency","LocalTransparencyModifier"]: category = "Appearance"
		elif key in ["StudsPerTileU","StudsPerTileV","OffsetStudsU","OffsetStudsV"]: category = "Tiling"
		elif key in ["Anchored","CanCollide","CanQuery","CanTouch","CollisionGroup","Massless"]: category = "Behavior"
		if not sections.has(category): sections[category] = _add_section(container,category)
		var parent: VBoxContainer = sections[category]
		var value: Variant = registry.read(studio,nodes[0],key)
		var mixed := false
		for node in nodes:
			if registry.read(studio,node,key) != value: mixed = true
		var commit := func(next):
			if studio.editor_selection.get_nodes() == nodes:
				if registry.edit(studio,nodes,key,next) and (next is bool or key == "Material"):
					studio.call_deferred("_on_properties_filter_changed",studio.properties_filter_edit.text)
		if key == "BrickColor":
			_brick_color_row(parent,nodes,mixed,studio._get_bobux_block_color(nodes[0],Color.WHITE))
		elif key == "CollisionGroup":
			_collision_group_row(parent, nodes, "" if mixed else value, commit)
		elif key == "Color":
			var button := Button.new()
			button.name = "PartColorButton"
			button.text = "" if mixed else "[%d, %d, %d]" % [roundi(value.r*255),roundi(value.g*255),roundi(value.b*255)]
			button.pressed.connect(func(): studio._open_part_color_editor(nodes))
			_row(parent,key,button)
		elif key=="Color3":
			var button:=Button.new()
			button.name="MultiFaceColor3Button"
			button.text="" if mixed else "[%d, %d, %d]"%[roundi(value.r*255),roundi(value.g*255),roundi(value.b*255)]
			button.pressed.connect(func():
				var valid:=func():
					if studio.editor_selection.get_nodes()!=nodes: return false
					for node in nodes:
						if not is_instance_valid(node) or node.is_queued_for_deletion() or not studio.is_ancestor_of(node): return false
					return true
				if not valid.call(): return
				var dialog:=preload("res://addons/roblox_studio/studio_color_editor.gd").new()
				dialog.configure_value(studio,value,commit,valid)
				studio.add_child(dialog)
				dialog.popup_centered(Vector2i(380,490)))
			_row(parent,key,button)
		elif key in ["Face", "ResampleMode"]:
			_face_option_row(parent, key, int(value), commit, mixed)
		elif key in ["ClassName","Parent"]:
			_string_row(parent,key,"" if mixed else str(value),Callable())
		elif value is bool:
			_bool_row(parent,key,false if mixed else value,commit)
			if mixed:
				var box: CheckBox = parent.get_child(-1).find_children("*","CheckBox",true,false)[0]
				box.text = "—"
		elif value is float:
			var face_number:bool=nodes[0].has_method("face_property")
			_spinbox_row(parent,key,value,0.01,-1000000 if face_number else 0,1000000 if face_number else 1,commit)
			if mixed:
				var input_: SpinBox = parent.get_child(-1).find_children("*","SpinBox",true,false)[0]
				input_.get_line_edit().text = ""
		elif value is int:
			_spinbox_row(parent,key,float(value),1,-2147483648,2147483647,commit)
		elif key == "Material":
			_option_row(parent,key,MATERIAL_OPTIONS,str(value),commit)
			if mixed:
				var option: OptionButton = parent.get_child(-1).find_children("*","OptionButton",true,false)[0]
				option.select(-1)
		else:
			var edit := LineEdit.new()
			edit.text = "" if mixed else str(value)
			edit.text_submitted.connect(commit)
			edit.focus_exited.connect(func():
				if not edit.text.is_empty(): commit.call(edit.text))
			_row(parent,key,edit)
		var row: Control = parent.get_child(-1)
		row.set_meta("mixed_value",mixed)
		if mixed: row.tooltip_text = "Multiple values"
	_finish_sections(container)


func build_into(container: VBoxContainer, node: Node, studio: Node) -> void:
	_studio = studio
	_target = node
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	if node == null or not is_instance_valid(node):
		var placeholder := Label.new()
		placeholder.text = "Select an instance to view its properties."
		placeholder.add_theme_color_override("font_color", Color("#777777"))
		placeholder.add_theme_font_size_override("font_size", 11)
		container.add_child(placeholder)
		return

	var roblox_class := str(node.get_meta(ROBLOX_CLASS_META, _infer_class(node)))

	# Build per-class property groups.
	match roblox_class:
		"Part", "WedgePart", "CornerWedgePart", "TrussPart", "MeshPart", \
		"SpawnLocation", "Seat", "VehicleSeat", "UnionOperation", \
		"NegateOperation", "IntersectOperation":
			_build_part_properties(container, node)
			if roblox_class == "SpawnLocation": _build_spawn_team_properties(container, node)
		"Team":
			_build_common_data(container, node)
			var team := _add_section(container, "Team")
			var props: Dictionary = node.get_meta("roblox_properties", {})
			_bool_row(team, "AutoAssignable", bool(node.get_meta("AutoAssignable", props.get("AutoAssignable", true))), _on_meta_bool_changed.bind(node, "AutoAssignable"))
			_team_color_row(team, node, props)
		"Model", "Folder", "Configuration":
			_build_container_properties(container, node)
		"Atmosphere", "BloomEffect", "ColorCorrectionEffect", "ColorGradingEffect":
			preload("res://addons/roblox_studio/roblox_lighting_effects.gd").build(self, container, node, roblox_class)
			_build_common_data(container, node)
		"Lighting":
			preload("res://addons/roblox_studio/roblox_lighting_inspector.gd").build(self, container, node)
			_build_common_data(container, node, true)
		"Workspace":
			_build_service_properties(container, node, roblox_class)
		"TextChatService", "Chat", "TextChatCommand", "TextChannel", \
		"ChatWindowConfiguration", "ChatInputBarConfiguration", "ChannelTabsConfiguration", "BubbleChatConfiguration":
			preload("res://addons/roblox_studio/studio_text_chat.gd").build(self, container, node, roblox_class)
		"SurfaceGui":
			if node is Control: preload("res://addons/roblox_studio/studio_surface_inspector.gd").build(self, container, node)
			else: _build_common_data(container, node)
		"MaterialVariant":
			preload("res://addons/roblox_studio/studio_variant_inspector.gd").build(self, container, node)
			_build_common_data(container, node)
		"Tool", "HopperBin":
			_build_tool_properties(container, node)
		"ProximityPrompt", "ClickDetector":
			if not node.get_meta("roblox_properties", {}) is Dictionary:
				_string_row(_add_section(container, "Data"), "Properties", "Invalid property data", Callable())
				_finish_sections(container)
				return
			_build_common_data(container, node)
			_build_interaction_properties(container, node, roblox_class == "ClickDetector")
		"Humanoid":
			_build_humanoid_properties(container, node)
		"BodyColors":
			_build_body_colors_properties(container, node)
		"Animator", "AnimationController":
			_build_animator_properties(container, node, roblox_class)
		"Animation", "KeyframeSequence", "Keyframe", "Pose", "KeyframeMarker":
			_build_animation_clip_properties(container, node, roblox_class)
		"Attachment":
			_build_attachment_properties(container, node)
		"Motor6D", "Weld", "WeldConstraint", "HingeConstraint", "BallSocketConstraint", "SpringConstraint":
			_build_constraint_properties(container, node, roblox_class)
		"Terrain":
			_build_terrain_properties(container, node)
		"Script", "LocalScript", "ModuleScript":
			_build_script_properties(container, node)
		"PointLight", "SpotLight", "SurfaceLight":
			_build_light_properties(container, node, roblox_class)
		"Sound":
			_build_sound_properties(container, node)
		"SoundGroup":
			preload("res://addons/roblox_studio/studio_sound_properties.gd").build(self, container, node)
		"Decal", "Texture":
			_build_decal_properties(container, node, roblox_class)
		"ScreenGui", "Frame", "TextLabel", "TextButton", "TextBox", \
		"ImageLabel", "ImageButton", "ViewportFrame", "CanvasGroup", "ScrollingFrame", "UIScale", "UIPadding", \
		"UICorner", "UIStroke", "UIListLayout", "UIGridLayout", "UIAspectRatioConstraint", "UISizeConstraint", "UITextSizeConstraint":
			_build_gui_properties(container, node, roblox_class)
		"UIPageLayout":
			_build_page_layout_properties(container, node)
		"UIDragDetector":
			_build_drag_detector_properties(container, node)
		"Camera", "ViewportCamera":
			_build_camera_properties(container, node)
		"RemoteEvent", "BindableEvent", "RemoteFunction", "BindableFunction":
			_build_passthrough_properties(container, node, roblox_class)
		"BoolValue", "IntValue", "NumberValue", "StringValue", "Vector3Value", \
		"Color3Value", "CFrameValue", "BrickColorValue", "ObjectValue":
			_build_value_properties(container, node, roblox_class)
		_:
			if bool(node.get_meta("is_roblox_service", false)):
				_build_service_properties(container, node, roblox_class)
			else:
				_build_generic_properties(container, node)

	# Tags and Attributes belong to every Roblox Instance. Keep them in one
	# shared editor so authored and imported objects use the same persistence
	# contract instead of class-specific placeholders.
	_build_instance_metadata_sections(container, node)
	_finish_sections(container)


# ── Section helpers ──────────────────────────────────────────────────────────

func _add_section(container: VBoxContainer, title: String) -> VBoxContainer:
	var header_btn := Button.new()
	header_btn.text = "▸ " + title if _collapsed_sections.get(title, false) else "▾ " + title
	header_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header_btn.flat = false
	header_btn.custom_minimum_size = Vector2(0, 22)
	header_btn.add_theme_font_size_override("font_size", 11)
	header_btn.add_theme_color_override("font_color", Color("#333333"))
	header_btn.add_theme_color_override("font_hover_color", Color("#222222"))
	header_btn.add_theme_color_override("font_pressed_color", Color("#222222"))
	var header_style := StyleBoxFlat.new()
	header_style.bg_color = Color("#E6E8EB")
	header_style.border_color = Color("#C8CBD0")
	header_style.border_width_bottom = 1
	header_style.content_margin_left = 5
	header_style.content_margin_right = 5
	header_style.content_margin_top = 3
	header_style.content_margin_bottom = 3
	header_btn.add_theme_stylebox_override("normal", header_style)
	header_btn.add_theme_stylebox_override("hover", header_style)
	header_btn.add_theme_stylebox_override("pressed", header_style)
	header_btn.pressed.connect(_toggle_section.bind(header_btn))
	container.add_child(header_btn)

	var body := VBoxContainer.new()
	body.set_meta("section_title", title)
	body.add_theme_constant_override("separation", 0)
	body.visible = not _collapsed_sections.get(title, false) or not _filter_text.is_empty()
	header_btn.set_meta("body", body)
	body.set_meta("header", header_btn)
	container.add_child(body)
	return body


func _toggle_section(header_btn: Button) -> void:
	var body: VBoxContainer = header_btn.get_meta("body", null)
	if body == null:
		return
	body.visible = not body.visible
	var title: String = body.get_meta("section_title")
	_collapsed_sections[title] = not body.visible
	header_btn.text = ("▾ " if body.visible else "▸ ") + title

func _finish_sections(container: VBoxContainer) -> void:
	for body in container.get_children():
		if not body.has_meta("section_title"): continue
		var header: Button = body.get_meta("header")
		var title: String = body.get_meta("section_title")
		var matches := title in ["Tags", "Attributes"]
		for row in body.get_children():
			if row is Control and row.visible: matches = true
		header.visible = matches
		body.visible = matches and (not _collapsed_sections.get(title, false) or not _filter_text.is_empty())
		header.text = ("▾ " if body.visible else "▸ ") + title


func _row(parent: VBoxContainer, label: String, control: Control) -> void:
	var row_panel := PanelContainer.new()
	row_panel.custom_minimum_size = Vector2(0, 22)
	row_panel.set_meta("property_label", label)
	var row_style := StyleBoxFlat.new()
	row_style.bg_color = Color.WHITE
	row_style.border_color = Color("#E0E2E5")
	row_style.border_width_bottom = 1
	row_style.content_margin_left = 5
	row_style.content_margin_right = 4
	row_panel.add_theme_stylebox_override("panel", row_style)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 4)
	row_panel.add_child(hbox)
	var lbl := Label.new()
	lbl.text = label
	lbl.custom_minimum_size = Vector2(112, 0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color("#34373B"))
	hbox.add_child(lbl)
	var divider := VSeparator.new()
	divider.add_theme_color_override("separator", Color("#D7D9DC"))
	hbox.add_child(divider)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.y = maxf(control.custom_minimum_size.y, 22.0)
	_style_property_control(control)
	hbox.add_child(control)
	row_panel.visible = _filter_text.is_empty() or label.to_lower().find(_filter_text) >= 0
	parent.add_child(row_panel)

func _style_property_control(control: Control) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color.WHITE
	normal.border_color = Color("#C8CBD0")
	normal.set_border_width_all(0)
	normal.content_margin_left = 4
	normal.content_margin_right = 4
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = Color("#2B7CD3")
	focus.set_border_width_all(1)
	control.add_theme_color_override("font_color", Color("#34373B"))
	control.add_theme_color_override("font_hover_color", Color("#222222"))
	control.add_theme_color_override("font_pressed_color", Color("#222222"))
	control.add_theme_color_override("font_disabled_color", Color("#777777"))
	control.add_theme_color_override("font_uneditable_color", Color("#777777"))
	control.add_theme_font_size_override("font_size", 11)
	if control is LineEdit:
		control.add_theme_stylebox_override("normal", normal)
		control.add_theme_stylebox_override("read_only", normal)
		control.add_theme_stylebox_override("focus", focus)
		control.add_theme_font_size_override("font_size", 11)
	elif control is SpinBox:
		var edit := (control as SpinBox).get_line_edit()
		edit.add_theme_stylebox_override("normal", normal)
		edit.add_theme_stylebox_override("read_only", normal)
		edit.add_theme_stylebox_override("focus", focus)
		edit.add_theme_color_override("font_color", Color("#34373B"))
		edit.add_theme_color_override("font_uneditable_color", Color("#777777"))
		edit.add_theme_font_size_override("font_size", 11)
	elif control is Button:
		control.add_theme_stylebox_override("normal", normal)
		control.add_theme_stylebox_override("hover", normal)
		control.add_theme_stylebox_override("focus", focus)
		control.add_theme_font_size_override("font_size", 11)
	elif control is HSlider:
		control.custom_minimum_size.y = 22


func _vec3_row(parent: VBoxContainer, label: String, value: Vector3, step: float, min_val: float, max_val: float, on_change: Callable) -> void:
	var editor := preload("res://addons/roblox_studio/studio_vector_property.gd").new()
	editor.configure(label, value, self, step, min_val, max_val)
	editor.set_expanded(bool(_expanded_vectors.get(label,false)))
	editor.expansion_changed.connect(func(expanded: bool): _expanded_vectors[label]=expanded)
	editor.visible = _filter_text.is_empty() or label.to_lower().contains(_filter_text)
	parent.add_child(editor)
	if on_change.is_null():
		editor.set_read_only(true)
	else: editor.value_changed.connect(on_change)


func _color_row(parent: VBoxContainer, label: String, color: Color, on_change: Callable) -> void:
	if label == "BrickColor" and _target is MeshInstance3D and is_instance_valid(_studio):
		_brick_color_row(parent,[_target],false,color)
		return
	if label == "Color" and _target is MeshInstance3D and is_instance_valid(_studio):
		var button := Button.new()
		button.name = "PartColorButton"
		button.text = "[%d, %d, %d]" % [roundi(color.r*255), roundi(color.g*255), roundi(color.b*255)]
		var swatch := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		swatch.fill(color)
		button.icon = ImageTexture.create_from_image(swatch)
		var target_ref := weakref(_target)
		button.pressed.connect(func():
			var target: Node = target_ref.get_ref()
			if is_instance_valid(target): _studio._open_part_color_editor([target]))
		_row(parent, label, button)
		return
	var target_ref:=weakref(_target)
	var host:=_studio
	var commit:=func(next: Color):
		var target: Node=target_ref.get_ref()
		if is_instance_valid(target): preload("res://addons/roblox_studio/studio_color_value_history.gd").edit(host,target,color,next,on_change)
	_row(parent, label, make_color_value_button(_target,color,Callable() if on_change.is_null() else commit))

func make_color_value_button(target: Node, color: Color, on_change: Callable) -> Button:
	var button := Button.new()
	button.name="Color3ValueButton"
	button.text="[%d, %d, %d]" % [roundi(color.r*255),roundi(color.g*255),roundi(color.b*255)]
	var swatch:=Image.create_empty(12,12,false,Image.FORMAT_RGBA8)
	swatch.fill(color)
	button.icon=ImageTexture.create_from_image(swatch)
	button.disabled=on_change.is_null()
	var target_ref:=weakref(target)
	var host:=_studio
	button.pressed.connect(func():
		if not is_instance_valid(host) or host._is_studio_property_editing_locked() or host.get_node_or_null("StudioColorEditor")!=null: return
		var valid:=func():
			var node: Node=target_ref.get_ref()
			return is_instance_valid(node) and not node.is_queued_for_deletion() and host.is_ancestor_of(node) and host.editor_selection.get_nodes()==[node]
		if not valid.call(): return
		var dialog:=preload("res://addons/roblox_studio/studio_color_editor.gd").new()
		dialog.configure_value(host,color,on_change,valid)
		host.add_child(dialog)
		dialog.popup_centered(Vector2i(380,490)))
	return button

func _brick_color_row(parent: VBoxContainer, nodes: Array, mixed: bool, color: Color) -> void:
	var button := Button.new()
	button.name="PartBrickColorButton"
	button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	if not mixed:
		var id: int=preload("res://addons/roblox_runtime/roblox_brick_color.gd").nearest(color)
		button.text=str(preload("res://addons/roblox_runtime/brick_color_reference.gd").ENTRIES[id][0])
		var swatch := Image.create_empty(12,12,false,Image.FORMAT_RGBA8)
		swatch.fill(color)
		button.icon=ImageTexture.create_from_image(swatch)
	var host := _studio
	button.pressed.connect(func():
		if not is_instance_valid(host) or host._is_studio_editing_locked(false) or host.get_node_or_null("StudioBrickColorPalette")!=null: return
		if host.editor_selection.get_nodes()!=nodes: return
		var palette := preload("res://addons/roblox_studio/studio_brick_color_editor.gd").new()
		host.add_child(palette)
		palette.configure(host,nodes)
		palette.position=Vector2i(button.global_position+Vector2(0,button.size.y))
		palette.popup())
	_row(parent,"BrickColor",button)


func _build_interaction_properties(container: VBoxContainer, node: Node, detector: bool) -> void:
	var commands := preload("res://addons/roblox_studio/studio_property_commands.gd")
	var section := _add_section(container, "Behavior")
	var editable: bool = is_instance_valid(_studio) and not _studio._is_studio_editing_locked(false) and not _studio.is_restoring_history
	var keys := ["MaxActivationDistance"] if detector else ["Enabled", "MaxActivationDistance"]
	for key in keys:
		var prior: Dictionary = commands.interaction_state(node, key)
		if prior.is_empty():
			_string_row(section, key, "Unavailable", Callable())
			continue
		var value: Variant = commands.interaction_value(prior, key, detector)
		var edit: Callable
		if detector:
			edit = _edit_detector.bind(weakref(section), weakref(node), prior)
		else:
			edit = _edit_prompt.bind(weakref(section), weakref(node), key, prior)
		if key == "Enabled":
			_bool_row(section, key, value, edit if editable else Callable())
		else:
			var field := SpinBox.new()
			field.step = 0.001
			field.allow_greater = true
			field.value = float(value)
			field.editable = editable
			if editable: field.value_changed.connect(edit)
			_row(section, key, field)


func _edit_prompt(value: Variant, row: WeakRef, target: WeakRef, key: String, prior: Dictionary) -> void:
	_edit_interaction(value, row, target, key, prior, false)


func _edit_detector(value: Variant, row: WeakRef, target: WeakRef, prior: Dictionary) -> void:
	_edit_interaction(value, row, target, "MaxActivationDistance", prior, true)


func _edit_interaction(value: Variant, row: WeakRef, target: WeakRef, key: String, prior: Dictionary, detector: bool) -> void:
	var section := row.get_ref() as Control
	var node := target.get_ref() as Node
	if not is_instance_valid(section) or not section.is_inside_tree() or not is_instance_valid(node): return
	if not is_instance_valid(_studio) or _studio._is_studio_editing_locked(false) or _studio.is_restoring_history: return
	if _studio.editor_selection.get_nodes() != [node] or _studio.undo_history.is_empty(): return
	var commands := preload("res://addons/roblox_studio/studio_property_commands.gd")
	if not commands.is_interaction_value(key, value) or commands.interaction_value(prior, key, detector) == value: return
	var change := {"target": target, "ref": str(node.get_meta("roblox_ref", "")), "key": key, "after": value}
	change["detector_before" if detector else "prompt_before"] = prior
	if not commands.apply(_studio, [change], "after"):
		_studio._on_properties_filter_changed(_studio.properties_filter_edit.text)
		return
	preload("res://addons/roblox_studio/studio_gui_history.gd").append(_studio, {
		"label": "Edit " + key, "property_edit": [change]
	})


func _build_spawn_team_properties(container: VBoxContainer, spawn: Node) -> void:
	var team := _add_section(container, "Spawn")
	var props := preload("res://addons/roblox_runtime/roblox_deferred_properties.gd").read_on_node(spawn)
	for key in ["Enabled", "Neutral"]:
		_bool_row(team, key, bool(spawn.get_meta(key, props.get(key, true))), _on_meta_bool_changed.bind(spawn, key))
	_team_color_row(team, spawn, props)

func _team_color_row(parent: VBoxContainer, node: Node, props: Dictionary) -> void:
	var brick := preload("res://addons/roblox_runtime/roblox_brick_color.gd")
	var id := brick.number(node.get_meta("TeamColor", props.get("TeamColor", 194)))
	var swatch := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	swatch.fill(brick.color(id))
	var button := Button.new()
	button.name = "TeamColorButton"
	button.text = str(preload("res://addons/roblox_runtime/brick_color_reference.gd").ENTRIES[id][0])
	button.icon = ImageTexture.create_from_image(swatch)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var host := _studio
	button.pressed.connect(func():
		if not is_instance_valid(host) or host._is_studio_editing_locked(false) or host.get_node_or_null("StudioBrickColorPalette") != null: return
		if host.editor_selection.get_nodes() != [node]: return
		var palette := preload("res://addons/roblox_studio/studio_brick_color_editor.gd").new()
		host.add_child(palette)
		palette.configure(host, [], false, func(color_id: int):
			if not is_instance_valid(node) or host.editor_selection.get_nodes() != [node]: return
			_on_meta_number_changed(color_id, node, "TeamColor")
			host._refresh_explorer()
			host._on_properties_filter_changed(host.properties_filter_edit.text))
		palette.position = Vector2i(button.global_position + Vector2(0, button.size.y))
		palette.popup())
	_row(parent, "TeamColor", button)

func _bool_row(parent: VBoxContainer, label: String, value: bool, on_change: Callable) -> void:
	var cb := CheckBox.new()
	cb.button_pressed = value
	if not on_change.is_null():
		cb.toggled.connect(on_change)
	else:
		cb.disabled = true
	_row(parent, label, cb)


func _string_row(parent: VBoxContainer, label: String, value: String, on_change: Callable) -> void:
	var le := LineEdit.new()
	le.text = value
	if not on_change.is_null():
		# Editing text is not a document command. Committing on every keystroke
		# rebuilt the inspector, interrupted typing and fragmented Undo history.
		var committed := [value]
		var commit := func(next: String):
			if next == committed[0]: return
			committed[0] = next
			on_change.call(next)
		le.text_submitted.connect(commit)
		le.focus_exited.connect(func(): commit.call(le.text))
	else:
		le.editable = false
	_row(parent, label, le)


func _option_row(parent: VBoxContainer, label: String, options: Array, value: String, on_change: Callable) -> void:
	var ob := OptionButton.new()
	for opt in options:
		ob.add_item(opt)
	var idx := options.find(value)
	if idx >= 0:
		ob.select(idx)
	if not on_change.is_null():
		ob.item_selected.connect(func(i: int): on_change.call(options[i]))
	else:
		ob.disabled = true
	_row(parent, label, ob)


func _collision_group_row(parent: VBoxContainer, nodes: Array, value: String, commit: Callable) -> void:
	var options := [CollisionGroups.DEFAULT]
	var primary := CollisionGroups.for_queries(CollisionGroups.find_world(nodes[0]))
	if primary != null:
		for row in primary.rows():
			if row.name == CollisionGroups.DEFAULT: continue
			var shared := true
			for node in nodes:
				var groups := CollisionGroups.for_queries(CollisionGroups.find_world(node))
				if groups == null or groups.id_for_name(row.name) < 0:
					shared = false
					break
			if shared: options.append(row.name)
	if not value.is_empty() and not options.has(value): options.append(value)
	var picker := OptionButton.new()
	picker.name = "CollisionGroupEditor"
	for label in options: picker.add_item(label)
	picker.select(options.find(value))
	picker.item_selected.connect(func(index: int): commit.call(options[index]))
	_row(parent, "CollisionGroup", picker)


func _slider_row(parent: VBoxContainer, label: String, value: float, min_val: float, max_val: float, step: float, on_change: Callable) -> void:
	var sl := HSlider.new()
	sl.min_value = min_val
	sl.max_value = max_val
	sl.step = step
	sl.value = value
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not on_change.is_null():
		sl.value_changed.connect(on_change)
	else:
		sl.editable = false
	_row(parent, label, sl)


# ── Part properties ─────────────────────────────────────────────────────────

func _build_part_properties(container: VBoxContainer, node: Node) -> void:
	var part := node as MeshInstance3D
	if part == null:
		_build_generic_properties(container, node)
		return

	var roblox_class := str(part.get_meta(ROBLOX_CLASS_META, "Part"))
	var shape_name := str(part.get_meta("shape_type", "Box"))
	var mat: StandardMaterial3D = part.get_active_material(0) as StandardMaterial3D
	var color: Color = _studio._get_bobux_block_color(part, Color(0.639, 0.635, 0.647))

	# --- Appearance ---
	var appearance := _add_section(container, "Appearance")
	_color_row(appearance, "BrickColor", color, _on_part_color_changed.bind(part))
	_bool_row(appearance, "CastShadow", part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, _on_part_cast_shadow_changed.bind(part))
	_color_row(appearance, "Color", color, _on_part_color_changed.bind(part))
	_option_row(appearance, "Material", MATERIAL_OPTIONS, str(part.get_meta("material_type", "Plastic")), _on_part_material_changed.bind(part))
	if not preload("res://addons/roblox_studio/studio_variant_inspector.gd").build_part(self, appearance, part):
		_string_row(appearance, "MaterialVariant", str(part.get_meta("MaterialVariant", "")), _on_part_meta_string_changed.bind(part, "MaterialVariant"))
	_spinbox_row(appearance, "Reflectance", float(part.get_meta("Reflectance", 0.0)), 0.01, 0.0, 1.0, _on_part_reflectance_changed.bind(part))
	_spinbox_row(appearance, "Transparency", float(part.get_meta("transparency", 0.0)), 0.01, 0.0, 1.0, _on_part_transparency_changed.bind(part))
	_option_row(appearance, "Shape", SHAPE_OPTIONS, shape_name, _on_part_shape_changed.bind(part))

	# --- Data ---
	var data := _add_section(container, "Data")
	_bool_row(data, "Archivable", bool(part.get_meta("Archivable", true)), _on_part_meta_bool_changed.bind(part, "Archivable"))
	_string_row(data, "ClassName", roblox_class, Callable())
	# Imported parts often store Locked only inside roblox_properties.
	var geometry = preload("res://addons/roblox_studio/studio_property_commands.gd")
	_bool_row(data, "Locked", geometry.read(_studio, part, "Locked"), _on_part_meta_bool_changed.bind(part, "Locked"))
	_string_row(data, "Name", InstanceTree.name_of(part), _on_part_name_changed.bind(part))
	var logical_parent := InstanceTree.parent(part)
	_string_row(data, "Parent", InstanceTree.name_of(logical_parent) if logical_parent != null else "", Callable())

	# --- Transform (CFrame + Size like Roblox) ---
	var transform := _add_section(container, "Transform")
	const ToolPiece = preload("res://addons/roblox_studio/studio_tool_piece_pose.gd")
	if ToolPiece.eligible(_studio, part):
		ToolPiece.build(self, transform, part)
	else:
		_vec3_row(transform, "Position", geometry.read(_studio,part,"Position"), 0.5, -100000, 100000, _on_part_position_changed.bind(part))
		_vec3_row(transform, "Orientation", geometry.read(_studio,part,"Orientation"), 1.0, -360, 360, _on_part_rotation_changed.bind(part))
		var dimensions: Vector3 = geometry.read(_studio,part,"Size")
		_vec3_row(transform, "Size", dimensions, 0.5, 0.001, 100000, _on_part_size_changed.bind(part))

	# --- Behavior ---
	var behavior := _add_section(container, "Behavior")
	_bool_row(behavior, "Anchored", geometry.read(_studio, part, "Anchored"), _on_part_anchored_changed.bind(part))
	_bool_row(behavior, "CanCollide", bool(part.get_meta("can_collide", true)), _on_part_can_collide_changed.bind(part))
	_bool_row(behavior, "CanQuery", bool(part.get_meta("CanQuery", true)), _on_part_meta_bool_changed.bind(part, "CanQuery"))
	_bool_row(behavior, "CanTouch", bool(part.get_meta("CanTouch", true)), _on_part_meta_bool_changed.bind(part, "CanTouch"))
	var groups := CollisionGroups.for_queries(CollisionGroups.find_world(part))
	var edit_group := func(value: String): geometry.edit(_studio, [part], "CollisionGroup", value)
	_collision_group_row(behavior, [part], CollisionGroups.part_group(part, groups), edit_group)
	_bool_row(behavior, "Massless", bool(part.get_meta("Massless", false)), _on_part_meta_bool_changed.bind(part, "Massless"))

	# --- Custom Bobux gameplay (kept, but grouped) ---
	var bobux := _add_section(container, "Bobux Gameplay")
	_bool_row(bobux, "DealsDamage", bool(part.get_meta("deals_damage", false)), _on_part_damage_enabled_changed.bind(part))
	_spinbox_row(bobux, "DamageAmount", float(part.get_meta("damage_amount", DEFAULT_BLOCK_DAMAGE)), 1.0, 0.0, 1000.0, _on_part_damage_amount_changed.bind(part))


func _spinbox_row(parent: VBoxContainer, label: String, value: float, step: float, min_val: float, max_val: float, on_change: Callable) -> void:
	var sp := SpinBox.new()
	sp.step = step
	sp.min_value = min_val
	sp.max_value = max_val
	sp.value = value
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not on_change.is_null():
		sp.value_changed.connect(on_change)
	else:
		sp.editable = false
	_row(parent, label, sp)


# ── Container (Model/Folder) properties ─────────────────────────────────────

func _build_container_properties(container: VBoxContainer, node: Node) -> void:
	var roblox_class := str(node.get_meta(ROBLOX_CLASS_META, "Model"))
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	_build_common_data(container,node)
	# Containers show their world transform so designers can move whole groups.
	var n3d := node as Node3D
	if n3d != null and roblox_class == "Model":
		var transform := _add_section(container, "Transform")
		_vec3_row(transform, "Position", n3d.position, 0.5, -10000, 10000, _on_node_position_changed.bind(n3d))
		_vec3_row(transform, "Orientation", n3d.rotation_degrees, 1.0, -360, 360, _on_node_rotation_changed.bind(n3d))
		if roblox_class == "Model":
			var pivot := _add_section(container, "Pivot")
			_string_row(pivot, "PrimaryPart", str(properties.get("PrimaryPart", node.get_meta("PrimaryPart", ""))), _on_model_primary_part_changed.bind(node))
			if _studio != null and RigScale.owns(n3d):
				# Snap from 0.01 in exact thousandths, not 0.05 steps (1 became 1.01).
				_spinbox_row(pivot, "Scale", RigScale.factor(_studio, n3d), 0.001, RigScale.MIN_FACTOR, RigScale.MAX_FACTOR, _on_model_scale_changed.bind(n3d))
			else:
				_spinbox_row(pivot, "Scale", float(properties.get("Scale", node.get_meta("ModelScale", n3d.scale.x))), 0.05, 0.01, 100.0, _on_model_scale_changed.bind(n3d))
			var world_pivot := n3d.global_position if n3d.is_inside_tree() else n3d.position
			var actual: Variant = preload("res://addons/roblox_studio/studio_model_pivot.gd").displayed(_studio, n3d)
			if actual is Vector3:
				# This legacy setter moves the whole model. Keep it separate
				# from the read-only, real pivot in public stud coordinates.
				_vec3_row(transform, "Move (scene units)", world_pivot, 0.5, -10000, 10000, _on_model_world_pivot_changed.bind(n3d))
				_vec3_row(pivot, "WorldPivot (studs)", actual, 0.001, -1e10, 1e10, Callable())
			else:
				_vec3_row(pivot, "WorldPivot", world_pivot, 0.5, -10000, 10000, _on_model_world_pivot_changed.bind(n3d))
			var behavior := _add_section(container, "Behavior")
			var streaming_modes := ["Default", "Atomic", "Persistent", "PersistentPerPlayer"]
			_option_row(behavior, "ModelStreamingMode", streaming_modes, _streaming_enum_label(properties.get("ModelStreamingMode", 0), streaming_modes), _on_meta_string_changed.bind(node, "ModelStreamingMode"))
			_streaming_note(behavior, "Atomic: load the model as a group. Persistent: keep all descendants available. PersistentPerPlayer: grouped; per-player persistence is not yet complete.")


func _build_tool_properties(container: VBoxContainer, node: Node) -> void:
	const ItemSettings = preload("res://addons/roblox_studio/studio_tool_settings.gd")
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_string_row(data, "ClassName", str(node.get_meta(ROBLOX_CLASS_META, "Tool")), Callable())
	_string_row(data, "Parent", str(node.get_parent().name) if node.get_parent() != null else "", Callable())
	_bool_row(data, "Archivable", bool(properties.get("Archivable", true)), _on_meta_bool_changed.bind(node, "Archivable"))

	var appearance := _add_section(container, "Appearance")
	_string_row(appearance, "ToolTip", str(properties.get("ToolTip", node.get_meta("ToolTip", ""))), ItemSettings.commit.bind(_studio, node, "ToolTip"))
	_string_row(appearance, "TextureId", str(properties.get("TextureId", "")), _on_meta_string_changed.bind(node, "TextureId"))

	var behavior := _add_section(container, "Behavior")
	_bool_row(behavior, "CanBeDropped", bool(properties.get("CanBeDropped", true)), ItemSettings.commit.bind(_studio, node, "CanBeDropped"))
	_bool_row(behavior, "Enabled", bool(properties.get("Enabled", true)), ItemSettings.commit.bind(_studio, node, "Enabled"))
	_bool_row(behavior, "ManualActivationOnly", bool(properties.get("ManualActivationOnly", false)), ItemSettings.commit.bind(_studio, node, "ManualActivationOnly"))
	_bool_row(behavior, "RequiresHandle", bool(properties.get("RequiresHandle", true)), ItemSettings.commit.bind(_studio, node, "RequiresHandle"))

	preload("res://addons/roblox_studio/studio_tool_activation_clip.gd").build(self, behavior, node)

	var grip := _add_section(container, "Grip")
	_vec3_row(grip, "GripPos", _property_vector3(properties.get("GripPos", Vector3.ZERO)), 0.05, -100.0, 100.0, _on_meta_vector_changed.bind(node, "GripPos"))
	_vec3_row(grip, "GripForward", _property_vector3(properties.get("GripForward", Vector3(0.0, 0.0, -1.0))), 0.05, -1.0, 1.0, _on_meta_vector_changed.bind(node, "GripForward"))
	_vec3_row(grip, "GripRight", _property_vector3(properties.get("GripRight", Vector3(1.0, 0.0, 0.0))), 0.05, -1.0, 1.0, _on_meta_vector_changed.bind(node, "GripRight"))
	_vec3_row(grip, "GripUp", _property_vector3(properties.get("GripUp", Vector3(0.0, 1.0, 0.0))), 0.05, -1.0, 1.0, _on_meta_vector_changed.bind(node, "GripUp"))


func _build_service_properties(container: VBoxContainer, node: Node, roblox_class: String) -> void:
	_build_common_data(container,node,true)
	if roblox_class == "StarterGui":
		preload("res://addons/roblox_studio/studio_screen_orientation.gd").build(self, container.get_child(-1) as VBoxContainer, node)
		var behavior := _add_section(container, "Behavior")
		var settings := preload("res://addons/roblox_studio/studio_gui_design.gd").starter_properties(node)
		_bool_row(behavior, "ShowDevelopmentGui", bool(settings.ShowDevelopmentGui), _on_development_gui_changed)
		_bool_row(behavior, "ResetPlayerGuiOnSpawn", bool(settings.ResetPlayerGuiOnSpawn), _on_starter_reset_changed.bind(node))
		return
	if roblox_class == "Players":
		preload("res://addons/roblox_studio/studio_players_settings.gd").build(self, container, node)
		return
	if roblox_class == "StarterPlayer":
		preload("res://addons/roblox_studio/studio_starter_movement.gd").build(self, container, node)
		return
	if roblox_class != "Workspace": return
	if node is Node3D: preload("res://addons/roblox_studio/studio_workspace_physics.gd").build(self, container, node)
	var props: Dictionary = node.get_meta("roblox_properties", {})
	var streaming := _add_section(container, "Streaming")
	_bool_row(streaming, "StreamingEnabled", bool(props.get("StreamingEnabled", false)), _on_meta_bool_changed.bind(node, "StreamingEnabled"))
	_spinbox_row(streaming, "StreamingMinRadius", float(props.get("StreamingMinRadius", 64)), 1.0, 1.0, 8192.0, _on_meta_number_changed.bind(node, "StreamingMinRadius"))
	_spinbox_row(streaming, "StreamingTargetRadius", float(props.get("StreamingTargetRadius", 1024)), 1.0, 1.0, 8192.0, _on_meta_number_changed.bind(node, "StreamingTargetRadius"))
	var modes := ["Default", "LowMemory", "Opportunistic"]
	var mode: Variant = props.get("StreamOutBehavior", 0)
	var value := _streaming_enum_label(mode, modes)
	_option_row(streaming, "StreamOutBehavior", modes, value, _on_meta_string_changed.bind(node, "StreamOutBehavior"))
	_streaming_note(streaming, "Opt in for large multiplayer places. Client scripts must tolerate objects outside the loaded region: use WaitForChild / check for nil and test teleports. Use Atomic for linked models and Persistent for required global models. Server state and collision-critical assets still load in full. Opportunistic streams out distant objects; LowMemory eviction is not implemented yet.")

static func _streaming_enum_label(value: Variant, choices: Array) -> String:
	if value is int or value is float:
		var numeric := float(value)
		if is_finite(numeric) and numeric == floorf(numeric) and numeric >= 0 and numeric < choices.size(): return str(choices[int(numeric)])
	if value is String or value is StringName:
		var name_ := str(value).get_slice(".", str(value).count("."))
		if name_ in choices: return name_
	return str(choices[0])

func _streaming_note(parent: VBoxContainer, message: String) -> void:
	var note := Label.new()
	note.text = message
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 10)
	note.add_theme_color_override("font_color", Color("#5C6570"))
	note.tooltip_text = message
	parent.add_child(note)

func _on_development_gui_changed(value: bool) -> void:
	if is_instance_valid(_studio) and _studio.studio_gui_preview_enabled != value and not _studio._is_studio_editing_locked():
		_studio._on_studio_menu_action(309, "View")

func _on_starter_reset_changed(value: bool, node: Node) -> void:
	preload("res://addons/roblox_studio/studio_gui_history.gd").edit(_studio, node, {"ResetPlayerGuiOnSpawn": value}, "Edit ResetPlayerGuiOnSpawn")

func _build_common_data(container: VBoxContainer, node: Node, service: bool = false) -> void:
	var data := _add_section(container,"Data")
	var props: Dictionary=node.get_meta("roblox_properties",{})
	_bool_row(data,"Archivable",bool(node.get_meta("Archivable",props.get("Archivable",true))),_on_common_scalar_changed.bind(node,"Archivable"))
	_string_row(data,"ClassName",str(node.get_meta(ROBLOX_CLASS_META,_infer_class(node))),Callable())
	_string_row(data,"Name",InstanceTree.name_of(node),Callable() if service else _on_common_scalar_changed.bind(node,"Name"))
	var parent := InstanceTree.parent(node)
	_string_row(data,"Parent",InstanceTree.name_of(parent) if parent!=null else "",Callable())
	var unique_id: Variant=props.get("UniqueId",null)
	if unique_id is Dictionary: unique_id=unique_id.get("hex",null)
	if unique_id is String and unique_id.length()==32 and unique_id.is_valid_hex_number(false):
		_string_row(data,"UniqueId",unique_id,Callable())

func _on_common_scalar_changed(value: Variant, node: Node, key: String) -> void:
	if not is_instance_valid(_studio) or _studio.editor_selection.get_nodes()!=[node]: return
	preload("res://addons/roblox_studio/studio_property_commands.gd").edit(_studio,[node],key,value)


func _build_humanoid_properties(container: VBoxContainer, node: Node) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_string_row(data, "RigType", str(properties.get("RigType", "R6")), Callable())
	var behavior := _add_section(container, "Behavior")
	_spinbox_row(behavior, "WalkSpeed", float(properties.get("WalkSpeed", 16.0)), 0.5, 0.0, 100.0, _on_meta_number_changed.bind(node, "WalkSpeed"))
	_spinbox_row(behavior, "JumpPower", float(properties.get("JumpPower", 50.0)), 0.5, 0.0, 200.0, _on_meta_number_changed.bind(node, "JumpPower"))
	_spinbox_row(behavior, "HipHeight", float(properties.get("HipHeight", 2.0)), 0.1, 0.0, 20.0, _on_meta_number_changed.bind(node, "HipHeight"))
	_bool_row(behavior, "AutoRotate", bool(properties.get("AutoRotate", true)), _on_meta_bool_changed.bind(node, "AutoRotate"))
	var health := _add_section(container, "Health")
	_spinbox_row(health, "Health", float(properties.get("Health", 100.0)), 1.0, 0.0, 10000.0, _on_meta_number_changed.bind(node, "Health"))
	_spinbox_row(health, "MaxHealth", float(properties.get("MaxHealth", 100.0)), 1.0, 1.0, 10000.0, _on_meta_number_changed.bind(node, "MaxHealth"))


func _build_body_colors_properties(container: VBoxContainer, node: Node) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_string_row(data, "ClassName", "BodyColors", Callable())
	var appearance := _add_section(container, "Appearance")
	var mappings := [
		["HeadColor3", "Head"],
		["TorsoColor3", "Torso"],
		["LeftArmColor3", "Left Arm"],
		["RightArmColor3", "Right Arm"],
		["LeftLegColor3", "Left Leg"],
		["RightLegColor3", "Right Leg"],
	]
	for mapping in mappings:
		var property_name := str(mapping[0])
		var part_name := str(mapping[1])
		_color_row(appearance, property_name, _property_color(properties.get(property_name, Color.WHITE)), _on_body_color_changed.bind(node, property_name, part_name))


func _build_animator_properties(container: VBoxContainer, node: Node, roblox_class: String) -> void:
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_string_row(data, "ClassName", roblox_class, Callable())
	_string_row(data, "Parent", str(node.get_parent().name) if node.get_parent() != null else "", Callable())
	if roblox_class == "Animator":
		var playback := _add_section(container, "Playback")
		var tracks: Array = LuaScriptEngine.BobuxInstance.wrap(node).GetPlayingAnimationTracks()
		_string_row(playback, "Playing Tracks", str(tracks.size()), Callable())

func _build_animation_clip_properties(container: VBoxContainer, node: Node, class_name_: String) -> void:
	var data := _add_section(container, "Data")
	const Clip = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	match class_name_:
		"Animation":
			var id := str(Clip.property_value(node, "AnimationId"))
			_string_row(data, "AnimationId", id, _on_meta_string_changed.bind(node, "AnimationId"))
			var model: Node = _studio.get("data_model")
			var assets := OptionButton.new()
			assets.add_item("None")
			for sequence in model.find_all_of_class("KeyframeSequence"):
				var content: String = Clip.PLACE_CLIP_PREFIX + model._ensure_node_ref(sequence)
				assets.add_item(InstanceTree.full_name(sequence))
				var index := assets.item_count - 1
				assets.set_item_metadata(index, content)
				if content == id:
					assets.select(index)
			assets.item_selected.connect(func(index: int):
				_on_meta_string_changed(str(assets.get_item_metadata(index)) if index > 0 else "", node, "AnimationId")
				_studio.call_deferred("_show_properties_for_node", node))
			_row(data, "KeyframeSequence", assets)
			preload("res://addons/roblox_studio/studio_local_walk.gd").build(self, data, node)
			preload("res://addons/roblox_studio/studio_r15_npc_play_preview.gd").build(self, data, node)
		"KeyframeSequence":
			_bool_row(data, "Loop", Clip.property_value(node, "Loop"), _on_meta_bool_changed.bind(node, "Loop"))
			_animation_enum_row(data, node, "Priority")
		"Keyframe":
			_spinbox_row(data, "Time", Clip.property_value(node, "Time"), 0.001, 0, 32768, _on_meta_number_changed.bind(node, "Time"))
		"KeyframeMarker":
			_string_row(data, "Value", Clip.property_value(node, "Value"), _on_meta_string_changed.bind(node, "Value"))
		"Pose":
			var frame: Transform3D = LuaScriptEngine.BobuxInstance.wrap(node)._get(&"CFrame").transform
			_vec3_row(data, "CFrame.Position", frame.origin, 0.01, -32768, 32768, _animation_pose_changed.bind(node, false))
			_vec3_row(data, "CFrame.Orientation", frame.basis.get_euler() * (180.0 / PI), 0.1, -360, 360, _animation_pose_changed.bind(node, true))
			_spinbox_row(data, "Weight", Clip.property_value(node, "Weight"), 0.01, 0, 1, _on_meta_number_changed.bind(node, "Weight"))
			_animation_enum_row(data, node, "EasingStyle")
			_animation_enum_row(data, node, "EasingDirection")

func _animation_enum_row(data: VBoxContainer, node: Node, key: String) -> void:
	const Clip = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
	var choices: Array = Clip.Enums.DEFINITIONS[Clip.ENUM_PROPERTIES[key]]
	var names: Array = []
	var current := ""
	var raw: Variant = Clip.property_value(node, key)
	for choice in choices:
		names.append(choice[0])
		if (raw is String and choice[0] == raw) or ((raw is int or raw is float) and choice[1] == raw):
			current = choice[0]
	_option_row(data, key, names, current, func(value: String):
		if LuaScriptEngine.BobuxInstance.wrap(node)._set(StringName(key), value):
			_commit_property_change())

func _animation_pose_changed(value: Vector3, node: Node, orientation: bool) -> void:
	var wrapper: Variant = LuaScriptEngine.BobuxInstance.wrap(node)
	var frame: Transform3D = wrapper._get(&"CFrame").transform
	if orientation:
		frame.basis = Basis.from_euler(value * (PI / 180.0))
	else:
		frame.origin = value
	if wrapper._set(&"CFrame", LuaScriptEngine.BobuxCFrame.new(frame)):
		_commit_property_change()


func _build_attachment_properties(container: VBoxContainer, node: Node) -> void:
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	if node is Node3D:
		var transform := _add_section(container, "Transform")
		if preload("res://addons/roblox_studio/studio_attachment_properties.gd").build(self, _studio, transform, node): return
		_vec3_row(transform, "Position", (node as Node3D).position, 0.05, -10000, 10000, _on_node_position_changed.bind(node as Node3D))
		_vec3_row(transform, "Orientation", (node as Node3D).rotation_degrees, 1.0, -360, 360, _on_node_rotation_changed.bind(node as Node3D))


func _build_constraint_properties(container: VBoxContainer, node: Node, roblox_class: String) -> void:
	var data := _add_section(container, "Data")
	_string_row(data, "ClassName", roblox_class, Callable())
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_string_row(data, "Part0", str(node.get_meta("Part0", "")), Callable())
	_string_row(data, "Part1", str(node.get_meta("Part1", "")), Callable())
	var behavior := _add_section(container, "Behavior")
	_bool_row(behavior, "Enabled", bool(node.get_meta("Enabled", true)), _on_direct_meta_bool_changed.bind(node, "Enabled"))


func _build_terrain_properties(container: VBoxContainer, node: Node) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {})
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_string_row(data, "CellSize", str(properties.get("CellSize", 2.0)), Callable())
	_string_row(data, "VoxelCells", str((properties.get("Cells", []) as Array).size()), Callable())
	preload("res://addons/roblox_studio/terrain_water_properties.gd").build(self,container,node,_studio)


func _build_script_properties(container: VBoxContainer, node: Node) -> void:
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_option_row(data, "ClassName", SCRIPT_TYPES, str(node.get_meta("script_type", "Script")), _on_script_type_changed.bind(node))

	var src := _add_section(container, "Source")
	var source_label := Label.new()
	var source_text: String = str(node.get_meta("code", node.get_meta("lua_source", "")))
	source_label.text = "Source: %d chars" % source_text.length()
	source_label.add_theme_color_override("font_color", Color(0.6, 0.65, 0.72))
	src.add_child(source_label)
	var open_button := Button.new()
	open_button.text = "Open Script Editor"
	open_button.pressed.connect(_open_script_editor.bind(node))
	src.add_child(open_button)

	if node.get_meta("roblox_class","") == "ModuleScript": return
	var behavior := _add_section(container, "Behavior")
	preload("res://addons/roblox_studio/studio_script_enabled.gd").build(self, behavior, node, _on_script_enabled_changed.bind(node))
	preload("res://addons/roblox_studio/studio_script_context.gd").build(self, behavior, node)


func _build_light_properties(container: VBoxContainer, node: Node, roblox_class: String) -> void:
	var light := node as Light3D
	if light == null:
		_build_generic_properties(container, node)
		return
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	var appearance := _add_section(container, "Appearance")
	_row(appearance, "Color", make_color_value_button(light, light.light_color, _on_light_color_changed.bind(light)))
	_bool_row(appearance, "Enabled", light.visible, func(enabled: bool):
		_edit_light(light, "Enabled", light.visible, enabled))
	_spinbox_row(appearance, "Brightness", light.light_energy, 0.1, 0.0, 100000.0, _on_light_energy_changed.bind(light))
	if light is OmniLight3D or light is SpotLight3D:
		_spinbox_row(appearance, "Range", _light_range(light), 0.1, 0.0, 100000.0, func(distance: float):
			_edit_light(light, "Range", _light_range(light), distance))
	if roblox_class == "SpotLight" and light is SpotLight3D:
		_spinbox_row(appearance, "Angle", light.spot_angle * 2.0, 1.0, 0.0, 180.0, _on_spot_angle_changed.bind(light))


func _build_sound_properties(container: VBoxContainer, node: Node) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_string_row(data, "SoundId", str(properties.get("SoundId", node.get_meta("SoundId", ""))), _on_sound_id_changed.bind(node))
	preload("res://addons/roblox_studio/studio_sound_properties.gd").build(self, container, node)


# Both surface enums store their numeric index. Generic string options send
# the caption instead, which cannot be compared to the committed integer.
func _face_option_row(parent: VBoxContainer, key: String, current: int, commit: Callable, mixed := false) -> void:
	var labels: Array = FaceTexture.FACE_NAMES if key == "Face" else FaceTexture.RESAMPLE_MODES
	var menu := OptionButton.new()
	for caption in labels:
		menu.add_item(caption)
	menu.select(-1 if mixed else current)
	menu.item_selected.connect(commit)
	_row(parent, key, menu)


func _build_decal_properties(container: VBoxContainer, node: Node, roblox_class: String) -> void:
	if node.has_method("face_property"):
		var commands:=preload("res://addons/roblox_studio/studio_property_commands.gd")
		var commit:=func(value:Variant,key:String):
			if _studio.editor_selection.get_nodes()==[node] and commands.edit(_studio,[node],key,value):
				if node.has_face_property(key) and node.face_property(key)!=value:
					_studio.call_deferred("_on_properties_filter_changed",_studio.properties_filter_edit.text)
		var appearance:=_add_section(container,"Appearance")
		_color_row(appearance,"Color3",node.face_property("Color3"),_on_meta_color_changed.bind(node,"Color3"))
		_string_row(appearance,"Texture",str(node.face_property("Texture")),commit.bind("Texture"))
		if node.has_face_property("ResampleMode"):
			_face_option_row(appearance, "ResampleMode", int(node.face_property("ResampleMode")), commit.bind("ResampleMode"))
		_spinbox_row(appearance,"Transparency",float(node.face_property("Transparency")),.01,-1000000,1000000,commit.bind("Transparency"))
		_spinbox_row(appearance,"ZIndex",float(node.face_property("ZIndex")),1,-2147483648,2147483647,commit.bind("ZIndex"))
		var data:=_add_section(container,"Data")
		_bool_row(data,"Archivable",bool(node.get_meta("Archivable",true)),commit.bind("Archivable"))
		_string_row(data,"ClassName",roblox_class,Callable())
		_face_option_row(data, "Face", int(node.face_property("Face")), commit.bind("Face"))
		_string_row(data,"Name",InstanceTree.name_of(node),commit.bind("Name"))
		_string_row(data,"Parent",InstanceTree.name_of(node.get_parent()) if node.get_parent()!=null else "",Callable())
		if roblox_class=="Texture":
			var tiling:=_add_section(container,"Tiling")
			for key in ["OffsetStudsU","OffsetStudsV","StudsPerTileU","StudsPerTileV"]:
				_spinbox_row(tiling,key,float(node.face_property(key)),.1,-1000000,1000000,commit.bind(key))
		return
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_string_row(data, "ClassName", roblox_class, Callable())
	var appearance := _add_section(container, "Appearance")
	_string_row(appearance, "Texture", str(properties.get("Texture", node.get_meta("Texture", ""))), _on_meta_string_changed.bind(node, "Texture"))
	_slider_row(appearance, "Transparency", float(properties.get("Transparency", node.get_meta("Transparency", 0.0))), 0.0, 1.0, 0.05, _on_meta_number_changed.bind(node, "Transparency"))
	_color_row(appearance, "Color3", _property_color(properties.get("Color3", Color.WHITE)), _on_meta_color_changed.bind(node, "Color3"))


func _build_value_properties(container: VBoxContainer, node: Node, roblox_class: String) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	var value: Variant = properties.get("Value", node.get_meta("Value", _default_value_for_class(roblox_class)))
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	_string_row(data, "ClassName", roblox_class, Callable())
	match roblox_class:
		"BoolValue":
			_bool_row(data, "Value", bool(value), _on_meta_bool_changed.bind(node, "Value"))
		"IntValue", "NumberValue":
			_spinbox_row(data, "Value", float(value), 1.0 if roblox_class == "IntValue" else 0.1, -1000000000.0, 1000000000.0, _on_meta_number_changed.bind(node, "Value"))
		"Vector3Value":
			_vec3_row(data, "Value", _property_vector3(value), 0.1, -1000000.0, 1000000.0, _on_meta_vector_changed.bind(node, "Value"))
		"Color3Value", "BrickColorValue":
			_color_row(data, "Value", _property_color(value), _on_meta_color_changed.bind(node, "Value"))
		_:
			_string_row(data, "Value", str(value), _on_meta_string_changed.bind(node, "Value"))


func _default_value_for_class(roblox_class: String) -> Variant:
	match roblox_class:
		"BoolValue":
			return false
		"IntValue", "NumberValue":
			return 0
		"Vector3Value":
			return Vector3.ZERO
		"Color3Value", "BrickColorValue":
			return Color.WHITE
		_:
			return ""


func _build_gui_properties(container: VBoxContainer, node: Node, roblox_class: String) -> void:
	preload("res://addons/roblox_studio/studio_gui_properties.gd").build(self, container, node, roblox_class)

func _on_gui_clipping_changed(value: bool, node: Control) -> void:
	_update_control_manifest_properties(node, {"ClipsDescendants": value})

func _build_page_layout_properties(container: VBoxContainer, layout: Node) -> void:
	var appearance := _add_section(container, "Appearance")
	var page_api := preload("res://addons/roblox_runtime/roblox_page_layout.gd")
	for key in page_api.ENUM_KEYS:
		var choices: Array = page_api.ENUM_NAMESPACE.DEFINITIONS[key]
		var names: Array = []
		var selected := ""
		for choice in choices:
			names.append(choice[0])
			if choice[1] == layout.get_property_value(key):
				selected = choice[0]
		_option_row(appearance, key, names, selected, _change_gui_component_property.bind(layout, key))
	var padding: Variant = layout.get_property_value("Padding")
	_spinbox_row(appearance, "Padding.Scale", padding._data[0], .01, -10, 10, _change_page_padding.bind(layout, 0))
	_spinbox_row(appearance, "Padding.Offset", padding._data[1], 1, -32768, 32767, _change_page_padding.bind(layout, 1))
	_spinbox_row(appearance, "TweenTime", layout.get_property_value("TweenTime"), .01, .01, 60, _change_gui_component_property.bind(layout, "TweenTime"))
	for key in ["Animated", "Circular", "GamepadInputEnabled", "ScrollWheelInputEnabled", "TouchInputEnabled"]:
		_bool_row(appearance, key, layout.get_property_value(key), _change_gui_component_property.bind(layout, key))

func _change_gui_component_property(value: Variant, component: Node, key: String) -> void:
	if component.set_property_value(key, value):
		_commit_property_change()

func _change_page_padding(value: float, layout: Node, component: int) -> void:
	var padding: Variant = layout.get_property_value("Padding")
	var scale := value if component == 0 else float(padding._data[0])
	var offset := value if component == 1 else float(padding._data[1])
	var dimensions := preload("res://addons/roblox_runtime/roblox_dimensions.gd")
	_change_gui_component_property(dimensions.new_udim(scale, offset), layout, "Padding")

func _build_drag_detector_properties(container: VBoxContainer, detector: Node) -> void:
	var behavior := _add_section(container, "Behavior")
	var api := preload("res://addons/roblox_runtime/roblox_ui_drag_detector.gd")
	_bool_row(behavior, "Enabled", detector.property_value("Enabled"), _change_gui_component_property.bind(detector, "Enabled"))
	for key in ["DragStyle", "ResponseStyle", "BoundingBehavior", "DragSpace", "DragRelativity"]:
		var names: Array = []
		var selected := ""
		for choice in api.ENUM_NAMESPACE.DEFINITIONS[api.ENUMS[key]]:
			names.append(choice[0])
			if choice[1] == detector.property_value(key):
				selected = choice[0]
		_option_row(behavior, key, names, selected, _change_gui_component_property.bind(detector, key))
	for key in ["MinDragAngle", "MaxDragAngle"]:
		_spinbox_row(behavior, key, detector.property_value(key), 0.1, -36000, 36000, _change_gui_component_property.bind(detector, key))
	var model: Node = _studio.get("data_model")
	var candidates := model.find_children("*", "Control", true, false)
	var workspace: Node = model.get_service("Workspace")
	if workspace != null and not model.is_ancestor_of(workspace):
		candidates.append_array(workspace.find_children("*", "Control", true, false))
	for key in api.REFERENCES:
		_drag_reference_row(behavior, detector, key, candidates)

func _drag_reference_row(section: VBoxContainer, detector: Node, key: String, candidates: Array[Node]) -> void:
	var selector := OptionButton.new()
	selector.add_item("None")
	var current: Node = detector.reference_node(key)
	for candidate in candidates:
		if not candidate.has_meta("roblox_class") or candidate.get_meta("bobux_runtime_generated", false) or not detector.can_reference(key, candidate):
			continue
		selector.add_item(InstanceTree.full_name(candidate))
		var index := selector.item_count - 1
		selector.set_item_metadata(index, candidate.get_instance_id())
		if candidate == current:
			selector.select(index)
	selector.item_selected.connect(func(index: int):
		var candidate := instance_from_id(int(selector.get_item_metadata(index))) as Node if index > 0 else null
		if (index == 0 or is_instance_valid(candidate)) and detector.assign_reference(key, candidate):
			_commit_property_change())
	_row(section, key, selector)

func _build_viewport_frame_properties(appearance: VBoxContainer, viewport: Control) -> void:
	var api := preload("res://addons/roblox_runtime/roblox_viewport_frame.gd")
	var props: Dictionary = viewport.get_meta("roblox_properties", {})
	for key in ["Ambient", "LightColor", "ImageColor3"]:
		_color_row(appearance, key, api.property_value(props, key), _on_meta_color_changed.bind(viewport, key))
	_spinbox_row(appearance, "ImageTransparency", api.property_value(props, "ImageTransparency"), 0.01, 0.0, 1.0, _on_meta_number_changed.bind(viewport, "ImageTransparency"))
	_vec3_row(appearance, "LightDirection", api.property_value(props, "LightDirection"), 0.01, -1000.0, 1000.0, _on_meta_vector_changed.bind(viewport, "LightDirection"))
	var cameras := OptionButton.new()
	cameras.add_item("None")
	var data_model: Node = _studio.get("data_model")
	var current: Variant = props.get("CurrentCamera")
	for camera in viewport.find_children("*", "Camera3D", true, false):
		var ref: String = data_model._ensure_node_ref(camera)
		cameras.add_item(InstanceTree.name_of(camera))
		cameras.set_item_metadata(cameras.item_count - 1, ref)
		if str(current) == ref:
			cameras.select(cameras.item_count - 1)
	cameras.item_selected.connect(func(index: int):
		var values: Dictionary = viewport.get_meta("roblox_properties", {}).duplicate(false)
		if index == 0:
			values.erase("CurrentCamera")
		else:
			values["CurrentCamera"] = cameras.get_item_metadata(index)
		viewport.set_meta("roblox_properties", values)
		_commit_property_change())
	_row(appearance, "CurrentCamera", cameras)


func _build_camera_properties(container: VBoxContainer, node: Node) -> void:
	var cam := node as Camera3D
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	if cam != null:
		preload("res://addons/roblox_studio/studio_camera_origin.gd").build(self, container, cam)
		var section := "Camera" if is_instance_valid(_studio) and cam.get_meta("roblox_class","") == "Camera" and cam.get_parent() == _studio.placement_parent else "Appearance"
		var appearance := _add_section(container, section)
		preload("res://addons/roblox_studio/studio_camera_fov.gd").build(self, appearance, cam)


func _build_passthrough_properties(container: VBoxContainer, node: Node, roblox_class: String) -> void:
	var data := _add_section(container, "Data")
	_string_row(data, "Name", InstanceTree.name_of(node), _on_node_name_changed.bind(node))
	var note := Label.new()
	note.text = "%s: fires across the client/server boundary. Use Connect to subscribe." % roblox_class
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Color(0.6, 0.65, 0.72))
	data.add_child(note)


func _build_instance_metadata_sections(container: VBoxContainer, node: Node) -> void:
	var tags_section := _add_section(container, "Tags")
	var attributes_section := _add_section(container, "Attributes")
	preload("res://addons/roblox_studio/studio_metadata_editor.gd").new(self).build(tags_section, attributes_section, node)


func _replace_nul_codepoints(value: String, replacement: String) -> String:
	var result := ""
	for index in range(value.length()):
		var codepoint := value.unicode_at(index)
		result += replacement if codepoint == 0 else String.chr(codepoint)
	return result


func _get_node_tags(node: Node) -> Array[String]:
	var raw: Variant = node.get_meta("roblox_tags") if node.has_meta("roblox_tags") else null
	if raw == null:
		var properties: Dictionary = node.get_meta("roblox_properties", {})
		raw = properties.get("Tags", [])
	var result: Array[String] = []
	if raw is Array:
		for value in raw as Array:
			var tag := str(value).strip_edges()
			if not tag.is_empty() and not result.has(tag):
				result.append(tag)
	elif raw is String:
		# Older V1 imports compacted even empty Tags into an opaque hash.
		# Length zero is recoverable; this string was never an authored tag.
		if raw.begins_with("__bobux_blob__:Tags:0:"): return result
		var normalized := _replace_nul_codepoints(str(raw), ",")
		for value in normalized.split(",", false):
			var tag := str(value).strip_edges()
			if not tag.is_empty() and not result.has(tag):
				result.append(tag)
	return result


func _get_node_attributes(node: Node) -> Dictionary:
	var properties: Dictionary = node.get_meta("roblox_properties", {})
	var attributes: Dictionary = {}
	if properties.get("Attributes") is Dictionary:
		attributes = (properties.Attributes as Dictionary).duplicate(true)
	elif node.get_meta("roblox_attributes", {}) is Dictionary:
		attributes = (node.get_meta("roblox_attributes", {}) as Dictionary).duplicate(true)
	for key in node.get_meta_list():
		if str(key).begins_with("attribute_"): attributes[str(key).trim_prefix("attribute_")] = node.get_meta(key)
	return attributes


func _on_tags_changed(value: String, node: Node) -> void:
	var tags: Array[String] = []
	for raw_tag in value.split(",", false):
		var tag := str(raw_tag).strip_edges()
		if not tag.is_empty() and not tags.has(tag):
			tags.append(tag)
	_set_node_tags(node, tags)

func _set_node_tags(node: Node, tags: Array) -> void:
	var before := preload("res://addons/roblox_studio/studio_metadata_history.gd").capture(node)
	node.set_meta("roblox_tags", tags)
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties["Tags"] = tags.duplicate()
	node.set_meta("roblox_properties", properties)
	_commit_metadata_change(node, before, "Edit Tags")
	# Chip/picker commits are discrete. Undo and Redo already rebuild in metadata history.
	if before.tags == tags or not is_instance_valid(_studio) or _studio.is_restoring_history: return
	if _studio.roblox_data_model_ready and _studio.explorer_filter_text.to_lower().begins_with("tag:"):
		_studio._refresh_explorer()

func _rename_node_attribute(node: Node, old_name: String, new_name: String) -> void:
	var before := preload("res://addons/roblox_studio/studio_metadata_history.gd").capture(node)
	var attributes := _get_node_attributes(node)
	if not attributes.has(old_name) or attributes.has(new_name): return
	var value: Variant = attributes[old_name]
	attributes.erase(old_name)
	attributes[new_name] = value
	if node.has_meta("attribute_" + old_name): node.remove_meta("attribute_" + old_name)
	preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").mirror_value(node,new_name,value)
	node.set_meta("roblox_attributes", attributes)
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties["Attributes"] = attributes.duplicate(true)
	node.set_meta("roblox_properties", properties)
	_commit_metadata_change(node, before, "Rename Attribute")


func _set_node_attribute(node: Node, key: String, value: Variant) -> void:
	var before := preload("res://addons/roblox_studio/studio_metadata_history.gd").capture(node)
	preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").mirror_value(node,key,value)
	var attributes := _get_node_attributes(node)
	attributes[key] = value
	node.set_meta("roblox_attributes", attributes)
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties["Attributes"] = attributes.duplicate(true)
	node.set_meta("roblox_properties", properties)
	_commit_metadata_change(node, before, "Edit Attribute")


func _remove_node_attribute(node: Node, key: String) -> void:
	var before := preload("res://addons/roblox_studio/studio_metadata_history.gd").capture(node)
	if node.has_meta("attribute_" + key): node.remove_meta("attribute_" + key)
	var attributes := _get_node_attributes(node)
	attributes.erase(key)
	node.set_meta("roblox_attributes", attributes)
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties["Attributes"] = attributes.duplicate(true)
	node.set_meta("roblox_properties", properties)
	_commit_metadata_change(node, before, "Delete Attribute")

func _commit_metadata_change(node: Node, before: Dictionary, label_: String) -> void:
	if is_instance_valid(_studio): preload("res://addons/roblox_studio/studio_metadata_history.gd").record(_studio, node, before, label_)


func _parse_attribute_value(text_value: String) -> Variant:
	var value := text_value.strip_edges()
	var lowered := value.to_lower()
	if lowered == "true":
		return true
	if lowered == "false":
		return false
	if value.is_valid_int():
		return value.to_int()
	if value.is_valid_float():
		return value.to_float()
	if (value.begins_with("[") and value.ends_with("]")) or (value.begins_with("{") and value.ends_with("}")):
		var parsed: Variant = JSON.parse_string(value)
		if parsed != null:
			return parsed
	return value


func _attribute_value_text(value: Variant) -> String:
	if preload("res://addons/roblox_runtime/roblox_lua_string.gd").is_value(value):
		return preload("res://addons/roblox_runtime/roblox_lua_string.gd").property_text(value)
	if value is Dictionary or value is Array:
		return JSON.stringify(value)
	return str(value)


func _refresh_property_editor(node: Node) -> void:
	if _studio != null and _studio.has_method("_show_properties_for_node"):
		_studio.call_deferred("_show_properties_for_node", node)


func _build_generic_properties(container: VBoxContainer, node: Node) -> void:
	_build_common_data(container,node)


func _infer_class(node: Node) -> String:
	if node.is_in_group("studio_parts"):
		return "Part"
	if node.is_in_group("bobux_scripts"):
		return str(node.get_meta("script_type", "Script"))
	if node is MeshInstance3D:
		return "Part"
	if node is Camera3D:
		return "Camera"
	if node is Light3D:
		return "Light"
	if node is AudioStreamPlayer3D:
		return "Sound"
	if node is Control:
		return "GuiObject"
	return "Instance"


# ── Change handlers (route back through studio callbacks) ───────────────────

func _refresh_after_block(part: MeshInstance3D) -> void:
	if _studio == null:
		return
	if _studio.has_method("_update_block_collision"):
		_studio._update_block_collision(part)
	if _studio.has_method("_refresh_explorer"):
		_studio._refresh_explorer()
	if _studio.has_method("_update_selection_status"):
		_studio._update_selection_status()
	if _studio.has_method("_commit_editor_history"):
		_studio._commit_editor_history("Edit Property")


func _on_meta_number_changed(value: float, node: Node, key: String) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties[key] = value
	node.set_meta("roblox_properties", properties)
	node.set_meta(key, value)
	_commit_property_change()


func _on_meta_bool_changed(value: bool, node: Node, key: String) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties[key] = value
	node.set_meta("roblox_properties", properties)
	node.set_meta(key, value)
	_commit_property_change()


func _on_meta_string_changed(value: String, node: Node, key: String) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties[key] = value
	node.set_meta("roblox_properties", properties)
	node.set_meta(key, value)
	_commit_property_change()


func _on_meta_vector_changed(value: Vector3, node: Node, key: String) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties[key] = [value.x, value.y, value.z]
	node.set_meta("roblox_properties", properties)
	node.set_meta(key, value)
	_commit_property_change()


func _on_meta_color_changed(value: Color, node: Node, key: String) -> void:
	if node.has_method("has_face_property") and node.has_face_property(key):
		_studio.get_node("/root/LuaScriptEngine").BobuxInstance.wrap(node).SetProperty(key,value)
		_commit_property_change()
		return
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties[key] = [value.r, value.g, value.b]
	node.set_meta("roblox_properties", properties)
	node.set_meta(key, value)
	_commit_property_change()


func _property_vector3(value: Variant) -> Vector3:
	if value is Vector3:
		return value as Vector3
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	if value is Dictionary:
		var data := value as Dictionary
		return Vector3(float(data.get("x", data.get("X", 0.0))), float(data.get("y", data.get("Y", 0.0))), float(data.get("z", data.get("Z", 0.0))))
	return Vector3.ZERO


func _property_color(value: Variant) -> Color:
	if value is Color:
		return value as Color
	if value is Array and (value as Array).size() >= 3:
		return Color(float(value[0]), float(value[1]), float(value[2]), float(value[3]) if (value as Array).size() >= 4 else 1.0)
	if value is Dictionary:
		var data := value as Dictionary
		return Color(
			float(data.get("r", data.get("R", data.get("x", 1.0)))),
			float(data.get("g", data.get("G", data.get("y", 1.0)))),
			float(data.get("b", data.get("B", data.get("z", 1.0)))),
			float(data.get("a", data.get("A", 1.0)))
		)
	if value is String and Color.html_is_valid(str(value)):
		return Color.from_string(str(value), Color.WHITE)
	return Color.WHITE


func _commit_property_change() -> void:
	if _studio != null and _studio.has_method("_commit_editor_history"):
		_studio.call("_commit_editor_history", "Edit Property")


func _on_direct_meta_bool_changed(value: bool, node: Node, key: String) -> void:
	node.set_meta(key, value)
	_commit_property_change()


func _on_body_color_changed(value: Color, body_colors: Node, property_name: String, part_name: String) -> void:
	if body_colors == null:
		return
	var character := body_colors.get_parent()
	if character == null:
		return
	var targets: Array = [[part_name]]
	if character.get_meta("roblox_properties", {}).get("BobuxRig", "") == "R15":
		targets = preload("res://addons/roblox_runtime/bobux_r6_geometry.gd").SEGMENTS.get(part_name, targets)
	for entry in targets:
		var part := character.get_node_or_null(entry[0]) as MeshInstance3D
		if part == null:
			continue
		part.set_meta("block_color", value)
		part.set_meta("bobux_color", Color(value.r, value.g, value.b, 1.0))
		if _studio != null and _studio.has_method("_rebuild_block_material"):
			_studio.call("_rebuild_block_material", part)
	# Commit once, after all pieces in this BodyColors channel were painted.
	_on_meta_color_changed(value, body_colors, property_name)


func _on_part_meta_bool_changed(value: bool, part: MeshInstance3D, key: String) -> void:
	if key == "Locked":
		_on_common_scalar_changed(value, part, key)
		return
	if part == null:
		return
	part.set_meta(key, value)
	_refresh_after_block(part)


func _on_part_meta_string_changed(value: String, part: MeshInstance3D, key: String) -> void:
	if part == null:
		return
	part.set_meta(key, value)
	_refresh_after_block(part)


func _set_instance_name(new_name: String, node: Node) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return false
	# Keep the runtime/Explorer public name and serialized editor name coherent
	# before Godot's renamed signal or editor history callbacks can observe it.
	node.set_meta("Name", new_name)
	node.set_meta("block_name", new_name)
	node.name = new_name
	return true


func _on_part_name_changed(new_name: String, part: MeshInstance3D) -> void:
	if not _set_instance_name(new_name, part):
		return
	_refresh_after_block(part)


func _on_part_class_changed(new_class: String, part: MeshInstance3D) -> void:
	if part == null:
		return
	part.set_meta(ROBLOX_CLASS_META, new_class)
	_refresh_after_block(part)


func _on_part_position_changed(pos: Vector3, part: MeshInstance3D) -> void:
	_on_common_scalar_changed(pos,part,"Position")


func _on_part_rotation_changed(rot_deg: Vector3, part: MeshInstance3D) -> void:
	_on_common_scalar_changed(rot_deg,part,"Orientation")


func _on_part_size_changed(size: Vector3, part: MeshInstance3D) -> void:
	_on_common_scalar_changed(size,part,"Size")


func _on_part_anchored_changed(value: bool, part: MeshInstance3D) -> void:
	_on_common_scalar_changed(value, part, "Anchored")


func _on_part_can_collide_changed(value: bool, part: MeshInstance3D) -> void:
	if part == null:
		return
	part.set_meta("can_collide", value)
	if _studio != null and _studio.has_method("_rebuild_block_helpers"):
		_studio._rebuild_block_helpers(part)
	_refresh_after_block(part)


func _on_part_color_changed(color: Color, part: MeshInstance3D) -> void:
	if part == null:
		return
	part.set_meta("block_color", color)
	part.set_meta("bobux_color", Color(color.r, color.g, color.b, 1.0))
	if _studio != null and _studio.has_method("_rebuild_block_material"):
		_studio._rebuild_block_material(part)
	_refresh_after_block(part)


func _on_part_cast_shadow_changed(value: bool, part: MeshInstance3D) -> void:
	if part == null:
		return
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if value else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_refresh_after_block(part)


func _on_part_material_changed(material_name: String, part: MeshInstance3D) -> void:
	if part == null:
		return
	part.set_meta("material_type", material_name)
	if _studio != null and _studio.has_method("_rebuild_block_material"):
		_studio._rebuild_block_material(part)
	_refresh_after_block(part)


func _on_part_transparency_changed(value: float, part: MeshInstance3D) -> void:
	if part == null:
		return
	part.set_meta("transparency", value)
	if _studio != null and _studio.has_method("_rebuild_block_material"):
		_studio._rebuild_block_material(part)
	_refresh_after_block(part)


func _on_part_reflectance_changed(value: float, part: MeshInstance3D) -> void:
	if part == null:
		return
	part.set_meta("Reflectance", value)
	if _studio != null and _studio.has_method("_rebuild_block_material"):
		_studio.call("_rebuild_block_material", part)
	_refresh_after_block(part)


func _on_part_shape_changed(shape: String, part: MeshInstance3D) -> void:
	if part == null:
		return
	var previous_material := str(part.get_meta("material_type", "Plastic"))
	part.set_meta("shape_type", shape)
	part.set_meta("is_spawn", shape == "Spawn")
	if shape == "Water":
		part.set_meta("material_type", "Water")
		part.set_meta("can_collide", false)
		part.set_meta("transparency", maxf(float(part.get_meta("transparency", 0.0)), 0.28))
		part.set_meta("bobux_color", Color(0.12, 0.55, 0.92, 0.72))
	elif previous_material.strip_edges().to_lower() == "water":
		part.set_meta("material_type", "Plastic")
		part.set_meta("can_collide", true)
		part.set_meta("transparency", 0.0)
	if _studio != null and _studio.has_method("_create_mesh_for_shape"):
		var replacement: Variant = _studio.call("_create_mesh_for_shape", shape)
		if replacement is Mesh:
			# Imported sizes may be baked into the mesh rather than the transform.
			var dimensions := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
			var scale_per_stud: float = _studio._get_workspace_stud_scale()
			var previous_size := dimensions.read(part, scale_per_stud)
			part.mesh = replacement as Mesh
			preload("res://addons/roblox_studio/studio_part_geometry.gd").set_shape(part, shape)
			dimensions.write(part, previous_size, scale_per_stud)
	if _studio != null and _studio.has_method("_rebuild_block_material"):
		_studio._rebuild_block_material(part)
	if _studio != null and _studio.has_method("_update_block_collision"):
		_studio.call("_update_block_collision", part)
	elif _studio != null and _studio.has_method("_rebuild_block_helpers"):
		_studio._rebuild_block_helpers(part)
	_refresh_after_block(part)


func _on_part_damage_enabled_changed(value: bool, part: MeshInstance3D) -> void:
	if part == null:
		return
	part.set_meta("deals_damage", value)
	_refresh_after_block(part)


func _on_part_damage_amount_changed(value: float, part: MeshInstance3D) -> void:
	if part == null:
		return
	part.set_meta("damage_amount", value)
	_refresh_after_block(part)


func _on_node_name_changed(new_name: String, node: Node) -> void:
	if not _set_instance_name(new_name, node):
		return
	if _studio != null and _studio.has_method("_refresh_explorer"):
		_studio._refresh_explorer()
	_commit_property_change()


func _on_node_position_changed(pos: Vector3, n3d: Node3D) -> void:
	if n3d == null:
		return
	n3d.position = pos
	_commit_property_change()


func _on_node_rotation_changed(rot: Vector3, n3d: Node3D) -> void:
	if n3d == null:
		return
	n3d.rotation_degrees = rot
	_commit_property_change()


func _on_model_primary_part_changed(value: String, node: Node) -> void:
	if node == null:
		return
	var primary_part_name := value.strip_edges()
	node.set_meta("PrimaryPart", primary_part_name)
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	properties["PrimaryPart"] = primary_part_name
	node.set_meta("roblox_properties", properties)
	_commit_property_change()


func _on_model_scale_changed(value: float, model: Node3D) -> void:
	if model == null:
		return
	if _studio != null and RigScale.owns(model):
		RigScale.resize(_studio, model, value)
		return
	var scale_value := maxf(value, 0.01)
	model.scale = Vector3.ONE * scale_value
	model.set_meta("ModelScale", scale_value)
	var properties: Dictionary = model.get_meta("roblox_properties", {}).duplicate(true)
	properties["Scale"] = scale_value
	model.set_meta("roblox_properties", properties)
	_commit_property_change()


func _on_model_world_pivot_changed(value: Vector3, model: Node3D) -> void:
	if model == null:
		return
	if model.is_inside_tree():
		model.global_position = value
	else:
		model.position = value
	var properties: Dictionary = model.get_meta("roblox_properties", {}).duplicate(true)
	properties["WorldPivot"] = [value.x, value.y, value.z]
	model.set_meta("roblox_properties", properties)
	_commit_property_change()


func _on_script_type_changed(new_type: String, node: Node) -> void:
	if node == null:
		return
	node.set_meta("script_type", new_type)
	node.set_meta(ROBLOX_CLASS_META, new_type)
	if _studio != null and _studio.has_method("_refresh_explorer"):
		_studio._refresh_explorer()
	_commit_property_change()


func _on_script_enabled_changed(value: bool, node: Node) -> void:
	preload("res://addons/roblox_studio/studio_script_enabled.gd").edit(_studio, node, value)


func _open_script_editor(node: Node) -> void:
	if node == null or _studio == null:
		return
	if _studio.has_method("_open_script_in_editor"):
		_studio.call("_open_script_in_editor", node)


func _on_sound_speed_changed(value: float, node: Node) -> void:
	_on_meta_number_changed(value, node, "PlaybackSpeed")
	if node.is_inside_tree():
		preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").configure(node)


func _on_sound_looped_changed(value: bool, node: Node) -> void:
	_on_meta_bool_changed(value, node, "Looped")
	if node.is_inside_tree():
		preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").configure(node)


func _on_sound_id_changed(value: String, node: Node) -> void:
	_on_meta_string_changed(value, node, "SoundId")
	if node.is_inside_tree():
		preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").configure(node)


func _on_sound_playing_changed(value: bool, node: Node) -> void:
	_on_meta_bool_changed(value, node, "Playing")
	if not node.is_inside_tree():
		return
	var sound_runtime := preload("res://addons/roblox_runtime/roblox_sound_runtime.gd")
	if value:
		sound_runtime.play(node)
	else:
		sound_runtime.stop(node)


func _on_light_color_changed(color: Color, light: Light3D) -> void:
	if not is_instance_valid(light): return
	var old := light.light_color
	_edit_light(light, "Color", [old.r, old.g, old.b], [color.r, color.g, color.b])


func _on_light_energy_changed(value: float, light: Light3D) -> void:
	if is_instance_valid(light) and is_finite(value):
		_edit_light(light, "Brightness", light.light_energy, maxf(0.0, value))


func _on_spot_angle_changed(value: float, light: SpotLight3D) -> void:
	if is_instance_valid(light) and is_finite(value):
		_edit_light(light, "Angle", light.spot_angle * 2.0, clampf(value, 0.0, 180.0))

func _light_range(light: Light3D) -> float:
	var distance: float = light.spot_range if light is SpotLight3D else light.omni_range
	return distance / maxf(0.0001, _studio._get_workspace_stud_scale())

func _edit_light(light: Light3D, key: String, previous: Variant, value: Variant) -> void:
	if not is_instance_valid(_studio) or _studio._is_studio_property_editing_locked() or _studio.is_restoring_history: return
	if light.is_queued_for_deletion() or not _studio.is_ancestor_of(light) or previous == value: return
	var change := {
		"target": weakref(light), "ref": _studio.data_model._ensure_node_ref(light), "key": key,
		"before": previous, "after": value
	}
	preload("res://addons/roblox_studio/studio_property_commands.gd")._write(_studio, light, key, value)
	if key == "Color": _studio._on_properties_filter_changed(_studio.properties_filter_edit.text)
	preload("res://addons/roblox_studio/studio_gui_history.gd").append(_studio, {
		"label": "Edit " + key, "property_edit": [change]
	})



# Compatibility callbacks for property panel extensions. Do not zero Scale
# when callers update the offset-only representation used by older builds.
func _on_control_visible_changed(value: bool, ctrl: Control) -> void:
	if not is_instance_valid(ctrl): return
	var key := "Enabled" if ctrl.get_meta("roblox_class", "") in ["ScreenGui", "SurfaceGui", "BillboardGui"] else "Visible"
	_update_control_manifest_properties(ctrl, {key: value})

func _on_control_position_changed(value: Vector3, ctrl: Control) -> void:
	_edit_gui_offset(ctrl, "Position", Vector2(value.x, value.y))

func _on_control_size_changed(value: Vector3, ctrl: Control) -> void:
	_edit_gui_offset(ctrl, "Size", Vector2(value.x, value.y))

func _edit_gui_offset(ctrl: Control, key: String, offset: Vector2) -> void:
	if not is_instance_valid(ctrl): return
	var v := preload("res://addons/roblox_studio/studio_gui_design.gd").dimension(ctrl, key)
	v.x.offset = offset.x
	v.y.offset = offset.y
	_update_control_manifest_properties(ctrl, {key: v})

func _on_control_z_index_changed(value: float, ctrl: Control) -> void:
	_update_control_manifest_properties(ctrl, {"ZIndex": roundi(value)})

func _on_control_text_changed(value: String, ctrl: Control) -> void:
	_update_control_manifest_properties(ctrl, {"Text": value})

func _update_control_manifest_properties(ctrl: Control, changes: Dictionary) -> void:
	preload("res://addons/roblox_studio/studio_gui_history.gd").edit(_studio, ctrl, changes, "Edit GUI")
