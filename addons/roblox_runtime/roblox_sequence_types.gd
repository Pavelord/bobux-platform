extends RefCounted
const Value = preload("res://addons/roblox_runtime/roblox_typed_attribute.gd")
static func libraries() -> Dictionary:
	return {"NumberRange":{"new":number_range},"Rect":{"new":rect},"NumberSequence":{"new":number_sequence},"ColorSequence":{"new":color_sequence},"NumberSequenceKeypoint":{"new":number_point},"ColorSequenceKeypoint":{"new":color_point}}
static func numeric(value: Variant) -> bool:
	return value is int or value is float or (value is String and value.is_valid_float())
static func f32(value: Variant) -> float: return PackedFloat32Array([float(value)])[0]
static func error_(message: String) -> Variant:
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(message)
static func is_kind(value: Variant, kind: String) -> bool:
	return value is RefCounted and value.get_script()==Value and value._kind==kind
static func number_range(first: Variant=null, last: Variant=null) -> Variant:
	if not numeric(first) or (last!=null and not numeric(last)): return error_("NumberRange.new expects a number or two numbers")
	var a:=f32(first)
	var b:=f32(last if last!=null else first)
	if a>b: return error_("NumberRange: invalid range")
	return Value.new("NumberRange",[a,b])
static func rect(a: Variant=0,b: Variant=0,c: Variant=0,d: Variant=0) -> Variant:
	if a is Vector2 and b is Vector2: return Value.new("Rect",[minf(a.x,b.x),minf(a.y,b.y),maxf(a.x,b.x),maxf(a.y,b.y)])
	if not numeric(a) or not numeric(b) or not numeric(c) or not numeric(d): return error_("Rect.new expects four numbers or two Vector2 values")
	return Value.new("Rect",[minf(f32(a),f32(c)),minf(f32(b),f32(d)),maxf(f32(a),f32(c)),maxf(f32(b),f32(d))])
static func number_point(time: Variant=null,value: Variant=null,envelope: Variant=0) -> Variant:
	if not numeric(time) or not numeric(value) or not numeric(envelope): return error_("NumberSequenceKeypoint.new expects time, value and optional envelope")
	return Value.new("NumberSequenceKeypoint",[f32(time),f32(value),f32(envelope)])
static func color_point(time: Variant=null,value: Variant=null) -> Variant:
	if not numeric(time) or not value is Color: return error_("ColorSequenceKeypoint.new expects time and Color3")
	return Value.new("ColorSequenceKeypoint",[f32(time),value.r,value.g,value.b])
static func number_sequence(value: Variant=null,last: Variant=null) -> Variant:
	if numeric(value):
		if last!=null and not numeric(last): return error_("NumberSequence.new expects numbers or keypoints")
		return Value.new("NumberSequence",[[0.0,f32(value),0.0],[1.0,f32(last if last!=null else value),0.0]])
	return sequence("NumberSequence",value)
static func color_sequence(value: Variant=null,last: Variant=null) -> Variant:
	if value is Color:
		if last!=null and not last is Color: return error_("ColorSequence.new expects Color3 values or keypoints")
		var goal: Color=last if last!=null else value
		return Value.new("ColorSequence",[[0.0,value.r,value.g,value.b],[1.0,goal.r,goal.g,goal.b]])
	return sequence("ColorSequence",value)
static func sequence(kind: String,points: Variant) -> Variant:
	var entries:=[]
	if points is Array: entries=points
	elif points is Dictionary:
		for i in range(1,points.size()+1): entries.append(points.get(i,points.get(float(i))))
	else: return error_(kind+".new(): table of keypoints expected")
	if entries.size()<2 or entries.size()>20: return error_(kind+".new(): expected 2 to 20 keypoints")
	var data:=[]
	var previous:=-INF
	for point in entries:
		if not is_kind(point,kind+"Keypoint"): return error_(kind+".new(): incorrect keypoint type")
		if point._data[0]<previous: return error_(kind+": all keypoints must be ordered by time")
		if kind=="NumberSequence" and point._data[2]<0: return error_(kind+": envelope must be non-negative")
		previous=point._data[0]
		data.append(point._data.duplicate())
	if data[0][0]!=0: return error_(kind+" must start at time=0.0")
	if data[-1][0]!=1: return error_(kind+" must end at time=1.0")
	return Value.new(kind,data)

static func render_value(value: Variant) -> Variant:
	var record_: Variant=preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode(value)
	if not record_ is Dictionary or not record_.has("__bobux_attribute_type"): return value
	if not preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").valid_record(record_): return value
	var kind: String=record_.__bobux_attribute_type
	var data: Variant=record_.value
	if kind=="NumberRange": return data
	if kind in ["NumberSequence","ColorSequence"]:
		var points:=[]
		for point in data:
			points.append({"time":point[0],"value":point[1],"envelope":point[2]} if kind=="NumberSequence" else {"time":point[0],"color":[point[1],point[2],point[3]]})
		return points
	return value
