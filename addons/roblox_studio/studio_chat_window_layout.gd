extends RefCounted
## Offline Studio preview. Alignment values follow the Roblox enum IDs;
## baseline dimensions are Bobux's own ChatBox.apply_top_left_layout. No
## message, account or network logic is used by the preview.
## https://create.roblox.com/docs/reference/engine/classes/ChatWindowConfiguration
const BASE := Vector2(320,184)


static func number(raw: Variant, fallback: float, low: float, high: float) -> float:
	if (raw is float or raw is int) and is_finite(float(raw)):
		return clampf(float(raw), low, high)
	return fallback


static func _alignment_id(value: Variant) -> int:
	if value is int or value is float:
		if value == 0: return 0
		if value == 2: return 2
	return 1 # Left / Top. Malformed axes fall back independently.


static func _axis_origin(id: int, extent: float, length: float, near_edge: float, far_inset: float) -> float:
	var far_edge := maxf(near_edge, extent - far_inset - length)
	if id == 0: return clampf((extent - length) * 0.5, near_edge, far_edge)
	if id == 2: return far_edge
	return near_edge


static func apply(panel: Panel, props: Dictionary, extent: Vector2, safe: Vector4) -> Rect2:
	if not is_instance_valid(panel) or not extent.is_finite() or not safe.is_finite() or extent.x < 1 or extent.y < 1: return Rect2()
	var left := clampf(safe.x,0.0,extent.x - 1.0)
	var top := clampf(safe.y,0.0,extent.y - 1.0)
	var width := BASE.x * number(props.get("WidthScale"),1.0,0.5,2.0)
	var height := BASE.y * number(props.get("HeightScale"),1.0,0.5,2.0)
	var right := maxf(0.0, safe.z)
	var bottom := maxf(0.0, safe.w)
	width = clampf(extent.x - left - right, 1.0, width)
	height = clampf(extent.y - top - bottom, 1.0, height)
	var x := _axis_origin(_alignment_id(props.get("HorizontalAlignment")), extent.x, width,left,right)
	var y := _axis_origin(_alignment_id(props.get("VerticalAlignment")), extent.y, height,top,bottom)
	panel.position = Vector2(x,y)
	panel.size = Vector2(width,height)
	return panel.get_rect()
