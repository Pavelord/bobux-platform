extends RefCounted
## Immutable weak target identity. Scope and realm are supplied by the calling VM.
var lua_metatable:Variant=null
var _target:WeakRef
var _ref:String
var _lookup_ref:String
var _wire_token:String=""
var _wire_identity:String=""
var _network_scope:WeakRef
var _network_denied:=false
func _init(ref_:String="",target:Node=null)->void:
	_ref=ref_
	_lookup_ref=ref_
	if is_instance_valid(target): _target=weakref(target)
static func from_node(target:Node)->RefCounted:
	if not is_instance_valid(target): return load("res://addons/roblox_runtime/roblox_instance_handle.gd").new()
	var ref_:String=str(target.get_meta("roblox_ref",""))
	if ref_.is_empty():
		ref_="handle:"+Crypto.new().generate_random_bytes(16).hex_encode()
		target.set_meta("roblox_ref",ref_)
	return load("res://addons/roblox_runtime/roblox_instance_handle.gd").new(ref_,target)
func target_node()->Node:
	var value:Variant=_target.get_ref() if _target!=null else null
	return value if is_instance_valid(value) and value is Node and not value.is_queued_for_deletion() else null
func _bobux_attribute_payload()->Dictionary:
	return {"__bobux_attribute_type":"InstanceHandle","value":{"ref":_ref}}
func __index(_lua:Variant,key:Variant)->Variant:
	if str(key)=="__bobux_attribute_kind": return "InstanceHandle"
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(str(key)+" is not a valid member of InstanceHandle")
func __newindex(_lua:Variant,_key:Variant,_value:Variant)->Variant:
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("InstanceHandle values are immutable")
func __eq(_lua:Variant,other:Variant)->bool:
	if not other is RefCounted or other.get_script()!=get_script():return false
	var a:=target_node()
	var b:Node=other.target_node()
	return a==b if a!=null and b!=null else _ref==other._ref
func __tostring(_lua:Variant=null)->String:
	var target:=target_node()
	return str(target.get_meta("Name",target.get_meta("block_name",target.name))) if target!=null else "nil"
func _to_string()->String:return __tostring()
