@tool
extends RefCounted
## Exact swept brush volumes for Draw (including Ctrl), Paint and Replace.
## The sphere brush is a capsule, not a string of dots. Solve its intersection
## with each grid column analytically so speed, direction and dropped
## mouse events do not change a straight stroke.
const Net := preload("res://addons/roblox_runtime/terrain_surface_net.gd")
const EPS := 0.0000001


static func apply(editor, mode: String, start: Vector3i, offset: Vector3,
		finish: Vector3i, next: Vector3) -> int:
	if editor._brush_shape.selected != 0:
		return _flat(editor,mode,start,offset,finish,next)
	var grid: GridMap = editor._grid
	var radius: float = editor._radius_spin.value
	var skip: bool = editor._ignore_liquid()
	var kind: int = editor._material_option.selected
	var source_id: int = editor._replace_from.selected
	# Keep the established tap footprint, including corners reached by the
	# smallest brush, and use precise differences local to the start cell.
	var radius_squared := maxf(0.751,(radius+0.2)**2)
	var extent := sqrt(radius_squared)
	var delta := finish - start
	var vx := float(delta.x) + next.x - offset.x
	var vy := float(delta.y) + next.y - offset.y
	var vz := float(delta.z) + next.z - offset.z
	var length_xy := vx*vx + vy*vy
	var line_squared := length_xy + vz*vz
	var changed := 0
	var begin_x := ceili(offset.x+minf(vx,0.0)-extent-EPS)
	var end_x := floori(offset.x+maxf(vx,0.0)+extent+EPS)
	for x in range(begin_x,end_x+1):
		var dx := float(x)-offset.x
		var t0 := 0.0
		var t1 := 1.0
		if absf(vx)>EPS:
			t0 = clampf((dx-extent)/vx,0.0,1.0)
			t1 = clampf((dx+extent)/vx,0.0,1.0)
		var begin_y := ceili(offset.y+minf(t0*vy,t1*vy)-extent-EPS)
		var end_y := floori(offset.y+maxf(t0*vy,t1*vy)+extent+EPS)
		for y in range(begin_y,end_y+1):
			var dy := float(y)-offset.y
			# With x and y fixed, the segment parameter t gives
			# z = z0 + t*dz +/- sqrt(q-projected_length²*(t-middle)²).
			# Two extrema plus their endpoint clamps bound all touched z.
			var low: float
			var high: float
			if length_xy < EPS*EPS:
				var q := radius_squared-dx*dx-dy*dy
				if q < -EPS: continue
				var slice_radius := sqrt(maxf(0,q))
				low = minf(vz,0)-slice_radius
				high = maxf(vz,0)+slice_radius
			else:
				var middle := (dx*vx+dy*vy)/length_xy
				var normal := dx*vy-dy*vx
				var q := radius_squared-normal*normal/length_xy
				var nearest := clampf(middle,0,1)-middle
				if q < -EPS or length_xy*nearest*nearest > q+EPS: continue
				var shift := vz*sqrt(maxf(q,0)/(length_xy*line_squared))
				var first := clampf(middle-shift,0,1)
				var last := clampf(middle+shift,0,1)
				low = vz*first-sqrt(maxf(0,q-length_xy*(first-middle)**2))
				high = vz*last+sqrt(maxf(0,q-length_xy*(last-middle)**2))
			var begin_z := ceili(offset.z+low-EPS)
			var end_z := floori(offset.z+high+EPS)
			# The previous ball was already committed in the same mode.
			# Avoid revisiting most of a large brush for small movements.
			var previous := radius_squared-dx*dx-dy*dy
			if previous >= 0.0:
				var covered := sqrt(previous)
				var inner_low := ceili(offset.z-covered+EPS)
				var inner_high := floori(offset.z+covered-EPS)
				if inner_low <= inner_high:
					if begin_z >= inner_low: begin_z = maxi(begin_z,inner_high+1)
					elif end_z <= inner_high: end_z = mini(end_z,inner_low-1)
			if end_z >= begin_z:
				changed += _write(editor,grid,start,x,y,begin_z,end_z,skip,mode,kind,source_id)
	return changed


