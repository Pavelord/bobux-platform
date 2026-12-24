extends RefCounted
## A controller belongs to one Studio. The Control owns us, not vice versa.
## Keep window state here strongly typed, and the scene path free of cycles.
const State := preload("res://scripts/place_editor/studio/studio_state.gd")
var host: State

func _init(window: State) -> void:
	host = window
