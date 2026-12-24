extends RefCounted
## Observed execution placement, shared by Studio, Main and dynamic instances.
## This selects a realm; ImportedPlaceNetwork separately enforces authority.
const SERVICES=["Workspace","Players","Lighting","ReplicatedFirst","ReplicatedStorage","ServerScriptService","ServerStorage","StarterGui","StarterPack","StarterPlayer","SoundService","TextChatService"]
static func run_context(properties:Dictionary)->int:
	var value:Variant=properties.get("RunContext",0)
	if value is int or value is float:return int(value)
	if value is String:
		var label:=str(value).trim_prefix("Enum.RunContext.")
		if label.is_valid_int():return label.to_int()
		return {"Legacy":0,"Server":1,"Client":2,"Plugin":3}.get(label,-1)
	return -1
static func enabled(script_:Node)->bool:
	var properties:Dictionary=script_.get_meta("roblox_properties",{})
	return not bool(script_.get_meta("disabled",properties.get("Disabled",not bool(properties.get("Enabled",true)))))
static func realm(script_:Node,local_peer:int,instance_parent:Callable)->String:
	if not is_instance_valid(script_) or script_.is_queued_for_deletion() or not script_.is_inside_tree() or not enabled(script_):return ""
	var class_:String=str(script_.get_meta("roblox_class",script_.get_meta("script_type","")))
	if class_ not in ["Script","LocalScript"]:return ""
	var service:=""
	var player:Node
	var character:=false
	var cursor:=instance_parent.call(script_) as Node
	while cursor!=null:
		var parent_class:=str(cursor.get_meta("roblox_class",""))
		if parent_class=="Player":player=cursor
		var owner_id:=int(cursor.get_meta("bobux_player_instance_id",0))
		if owner_id>0 and is_instance_valid(instance_from_id(owner_id)):
			player=instance_from_id(owner_id)
			character=true
		if parent_class in SERVICES:
			service=parent_class
			break
		cursor=instance_parent.call(cursor) as Node
	if service.is_empty():return ""
	var local_owner:=is_instance_valid(player) and int(player.get_meta("bobux_peer_id",0))==local_peer
	if class_=="LocalScript":
		return "client" if service=="ReplicatedFirst" or local_owner else ""
	match run_context(script_.get_meta("roblox_properties",{})):
		1:return "server"
		2:
			if service in ["ServerStorage","ServerScriptService"] or (is_instance_valid(player) and not local_owner):return ""
			return "client"
		0:return "server" if service in ["Workspace","ServerScriptService"] or is_instance_valid(player) or character else ""
	return ""
static func manifest_candidate(entry:Dictionary,class_:String)->bool:
	var service:=str(entry.get("service_name",""))
	if class_=="Script":
		match run_context(entry.get("properties",{})):
			1:return true
			2:return service not in ["ServerStorage","ServerScriptService"]
			0:return service.is_empty() or service in ["Workspace","ServerScriptService","Players"]
		return false
	return class_=="LocalScript" and (service.is_empty() or service in ["ReplicatedFirst","Players","Workspace"])
