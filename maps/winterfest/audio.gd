extends RefCounted

const PATH := "res://assets/events/winterfest/"
const TRACKS := {
	"obby": "frost_obby.ogg",
	"delivery": "christmas_delivery.ogg",
	"snowball": "snowball_challenge.ogg",
}

const LOBBY := "snow_window.ogg"
const CITY := "star_promenade.ogg"

static func play_music(parent: Node, volume: float, round_name := "", fade := 1.4) -> AudioStreamPlayer:
	if DisplayServer.get_name() == "headless":
		return null
	var clip: String = round_name if round_name.ends_with(".ogg") else TRACKS.get(round_name, CITY)
	var stream := _loop(clip)
	if stream == null:
		return null
	var player := AudioStreamPlayer.new()
	player.bus = preload("res://autoload/client_preferences.gd").MUSIC_BUS
	player.name = "WinterfestMusic" if round_name.is_empty() or round_name == LOBBY else round_name.capitalize() + "Music"
	player.stream = stream
	player.set_meta("winterfest_track", clip)
	player.volume_db = -70.0
	parent.add_child(player)
	player.play()
	_fade_to(player, volume, fade)
	return player

static func retire_music(player: AudioStreamPlayer) -> void:
	if is_instance_valid(player):
		_fade_to(player, -70.0, 0.64).tween_callback(player.queue_free)

static func _fade_to(player: AudioStreamPlayer, volume: float, seconds: float) -> Tween:
	var previous: Tween = player.get_meta("winterfest_volume_tween", null) if player.has_meta("winterfest_volume_tween") else null
	if previous != null:
		previous.kill()
	var fade := player.create_tween()
	fade.tween_method(func(amplitude: float):
		player.volume_db = linear_to_db(maxf(0.0001, amplitude))
	, db_to_linear(player.volume_db), db_to_linear(volume), seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	player.set_meta("winterfest_volume_tween", fade)
	return fade

static func place(parent: Node3D, source_name: StringName, clip: String, at: Vector3, volume: float, near_range: float, far_range: float) -> AudioStreamPlayer3D:
	if DisplayServer.get_name() == "headless":
		return null
	var player := AudioStreamPlayer3D.new()
	player.name = source_name
	player.stream = _loop(clip)
	if player.stream == null:
		player.free()
		return null
	player.set_meta("audio_source", PATH + clip)
	player.position = at
	player.volume_db = volume
	player.unit_size = near_range
	player.max_distance = far_range
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.attenuation_filter_cutoff_hz = 4200
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	parent.add_child(player)
	player.play()
	return player

static func _loop(clip: String) -> AudioStreamOggVorbis:
	var path := PATH + clip
	var source := load(path) as AudioStreamOggVorbis if ResourceLoader.exists(path) else null
	if source == null:
		return null
	var stream := source.duplicate() as AudioStreamOggVorbis
	stream.loop = true
	return stream
