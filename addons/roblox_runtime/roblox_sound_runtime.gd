extends RefCounted
const Mix := preload("res://addons/roblox_runtime/roblox_sound_groups.gd")

const LOADER = preload("res://addons/roblox_runtime/audio_file_loader.gd")
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const SOUNDS := &"roblox_sound_instances"
const DIRTY_MIX := &"_bobux_mixer_pending"
const MAX_MISSING_REPORTS := 1024
const LOADED_SOURCE := &"_bobux_loaded_sound_source"
const WAITING_SOURCE := &"_bobux_waiting_sound_source"
static var streams: Dictionary = {}
static var _missing_reports: Dictionary = {}

static func _source(sound: Node) -> String:
	return str(sound.get_meta("SoundId", sound.get_meta("roblox_properties", {}).get("SoundId", "")))

static func player_for(sound: Node) -> Node:
	if not is_instance_valid(sound): return null
	var parent := sound.get_parent()
	var spatial := parent is MeshInstance3D or (parent != null and str(parent.get_meta("roblox_class", "")) == "Attachment")
	if spatial:
		var global_player := sound.get_node_or_null("GlobalAudio")
		if global_player != null: global_player.stop()
		if sound is AudioStreamPlayer3D: return sound
		var spatial_player := sound.get_node_or_null("AudioStreamPlayer3D") as AudioStreamPlayer3D
		if spatial_player == null:
			spatial_player = AudioStreamPlayer3D.new()
			spatial_player.name = "AudioStreamPlayer3D"
			spatial_player.set_meta("bobux_runtime_generated", true)
			sound.add_child(spatial_player)
		return spatial_player
	if sound is AudioStreamPlayer3D:
		sound.stop()
	else:
		var old_spatial_player := sound.get_node_or_null("AudioStreamPlayer3D")
		if old_spatial_player != null: old_spatial_player.stop()
	var player := sound.get_node_or_null("GlobalAudio")
	if player == null:
		player = AudioStreamPlayer.new()
		player.name = "GlobalAudio"
		player.set_meta("bobux_runtime_generated", true)
		sound.add_child(player)
	if sound is AudioStreamPlayer3D: sound.stop()
	return player

static func _stream_for(source: String, looped: bool) -> AudioStream:
	if source.is_empty(): return null
	var key := source + "|" + str(looped)
	if not streams.has(key):
		var resolver = load("res://addons/rbxl_importer/rbxl_runtime_importer.gd").new()
		var path: String = resolver._resolve_sound_content_to_local_path(source)
		if path.is_empty() and source.begins_with("res://"): path = source
		var stream := LOADER.load_stream(path, not looped)
		if stream != null:
			if stream is AudioStreamWAV:
				stream.loop_mode = AudioStreamWAV.LOOP_FORWARD if looped else AudioStreamWAV.LOOP_DISABLED
				# WAV files without a sampler chunk have loop_end=0. Enabling
				# that empty loop ends playback immediately instead of looping.
				if looped and stream.loop_end <= stream.loop_begin:
					stream.loop_begin = 0
					stream.loop_end = int(round(stream.get_length() * stream.mix_rate))
			elif stream is AudioStreamOggVorbis or stream is AudioStreamMP3: stream.loop = looped
			streams[key] = stream
	return streams.get(key, null)

static func configure(sound: Node) -> Node:
	var player := player_for(sound)
	if player == null: return null
	if not sound.is_in_group(SOUNDS): sound.add_to_group(SOUNDS)
	var props: Dictionary = sound.get_meta("roblox_properties", {})
	var source := _source(sound)
	var looped := bool(sound.get_meta("Looped", props.get("Looped", false)))
	var stream := _stream_for(source, looped)
	if player.stream != stream: player.stream = stream
	if stream != null:
		if str(sound.get_meta(LOADED_SOURCE, "")) != source:
			sound.set_meta(LOADED_SOURCE, source)
			_emit_loaded.call_deferred(sound.get_instance_id(), source)
	else:
		sound.remove_meta(LOADED_SOURCE)
		if sound.is_inside_tree() and not source.is_empty() and str(sound.get_meta(WAITING_SOURCE, "")) != source:
			var media := sound.get_tree().root.get_node_or_null("MapMediaStream")
			if media != null and media.can_stream(source) and not FileAccess.file_exists(source):
				sound.set_meta(WAITING_SOURCE, source)
				_load_when_ready(sound.get_instance_id(), source)
	var finished_callback := _finished.bind(sound.get_instance_id())
	if not player.finished.is_connected(finished_callback): player.finished.connect(finished_callback)
	_levels(sound, player)
	player.pitch_scale = clampf(float(sound.get_meta("PlaybackSpeed", sound.get_meta("Pitch", props.get("PlaybackSpeed", props.get("Pitch", 1.0))))), 0.01, 8.0)
	return player

