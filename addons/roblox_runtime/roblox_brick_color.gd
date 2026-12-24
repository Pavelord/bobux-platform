extends RefCounted
const Data=preload("res://addons/roblox_runtime/brick_color_reference.gd")
const Value=preload("res://addons/roblox_runtime/roblox_typed_attribute.gd")
static func libraries() -> Dictionary:
	return {"new":construct,"palette":palette,"Random":random_color,"random":random_color,"White":func():return value(1),"Gray":func():return value(194),"DarkGray":func():return value(199),"Black":func():return value(26),"Red":func():return value(21),"Yellow":func():return value(24),"Green":func():return value(28),"Blue":func():return value(23)}
static func value(id:int) -> RefCounted: return Value.new("BrickColor",id if Data.ENTRIES.has(id) else 194)
static func color(id:int) -> Color:
	var row:Array=Data.ENTRIES.get(id,Data.ENTRIES[194])
	return Color(row[1],row[2],row[3])
static func number(input: Variant) -> int:
	if input is RefCounted and input.get_script() == Value:
		var record: Dictionary = input._bobux_attribute_payload()
		if record.get("__bobux_attribute_type") == "BrickColor": return int(record.value)
	if numeric(input) and is_finite(float(input)):
		var id := int(float(input))
		return id if Data.ENTRIES.has(id) else 194
	if input is Color: return nearest(input)
	return int(Data.NAME_IDS.get(str(input), 194))
static func nearest(input:Color) -> int:
	var best:=194
	var distance:=INF
	for id in Data.ENTRIES:
		var candidate:=color(id)
		# Native oracle: component-wise absolute distance, not squared RGB.
		var delta:=absf(input.r-candidate.r)+absf(input.g-candidate.g)+absf(input.b-candidate.b)
		if delta<distance: best=id;distance=delta
	return best
static func construct(a:Variant=null,b:Variant=null,c:Variant=null) -> Variant:
	if a==null and b==null and c==null: return value(1003)
	if b!=null or c!=null:
		if not numeric(a) or not numeric(b) or not numeric(c): return error_("BrickColor.new expects three numbers")
		return value(nearest(Color(float(a),float(b),float(c))))
	if a is String: return value(Data.NAME_IDS.get(a,194))
	if a is int or a is float: return value(int(a) if is_finite(float(a)) else 194)
	if a is Color: return value(nearest(a))
	return error_("BrickColor.new expects a number, name, Color3 or RGB components")
static func palette(index:Variant=null) -> Variant:
	if not numeric(index): return error_("BrickColor.palette expects an index")
	if not is_finite(float(index)) or int(index)<0 or int(index)>=Data.PALETTE.size(): return error_("palette index out of bounds")
	return value(Data.PALETTE[int(index)])
static func random_color() -> RefCounted:
	return value(Data.PALETTE[randi_range(0,Data.PALETTE.size()-1)])
static func numeric(input:Variant) -> bool:
	return input is int or input is float or (input is String and input.is_valid_float())
static func error_(message:String) -> Variant:
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(message)
