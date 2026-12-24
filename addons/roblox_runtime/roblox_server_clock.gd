extends RefCounted

const EpochOffset := &"_bobux_server_clock_offset"
const LastReading := &"_bobux_server_clock_last_reading"
static var _server_offset := 0.0


static func authoritative() -> float:
	var monotonic := float(Time.get_ticks_usec()) / 1000000.0
	if _server_offset == 0.0:
		_server_offset = Time.get_unix_time_from_system() - monotonic
	return _server_offset + monotonic


static func update(workspace: Node, stamp: Variant, received_usec: int) -> void:
	if not (stamp is float or stamp is int) or not is_finite(float(stamp)) or float(stamp) <= 0.0:
		return
	workspace.set_meta(EpochOffset, float(stamp) - float(received_usec) / 1000000.0)


static func for_workspace(workspace: Node) -> float:
	if workspace.get_meta("bobux_network_role", "") != "client":
		return authoritative()
	var value := authoritative()
	if workspace.has_meta(EpochOffset):
		value = float(workspace.get_meta(EpochOffset)) + float(Time.get_ticks_usec()) / 1000000.0
	var reading := maxf(value, float(workspace.get_meta(LastReading, 0.0)))
	workspace.set_meta(LastReading, reading)
	return reading