# Volumes already assigned to 2D/3D voices also depend on the *current*
# parent chain. A move can emit exit and enter for several mixer nodes at
# once. Coalesce the update until the tree is settled, with no strong refs.
static func _dirty_mix(channel_id: int) -> void:
	if not is_instance_id_valid(channel_id): return
	# A channel can leave one document and enter another. Resolve the
	# owning service on each signal, even on an exiting, queued branch.
	var model := instance_from_id(channel_id) as Node
	while is_instance_valid(model) and not InstanceTree.is_root(model):
		var alias_root := InstanceTree.workspace_root(model)
		model = alias_root if alias_root != null else model.get_parent()
	if not is_instance_valid(model) or model.is_queued_for_deletion() or not model.is_inside_tree() or model.has_meta(DIRTY_MIX): return
	model.set_meta(DIRTY_MIX, true)
	_settled_mix.call_deferred(model.get_instance_id())


static func _settled_mix(model_id: int) -> void:
	if not is_instance_id_valid(model_id): return
	var model := instance_from_id(model_id) as Node
	if not is_instance_valid(model): return
	model.remove_meta(DIRTY_MIX)
	if not model.is_queued_for_deletion() and model.is_inside_tree():
		_refresh_document(model, false)


static func _watch_route(channel: Node) -> void:
	var changed := _dirty_mix.bind(channel.get_instance_id())
	if not channel.tree_exiting.is_connected(changed):
		channel.tree_exiting.connect(changed)
	if not channel.tree_entered.is_connected(changed):
		channel.tree_entered.connect(changed)


# Sound distances are authored in studs. Use the owning document rather
# than the active scene: detached and old sounds retain the previous scale.
# Accept the same scale interval as the place loader (map_files.gd).
static func _stud_scale(sound: Node) -> float:
	var model := Mix.model_of(sound)
	if not is_instance_valid(model): return 0.5
	var workspace: Node = model.get_workspace()
	if not is_instance_valid(workspace): return 0.5
	var value: Variant = workspace.get_meta("roblox_stud_scale", 0.5)
	if (value is int or value is float) and is_finite(float(value)) and value >= 0.25 and value <= 2.0:
		return float(value)
	return 0.5


static func _levels(sound: Node, player: Node, index: Dictionary = {}) -> void:
	if not Mix.ref_string(Mix.raw(sound, "SoundGroup")).is_empty():
		if index.is_empty(): index = Mix.catalog(Mix.model_of(sound))
		var channel := Mix.route(sound, index)
		if is_instance_valid(channel): _watch_route(channel)
	player.volume_db = linear_to_db(maxf(Mix.gain(sound, index), 0.0001))
	if player is AudioStreamPlayer3D:
		var unit := _stud_scale(sound)
		player.unit_size = maxf(0.0001, Mix.number(sound, "RollOffMinDistance") * unit)
		player.max_distance = Mix.number(sound, "RollOffMaxDistance") * unit


# Applying a mixer change must not download, decode, restart or stop a stream.
# Share the document index for all existing voices in this document.
static func refresh_levels(item: Node) -> void:
	if not is_instance_valid(item) or not item.is_inside_tree() or item.is_queued_for_deletion(): return
	if item.get_meta("roblox_class", "") == "Sound":
		if not item.is_in_group(SOUNDS): item.add_to_group(SOUNDS)
		_levels(item, player_for(item))
		return
	_refresh_document(Mix.model_of(item), false)


# Manifest entries can be configured while detached, before Part/Attachment
# parenting and forward SoundGroup references have settled. Recompute just
# the levels after hierarchy restoration; do not decode, seek or start audio.
static func refresh_installed(workspace: Node) -> void:
	_refresh_document(InstanceTree.workspace_root(workspace), true)


static func _refresh_document(model: Node, include_unrouted: bool) -> void:
	if not is_instance_valid(model) or not model.is_inside_tree(): return
	var index := {}
	for sound in model.get_tree().get_nodes_in_group(SOUNDS):
		if sound.is_queued_for_deletion() or sound.get_meta("roblox_class", "") != "Sound": continue
		var routed := Mix.raw(sound, "SoundGroup") != null
		if not include_unrouted and not routed: continue
		if Mix.model_of(sound) != model: continue
		if routed and index.is_empty(): index = Mix.catalog(model)
		_levels(sound, player_for(sound), index)

static func loaded_stream(sound: Node) -> AudioStream:
	var player := configure(sound)
	return player.stream if player != null else null

static func start_authored_in(workspace: Node) -> void:
	if not is_instance_valid(workspace) or not workspace.is_inside_tree(): return
	var model := InstanceTree.workspace_root(workspace)
	var sound_service: Node = model.get_service("SoundService") if model != null else null
	var players: Node = model.get_service("Players") if model != null else null
	var local_player := players.get_node_or_null("LocalPlayer") if players != null else null
	for sound in workspace.get_tree().get_nodes_in_group(SOUNDS):
		if sound.is_queued_for_deletion(): continue
		if not workspace.is_ancestor_of(sound) and (sound_service == null or not sound_service.is_ancestor_of(sound)) and (local_player == null or not local_player.is_ancestor_of(sound)):
			continue
		var props: Dictionary = sound.get_meta("roblox_properties", {})
		if bool(sound.get_meta("Playing", props.get("Playing", false))) and not player_for(sound).playing:
			play(sound)

