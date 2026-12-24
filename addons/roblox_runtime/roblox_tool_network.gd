extends RefCounted
## Tool input is a bounded engine message, never a client-supplied property edit.
const MESSAGE="__bobux_tool_input_v1"
const STATE_MESSAGE="__bobux_tool_state_v1"
const ACTIONS=["equip","unequip","activate","deactivate"]
static func send(bridge:Node,tool:Node,action:String)->bool:
	var applying:Dictionary=bridge._applying_tool_state
	if applying.get("tool")==tool and applying.get("action")==action and not bool(applying.get("consumed",false)):
		applying["consumed"]=true
		return false
	if action in ACTIONS and bridge.role(tool)=="server" and bridge.networked():return _send_state(bridge,tool,action)
	if action not in ACTIONS or bridge.role(tool)!="client" or not bridge.networked() or bridge._client.is_empty():return false
	var state:Dictionary=bridge._client
	if not bool(state.get("ready",false)):return false
	var ref:=str(tool.get_meta("roblox_ref",""))
	var actor_token:=int(state.get("actor_token",0))
	if ref.is_empty() or actor_token<=0:return false
	var sequence:=int(state.get("tool_input_sequence",0))+1
	state["tool_input_sequence"]=sequence
	var predicted:Dictionary=state.get("predicted_tool_inputs",{})
	predicted[sequence]=[ref,action]
	while predicted.size()>128:predicted.erase(predicted.keys()[0])
	state["predicted_tool_inputs"]=predicted
	bridge._remote_call.rpc_id(1,str(state.room),ref,MESSAGE,[action,int(state.token),actor_token,sequence],0)
	return true
static func receive(bridge:Node,sender:int,room:String,ref:String,args:Array,ticket:int)->void:
	if not bridge.multiplayer.is_server() or ticket!=0 or room!=bridge._room_for_peer(sender):return
	if args.size()!=4 or not args[0] is String or args[0] not in ACTIONS:return
	for index in [1,2,3]:
		if not args[index] is int or args[index]<=0:return
	var sub:Dictionary=bridge._subscriptions.get(sender,{})
	if sub.is_empty() or sub.get("room")!=room or int(sub.get("token",0))!=args[1]:return
	if args[3]<=int(sub.get("tool_input_sequence",0)):return
	var state:Dictionary=bridge._rooms.get(room,{})
	if state.is_empty():return
	var player:Node=state.nodes.get("player:%d"%sender)
	var tool:Node=state.nodes.get(ref)
	var engine:Node=bridge.get_node("/root/LuaScriptEngine")
	if not is_instance_valid(player) or not is_instance_valid(tool) or not engine._is_tool_node(tool):return
	var character:Node=engine._bound_character_for_player(player)
	if not is_instance_valid(character) or character.get_multiplayer_authority()!=sender:return
	if not bridge._current_server_character(character,sender,room) or bridge._humanoid_actor_token(character)!=args[2]:return
	var backpack:=player.get_node_or_null("Backpack")
	if tool.get_parent()!=backpack and tool.get_parent()!=character:return
	sub["tool_input_sequence"]=args[3]
	var previous:Dictionary=bridge._tool_input_origin
	bridge._tool_input_origin={"peer":sender,"ref":ref,"action":args[0],"sequence":args[3]}
	match args[0]:
		"equip":engine.equip_local_tool(tool,state.workspace,character)
		"unequip":engine.unequip_local_tool(tool,state.workspace)
		"activate":engine.activate_local_tool(tool,state.workspace)
		"deactivate":engine.deactivate_local_tool(tool,state.workspace)
	bridge._tool_input_origin=previous

