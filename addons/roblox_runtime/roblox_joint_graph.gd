extends RefCounted
const RIGID=["Weld","Snap","ManualWeld","Motor","Motor6D","WeldConstraint"]
const PARTS=preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const ASSEMBLY=preload("res://addons/roblox_runtime/roblox_surface_assembly.gd")
static func container(part: Node) -> Node:
	var current:=part
	while current!=null:
		if str(current.get_meta("roblox_class","")) in ["Workspace","WorldModel"]: return current
		if str(current.get_meta("roblox_class","")) in ["ServerStorage","ReplicatedStorage","DataModel"]: return null
		current=current.get_parent()
	return null
static func edge(graph: Dictionary,a: int,b: int) -> void:
	if a==b: return
	if not graph.has(a): graph[a]={}
	if not graph.has(b): graph[b]={}
	graph[a][b]=true
	graph[b][a]=true
static func connected(part: Node,recursive: bool,resolve: Callable) -> Array[Node]:
	var result: Array[Node]=[]
	if not is_instance_valid(part) or not part.is_inside_tree(): return result
	var simulation:=container(part)
	if simulation==null: return result
	var pending: Array[Node]=[simulation]
	var parts: Dictionary={}
	var joints: Array[Node]=[]
	var assemblies: Dictionary={}
	while not pending.is_empty():
		var current: Node=pending.pop_back()
		if current.is_queued_for_deletion() or bool(current.get_meta("_bobux_destroyed",false)): continue
		var class_: String=str(current.get_meta("roblox_class",""))
		if current!=simulation and class_ in ["WorldModel","Workspace","DataModel","ServerStorage","ReplicatedStorage"]: continue
		if PARTS.is_part(current): parts[current.get_instance_id()]=current
		if class_ in RIGID: joints.append(current)
		if current.get_script()==ASSEMBLY: assemblies[current.get_instance_id()]=current
		pending.append_array(current.get_children())
	var graph: Dictionary={}
	for joint in joints:
		var properties: Dictionary=joint.get_meta("roblox_properties",{})
		if not bool(joint.get_meta("Enabled",properties.get("Enabled",true))): continue
		var a: Node=resolve.call(joint,joint.get_meta("Part0",properties.get("Part0")))
		var b: Node=resolve.call(joint,joint.get_meta("Part1",properties.get("Part1")))
		if not is_instance_valid(a) or not is_instance_valid(b): continue
		if parts.has(a.get_instance_id()) and parts.has(b.get_instance_id()): edge(graph,a.get_instance_id(),b.get_instance_id())
	for assembly in assemblies.values():
		for a in assembly.edges:
			for b in assembly.edges[a]:
				if parts.has(a) and parts.has(b): edge(graph,a,b)
		for a in assembly.external_supports:
			for b in assembly.external_supports[a]:
				if parts.has(a) and parts.has(b): edge(graph,a,b)
	var origin:=part.get_instance_id()
	var seen: Dictionary={origin:true}
	var queue: Array=graph.get(origin,{}).keys()
	while not queue.is_empty():
		var id: int=queue.pop_back()
		if seen.has(id): continue
		seen[id]=true
		result.append(parts[id])
		if recursive: queue.append_array(graph.get(id,{}).keys())
	return result
