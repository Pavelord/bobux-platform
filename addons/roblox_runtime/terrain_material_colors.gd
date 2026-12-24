@tool
extends RefCounted

## Per-place visual overrides, independent of numerical voxel IDs, colormap
## import keys, WaterColor and imported native MaterialColors binary data.
const Palette := preload("res://addons/roblox_runtime/terrain_materials.gd")
const Net := preload("res://addons/roblox_runtime/terrain_surface_net.gd")
const KEY := "BobuxMaterialColors"


static func _rgb(raw: Variant, fallback: Color) -> Color:
	if not raw is Array or raw.size() != 3:
		return fallback
	for channel in raw:
		if not (channel is int or channel is float) or not is_finite(float(channel)) \
				or channel < 0 or channel > 255 or channel != roundf(float(channel)):
			return fallback
	return Color8(int(raw[0]),int(raw[1]),int(raw[2]))


# The author's neutral Color3 swatches are the canonical terrain colormap,
# not the base pixels of Bobux's procedural textures. Separate these so
# opening an older place never changes its appearance.
static func neutral(id: int) -> Color:
	return Palette.IMPORT[Palette.LIST[id].name]


static func authored(props: Dictionary, id: int) -> Color:
	var fallback := neutral(id)
	var raw: Variant = props.get(KEY)
	return _rgb(raw.get(Palette.LIST[id].name),fallback) if raw is Dictionary else fallback


# Continuous monotone tone curve through 0 -> 0, neutral -> original,
# 1 -> 1. A one-step tint edit must not snap to a different material color.
static func _tint_channel(value: float, center: float, original: float) -> float:
	var endpoint := 1.0 if value>=center else 0.0
	var span := absf(endpoint-center)
	var target := absf(endpoint-original)
	var t := absf(value-center)/maxf(span,0.000001)
	# Near a bright neutral such as CrackedLava red, linear scaling would
	# change the displayed channel by 8 bytes on the first +1 RGB step.
	var slope := minf(1.0,span/maxf(target,0.000001))
	return lerpf(original,endpoint,t*lerpf(slope,1.0,t))


static func paint(id: int, value: Color, original: Color) -> Color:
	var center := neutral(id)
	if center.is_equal_approx(value): return original
	return Color(_tint_channel(value.r,center.r,original.r),
			_tint_channel(value.g,center.g,original.g),
			_tint_channel(value.b,center.b,original.b))


static func resolve(props: Dictionary, source: Array = Palette.LIST) -> Array:
	var raw: Variant = props.get(KEY)
	if not raw is Dictionary or raw.is_empty():
		return source
	var result := source.duplicate(false)
	for i in result.size():
		var item: Dictionary = source[i]
		if i == Net.WATER or not raw.has(item.name): continue
		var value := paint(i,authored(props,i),item.color)
		if not value.is_equal_approx(item.color):
			result[i] = item.duplicate(false)
			result[i].color = value
	return result


static func override_color(before: Dictionary, id: int, color: Color) -> Dictionary:
	if id < 0 or id >= Palette.LIST.size() or id == Net.WATER or not Vector3(color.r,color.g,color.b).is_finite():
		return before
	var raw: Variant = before.get(KEY,{})
	if not raw is Dictionary: return before
	var named: Dictionary = raw.duplicate(false)
	var entry: Dictionary = Palette.LIST[id]
	var chosen := color.clamp()
	var standard := neutral(id)
	if chosen.r8 == standard.r8 and chosen.g8 == standard.g8 and chosen.b8 == standard.b8:
		named.erase(entry.name)
	else:
		# Parsed save data may store the same bytes as floats. Preserve
		# their exact representation when accepting the unchanged picker.
		if authored(before,id).is_equal_approx(Color8(chosen.r8,chosen.g8,chosen.b8)):
			return before
		named[entry.name] = [chosen.r8,chosen.g8,chosen.b8]
	return _apply(before,named)


static func reset_known(before: Dictionary) -> Dictionary:
	var raw: Variant = before.get(KEY,{})
	if not raw is Dictionary: return before
	var named: Dictionary = raw.duplicate(false)
	for i in Palette.LIST.size():
		if i != Net.WATER:
			named.erase(Palette.LIST[i].name)
	return _apply(before,named)


static func _apply(before: Dictionary, named: Dictionary) -> Dictionary:
	var after := before.duplicate(false)
	if named.is_empty():
		after.erase(KEY)
	else:
		after[KEY] = named
	return after


# Ground and water are independent meshes. Upload a new land surface only
# where a changed swatch can contribute, using the same canonical builder.
# Re-encoding normals from surface_get_arrays() on each click causes drift.
# Never replace the collider, water sensor, water mesh or blade placements.
static func refresh(surface: Node3D, grid: GridMap, buckets: Dictionary, dirty: Dictionary,
		previous: Array, display: Array, chunk_of: Callable) -> void:
	if previous.is_empty() or is_same(previous,display): return
	var changed := {}
	for i in display.size():
		if i >= previous.size() or not previous[i].color.is_equal_approx(display[i].color):
			changed[i] = true
	if changed.is_empty(): return
	var candidates := {}
	for key: Vector3i in buckets:
		var cells: Dictionary = buckets[key]
		for pos: Vector3i in cells:
			if not changed.has(cells[pos]): continue
			# Neighbouring faces share dual vertices with this cell only
			# when it lies at a boundary. Count both sides of the border.
			var low: Vector3i = chunk_of.call(pos-Vector3i.ONE)
			var high: Vector3i = chunk_of.call(pos+Vector3i.ONE)
			for x in range(low.x,high.x+1):
				for y in range(low.y,high.y+1):
					for z in range(low.z,high.z+1):
						var k := Vector3i(x,y,z)
						if not dirty.has(k) and buckets.has(k): candidates[k] = true
	for k: Vector3i in candidates:
		var chunk := surface.get_node_or_null(NodePath("Chunk_%d_%d_%d" % [k.x,k.y,k.z]))
		if chunk == null: continue
		for child in chunk.get_children():
			if child is MeshInstance3D and child.mesh is ArrayMesh \
					and child.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				var source: Material = child.mesh.surface_get_material(0)
				var land := Net.new().build(grid,buckets[k],display,false,source)
				if land != null: child.mesh = land
				break
