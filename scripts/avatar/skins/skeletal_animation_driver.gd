extends RefCounted
## Uses the imported rig's actual AnimationPlayer through one manually advanced
## AnimationTree. The platform character remains responsible for locomotion.
var tree: AnimationTree
var player: AnimationPlayer
var playback: AnimationNodeStateMachinePlayback
var missing_clips: Array[String] = []
var _states: Dictionary = {}
var _current := ""
var _walk_directional := false
var _run_directional := false
var _rate := 1.0
var _direction := Vector2(0,1)
var _direction_initialized := false

func configure(root: Node3D) -> bool:
	player = _find_player(root)
	if player == null or player.get_animation_list().is_empty(): return false
	player.stop()
	for name in player.get_animation_list():
		var clean := str(name).get_file().split("|")[-1].to_lower()
		if clean.begins_with("idle") or clean.begins_with("walk") or clean.begins_with("run") or clean.begins_with("sprint") or clean.begins_with("seated") or clean.begins_with("sit") or clean.begins_with("climb") or clean.begins_with("swim"):
			player.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	var machine := AnimationNodeStateMachine.new()
	var requests := {
		"Idle":["idle"], "Walk":["walk","walk_forward"], "Run":["run","run_forward","sprint"],
		"Jump":["jump"],"Fall":["fall"],"Land":["land","landing"],
		"Seated":["seated","sit"],"Climb":["climb","climbing"],"Swim":["swim","swimming"],"Dead":["dead","death"]
	}
	var idle := _clip(requests.Idle)
	if idle.is_empty(): idle = str(player.get_animation_list()[0])
	for state in requests:
		var clip := _clip(requests[state])
		if clip.is_empty():
			missing_clips.append(state)
			clip = idle
		_states[state] = clip
		var node: AnimationNode
		if state in ["Walk","Run"]:
			node = _directional(state.to_lower(),clip)
		else:
			var animation := AnimationNodeAnimation.new()
			animation.animation = clip
			node = animation
		machine.add_node(state,node)
	for from in requests:
		for to in requests:
			if from == to: continue
			var transition := AnimationNodeStateMachineTransition.new()
			transition.xfade_time = 0.13 if to not in ["Jump","Land","Dead"] else 0.08
			transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			machine.add_transition(from,to,transition)
	var blend := AnimationNodeBlendTree.new()
	blend.add_node("State",machine)
	blend.add_node("Rate",AnimationNodeTimeScale.new())
	blend.connect_node("Rate",0,"State")
	blend.connect_node("output",0,"Rate")
	tree = AnimationTree.new()
	tree.name = "SkeletalLocomotionTree"
	root.add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.tree_root = blend
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	playback = tree.get("parameters/State/playback")
	if playback == null: return false
	playback.start("Idle")
	_current = "Idle"
	return true

func _directional(prefix: String, forward: String) -> AnimationNode:
	var space := AnimationNodeBlendSpace2D.new()
	space.min_space = Vector2(-1,-1)
	space.max_space = Vector2(1,1)
	var names := [[prefix+"_forward",Vector2(0,1)],[prefix+"_backward",Vector2(0,-1)],[prefix+"_left",Vector2(-1,0)],[prefix+"_right",Vector2(1,0)]]
	var complete := true
	for entry in names:
		var clip := _clip([entry[0]])
		if clip.is_empty():
			complete = false
			clip = forward
		var animation := AnimationNodeAnimation.new()
		animation.animation = clip
		space.add_blend_point(animation,entry[1],-1,StringName(str(entry[0])))
	if prefix == "walk": _walk_directional = complete
	if prefix == "run": _run_directional = complete
	return space

func _clip(candidates: Array) -> String:
	for requested in candidates:
		for available in player.get_animation_list():
			var clean := str(available).get_file().split("|")[-1].to_lower().replace(" ","_")
			if clean.replace("_","") == str(requested).replace("_",""): return str(available)
	return ""

func advance(delta: float, state: String, direction: Vector2, rate: float = 1.0) -> void:
	if tree == null or playback == null: return
	if not _states.has(state): state = "Idle"
	if state != _current:
		playback.travel(state)
		_current = state
	# Blend directional poses without restarting the running gait. Keep the
	# previous direction while stopped; initialize immediately on first motion.
	if direction.is_finite() and direction.length_squared() > 0.0001:
		var target := direction.limit_length()
		if not _direction_initialized:
			_direction = target
			_direction_initialized = true
		else:
			_direction = _direction.lerp(target,1.0-exp(-maxf(delta,0.0)/0.075))
	tree.set("parameters/State/Walk/blend_position",_direction)
	tree.set("parameters/State/Run/blend_position",_direction)
	_rate = clampf(rate,0.2,3.8) if state in ["Walk","Run","Climb","Swim"] else 1.0
	tree.set("parameters/Rate/scale",_rate)
	tree.advance(minf(delta,0.1))

func gait_phase() -> float:
	if playback == null: return 0.0
	return fposmod(playback.get_current_play_position()/maxf(playback.get_current_length(),0.0001),1.0)

func diagnostics() -> Dictionary:
	return {"state":_current,"rate":_rate,"missing_clips":missing_clips.duplicate(),"walk_directional":_walk_directional,"run_directional":_run_directional,"clips":_states.duplicate()}

static func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer: return node
	for child in node.get_children():
		var found := _find_player(child)
		if found != null: return found
	return null
