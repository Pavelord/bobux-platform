extends RefCounted
## Pending invocation result; callback execution stays in its owning VM scheduler.
var lua_metatable:Variant=null
var _engine:WeakRef
var _runtime:int
var done:=false
var values:Array=[]
var error:String=""
var _waiting_target:WeakRef
var _waiting_property:String
var _arguments:Array=[]
var _forward:RefCounted
func _init(engine:Node=null,runtime:int=0)->void:
	if engine!=null:_engine=weakref(engine)
	_runtime=runtime
static func waiting(target:Node,key:String,args:Array)->RefCounted:
	var result:RefCounted=load("res://addons/roblox_runtime/roblox_function_result.gd").new()
	result._waiting_target=weakref(target)
	result._waiting_property=key
	result._arguments=args
	return result
func complete(packed:Variant,count:int)->void:
	if done:return
	done=true
	if count<1 or count>4097:
		error="Invalid function result count"
		return
	if not _entry(packed,1):
		error=str(_entry(packed,2))
		return
	for index in range(2,count+1):values.append(_entry(packed,index))
func _entry(packed:Variant,index:int)->Variant:
	var box:Variant=null
	if packed is Array:box=packed[index-1] if index<=packed.size() else null
	elif packed is Dictionary:box=packed.get(index,packed.get(float(index)))
	if box is Dictionary:return box.get("value")
	return null
func Poll(_self:Variant=null)->Dictionary:
	if _waiting_target!=null and not done:
		var target:Variant=_waiting_target.get_ref()
		if not is_instance_valid(target) or target.is_queued_for_deletion():
			done=true
			error="Function target no longer exists"
		else:
			var callback:Variant=target.get_meta(_waiting_property) if target.has_meta(_waiting_property) else null
			if callback is Callable:
				_waiting_target=null
				var returned:Variant=callback.callv(_arguments)
				_arguments=[]
				if returned is RefCounted and returned.get_script()==get_script():_forward=returned
				else:
					values=[returned]
					done=true
	if _forward!=null:return _forward.Poll()
	var engine:Variant=_engine.get_ref() if _engine!=null else null
	if not done and _engine!=null and (not is_instance_valid(engine) or (not engine._script_runtimes.has(_runtime) and not engine._retained_lua_states.has(_runtime))):
		done=true
		error="Function callback owner stopped"
	return {"done":done,"values":values,"count":values.size(),"error":error}
func __index(_lua:Variant,key:Variant)->Variant:
	if str(key)=="__bobux_function_request":return true
	if str(key)=="Poll":return Callable(self,"Poll")
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Invalid function request member")
func __newindex(_lua:Variant,_key:Variant,_value:Variant)->Variant:
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Function request is immutable")
