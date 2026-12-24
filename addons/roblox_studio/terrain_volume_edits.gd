@tool
extends RefCounted

## Immutable source and destination snapshots. Source and destination may
## overlap: build one final map before changing any cell, and journal once.
const Region := preload("res://addons/roblox_studio/terrain_region.gd")


static func capture(grid: GridMap, origin: Vector3i, size: Vector3i) -> Dictionary:
	if grid == null or not _bounded(origin, size):
		return {}
	var data := Region.snapshot(grid, origin, size)
	if data.count(-1) == data.size():
		return {}
	return {"start":origin, "size":size, "cells":data, "id":grid.get_instance_id(), "width":grid.cell_size.x}


static func _bounded(origin: Vector3i, size: Vector3i) -> bool:
	for i in 3:
		if size[i] < 1 or size[i] > Region.LIMIT[i] or absi(origin[i]) > Region.CENTER_LIMIT + Region.LIMIT[i]:
			return false
	return true


static func current(grid: GridMap, source: Dictionary) -> bool:
	if source.is_empty() or not is_instance_valid(grid) or grid.get_instance_id() != source.id:
		return false
	if grid.cell_size.x != source.width or not _bounded(source.start, source["size"]):
		return false
	return Region.snapshot(grid, source.start, source["size"]) == source.cells


static func span(source: Vector3i, rotation: Basis) -> Vector3:
	return (rotation.x.abs() * source.x + rotation.y.abs() * source.y + rotation.z.abs() * source.z).max(Vector3.ONE)


static func raster(source: Dictionary, size: Vector3i, rotation: Basis) -> Dictionary:
	# Rotate around the exact center and resample inverse coordinates. A
	# forward scatter would leave holes on enlargement or non-right angles.
	var data: PackedInt32Array = source.cells
	var bounds: Vector3i = source["size"]
	var inv := rotation.transposed()
	var factor := span(bounds, rotation) / Vector3(size)
	var base := inv * ((Vector3.ONE - Vector3(size)) * factor * 0.5) + Vector3(bounds) * 0.5
	var u := inv.x * factor.x
	var v := inv.y * factor.y
	var w := inv.z * factor.z
	var result := {}
	for x in size.x:
		for z in size.z:
			var column := base + u * x + w * z
			for y in size.y:
				var cell := Vector3i((column + v * y + Vector3.ONE * 0.00001).floor())
				if cell.x < 0 or cell.y < 0 or cell.z < 0 or cell.x >= bounds.x or cell.y >= bounds.y or cell.z >= bounds.z:
					continue
				var item := data[(cell.x * bounds.z + cell.z) * bounds.y + cell.y]
				if item >= 0:
					result[Vector3i(x,y,z)] = item
	return result


static func transform(editor, source: Dictionary, origin: Vector3i, size: Vector3i, rotation: Basis,
		duplicate_region: bool, overwrite_air: bool) -> int:
	if not editor._can_edit() or not _bounded(origin, size) or not current(editor._grid, source):
		return -1
	var grid := editor._grid as GridMap
	var output := {}
	var data: PackedInt32Array = source.cells
	var bounds: Vector3i = source["size"]
	if not duplicate_region:
		var index := 0
		for x in bounds.x:
			for z in bounds.z:
				for y in bounds.y:
					if data[index] >= 0:
						output[source.start + Vector3i(x,y,z)] = -1
					index += 1
	var target := raster(source, size, rotation)
	# A small target can miss every occupied sample of a sparse source.
	# A transform must never delete the entire selection in that case.
	if target.is_empty():
		return -2
	if overwrite_air:
		for x in size.x:
			for z in size.z:
				for y in size.y:
					output[origin + Vector3i(x,y,z)] = -1
	for point: Vector3i in target:
		output[origin + point] = target[point]
	var previous: Dictionary = editor._properties()
	var changed := 0
	for p: Vector3i in output:
		if grid.get_cell_item(p) != output[p]:
			grid.set_cell_item(p, output[p])
			changed += 1
	if changed:
		editor._sync_metadata()
		editor._notify_changed("Copy Terrain" if duplicate_region else "Transform Terrain", previous)
	return changed


static func region(editor, origin: Vector3i, size: Vector3i, operation: String, source: int, target: int) -> int:
	if not editor._can_edit() or not _bounded(origin, size):
		return -1
	var grid := editor._grid as GridMap
	var previous := Region.snapshot(grid, origin, size)
	var result := Region.transform(previous, operation, source, target, editor._material_index_by_name("Water"))
	var counts := Region.differences(previous, result)
	if counts == Vector3i.ZERO:
		return 0
	var ok := Region.commit(editor, {
		"start":origin, "extent":size, "action":operation, "before":previous, "after":result,
		"grid_id":grid.get_instance_id() if is_instance_valid(grid) else 0
	})
	return counts.x + counts.y + counts.z if ok else -1