# A box/cylinder keeps the same integer height as a single tap. Intersect
# the segment with each vertical slab first. Its horizontal projection is
# a smaller swept rectangle or a capsule with two circular end caps.
static func _flat(editor, mode: String, start: Vector3i, offset: Vector3,
		finish: Vector3i, next: Vector3) -> int:
	var grid: GridMap = editor._grid
	var box: bool = editor._brush_shape.selected == 1
	var radius: float = editor._radius_spin.value
	var height: int = int(editor._height_spin.value)
	var skip: bool = editor._ignore_liquid()
	var kind: int = editor._material_option.selected
	var source_id: int = editor._replace_from.selected
	var width := radius if box else sqrt(maxf(0.751,(radius+0.2)**2))
	var squared := width*width
	var delta := finish - start
	var vx := float(delta.x)+next.x-offset.x
	var vy := float(delta.y)+next.y-offset.y
	var vz := float(delta.z)+next.z-offset.z
	var shift := vz*width/sqrt(vx*vx*(vx*vx+vz*vz)) if absf(vx)>EPS else 0.0
	var bottom := -floori(height*0.5)
	var top := bottom+height-1
	var changed := 0
	# Enumerate only Y layers actually entered. The first and last cells
	# are already resolved by GridMap, including half-step ties.
	for y in range(bottom+mini(0,delta.y),top+maxi(0,delta.y)+1):
		var first := 0.0
		var last := 1.0
		if absf(vy)>EPS:
			var ty0 := (y-top-0.5-offset.y)/vy
			var ty1 := (y-bottom+0.5-offset.y)/vy
			first = maxf(0,minf(ty0,ty1))
			last = minf(1,maxf(ty0,ty1))
			if first>last+EPS: continue
		var low_x := ceili(offset.x+minf(first*vx,last*vx)-width-EPS)
		var high_x := floori(offset.x+maxf(first*vx,last*vx)+width+EPS)
		for x in range(low_x,high_x+1):
			var dx := float(x)-offset.x
			var low: float
			var high: float
			if box:
				var begin := first
				var end := last
				if absf(vx)>EPS:
					var tx0 := (dx-width)/vx
					var tx1 := (dx+width)/vx
					begin = maxf(first,minf(tx0,tx1))
					end = minf(last,maxf(tx0,tx1))
					if begin>end+EPS: continue
				low = minf(begin*vz,end*vz)-width
				high = maxf(begin*vz,end*vz)+width
			elif absf(vx)<=EPS:
				var reach := sqrt(maxf(0,squared-dx*dx))
				low = minf(first*vz,last*vz)-reach
				high = maxf(first*vz,last*vz)+reach
			else:
				var a := clampf(dx/vx-shift,first,last)
				var b := clampf(dx/vx+shift,first,last)
				low = a*vz-sqrt(maxf(0,squared-(dx-a*vx)**2))
				high = b*vz+sqrt(maxf(0,squared-(dx-b*vx)**2))
			var begin_z := ceili(offset.z+low-EPS)
			var end_z := floori(offset.z+high+EPS)
			if y>=bottom and y<=top and absf(dx)<=width:
				var covered := width if box else sqrt(maxf(0,squared-dx*dx))
				var inner_low := ceili(offset.z-covered+EPS)
				var inner_high := floori(offset.z+covered-EPS)
				if inner_low<=inner_high:
					if begin_z>=inner_low: begin_z=maxi(begin_z,inner_high+1)
					elif end_z<=inner_high: end_z=mini(end_z,inner_low-1)
			if end_z >= begin_z:
				changed += _write(editor,grid,start,x,y,begin_z,end_z,skip,mode,kind,source_id)
	return changed


static func _write(editor,grid: GridMap,start: Vector3i,x: int,y: int,begin_z: int,end_z: int,
		skip: bool,mode: String,kind: int,source_id: int) -> int:
	var changed := 0
	var auto_draw: bool = mode=="add" and editor._auto_drawing
	var replacement := -1 if mode=="subtract" else kind
	for z in range(begin_z,end_z+1):
		var cell := start+Vector3i(x,y,z)
		var old := grid.get_cell_item(cell)
		if skip and old==Net.WATER: continue
		match mode:
			"add":
				if old>=0: continue
			"subtract":
				if old<0: continue
			"paint":
				if old<0 or old==kind: continue
			"replace":
				if old!=source_id or old<0 or old==kind: continue
			_:
				continue
		editor._set_stamp_cell(cell,editor._nearby_material(cell,kind) if auto_draw else replacement)
		changed += 1
	return changed
