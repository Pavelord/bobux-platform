extends RefCounted

## Opt-in Humanoid boundary; the motor and shared wrappers keep scalar IDs.
## Native coercion reference: c475020d-1687-4cb5-9b53-2ecbe4d5a2f7.
## Enabled-string/receiver observations: Studio 0.743 run 481ea197-ed76-4972-b05e-7a875c3fc888.
## Unmeasured bool casts and ChangeState opaque strings remain partial.
const REGISTRY = preload("res://addons/roblox_runtime/enums/roblox_enum_registry.gd")
const OWNER_META := &"bobux_enum_boundary_owner"
# This is a boundary result tag, never a Humanoid state ID or motor input.
const OPAQUE_ENABLED_STATE := &"opaque_enabled_state_noop"
var registry: RefCounted
var _humanoid_classifier: Callable
var _transport_classifier: Callable
var _camera_classifier: Callable
var _connections: Array[WeakRef] = []
var _connection_registrations := 0

func _init(registry_: RefCounted, classifier: Callable, transport_classifier: Callable, camera_classifier: Callable) -> void:
	registry = registry_
	_humanoid_classifier = classifier
	_transport_classifier = transport_classifier
	_camera_classifier = camera_classifier

func kind(value: Variant) -> String:
	return registry.kind(value)

func is_humanoid(value: Variant) -> bool:
	return _humanoid_classifier.call(value)

func is_remote(value: Variant) -> bool:
	return _transport_classifier.call(value)

func is_camera(value: Variant) -> bool:
	return _camera_classifier.call(value)

func camera_type(receiver: Object) -> Variant:
	if not is_camera(receiver): return _error("RobloxParity.EnumItem: Camera receiver required")
	var camera: Camera3D = receiver.get("node")
	var raw: Variant
	if camera.has_meta("CameraType"):
		raw = camera.get_meta("CameraType")
	else:
		var properties: Variant = camera.get_meta("roblox_properties", {})
		if properties is Dictionary and properties.has("CameraType"):
			raw = properties["CameraType"]
		else:
			# The existing player rig has an untagged SpringArm Camera3D and
			# behaves as Custom. Fresh/authored Roblox Cameras default to Fixed.
			raw = 5 if camera.get_parent() is SpringArm3D and str(camera.get_meta("roblox_class", "")) != "Camera" else 0
	var item: Variant = null
	if raw is String:
		var name_: String = raw.trim_prefix("Enum.CameraType.")
		item = registry.item("CameraType", name_)
		if item == null and name_.is_valid_int(): item = registry.item_from_value("CameraType", name_.to_int())
	elif raw is int or raw is float:
		if is_finite(float(raw)) and float(raw) >= 0 and float(raw) < 8:
			item = registry.item_from_value("CameraType", int(raw))
	return item if item != null else _error("RobloxParity.EnumItem: CameraType backend representation is not implemented")

func set_camera_type(receiver: Object, value: Variant) -> Variant:
	if not is_camera(receiver): return _error("RobloxParity.EnumItem: Camera receiver required")
	var scalar: Variant = _camera_type_argument(value)
	if scalar is Object: return scalar
	# Existing camera side effects and notifications remain in BobuxInstance.
	# No EnumItem is written to Node metadata or the replication boundary.
	return receiver.call("SetProperty", "CameraType", scalar)

func _camera_type_argument(value: Variant) -> Variant:
	var prefix := "Unable to assign property CameraType. "
	if kind(value) == "EnumItem":
		var scalar: Variant = registry.coerce(value, "CameraType")
		if scalar != null: return scalar
		var domain: Variant = value.enum_type()
		return _error(prefix + "EnumItem of type CameraType expected, got an EnumItem of type %s" % (domain.name() if domain != null else "<expired>"))
	if value is int or value is float:
		if not is_finite(float(value)):
			return _error(prefix + "Invalid value -2147483648 for enum CameraType")
		if float(value) < -2147483648.0 or float(value) >= 2147483648.0:
			return _error("RobloxParity.EnumItem: large CameraType numeric conversion is not implemented")
		var scalar := int(value)
		if registry.item_from_value("CameraType", scalar) != null: return scalar
		return _error(prefix + "Invalid value %d for enum CameraType" % scalar)
	if value is String:
		var item: Variant = registry.item("CameraType", value)
		if item != null: return item.value()
		if value.is_valid_int():
			if value.length() > 11: return _error("RobloxParity.EnumItem: large CameraType numeric string conversion is not implemented")
			var numeric_string: int = value.to_int()
			if numeric_string < -2147483648 or numeric_string >= 2147483648:
				return _error("RobloxParity.EnumItem: large CameraType numeric string conversion is not implemented")
			var item_from_number: Variant = registry.item_from_value("CameraType", numeric_string)
			if item_from_number != null: return item_from_number.value()
		return _error(prefix + 'Invalid value "%s" for enum CameraType' % value)
	return _error("RobloxParity.EnumItem: this CameraType input conversion is not implemented")

