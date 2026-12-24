extends Node
## Local selection/preview and authenticated, short-lived room appearance tickets.
## The room server remains the authority for another peer's visible skin.
const Catalog = preload("res://scripts/avatar/character_skin_catalog.gd")
const Ticket = preload("res://scripts/avatar/appearance_ticket.gd")
signal selection_changed(skin_id: String, emotion: Dictionary)
signal availability_changed()

var last_error := ""
var _tickets: Dictionary = {}
var _request_serial := 0

const VISUAL_ADAPTER := "res://scripts/avatar/skins/rem_skin.gd"
var _entitled_account := ""
var _entitled := false
var _entitlement_checked_at := 0
var _entitlement_fetching := false
var _entitlement_epoch := 0
const ENTITLEMENT_TTL_MS := 60000

func _ready() -> void:
	var cloud := get_node_or_null("/root/CloudAPI")
	if cloud != null:
		cloud.auth_session_ready.connect(func(_session:Dictionary): _invalidate_entitlements(); ensure_entitlements.call_deferred())
		cloud.profile_authenticated.connect(func(_profile:Dictionary): ensure_entitlements.call_deferred())
		cloud.auth_session_failed.connect(func(_reason:String): _invalidate_entitlements())

func _invalidate_entitlements() -> void:
	_entitlement_epoch += 1
	_entitled_account = ""
	_entitled = false
	_entitlement_checked_at = 0
	_tickets.clear()
	availability_changed.emit()

func _authenticated_account() -> String:
	var session:=get_node_or_null("/root/UserSession")
	var cloud:=get_node_or_null("/root/CloudAPI")
	if session==null or cloud==null or not cloud.has_authenticated_session() or not session.is_logged_in: return ""
	var id:=str(cloud.get_current_user_id())
	return id if not id.is_empty() and id==str(session.user_id) else ""

func _has_entitlement() -> bool:
	var id:=_authenticated_account()
	return not id.is_empty() and id==_entitled_account and _entitled and Time.get_ticks_msec()-_entitlement_checked_at<ENTITLEMENT_TTL_MS and ResourceLoader.exists(VISUAL_ADAPTER)

func ensure_entitlements() -> bool:
	var account:=_authenticated_account()
	if account.is_empty() or not ResourceLoader.exists(VISUAL_ADAPTER): return false
	if account==_entitled_account and Time.get_ticks_msec()-_entitlement_checked_at<ENTITLEMENT_TTL_MS: return _entitled
	var deadline:=Time.get_ticks_msec()+5000
	while _entitlement_fetching:
		if Time.get_ticks_msec()>=deadline or _authenticated_account()!=account: return false
		await get_tree().process_frame
		if account==_entitled_account and Time.get_ticks_msec()-_entitlement_checked_at<ENTITLEMENT_TTL_MS: return _entitled
	_entitlement_fetching = true
	var epoch := _entitlement_epoch
	var cloud:=get_node_or_null("/root/CloudAPI")
	var result:Dictionary=await cloud._request_authenticated_auth_json("/avatar/v1/skins",HTTPClient.METHOD_GET,null,"character_skin_entitlements",4.0)
	_entitlement_fetching=false
	if epoch!=_entitlement_epoch or _authenticated_account()!=account: return false
	var allowed:=false
	var data:Variant=result.get("data",{})
	if result.get("ok",false) and data is Dictionary:
		var choices:Variant=data.get("available_skins",[])
		if choices is Array:
			for entry in choices:
				if entry is Dictionary and entry.get("id","")==Catalog.REM_ID and entry.get("personal",false)==true: allowed=true
	_entitled_account=account
	_entitled=allowed
	_entitlement_checked_at=Time.get_ticks_msec()
	availability_changed.emit()
	return _entitled

func selected_skin_id() -> String:
	var session:=get_node_or_null("/root/UserSession")
	return Catalog.resolve_skin_id(_has_entitlement(),session.avatar_data) if session!=null else ""

func selected_emotion() -> Dictionary:
	return Catalog.sanitize_emotion({})

func available_skins() -> Array[Dictionary]:
	if not _authenticated_account().is_empty(): ensure_entitlements.call_deferred()
	return Catalog.local_choices(_has_entitlement())

func select_skin(skin_id:String,emotion:Dictionary={}) -> bool:
	var canonical:=Catalog.normalize_id(skin_id)
	if not skin_id.is_empty() and canonical.is_empty(): return false
	var session:=get_node_or_null("/root/UserSession")
	if _authenticated_account().is_empty() or session==null: return false
	if not canonical.is_empty() and not _has_entitlement(): return false
	session.avatar_data["character_skin_id"]=canonical
	session.avatar_data["character_skin_choice_explicit"]=true
	session.avatar_data["character_emotion"]=Catalog.sanitize_emotion(emotion)
	session.save_profile()
	session.apply_avatar_to_game_state()
	_tickets.clear()
	_request_serial+=1
	last_error=""
	selection_changed.emit(canonical,selected_emotion())
	return true

func cancel_room_appearance_requests() -> void:
	_request_serial += 1
	_tickets.clear()