static func _send_state(bridge:Node,tool:Node,action:String)->bool:
	var engine:Node=bridge.get_node("/root/LuaScriptEngine")
	var inventory:Dictionary=engine._tool_inventory_state(tool)
	var player:Node=inventory.get("local_player")
	var character:Node=inventory.get("character")
	if not is_instance_valid(player) or not is_instance_valid(character):return false
	var peer:=int(player.get_meta("bobux_peer_id",0))
	var sub:Dictionary=bridge._subscriptions.get(peer,{})
	if sub.is_empty() or not bridge.multiplayer.get_peers().has(peer):return false
	var room:=str(sub.get("room",""))
	if room!=bridge._room_for_peer(peer) or not bridge._current_server_character(character,peer,room):return false
	var ref:=str(tool.get_meta("roblox_ref",""))
	if ref.is_empty():return false
	var sequence:=int(sub.get("tool_state_sequence",0))+1
	sub["tool_state_sequence"]=sequence
	var origin:Dictionary=bridge._tool_input_origin
	var acknowledgment:=0
	if origin.get("peer")==peer and origin.get("ref")==ref and origin.get("action")==action:
		acknowledgment=int(origin.get("sequence",0))
		bridge._tool_input_origin={}
	bridge._remote_call.rpc_id(peer,room,ref,STATE_MESSAGE,[action,int(sub.token),bridge._humanoid_actor_token(character),sequence,acknowledgment],0)
	return true

static func receive_state(bridge:Node,sender:int,room:String,ref:String,args:Array,ticket:int)->void:
	if bridge.multiplayer.is_server() or sender!=1 or ticket!=0 or bridge._client.is_empty():return
	var state:Dictionary=bridge._client
	if str(state.room)!=room or args.size()!=5 or not args[0] is String or args[0] not in ACTIONS:return
	for index in [1,2,3,4]:
		if not args[index] is int or args[index]<(0 if index==4 else 1):return
	if int(state.token)!=args[1] or args[3]<=int(state.get("tool_state_sequence",0)):return
	if int(state.get("actor_token",0))>0 and int(state.actor_token)!=args[2]:return
	state["tool_state_sequence"]=args[3]
	var predicted:Dictionary=state.get("predicted_tool_inputs",{})
	if args[4]>0 and predicted.get(args[4])==[ref,args[0]]:
		predicted.erase(args[4])
		return
	var pending:Array=state.get("pending_tool_states",[])
	if pending.size()>=64:pending.pop_front()
	pending.append({"ref":ref,"args":args.duplicate(),"expires":Time.get_ticks_msec()+5000})
	state["pending_tool_states"]=pending
	flush_pending(bridge)

static func flush_pending(bridge:Node)->void:
	if bridge._client.is_empty() or not bridge._applying_tool_state.is_empty():return
	var state:Dictionary=bridge._client
	if not bool(state.get("ready",false)):return
	var pending:Array=state.get("pending_tool_states",[])
	if pending.is_empty():return
	var engine:Node=bridge.get_node("/root/LuaScriptEngine")
	var inventory:Dictionary=engine.get_local_inventory_state(state.workspace)
	var character:Node=inventory.get("character")
	var remaining:Array=[]
	for envelope in pending:
		var args:Array=envelope.args
		if int(envelope.expires)<Time.get_ticks_msec() or int(state.token)!=args[1] or (int(state.get("actor_token",0))>0 and int(state.actor_token)!=args[2]):continue
		var tool:Node=state.nodes.get(envelope.ref)
		if not is_instance_valid(tool) or not is_instance_valid(character) or int(state.get("actor_token",0))<=0:
			remaining.append(envelope)
			continue
		if not engine._is_tool_node(tool) or (tool.get_parent()!=inventory.get("backpack") and tool.get_parent()!=character):continue
		bridge._applying_tool_state={"tool":tool,"action":args[0],"consumed":false}
		match args[0]:
			"equip":engine.equip_local_tool(tool,state.workspace,character)
			"unequip":engine.unequip_local_tool(tool,state.workspace)
			"activate":engine.activate_local_tool(tool,state.workspace)
			"deactivate":engine.deactivate_local_tool(tool,state.workspace)
		bridge._applying_tool_state={}
	state["pending_tool_states"]=remaining
