extends RefCounted
## Existing numeric profile: measured missing names, with explicit legacy IDs retained.
const Namespace=preload("res://addons/roblox_runtime/enums/roblox_enum_namespace.gd")
const Registry=preload("res://addons/roblox_runtime/enums/roblox_enum_registry.gd")
static var _domains:Dictionary={}
static func domain(name_:String)->Variant:
	if not Namespace.DEFINITIONS.has(name_):return null
	if not _domains.has(name_):
		var values:Dictionary={}
		for pair in Namespace.DEFINITIONS[name_]:values[pair[0]]=int(pair[1])
		for alias_ in Registry.ALIASES.get(name_,{}):values[alias_]=values[Registry.ALIASES[name_][alias_]]
		_domains[name_]=values
	return _domains[name_]
static func type_setup()->String:
	return """
    local enum_kind=nil
    local numeric_domain=__bobux_enum_numeric_domain
    __bobux_enum_numeric_domain=nil
    if numeric_domain then
        local function enrich(name,values)
            local loaded=false
            return setmetatable(values,{__index=function(target,key)
                if not loaded then
                    loaded=true
                    local measured=numeric_domain(name)
                    if measured then
                        for member,id in pairs(measured) do
                            if rawget(target,member)==nil then rawset(target,member,id) end
                        end
                    end
                end
                return rawget(target,key)
            end})
        end
        for name,values in pairs(Enum) do
            if type(values)=='table' then enrich(name,values) end
        end
        setmetatable(Enum,{__index=function(target,key)
            if type(key)~='string' then return nil end
            local values=numeric_domain(key)
            if values~=nil then
                values=enrich(key,values)
                rawset(target,key,values)
            end
            return values
        end})
    end
"""