static func play_on_remove(branch: Node, include_descendants: bool = true) -> void:
	if not branch.is_inside_tree(): return
	if branch.get_meta("roblox_class", "") == "Sound": _play_removed_sound(branch)
	if include_descendants and branch.get_child_count() > 0:
		for sound in branch.get_tree().get_nodes_in_group(SOUNDS):
			if branch.is_ancestor_of(sound): _play_removed_sound(sound)

static func _play_removed_sound(sound: Node) -> void:
	var props: Dictionary = sound.get_meta("roblox_properties", {})
	if not bool(sound.get_meta("PlayOnRemove", props.get("PlayOnRemove", false))): return
	var engine := sound.get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine == null: return
	var workspace: Node = engine._resolve_workspace_node(sound.get_tree().current_scene, sound)
	if not is_instance_valid(workspace) or not workspace.is_inside_tree() or workspace.get_meta("bobux_network_role", "") == "server": return
	var stream := _stream_for(_source(sound), false)
	if stream == null: return
	var player := configure(sound)
	var voice: Node
	if player is AudioStreamPlayer3D:
		var spatial := AudioStreamPlayer3D.new()
		spatial.top_level = true
		spatial.position = player.global_position
		spatial.unit_size = player.unit_size
		spatial.max_distance = player.max_distance
		voice = spatial
	else:
		voice = AudioStreamPlayer.new()
	voice.set_meta("bobux_runtime_generated", true)
	voice.stream = stream
	voice.volume_db = player.volume_db
	voice.pitch_scale = player.pitch_scale
	voice.bus = player.bus
	workspace.add_child(voice)
	voice.finished.connect(voice.queue_free, CONNECT_ONE_SHOT)
	voice.play()

static func _emit_loaded(sound_id: int, source: String) -> void:
	var sound := instance_from_id(sound_id) as Node
	if not is_instance_valid(sound) or not sound.is_inside_tree() or sound.is_queued_for_deletion() or str(sound.get_meta(LOADED_SOURCE, "")) != source: return
	var engine := sound.get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine != null: engine.fire_roblox_instance_event(sound, "Loaded")

static func _finished(sound_id: int) -> void:
	var sound: Variant = instance_from_id(sound_id)
	if not is_instance_valid(sound): return
	sound.set_meta("Playing", false)
	_mark_playback_changed(sound)
	if sound.is_inside_tree():
		var engine: Node = sound.get_tree().root.get_node_or_null("LuaScriptEngine")
		if engine != null: engine.fire_roblox_instance_event(sound, "Ended")

static func play(sound: Node) -> void:
	if not is_instance_valid(sound): return
	sound.set_meta("bobux_sound_request", int(sound.get_meta("bobux_sound_request", 0)) + 1)
	# Playing describes the authored request even while the asset is loading.
	# Clients need that request; a native audio player on a headless server is
	# not the source of truth for whether the mode started a sound.
	sound.set_meta("Playing", true)
	sound.set_meta("BobuxSoundPlayGeneration", int(sound.get_meta("BobuxSoundPlayGeneration", 0)) + 1)
	_mark_playback_changed(sound)
	var player := configure(sound)
	if player != null and player.stream != null and sound.is_inside_tree():
		player.play(float(sound.get_meta("TimePosition", 0.0)))
		sound.set_meta("Playing", true)
	elif sound.is_inside_tree():
		var source := _source(sound)
		if not source.is_empty() and str(sound.get_meta(WAITING_SOURCE, "")) != source and not _missing_reports.has(source):
			if _missing_reports.size() >= MAX_MISSING_REPORTS: _missing_reports.clear()
			_missing_reports[source] = true
			push_warning("[Roblox Sound] Audio asset is unavailable: " + source)

static func _load_when_ready(sound_id: int, source: String) -> void:
	while true:
		var sound: Node = instance_from_id(sound_id) as Node
		if not is_instance_valid(sound) or str(sound.get_meta(WAITING_SOURCE, "")) != source: return
		if not sound.is_inside_tree() or _source(sound) != source:
			sound.remove_meta(WAITING_SOURCE)
			return
		if FileAccess.file_exists(source):
			sound.remove_meta(WAITING_SOURCE)
			var player := configure(sound)
			if player != null and player.stream != null and not player.playing and bool(sound.get_meta("Playing", false)):
				player.play(float(sound.get_meta("TimePosition", 0.0)))
			return
		var media := sound.get_tree().root.get_node_or_null("MapMediaStream")
		if media == null or not media.can_stream(source):
			sound.remove_meta(WAITING_SOURCE)
			return
		await sound.get_tree().create_timer(0.1).timeout

static func stop(sound: Node) -> void:
	if not is_instance_valid(sound): return
	sound.set_meta("bobux_sound_request", int(sound.get_meta("bobux_sound_request", 0)) + 1)
	var player := player_for(sound)
	if player != null: player.stop()
	sound.set_meta("Playing", false)
	_mark_playback_changed(sound)

static func _mark_playback_changed(sound: Node) -> void:
	if not sound.is_inside_tree(): return
	var replication := sound.get_tree().root.get_node_or_null("ImportedPlaceNetwork")
	if replication != null: replication.mark_changed(sound, "Playing")