# Five independent native Plays / 720 scalar cases; physical rig conversion
# is outside this VM property boundary (see ROBLOX_RIG_TYPE_OBSERVED_RU.md).
func rig_type(receiver: Object) -> Variant:
	if not is_humanoid(receiver): return _error("RobloxParity.EnumItem: Humanoid receiver required")
	var humanoid: Node = receiver.get("node")
	var properties: Variant = humanoid.get_meta("roblox_properties", {})
	var raw: Variant = humanoid.get_meta("RigType") if humanoid.has_meta("RigType") else (properties.get("RigType", 0) if properties is Dictionary else 0)
	var item: Variant = null
	# Historical scalar/string storage is read without changing shared metadata.
	# Setter inputs below deliberately do not accept full Enum path strings.
	if raw is String:
		var name_: String = raw.trim_prefix("Enum.HumanoidRigType.")
		item = registry.item("HumanoidRigType", name_)
		if item == null and name_ in ["0", "1"]:
			item = registry.item_from_value("HumanoidRigType", name_.to_int())
	elif raw is int or raw is float:
		if is_finite(float(raw)) and float(raw) > -1.0 and float(raw) < 2.0:
			item = registry.item_from_value("HumanoidRigType", int(raw))
	return item if item != null else _error("RobloxParity.EnumItem: RigType backend representation is not implemented")

func set_rig_type(receiver: Object, value: Variant) -> Variant:
	if not is_humanoid(receiver): return _error("RobloxParity.EnumItem: Humanoid receiver required")
	var scalar: Variant = _rig_type_argument(value)
	if scalar is Object: return scalar
	var current: Variant = rig_type(receiver)
	if kind(current) != "EnumItem": return current
	# Logical no-op must not normalize storage, notify or mark replication dirty.
	if current.value() == scalar: return true
	return receiver.call("_set_humanoid_rig_type_scalar", scalar)

func _rig_type_argument(value: Variant) -> Variant:
	var prefix := "Unable to assign property RigType. "
	if kind(value) == "EnumItem":
		var scalar: Variant = registry.coerce(value, "HumanoidRigType")
		if scalar != null: return scalar
		var domain: Variant = value.enum_type()
		return _error(prefix + "EnumItem of type HumanoidRigType expected, got an EnumItem of type %s" % (domain.name() if domain != null else "<expired>"))
	if value is int or value is float:
		if not is_finite(float(value)):
			return _error(prefix + "Invalid value -2147483648 for enum HumanoidRigType")
		if float(value) < -2147483648.0 or float(value) >= 2147483648.0:
			return _error("RobloxParity.EnumItem: large RigType numeric conversion is not implemented")
		var scalar := int(value)
		if registry.item_from_value("HumanoidRigType", scalar) != null: return scalar
		return _error(prefix + "Invalid value %d for enum HumanoidRigType" % scalar)
	if value is String:
		var item: Variant = registry.item("HumanoidRigType", value)
		if item != null: return item.value()
		if value in ["0", "1"]: return value.to_int()
		return _error(prefix + 'Invalid value "%s" for enum HumanoidRigType' % value)
	return _error("RobloxParity.EnumItem: this RigType input conversion is not implemented")

func track_connection(connection: Variant) -> Variant:
	if connection is Object and is_instance_valid(connection):
		_connection_registrations += 1
		if _connection_registrations % 64 == 0:
			var live: Array[WeakRef] = []
			for reference in _connections:
				var current: Variant = reference.get_ref()
				if current != null and bool(current.Connected): live.append(reference)
			_connections = live
		_connections.append(weakref(connection))
	return connection

func disconnect_connections() -> void:
	# Release Lua callables before the LuaAPI enters the teardown quarantine.
	for reference in _connections:
		var connection: Variant = reference.get_ref()
		if is_instance_valid(connection): connection.call("Disconnect")
	_connections.clear()

