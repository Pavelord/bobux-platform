extends RefCounted
## Versioned remote values. User dictionaries are always escaped as pairs.
const Codec=preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const Handle=preload("res://addons/roblox_runtime/roblox_instance_handle.gd")
const LuaString=preload("res://addons/roblox_runtime/roblox_lua_string.gd")
static func pack(value:Variant,host:Node,state:Dictionary,depth:int=0)->Array:
	if depth>20:return ["scalar",null]
	if value is StringName:return ["scalar",str(value)]
	if value is PackedByteArray:return ["buffer",value]
	if LuaString.is_value(value):return ["string_bytes",value.get_bytes()]
	if value is Dictionary:
		var pairs:=[]
		for key in value:
			if key is String or key is StringName or key is int or key is float or key is bool or LuaString.is_value(key):pairs.append([pack(key,host,state,depth+1),pack(value[key],host,state,depth+1)])
		return ["dict",pairs]
	if value is Array:
		var array:=[]
		for item in value:array.append(pack(item,host,state,depth+1))
		return ["array",array]
	if value is RefCounted and value.get_script()==Handle:return ["handle",host._pack_remote_handle(value,state)]
	if value is Object:
		if value.has_method("_bobux_attribute_payload"):return ["value",value._bobux_attribute_payload()]
		var target:Node=host._remote_instance_node(value)
		return ["instance",host._id(target,state.roots)] if is_instance_valid(target) else ["scalar",null]
	if value is Vector2 or value is Vector3 or value is Color or value is Transform3D:return ["value",Codec.encode(value)]
	if value==null or value is String or value is bool or value is int or value is float:return ["scalar",value]
	return ["scalar",null]
static func unpack(value:Variant,host:Node,state:Dictionary,sender:int,budget:Variant=null,depth:int=0)->Dictionary:
	if budget==null:budget={"left":4096}
	budget.left-=1
	if depth>20 or budget.left<0 or not value is Array or value.size()!=2 or not value[0] is String:return {"ok":false}
	var data:Variant=value[1]
	match value[0]:
		"string_bytes":
			if not data is PackedByteArray or not ClassDB.class_exists("LuaByteString"):return {"ok":false}
			return {"ok":true,"value":LuaString.from_bytes(data)}
		"buffer":return {"ok":data is PackedByteArray,"value":data}
		"scalar":return {"ok":data==null or data is String or data is int or data is float or data is bool,"value":data}
		"instance":
			if not data is String:return {"ok":false}
			return {"ok":true,"value":host._remote_instance_value(data,state,sender)}
		"handle":return host._unpack_remote_handle(data,state,sender)
		"value":
			if not Codec.valid_record(data) or data.get(Codec.MARKER)=="InstanceHandle":return {"ok":false}
			return {"ok":true,"value":host._remote_attribute_value(data)}
		"array":
			if not data is Array:return {"ok":false}
			var array:=[]
			for item in data:
				var decoded:=unpack(item,host,state,sender,budget,depth+1)
				if not decoded.ok:return decoded
				array.append(decoded.value)
			return {"ok":true,"value":array}
		"dict":
			if not data is Array:return {"ok":false}
			var dictionary:Dictionary={}
			var byte_keys:Dictionary={}
			for pair in data:
				if not pair is Array or pair.size()!=2:return {"ok":false}
				var key:=unpack(pair[0],host,state,sender,budget,depth+1)
				var item:=unpack(pair[1],host,state,sender,budget,depth+1)
				if not key.ok or not item.ok or not (key.value is String or key.value is int or key.value is float or key.value is bool or LuaString.is_value(key.value)):return {"ok":false}
				if dictionary.has(key.value):return {"ok":false}
				if LuaString.is_value(key.value):
					var fingerprint:String=key.value.get_bytes().hex_encode()
					if byte_keys.has(fingerprint):return {"ok":false}
					byte_keys[fingerprint]=true
				dictionary[key.value]=item.value
			return {"ok":true,"value":dictionary}
	return {"ok":false}
