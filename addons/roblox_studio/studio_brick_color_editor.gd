extends PopupPanel
## Named BrickColor palette, shared by single and multi-selection Properties.
const Brick = preload("res://addons/roblox_runtime/roblox_brick_color.gd")
const Data = preload("res://addons/roblox_runtime/brick_color_reference.gd")
var host: Node
var targets: Array[WeakRef] = []
var originals: Array[Color] = []
var ribbon_mode:=false
var property_selected: Callable
func configure(studio: Node, nodes: Array, for_ribbon:bool=false, on_property_selected: Callable = Callable()) -> void:
	ribbon_mode=for_ribbon
	property_selected = on_property_selected
	name="StudioBrickColorPalette"
	host=studio
	theme=studio.theme
	for node in nodes:
		if node is MeshInstance3D:
			targets.append(weakref(node))
			originals.append(host._get_bobux_block_color(node,Color.WHITE))
	var panel := StyleBoxFlat.new()
	panel.bg_color=Color.WHITE
	panel.border_color=Color("#BABEC3")
	panel.set_border_width_all(1)
	panel.set_content_margin_all(6)
	add_theme_stylebox_override("panel",panel)
	if ribbon_mode:
		var canvas:=Control.new()
		canvas.custom_minimum_size=Vector2(364,386)
		add_child(canvas)
		var index:=0
		for row in 13:
			var count:=13-absi(row-6)
			for col in count:
				_add_hex(canvas,Data.PALETTE[index],Vector2((364-count*28)*.5+col*28,row*24))
				index+=1
		# The API's final palette entry remains directly selectable too.
		_add_hex(canvas,Data.PALETTE[index],Vector2(0,320))
		var caption:=Label.new()
		caption.text="Click object to apply color"
		caption.position=Vector2(0,358)
		canvas.add_child(caption)
		var toggle:=preload("res://addons/roblox_studio/studio_palette_switch.gd").new()
		toggle.name="ClickObjectToApplyColor"
		toggle.position=Vector2(318,356)
		toggle.size=Vector2(40,24)
		canvas.add_child(toggle)
		toggle.set_pressed_no_signal(host.current_editor_tool=="color")
		toggle.toggled.connect(func(active:bool):preload("res://addons/roblox_studio/studio_color_paint.gd").set_active(host,active))
		popup_hide.connect(queue_free)
		return
	var grid := GridContainer.new()
	grid.columns=16
	grid.add_theme_constant_override("h_separation",2)
	grid.add_theme_constant_override("v_separation",2)
	add_child(grid)
	for id in Data.PALETTE:
		var button := Button.new()
		button.name="BrickColor%d" % id
		button.custom_minimum_size=Vector2(20,20)
		button.tooltip_text=str(Data.ENTRIES[id][0])
		button.set_meta("brick_color_id",id)
		var swatch := StyleBoxFlat.new()
		swatch.bg_color=Brick.color(id)
		swatch.border_color=swatch.bg_color.darkened(.2)
		swatch.set_border_width_all(1)
		button.add_theme_stylebox_override("normal",swatch)
		var hover := swatch.duplicate() as StyleBoxFlat
		hover.border_color=Color("#2783D9")
		hover.set_border_width_all(2)
		button.add_theme_stylebox_override("hover",hover)
		button.add_theme_stylebox_override("pressed",hover)
		button.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
		button.pressed.connect(choose.bind(id))
		grid.add_child(button)
	popup_hide.connect(queue_free)

func _add_hex(canvas:Control,id:int,point:Vector2)->void:
	var button:=preload("res://addons/roblox_studio/studio_hex_color_button.gd").new()
	button.name="BrickColor%d"%id
	button.swatch=Brick.color(id)
	button.selected=button.swatch.is_equal_approx(host.current_color)
	button.tooltip_text=str(Data.ENTRIES[id][0])
	button.set_meta("brick_color_id",id)
	button.position=point
	button.size=Vector2(28,32)
	button.pressed.connect(choose.bind(id))
	canvas.add_child(button)

func choose(id: int) -> void:
	if not is_instance_valid(host) or host._is_studio_property_editing_locked() or not Data.ENTRIES.has(id): return
	if property_selected.is_valid():
		property_selected.call(id)
		hide()
		return
	if ribbon_mode:
		host.current_color=Brick.color(id)
		host._refresh_ribbon_color_swatch()
		hide()
		return
	var selected: Array=host.editor_selection.get_nodes()
	for ref in targets:
		var node: Node=ref.get_ref()
		if not is_instance_valid(node) or not selected.has(node): hide();return
	var color := Brick.color(id)
	for ref in targets:
		var node: Node=ref.get_ref()
		node.set_meta("bobux_color",color)
		node.set_meta("block_color",color)
		host._rebuild_block_material(node)
	preload("res://addons/roblox_studio/studio_color_history.gd").record(host,targets,originals,color)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	hide()