func state_item(value: Variant) -> Variant:
	var item: Variant = registry.to_boundary(value, "HumanoidStateType", REGISTRY.ROBLOX_PARITY_ENUM_ITEM)
	return item if item != null else _error("RobloxParity.EnumItem: backend returned an unknown HumanoidStateType")

func call_humanoid(method: String, tuple: Variant) -> Variant:
	var args: Array = tuple.to_array()
	if args.is_empty() or not is_humanoid(args[0]):
		return _error("Expected ':' not '.' calling member function %s" % method)
	var receiver: Object = args[0]
	if method == "GetState": return state_item(receiver.call("GetState"))
	# Native checks argument 2 before argument 1 for SetStateEnabled.
	var enabled: Variant = null
	if method == "SetStateEnabled":
		if args.size() < 3 or args[2] == null: return _error("Argument 2 missing or nil")
		enabled = _enabled_argument(args[2])
		if enabled is Object: return enabled
	if args.size() < 2 or args[1] == null:
		if method == "ChangeState": return _empty_tuple()
		return _error("Argument 1 missing or nil")
	var state: Variant = _state_argument(args[1])
	if state is Object: return state
	if state is StringName and state == OPAQUE_ENABLED_STATE:
		# Native accepts opaque state strings for enabled flags without storing
		# a new flag or emitting StateEnabledChanged. Do not send a fake state
		# into the motor; ChangeState physical behavior is not established here.
		if method == "GetStateEnabled": return true
		if method == "SetStateEnabled": return _empty_tuple()
		return _error("RobloxParity.EnumItem: noncanonical ChangeState strings are not implemented")
	match method:
		"ChangeState": receiver.call("ChangeState", state)
		"SetStateEnabled": receiver.call("SetStateEnabled", state, enabled)
		"GetStateEnabled": return receiver.call("GetStateEnabled", state)
		_: return _error("RobloxParity.EnumItem: unknown Humanoid method")
	return _empty_tuple()

func _state_argument(value: Variant) -> Variant:
	if kind(value) == "EnumItem":
		var scalar: Variant = registry.coerce(value, "HumanoidStateType")
		if scalar != null: return scalar
		var domain: Variant = value.enum_type()
		return _error("Unable to cast %s to HumanoidStateType" % (domain.name() if domain != null else "EnumItem"))
	if value is int or value is float:
		# Only measured canonical range and positive fractional truncation.
		if is_finite(float(value)) and float(value) >= 0.0 and float(value) < 19.0:
			var item: Variant = registry.item_from_value("HumanoidStateType", int(value))
			if item != null: return item.value()
		return _error("Unable to cast double to HumanoidStateType")
	if value is String:
		var item: Variant = registry.item("HumanoidStateType", value)
		if item != null: return item.value()
		# Native treats opaque strings unlike property setters; do not int().
		return OPAQUE_ENABLED_STATE
	if value is bool: return _error("Unable to cast bool to HumanoidStateType")
	if value is Array or value is Dictionary: return _error("Unable to cast Array to HumanoidStateType")
	return _error("RobloxParity.EnumItem: Humanoid state input type is not implemented")

func _enabled_argument(value: Variant) -> Variant:
	if value is bool: return value
	if value is String and value == "false": return false
	if (value is int or value is float) and value == 0: return false
	if value is Array or value is Dictionary: return _error("Unable to cast Array to bool")
	return _error("RobloxParity.EnumItem: this enabled argument coercion is not implemented")

func _empty_tuple() -> Variant:
	var tuple: Variant = ClassDB.instantiate("LuaTuple")
	return tuple

func _error(message: String) -> Variant:
	var error_: Variant = ClassDB.instantiate("LuaError")
	error_.set_message(message)
	return error_

