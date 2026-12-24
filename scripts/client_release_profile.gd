extends RefCounted
## The public baseline uses the canonical service and no private resources.
## This optional assembled-client profile supplies only old public migration
## aliases and UI/resource metadata. It cannot supply credentials or permissions.
const PATH := "res://private_client/official_presentation.json"
const API_ORIGIN := "https://bobux.cc.cd"
const MAX_BYTES := 16384
static var _profile: Dictionary = {}
static var _loaded := false

static func _data() -> Dictionary:
	if _loaded: return _profile
	_loaded=true
	if not FileAccess.file_exists(PATH): return _profile
	var f:=FileAccess.open(PATH,FileAccess.READ)
	if f==null: return _profile
	if f.get_length()>MAX_BYTES:
		f.close()
		return _profile
	var raw: Variant=JSON.parse_string(f.get_as_text())
	f.close()
	if raw is Dictionary: _profile=raw
	return _profile

static func resource_mode() -> String:
	return "authorized-local" if _data().get("resource_profile","")=="authorized-local" else "neutral"

static func legacy_host() -> String:
	# Only a literal IPv4; never an arbitrary URL/authority or credential.
	var host:=str(_data().get("legacy_host",""))
	var parts:=host.split(".")
	if parts.size()!=4: return ""
	for part in parts:
		if not part.is_valid_int() or part!=str(int(part)) or int(part)<0 or int(part)>255: return ""
	return host

static func rebase_legacy(value:String) -> String:
	var host:=legacy_host()
	if host.is_empty(): return value
	for scheme in ["http://","https://"]:
		var prefix:String=scheme+host+"/"
		if value.begins_with(prefix): return API_ORIGIN+"/"+value.trim_prefix(prefix)
	return value

static func legacy_api_origins() -> PackedStringArray:
	var host:=legacy_host()
	return PackedStringArray() if host.is_empty() else PackedStringArray(["https://"+host+"/api","http://"+host+"/api"])

static func template_display_name(name_:String) -> String:
	if resource_mode()=="authorized-local": return name_
	if name_=="Obby 1": return "Starter Course A"
	if name_=="Obby 2": return "Starter Course B"
	return name_

static func template_description(name_:String,actual:String) -> String:
	if resource_mode()=="authorized-local": return actual
	if name_ in ["Obby 1","Obby 2"]: return "Original neutral public starter course"
	if name_ in ["Baseplate","Classic Baseplate"]: return "Original simple public baseplate"
	return actual

static func featured_creator_name() -> String:
	return str(_data().get("featured_creator","")).strip_edges().left(64)

static func featured_creator_ids() -> Array:
	var raw: Variant=_data().get("featured_creator_ids",[])
	return raw.slice(0,10) if raw is Array else []

static func public_support_url(kind:String) -> String:
	var value:=str(_data().get(kind+"_url",""))
	return value if value.begins_with("https://") and not value.contains("@") and not value.contains("\n") else ""
