extends RefCounted
## Lossless Lua strings that cannot be represented by a Godot Unicode String.
static func is_value(value:Variant)->bool:
	return value is Object and is_instance_valid(value) and value.is_class("LuaByteString")
static func from_bytes(bytes:PackedByteArray)->Variant:
	if not ClassDB.class_exists("LuaByteString"):return null
	return ClassDB.class_call_static("LuaByteString","from_bytes",bytes)
## Properties displays the UTF-8 prefix before NUL; the stored value stays lossless.
static func property_text(value:Variant)->String:
	if not is_value(value):return str(value)
	var bytes:PackedByteArray=value.get_bytes()
	var end:=bytes.find(0)
	if end>=0:bytes=bytes.slice(0,end)
	# Decode manually: Godot emits errors for invalid UTF-8 input. Invalid bytes
	# are display-only replacements and must never overwrite the original value.
	var result:=""
	var i:=0
	while i<bytes.size():
		var first:=int(bytes[i])
		var count:=1
		var point:=first
		if first>=0xC2 and first<=0xDF:count=2;point=first&31
		elif first>=0xE0 and first<=0xEF:count=3;point=first&15
		elif first>=0xF0 and first<=0xF4:count=4;point=first&7
		elif first>=128:point=0xFFFD
		var valid:=i+count<=bytes.size()
		for offset in range(1,count):
			if not valid:break
			var next:=int(bytes[i+offset])
			if next<128 or next>191:valid=false;break
			point=(point<<6)|(next&63)
		if (count==2 and point<128) or (count==3 and point<2048) or (count==4 and point<65536) or point>0x10FFFF or (point>=0xD800 and point<=0xDFFF):valid=false
		result+=String.chr(point if valid else 0xFFFD)
		i+=count if valid else 1
	return result
static func valid_base64(value:Variant)->bool:
	if not value is String or value.length()>2097152:return false
	var expression:=RegEx.new()
	expression.compile("^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$")
	if expression.search(value)==null:return false
	return Marshalls.raw_to_base64(Marshalls.base64_to_raw(value))==value