static func type_setup() -> String:
	return """
    local enum_kind = __bobux_enum_kind
    local function install_enum_adapter()
        local humanoid, invoke, state_item, remote = __bobux_enum_humanoid, __bobux_enum_call, __bobux_enum_state, __bobux_enum_remote
        local camera,camera_get,camera_set=__bobux_enum_camera,__bobux_enum_camera_get,__bobux_enum_camera_set
        local rig_get,rig_set=__bobux_enum_rig_get,__bobux_enum_rig_set
        local meta = getmeta(__bobux_enum_sample)
        local index = meta.__index
        local domains = setmetatable({}, {__mode='k'})
        local methods = {GetState=true, ChangeState=true, GetStateEnabled=true, SetStateEnabled=true}
        local enum_methods = {GetEnumItems=true, FromName=true, FromValue=true, GetEnums=true}
        local signals = {Connect='__bobux_connect', connect='__bobux_connect', Once='__bobux_once', Wait='__bobux_signal_wait', wait='__bobux_signal_wait'}
        local transports = {FireServer=true, FireClient=true, FireAllClients=true, InvokeServer=true, InvokeClient=true, DispatchPacked=true, DispatchBoxed=true}
        local function value_kind(value)
            -- Native getVariant recursively converts tables before GDScript
            -- gets control. Classify userdata only, including error operands.
            if type(value)~='userdata' then return '' end
            return enum_kind(value)
        end
        local function operand_type(value)
            local kind=value_kind(value)
            return kind~='' and kind or type(value)
        end
        local function namespace_operator(a,b,operation)
            local left,right=value_kind(a),value_kind(b)
            if left=='Enum' or left=='Enums' or right=='Enum' or right=='Enums' then
                -- Enum/Enums operators were not measured. Fail in Lua before
                -- the generic native fallback converts a cyclic operand.
                error('RobloxParity.EnumItem: operator '..operation..' on enum namespaces is not implemented',0)
            end
        end
        local function enum_method_call(member, key, ...)
            local count=select('#',...)
            local receiver,argument=...
            local expected=key=='GetEnums' and 'Enums' or 'Enum'
            if count==0 then
                error("missing argument #1 to '"..key.."' ("..expected.." expected)",0)
            end
            if value_kind(receiver)~=expected then
                error("invalid argument #1 to '"..key.."' ("..expected.." expected, got "..operand_type(receiver)..")",0)
            end
            if key=='GetEnums' or key=='GetEnumItems' then return member(receiver) end
            local argument_type=key=='FromName' and 'string' or 'number'
            if count<2 then
                error("missing argument #2 to '"..key.."' ("..argument_type.." expected)",0)
            end
            if type(argument)~=argument_type then
                error("invalid argument #2 to '"..key.."' ("..argument_type.." expected, got "..operand_type(argument)..")",0)
            end
            -- Native ignores extras. In particular, do not convert cycles in
            -- ignored args, wrong receivers, or invalid table arguments.
            return member(receiver,argument)
        end
        local function contains_enum(value, visited)
            -- Do not send Lua tables to a native classifier: getVariant walks
            -- tables and a cyclic payload would recurse before this guard.
            if value_kind(value) ~= '' then return true end
            if type(value) ~= 'table' or visited[value] then return false end
            visited[value] = true
            for k, v in pairs(value) do
                if contains_enum(k, visited) or contains_enum(v, visited) then return true end
            end
            return false
        end
        local function validate_remote(value)
            if contains_enum(value,{}) then
                error('RobloxParity.EnumItem: remote enum transport is not implemented',0)
            end
        end
        local function fovmode_read(value)
            local number=index(value,'FieldOfViewMode')
            local domain=Enum.FieldOfViewMode
            local item=({[0]=domain.Vertical,domain.Diagonal,domain.MaxAxis})[number]
            if not item then error('Camera.FieldOfViewMode has invalid backend state',0) end
            return item
        end
        local function camera_write(value,key,replacement)
            if key~='FieldOfViewMode' and key~='CameraType' then return false end
            if type(value)~='userdata' or not camera(value) then return false end
            if key=='FieldOfViewMode' then
                local number=replacement
                if value_kind(replacement)=='EnumItem' then
                    if replacement.EnumType~=Enum.FieldOfViewMode then
                        error('Unable to assign Camera.FieldOfViewMode: expected Enum.FieldOfViewMode',0)
                    end
                    number=replacement.Value
                end
                if type(number)~='number' or not (number==0 or number==1 or number==2) then
                    error('Unable to assign Camera.FieldOfViewMode: expected enum or valid scalar',0)
                end
                local setter=index(value,'SetProperty')
                if not setter(value,key,number) then error('Camera.FieldOfViewMode requires a perspective camera',0) end
                return true
            end
            if key~='CameraType' then return false end
            local kind=type(replacement)
            if kind=='table' or kind=='nil' or kind=='boolean' then
                error('Unable to assign property CameraType. EnumItem, number, or string expected, got '..kind,0)
            end
            if kind~='number' and kind~='string' and value_kind(replacement)~='EnumItem' then
                error('RobloxParity.EnumItem: this CameraType input conversion is not implemented',0)
            end
            camera_set(value,replacement)
            return true
        end
        local function rig_write(value,key,replacement)
            if key~='RigType' or type(value)~='userdata' or not humanoid(value) then return false end
            local kind=type(replacement)
            if kind=='table' or kind=='nil' or kind=='boolean' then
                error('Unable to assign property RigType. EnumItem, number, or string expected, got '..kind,0)
            end
            if kind~='number' and kind~='string' and value_kind(replacement)~='EnumItem' then
                error('RobloxParity.EnumItem: this RigType input conversion is not implemented',0)
            end
            rig_set(value,replacement)
            return true
        end
        meta.__index = function(value, key)
            local kind = value_kind(value)
            if kind ~= '' then
                if type(key)~='string' then
                    error('RobloxParity.EnumItem: nonstring enum members are not implemented',0)
                end
                local member = index(value, key)
                if (kind == 'Enum' or kind == 'Enums') and enum_methods[key] then
                    return function(...) return enum_method_call(member,key,...) end
                end
                return member
            end
            if key=='FieldOfViewMode' and camera(value) then return fovmode_read(value) end
            if key=='CameraType' and camera(value) then return camera_get(value) end
            if key=='RigType' and humanoid(value) then return rig_get(value) end
            if (key=='GetProperty' or key=='SetProperty') and (camera(value) or humanoid(value)) then
                local receiver_is_camera=camera(value)
                local member=index(value,key)
                return function(...)
                    local receiver,property,replacement=...
                    if type(receiver)=='string' then
                        -- Bobux's existing bound-dot extension convenience.
                        receiver,property,replacement=value,receiver,property
                    end
                    if type(receiver)~='userdata' or type(property)~='string' or
                        (receiver_is_camera and not camera(receiver)) or (not receiver_is_camera and not humanoid(receiver)) then
                        error('RobloxParity.EnumItem: '..(receiver_is_camera and 'Camera' or 'Humanoid')..' property extension receiver/name is not implemented',0)
                    end
                    if property=='RigType' and not receiver_is_camera then
                        if key=='GetProperty' then return rig_get(receiver) end
                        rig_write(receiver,property,replacement)
                        return true
                    end
                    if property=='FieldOfViewMode' and receiver_is_camera then
                        if key=='GetProperty' then return fovmode_read(receiver) end
                        camera_write(receiver,property,replacement)
                        return true
                    end
                    if property=='CameraType' and receiver_is_camera then
                        if key=='GetProperty' then return camera_get(receiver) end
                        camera_write(receiver,property,replacement)
                        return true
                    end
                    if key=='GetProperty' then return member(receiver,property) end
                    return member(receiver,property,replacement)
                end
            end
            if methods[key] and humanoid(value) then
                return function(...)
                    local count=select('#',...)
                    local receiver,state,enabled=...
                    if type(receiver)~='userdata' or not humanoid(receiver) then
                        error("Expected ':' not '.' calling member function "..key,0)
                    end
                    if key=='GetState' then return invoke(key,receiver) end
                    if key=='SetStateEnabled' then
                        if type(enabled)=='table' then error('Unable to cast Array to bool',0) end
                        if count<3 or enabled==nil then return invoke(key,receiver) end
                        if type(state)=='table' then error('Unable to cast Array to HumanoidStateType',0) end
                        return invoke(key,receiver,state,enabled)
                    end
                    if type(state)=='table' then error('Unable to cast Array to HumanoidStateType',0) end
                    if count<2 then return invoke(key,receiver) end
                    return invoke(key,receiver,state)
                end
            end
            local member = index(value, key)
            if (key == 'StateChanged' or key == 'StateEnabledChanged') and humanoid(value) then
                domains[member] = key == 'StateChanged' and {true,true} or {true,false}
            elseif key == 'TeleportInitFailed' and member ~= nil and index(value, 'ClassName') == 'TeleportService' then
                domains[member] = 'TeleportResult'
            elseif key == 'MessageOut' and member ~= nil and index(value, 'ClassName') == 'LogService' then
                domains[member] = 'MessageType'
            elseif (key=='GamepadConnected' or key=='GamepadDisconnected' or key=='LastInputTypeChanged') and member~=nil and index(value,'ClassName')=='UserInputService' then
                domains[member] = 'UserInputType'
            elseif (key=='InputBegan' or key=='InputEnded' or key=='InputChanged') and member~=nil and index(value,'ClassName')=='UserInputService' then
                domains[member] = 'InputObject'
            elseif signals[key] and domains[value] then
                return function(...) return bindings_for_call()[signals[key]](...) end
            elseif transports[key] and remote(value) then
                -- Until tagged codec + negotiation exist, fail before Object
                -- payloads reach the old serializer and silently become nil.
                return function(...)
                    for i=1,select('#',...) do
                        if contains_enum(select(i,...), {}) then
                            error('RobloxParity.EnumItem: remote enum transport is not implemented', 0)
                        end
                    end
                    return member(...)
                end
            end
            return member
        end
        local newindex, call = meta.__newindex, meta.__call
        meta.__newindex = function(value,key,replacement)
            if value_kind(value)~='' then
                if type(key)~='string' then
                    error('RobloxParity.EnumItem: nonstring enum members are not implemented',0)
                end
                -- All enum writes are readonly; kernel ignores the value.
                return newindex(value,key,nil)
            end
            if camera_write(value,key,replacement) then return end
            if rig_write(value,key,replacement) then return end
            return newindex(value,key,replacement)
        end
        meta.__call = function(value,...)
            if value_kind(value)~='' then
                error('RobloxParity.EnumItem: calling enum values is not implemented',0)
            end
            return call(value,...)
        end
        local function signal_args(signal, packed)
            local schema = domains[signal]
            if schema == 'UserInputType' then
                packed[1] = Enum.UserInputType:FromValue(packed[1])
            elseif schema == 'InputObject' then
                packed[1] = input_api.typed(packed[1])
            elseif schema == 'TeleportResult' or schema == 'MessageType' then
                packed[2] = Enum[schema]:FromValue(packed[2])
            elseif schema then
                for i=1,math.min(#schema,packed.n) do
                    if schema[i] then packed[i] = state_item(packed[i]) end
                end
            end
            return packed
        end
        for key, operation in pairs({__add='add',__sub='sub',__mul='mul',__div='div'}) do
            local previous = meta[key]
            meta[key] = function(a,b)
                if value_kind(a)=='EnumItem' or value_kind(b)=='EnumItem' then
                    error('attempt to perform arithmetic ('..operation..') on '..operand_type(a)..' and '..operand_type(b),0)
                end
                namespace_operator(a,b,operation)
                return previous(a,b)
            end
        end
        for key, operation in pairs({__lt='<',__le='<='}) do
            local previous = meta[key]
            meta[key] = function(a,b)
                if value_kind(a)=='EnumItem' or value_kind(b)=='EnumItem' then
                    error('attempt to compare '..operand_type(a)..' '..operation..' '..operand_type(b),0)
                end
                namespace_operator(a,b,operation)
                return previous(a,b)
            end
        end
        local unm, concat = meta.__unm, meta.__concat
        meta.__unm = function(value)
            if value_kind(value)=='EnumItem' then error('attempt to perform arithmetic (unm) on EnumItem',0) end
            namespace_operator(value,nil,'unm')
            return unm(value)
        end
        meta.__concat = function(a,b)
            if value_kind(a)=='EnumItem' or value_kind(b)=='EnumItem' then
                error('attempt to concatenate '..operand_type(a)..' with '..operand_type(b),0)
            end
            namespace_operator(a,b,'..')
            return concat(a,b)
        end
        for key,operation in pairs({__mod='%',__pow='^',__idiv='//'}) do
            local previous=meta[key]
            meta[key]=function(a,b)
                if value_kind(a)=='EnumItem' or value_kind(b)=='EnumItem' then
                    error('RobloxParity.EnumItem: operator '..operation..' is not implemented',0)
                end
                namespace_operator(a,b,operation)
                return previous(a,b)
            end
        end
        return {
            validate_remote = validate_remote,
            rig_write = rig_write,
            camera_write = camera_write,
            raw_member = index,
            signal_args = signal_args,
        }
    end
    if enum_kind then
        local adapter
        if install_metatables then
            adapter = install_enum_adapter()
            if shared_context then dispatch.enum_adapter = adapter end
        else
            adapter = dispatch.enum_adapter
        end
        __bobux_enum_validate_remote = adapter.validate_remote
        __bobux_enum_rig_write = adapter.rig_write
        __bobux_enum_camera_write = adapter.camera_write
        __bobux_enum_raw_member = adapter.raw_member
        __bobux_enum_signal_args = adapter.signal_args
        __bobux_enum_kind, __bobux_enum_humanoid, __bobux_enum_call, __bobux_enum_state, __bobux_enum_sample, __bobux_enum_remote = nil,nil,nil,nil,nil,nil
        __bobux_enum_camera,__bobux_enum_camera_get,__bobux_enum_camera_set=nil,nil,nil
        __bobux_enum_rig_get,__bobux_enum_rig_set=nil,nil
    end
"""
