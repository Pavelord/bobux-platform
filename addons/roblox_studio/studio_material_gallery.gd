extends PopupPanel
## Material picker uses the same real materials as authored Parts. One private
## viewport renders an atlas, rather than creating a World3D per visible card.
const Cache=preload("res://addons/rbxl_importer/material_cache.gd")
const CELL=96
const COLUMNS=8
var host:Node
var search:LineEdit
var grid:GridContainer
var scroll:ScrollContainer
var atlas:SubViewport
var atlas_ready:=false
var names:Array[String]=[]
var previews:Dictionary={}
var cards:Dictionary={}
var recent_filter:Button
var applied_filter:Button
var list_toggle:Button
var state:Dictionary

func configure(studio:Node)->void:
	host=studio
	name="StudioMaterialSelector"
	theme=host.theme
	state=host.studio_material_picker_state
	var panel:=StyleBoxFlat.new()
	panel.bg_color=Color("#F6F6F7")
	panel.border_color=Color("#BABEC3")
	panel.set_border_width_all(1)
	panel.set_content_margin_all(5)
	add_theme_stylebox_override("panel",panel)
	var column:=VBoxContainer.new()
	column.custom_minimum_size=Vector2(260,320)
	column.add_theme_constant_override("separation",6)
	add_child(column)
	var row:=HBoxContainer.new()
	column.add_child(row)
	search=LineEdit.new()
	search.name="SearchMaterials"
	search.placeholder_text="Search Materials"
	search.clear_button_enabled=true
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	search.text=str(state.get("query",""))
	row.add_child(search)
	list_toggle=Button.new()
	list_toggle.name="MaterialListView"
	list_toggle.toggle_mode=true
	list_toggle.set_pressed_no_signal(bool(state.get("list",false)))
	list_toggle.text="▦" if list_toggle.button_pressed else "☷"
	list_toggle.tooltip_text="Grid View" if list_toggle.button_pressed else "List View"
	row.add_child(list_toggle)
	var filters:=HBoxContainer.new()
	column.add_child(filters)
	recent_filter=_filter_button(filters,"Recents","recent")
	applied_filter=_filter_button(filters,"Applied","applied")
	scroll=ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(260,254)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	grid=GridContainer.new()
	grid.name="MaterialCards"
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",3)
	grid.add_theme_constant_override("v_separation",3)
	scroll.add_child(grid)
	for material_name in Cache.NAMED_MATERIAL_ENUMS:
		# Native picker excludes these terrain-only UI entries; the runtime enum
		# and programmatic Material property still support both values.
		if material_name not in ["Air","Water"]:names.append(material_name)
	names.sort()
	_build_preview_atlas()
	for index in names.size():_add_card(names[index],index)
	search.text_changed.connect(func(query:String):state.query=query;refresh())
	list_toggle.toggled.connect(func(enabled:bool):
		state.list=enabled
		list_toggle.text="▦" if enabled else "☷"
		list_toggle.tooltip_text="Grid View" if enabled else "List View"
		refresh())
	popup_hide.connect(queue_free)
	refresh()

func _filter_button(parent:Node,label_:String,key:String)->Button:
	var button:=Button.new()
	button.name="Material"+label_
	button.text=label_
	button.toggle_mode=true
	button.set_pressed_no_signal(bool(state.get(key,false)))
	button.toggled.connect(func(enabled:bool):state[key]=enabled;refresh())
	parent.add_child(button)
	return button

static func title_for(material_name:String)->String:
	var label_:=""
	for i in material_name.length():
		var character:=material_name.substr(i,1)
		if i>0 and character==character.to_upper() and character!=character.to_lower():label_+=" "
		label_+=character
	return label_

