extends VBoxContainer
## Only preview private, local classic clothing chosen explicitly by the
## creator. This view never calls the layer cache or an authoring command.
const Cloth := preload("res://addons/roblox_studio/studio_rig_clothing.gd")
const History := preload("res://addons/roblox_studio/studio_rig_outfit_history.gd")
const Wardrobe := preload("res://addons/roblox_studio/studio_rig_wardrobe.gd")
var panel: AcceptDialog
var visible_art: CheckBox
var review: Button
var toggle := Button.new()
var hint := Label.new()
var wardrobe: Wardrobe
var hidden_originals := {}
var overlays: Array[MeshInstance3D] = []


func build(window: AcceptDialog, art: CheckBox, action: Button) -> void:
	panel = window
	review = action
	visible_art = art
	name = "ClothingTrial"
	toggle.name = "TryClassicClothing"
	toggle.text = "Try Local Clothing…"
	toggle.toggle_mode = true
	toggle.toggled.connect(_toggle_trial)
	add_child(toggle)
	hint.name = "TrialNote"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(286, 42)
	hint.size = hint.custom_minimum_size
	hint.text = "Try classic shirts and pants on this body. Face decals stay visible."
	add_child(hint)
	visible_art.toggled.connect(_visibility)


func _toggle_trial(start: bool) -> void:
	if not panel.is_visible() or panel.is_queued_for_deletion(): return
	if start:
		toggle.text = "Restore Original Outfit"
		wardrobe = Wardrobe.new()
		add_child(wardrobe)
		move_child(wardrobe, 1)
		wardrobe.configure(true)
		var designer := wardrobe.mount_design(self)
		move_child(designer, 2)
		for slot in Wardrobe.SLOTS:
			var button: OptionButton = wardrobe._pickers[slot]
			button.tooltip_text = "Preview a local classic %s. No changes to the model." % slot
		wardrobe.outfit_changed.connect(_refresh)
		hint.text = "Choose My Avatar, a local draft or Design to make your own."
		return
	if is_instance_valid(wardrobe):
		wardrobe.designer.queue_free()
		wardrobe.queue_free()
		wardrobe = null
	toggle.text = "Try Local Clothing…"
	_clear("Restored the original outfit on this preview.")


func _clear(message: String) -> void:
	if is_instance_valid(wardrobe):
		for slot in Wardrobe.SLOTS: wardrobe._pickers[slot].select(0)
		wardrobe.selected.clear()
		wardrobe.issue = ""
		wardrobe.garments()
	hint.custom_minimum_size.y = 42
	var blank: Array[Dictionary] = []
	_show(blank, {})
	hint.text = message


func _refresh() -> void:
	if not is_instance_valid(wardrobe) or not panel.is_visible() or panel.is_queued_for_deletion(): return
	if not is_instance_valid(panel.host) or not is_instance_valid(panel.model) or not panel.model.is_inside_tree() or panel.model.is_queued_for_deletion() \
			or panel.host.editor_selection.get_nodes() != [panel.model.get_node_or_null("Humanoid")]:
		_clear("Character changed. Reopen Setup.")
		return
	if not wardrobe.issue.is_empty() or not wardrobe.unchanged():
		_clear("Clothing changed or unavailable. Open the trial again.")
		return
	var garments := wardrobe.garments()
	var shirt := wardrobe.operation("shirt")
	var pants := wardrobe.operation("pants")
	var retained := false
	var hidden := {}
	for copy: MeshInstance3D in panel.wearing.clothes:
		var id: int = panel.wearing.sources.get(copy, 0)
		if not is_instance_id_valid(id): continue
		var layer := instance_from_id(id) as Node
		if not is_instance_valid(layer) or not panel.model.is_ancestor_of(layer): continue
		var limb := str(layer.get_parent().name)
		var slot := History.owned(layer, limb)
		var torso := Cloth.Geometry.mesh_source(limb) == "Torso"
		if slot == "shirt":
			if shirt == "keep": retained = true
			else: hidden[copy] = true
		elif slot == "pants" and (pants != "keep" or (torso and shirt == "replace")):
			hidden[copy] = true
	var pieces: Array[Dictionary] = []
	var fronts := {}
	for piece in Cloth.panels("R15" if panel.segmented else "R6", garments):
		if retained and Cloth.Geometry.mesh_source(piece.part) == "Torso": continue
		pieces.append(piece)
		var slot := "shirt" if piece.name.begins_with("ClassicShirt") else "pants"
		if not fronts.has(slot) or (piece.face == 5 and fronts[slot].face != 5): fronts[slot] = piece
	if (shirt == "replace" and not fronts.has("shirt")) or (pants == "replace" and not fronts.has("pants")):
		_clear("No visible art for this selection. Try another template.")
		return
	for slot in fronts:
		var picker: OptionButton = wardrobe._pickers[slot]
		var image := (fronts[slot].image as Image).duplicate() as Image
		var factor := 22.0 / maxf(image.get_width(), image.get_height())
		image.resize(maxi(1, roundi(factor * image.get_width())), maxi(1, roundi(factor * image.get_height())), Image.INTERPOLATE_BILINEAR)
		picker.set_item_icon(picker.selected, ImageTexture.create_from_image(image))
	_show(pieces, hidden)
	var designing := wardrobe.designer.visible
	hint.custom_minimum_size.y = 24 if designing else 42
	hint.text = "Check this design in Animations." if designing else "Preview only. Switch to Animations to check the fit."
	if not visible_art.button_pressed: hint.text = "Enable Body decals to see the clothes."


func _show(pieces: Array[Dictionary], hidden: Dictionary) -> void:
	overlays.clear()
	hidden_originals = hidden
	Cloth.show(panel.preview, pieces)
	for mesh in panel.preview._meshes.values():
		for patch in mesh.get_children():
			if patch is MeshInstance3D and patch.has_meta("rig_clothing_preview"): overlays.append(patch)
	var total: int = panel.wearing.clothes.size() - hidden.size() + overlays.size()
	visible_art.text = "Body decals   /   %d pieces" % total
	visible_art.disabled = total == 0
	_visibility(visible_art.button_pressed)
	review.text = "Review This Trial…" if selected_trial() != null else "Edit Classic Clothing…"


func selected_trial() -> Wardrobe:
	if overlays.is_empty() and hidden_originals.is_empty(): return null
	return wardrobe


func can_review() -> bool:
	if selected_trial() == null: return true
	if not wardrobe.designer.current():
		_refresh()
		if selected_trial() != null: hint.text = "Preview updated. Review it again."
		return false
	if wardrobe.transferable(): return true
	_clear("Your selection has changed. Please choose the clothing again.")
	return false


func _visibility(shown: bool) -> void:
	for mesh: MeshInstance3D in panel.wearing.clothes: mesh.visible = shown and not hidden_originals.has(mesh)
	for patch in overlays: patch.visible = shown
	panel.preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE