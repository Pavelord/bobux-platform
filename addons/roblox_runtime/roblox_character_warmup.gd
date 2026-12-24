extends RefCounted
## Initialize the existing avatar asset caches before a listener opens. The
## first geometry/texture pass must not block concurrent WebSocket handshakes.
static func prepare(scene:PackedScene,parent:Node)->Array:
	var started:=Time.get_ticks_msec()
	var preview:Node=scene.instantiate()
	preview.name="BobuxCharacterWarmup"
	preview.set_multiplayer_authority(2147483646)
	preview.set_meta("bobux_studio_playtest",true)
	preview.set_meta("bobux_runtime_generated",true)
	var synchronizer:=preview.get_node_or_null("StateSynchronizer")
	if synchronizer!=null:
		preview.remove_child(synchronizer)
		synchronizer.free()
	parent.add_child(preview)
	var meshes:Array=[]
	for field in ["head_mesh","torso_mesh","left_arm_mesh","right_arm_mesh","left_leg_mesh","right_leg_mesh"]:
		var part:MeshInstance3D=preview.get(field)
		meshes.append(part.mesh if part!=null else null)
	preview.free()
	if OS.get_cmdline_user_args().has("--profile-loading"):print("[character] warmup_ms=",Time.get_ticks_msec()-started)
	return meshes