func _build_preview_atlas()->void:
	var rows:=ceili(float(names.size())/COLUMNS)
	atlas=SubViewport.new()
	atlas.name="MaterialPreviewAtlas"
	atlas.size=Vector2i(COLUMNS*CELL,rows*CELL)
	atlas.own_world_3d=true
	atlas.transparent_bg=true
	atlas.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(atlas)
	var camera:=Camera3D.new()
	atlas.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=rows*2.5
	camera.position=Vector3(0,0,20)
	var environment:=WorldEnvironment.new()
	atlas.add_child(environment)
	environment.environment=Environment.new()
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color.WHITE
	environment.environment.ambient_light_energy=.6
	var light:=DirectionalLight3D.new()
	atlas.add_child(light)
	light.rotation_degrees=Vector3(-35,-30,0)
	light.light_energy=1.3
	var sphere:=SphereMesh.new()
	sphere.radius=1
	sphere.height=2
	for index in names.size():
		var mesh:=MeshInstance3D.new()
		mesh.name="Preview"+names[index]
		mesh.mesh=sphere
		mesh.material_override=host.rbxl_material_cache.get_named_material(Color.WHITE,names[index])
		atlas.add_child(mesh)
		mesh.position=Vector3((index%COLUMNS-(COLUMNS-1)*.5)*2.5,((rows-1)*.5-index/COLUMNS)*2.5,0)
		previews[names[index]]=mesh
	RenderingServer.frame_post_draw.connect(_mark_atlas_ready,CONNECT_ONE_SHOT)

func _mark_atlas_ready()->void:
	atlas_ready=true

func _add_card(material_name:String,index:int)->void:
	var button:=Button.new()
	button.name="Material"+material_name
	button.tooltip_text=title_for(material_name)
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.pressed.connect(choose.bind(material_name))
	grid.add_child(button)
	var thumbnail:=TextureRect.new()
	thumbnail.name="Preview"
	thumbnail.mouse_filter=Control.MOUSE_FILTER_IGNORE
	thumbnail.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	thumbnail.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var region:=AtlasTexture.new()
	region.atlas=atlas.get_texture()
	region.region=Rect2(index%COLUMNS*CELL,index/COLUMNS*CELL,CELL,CELL)
	thumbnail.texture=region
	button.add_child(thumbnail)
	var label_:=Label.new()
	label_.name="Caption"
	label_.text=title_for(material_name)
	label_.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label_.add_theme_font_size_override("font_size",11)
	button.add_child(label_)
	button.mouse_entered.connect(func():if not list_toggle.button_pressed:label_.show())
	button.mouse_exited.connect(func():if not list_toggle.button_pressed:label_.hide())
	cards[material_name]=button

func visible_names()->Array[String]:
	var result:Array[String]=[]
	for material_name in names:
		if cards[material_name].visible:result.append(material_name)
	return result

func refresh()->void:
	if grid==null:return
	var applied:Array[String]=[]
	if bool(state.get("applied",false)):
		for part in host._get_editor_parts():
			var material_name:=str(part.get_meta("material_type","Plastic"))
			if not applied.has(material_name):applied.append(material_name)
	var query:=str(state.get("query","")).strip_edges().to_lower().replace(" ","")
	var is_list:=bool(state.get("list",false))
	grid.columns=1 if is_list else 3
	for material_name in names:
		var card:Button=cards[material_name]
		card.visible=(query.is_empty() or material_name.to_lower().contains(query)) and (not recent_filter.button_pressed or host.studio_material_recent.has(material_name)) and (not applied_filter.button_pressed or applied.has(material_name))
		card.custom_minimum_size=Vector2(244,40) if is_list else Vector2(80,80)
		var thumbnail:TextureRect=card.get_node("Preview")
		thumbnail.position=Vector2(3,3)
		thumbnail.size=Vector2(34,34) if is_list else Vector2(74,74)
		var label_:Label=card.get_node("Caption")
		label_.position=Vector2(43,11) if is_list else Vector2(4,58)
		label_.visible=is_list
		var style:=StyleBoxFlat.new()
		style.bg_color=Color.WHITE
		style.border_color=Color("#666CF2") if host.current_material_type==material_name else Color("#C0C2C5")
		style.set_border_width_all(1)
		style.set_corner_radius_all(5)
		card.add_theme_stylebox_override("normal",style)
	var scrollbar:=scroll.get_v_scroll_bar()
	if scrollbar!=null:scrollbar.value=0

func choose(material_name:String)->void:
	if not names.has(material_name) or host._is_studio_property_editing_locked():return
	if DisplayServer.get_name()!="headless" and atlas_ready:
		var picture:=atlas.get_texture().get_image()
		var index:=names.find(material_name)
		if picture!=null and not picture.is_empty():
			host.studio_material_thumbnails[material_name]=ImageTexture.create_from_image(picture.get_region(Rect2i(index%COLUMNS*CELL,index/COLUMNS*CELL,CELL,CELL)))
	host._apply_ribbon_material(material_name)
	hide()