func prepare_room_appearance(room_id: String, challenge: String = "") -> Dictionary:
	if not Ticket.valid_challenge(challenge): return {}
	if not await ensure_entitlements(): return {}
	var chosen := selected_skin_id()
	if chosen.is_empty(): return {}
	var cached := get_room_appearance(room_id, challenge)
	if not cached.is_empty(): return cached
	var cloud := get_node_or_null("/root/CloudAPI")
	if cloud == null or not cloud.has_authenticated_session():
		last_error = "Для персонального скина войдите в аккаунт Bobux."
		return {}
	var serial := _request_serial
	var account_id: String = cloud.get_current_user_id()
	var endpoint: String = str(cloud.project_url).trim_suffix("/") + "/avatar/v1/appearance-ticket"
	var result: Dictionary = await cloud._request_authenticated_auth_json(endpoint,HTTPClient.METHOD_POST,{"skin_id":chosen,"room_id":room_id,"challenge":challenge},"character_appearance_ticket",4.0)
	if serial != _request_serial or selected_skin_id() != chosen or cloud.get_current_user_id() != account_id: return {}
	var data: Variant = result.get("data",{})
	if not result.get("ok",false) or not (data is Dictionary) or not (data.get("ticket") is String):
		last_error = "Сервер пока не подтвердил персональный скин. В режиме будет обычный персонаж."
		return {}
	var expires := int(data.get("expires_at",0))
	if expires <= int(Time.get_unix_time_from_system())+5 or str(data.get("skin_id","")) != chosen: return {}
	_tickets[room_id + ":" + challenge] = {"skin_id":chosen,"appearance_ticket":data.ticket,"expires_at":expires,"account_id":account_id,"emotion":selected_emotion()}
	return get_room_appearance(room_id, challenge)

func get_room_appearance(room_id: String, challenge: String = "") -> Dictionary:
	if not Ticket.valid_challenge(challenge): return {}
	var cache_key := room_id + ":" + challenge
	var entry: Dictionary = _tickets.get(cache_key,{})
	var cloud := get_node_or_null("/root/CloudAPI")
	if entry.is_empty() or cloud == null: return {}
	if int(entry.get("expires_at",0)) <= int(Time.get_unix_time_from_system())+5 or entry.get("account_id","") != cloud.get_current_user_id() or entry.get("skin_id","") != selected_skin_id():
		_tickets.erase(cache_key)
		return {}
	return {"skin_id":entry.skin_id,"appearance_ticket":entry.appearance_ticket,"emotion":Catalog.sanitize_emotion(entry.emotion)}

func preview_appearance(profile: Dictionary) -> Dictionary:
	var resolved := profile.duplicate(true)
	var account_id := Catalog.profile_account_id(profile)
	var session := get_node_or_null("/root/UserSession")
	var cloud := get_node_or_null("/root/CloudAPI")
	if session != null and cloud != null and not account_id.is_empty() and account_id == str(session.user_id) and account_id == str(cloud.get_current_user_id()):
		resolved["avatar_data"] = session.avatar_data
		# The local acknowledged selection takes priority over a cached outfit.
		resolved.erase("avatar_outfit")
	return {"skin_id":selected_skin_id() if account_id == _authenticated_account() else "", "emotion":Catalog.sanitize_emotion({})}

func configure_preview(actor: Node, profile: Dictionary) -> void:
	if not is_instance_valid(actor): return
	var appearance := preview_appearance(profile)
	actor.set("is_ui_preview",true)
	actor.set_meta("bobux_preview_account_id",Catalog.profile_account_id(profile))
	actor.set_meta("bobux_preview_skin_id",appearance.skin_id)
	actor.set_meta("bobux_preview_skin_emotion",appearance.emotion)
	# Ready previews run their standard pose only once. Refresh explicitly when
	# switching viewed accounts or selecting the standard character again.
	if actor.is_inside_tree(): update_player(actor)

func appearance_for_actor(actor: Node) -> Dictionary:
	if bool(actor.get("is_ui_preview")):
		return {"skin_id":Catalog.normalize_id(actor.get_meta("bobux_preview_skin_id","")),"emotion":Catalog.sanitize_emotion(actor.get_meta("bobux_preview_skin_emotion",{}))}
	var api: MultiplayerAPI = actor.multiplayer
	var connected := api != null and api.has_multiplayer_peer() and not api.multiplayer_peer is OfflineMultiplayerPeer
	if connected:
		var network := get_node_or_null("/root/NetworkManager")
		if network == null: return {}
		return network.get_peer_appearance(actor.get_multiplayer_authority()) if network.has_method("get_peer_appearance") else {}
	if actor.has_method("_is_local_authority_safe") and not actor._is_local_authority_safe(): return {}
	return {"skin_id":selected_skin_id(),"emotion":selected_emotion()}

func update_player(actor: Node3D) -> void:
	var appearance := appearance_for_actor(actor)
	var wanted := Catalog.normalize_id(appearance.get("skin_id",""))
	var controller: Variant = actor.get_meta("_bobux_skeletal_skin") if actor.has_meta("_bobux_skeletal_skin") else null
	if not is_instance_valid(controller): controller = null
	if wanted.is_empty() or not ResourceLoader.exists(VISUAL_ADAPTER):
		if controller != null:
			controller.restore_default_visuals()
			controller.queue_free()
			actor.remove_meta("_bobux_skeletal_skin")
		return
	if controller == null:
		var script_path := VISUAL_ADAPTER
		if not ResourceLoader.exists(script_path): return
		var skin_script: Script = load(script_path)
		controller = skin_script.new()
		controller.name = "SkeletalCharacterSkin"
		controller.set_meta("bobux_runtime_generated",true)
		actor.visuals.add_child(controller)
		if not controller.configure(actor):
			controller.queue_free()
			return
		actor.set_meta("_bobux_skeletal_skin",controller)
	controller.set_emotion(Catalog.sanitize_emotion(appearance.get("emotion",{})))
	controller.hide_default_visuals()
