extends RefCounted
## Native Color brush addresses the hit BasePart, including Locked parts,
## without promoting it to Model or changing the current selection.
static func set_active(host:Node,active:bool)->void:
	if active and host._is_studio_property_editing_locked():return
	if active and host.studio_playtest_active and host.studio_test_mode!="Run":return
	host._set_shape("Select")
	if not active:return
	host.is_box_selecting=false
	host._clear_selection_box_visual()
	if host.is_gizmo_dragging:host._cancel_gizmo_drag()
	host.current_editor_tool="color"
	if is_instance_valid(host.viewport_container_node):host.viewport_container_node.mouse_default_cursor_shape=Control.CURSOR_CROSS
	if DisplayServer.get_name()!="headless":
		var picture:=Image.new()
		picture.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32"><g stroke="#fff" stroke-width="3" stroke-linejoin="round"><path d="M7 2v10M2 7h10M16 13l8-5 6 11-8 5zM17 12l-2-4 5-3 3 4M15 25c-4 5 3 7 3 2z" fill="#161616"/></g><g stroke="#161616" stroke-width="1.3" fill="none"><path d="M7 2v10M2 7h10M16 13l8-5 6 11-8 5zM17 12l-2-4 5-3 3 4"/></g></svg>')
		host.studio_color_paint_cursor=ImageTexture.create_from_image(picture)
		Input.set_custom_mouse_cursor(host.studio_color_paint_cursor,Input.CURSOR_CROSS,Vector2(7,7))
	host._refresh_toolbar_states()
	host._update_transform_gizmo()

static func reset_cursor(host:Node)->void:
	if is_instance_valid(host.viewport_container_node):host.viewport_container_node.mouse_default_cursor_shape=Control.CURSOR_ARROW
	if DisplayServer.get_name()!="headless":
		Input.set_custom_mouse_cursor(null,Input.CURSOR_CROSS)
		if host.studio_color_paint_cursor_inside:Input.set_custom_mouse_cursor(null,Input.CURSOR_ARROW)
	host.studio_color_paint_cursor_inside=false
	host.studio_color_paint_cursor=null

static func update_cursor(host:Node)->void:
	if DisplayServer.get_name()=="headless" or host.current_editor_tool!="color":return
	var hovered:Control=host.get_viewport().gui_get_hovered_control()
	var viewport:Control=host.viewport_container_node
	var inside:bool=is_instance_valid(hovered) and (hovered==viewport or viewport.is_ancestor_of(hovered))
	if inside==host.studio_color_paint_cursor_inside:return
	host.studio_color_paint_cursor_inside=inside
	# Embedded SubViewport can request Arrow even when its container uses Cross.
	# Override only while hovering this viewport; ribbon and Properties keep Arrow.
	Input.set_custom_mouse_cursor(host.studio_color_paint_cursor if inside else null,Input.CURSOR_ARROW,Vector2(7,7) if inside else Vector2.ZERO)

static func handle(host:Node,event:InputEvent,point:Vector2)->bool:
	if host.current_editor_tool!="color" or not event is InputEventMouseButton:return false
	if event.button_index!=MOUSE_BUTTON_LEFT or event.alt_pressed or host.is_dragging:return false
	if event.pressed and not host._is_studio_property_editing_locked():
		var part:Node3D=host._get_block_from_ray_result(host._get_ray_intersection(host.SELECTION_RAY_MASK,point))
		if part is MeshInstance3D:host._apply_color_to_parts([part])
	return true
