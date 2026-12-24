extends VBoxContainer
## Inserted only into the locally spawned, offline Studio Play HUD.
const Slots := preload("res://addons/roblox_studio/studio_emote_draft_slots.gd")
var character: CharacterBody3D
var entries: Array[Dictionary]
var track: Variant
var picker: VBoxContainer


func setup(player: CharacterBody3D) -> bool:
	character = player
	if not is_instance_valid(character) or not character.has_node("Humanoid/Animator") or not character.has_node("Torso/Right Shoulder"):
		return false
	entries = Slots.entries(character.get_parent())
	if entries.is_empty(): return false
	name = "StudioPlayEmotes"
	var toggle := Button.new()
	toggle.name = "EmotesButton"
	toggle.text = "Emotes"
	toggle.focus_mode = Control.FOCUS_NONE
	add_child(toggle)
	picker = VBoxContainer.new()
	picker.hide()
	add_child(picker)
	toggle.pressed.connect(func(): picker.visible = not picker.visible)
	for i in entries.size():
		var button := Button.new()
		button.name = "Emote%d" % (i + 1)
		button.text = entries[i].name
		button.clip_text = true
		button.custom_minimum_size.x = 130
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_play.bind(i))
		picker.add_child(button)
	var stop := Button.new()
	stop.name = "StopEmote"
	stop.text = "Stop Emote"
	stop.focus_mode = Control.FOCUS_NONE
	stop.pressed.connect(stop_emote)
	picker.add_child(stop)
	return true


func _play(i: int) -> void:
	if not is_visible_in_tree() or i < 0 or i >= entries.size() or not is_instance_valid(character): return
	if character.call("get_health") <= 0: return
	var animator := character.get_node_or_null("Humanoid/Animator")
	var asset: Node = entries[i].asset.get_ref()
	var folder := Slots.Index.folder_for(character.get_parent())
	if animator == null or Slots.uri(asset, folder) != entries[i].uri or not Slots.equipped(folder, entries[i].uri): return
	var engine := get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine == null: return
	var prospective: Variant = engine.BobuxInstance.wrap(animator).LoadAnimation(engine.BobuxInstance.wrap(asset))
	if not prospective is RefCounted or not prospective.has_method("Play"): return
	stop_emote()
	track = prospective
	track.Looped = false
	track.Play(null, 0.08)


func stop_emote() -> void:
	if track == null: return
	track.Stop(null, 0.0)
	track.Destroy()
	track = null


func _exit_tree() -> void:
	stop_emote()