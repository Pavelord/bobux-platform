extends "res://scripts/place_editor/studio/controller.gd"

func _on_music_browse_pressed() -> void:
	if host._is_studio_editing_locked(): return
	if not is_instance_valid(host.studio_music_dialog):
		host.studio_music_dialog = AcceptDialog.new()
		host.studio_music_dialog.title = "Фоновая музыка режима"
		host.studio_music_dialog.ok_button_text = "Готово"
		host.studio_music_dialog.add_theme_stylebox_override(
			"panel",
			host._studio_panel_style(Color("#F7FAFE"), Color("#CBDCEB"), 1, 8)
		)
		var column := VBoxContainer.new()
		column.custom_minimum_size = Vector2(600, 320)
		column.add_theme_constant_override("separation", 10)
		var heading := Label.new()
		heading.text = "Музыка проекта"
		heading.add_theme_font_size_override("font_size", 20)
		heading.add_theme_color_override("font_color", Color("#1F2937"))
		column.add_child(heading)
		var info := Label.new()
		info.text = "Добавьте плейлист проекта. Треки сохраняются вместе с картой и проигрываются по порядку."
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_color_override("font_color", Color("#687386"))
		column.add_child(info)
		var actions := HBoxContainer.new()
		column.add_child(actions)
		var browse := Button.new()
		browse.text = "＋  Добавить треки"
		browse.pressed.connect(func(): host.music_file_dialog.popup_centered(Vector2(720, 420)))
		host._style_white_button(browse, Color("#D14BB4"))
		actions.add_child(browse)
		var preview := Button.new()
		preview.text = "▶  Прослушать"
		preview.pressed.connect(func() -> void:
			if not host.current_music_source_paths.is_empty():
				_play_studio_music(host.studio_music_track)
		)
		host._style_white_button(preview, Color("#229B5C"))
		actions.add_child(preview)
		var stop := Button.new()
		stop.text = "■  Стоп"
		stop.pressed.connect(func(): if is_instance_valid(host.studio_music_player): host.studio_music_player.stop())
		host._style_white_button(stop, Color("#DC5864"))
		actions.add_child(stop)
		var clear := Button.new()
		clear.text = "Очистить"
		clear.pressed.connect(_on_music_clear_pressed)
		host._style_white_button(clear)
		actions.add_child(clear)
		host.atmosphere_music_volume_label = Label.new()
		column.add_child(host.atmosphere_music_volume_label)
		host.atmosphere_music_volume_slider = HSlider.new()
		host.atmosphere_music_volume_slider.max_value = 100
		host.atmosphere_music_volume_slider.value = host.studio_music_volume * 100
		host.atmosphere_music_volume_slider.value_changed.connect(_on_music_volume_changed)
		column.add_child(host.atmosphere_music_volume_slider)
		host.studio_music_toggle_check = CheckButton.new()
		host.studio_music_toggle_check.text = "Кнопка включения музыки в игре"
		host.studio_music_toggle_check.button_pressed = host.studio_music_toggle_enabled
		host.studio_music_toggle_check.add_theme_color_override("font_color", Color("#263238"))
		host.studio_music_toggle_check.toggled.connect(func(enabled: bool): host.studio_music_toggle_enabled = enabled)
		column.add_child(host.studio_music_toggle_check)
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.y = 150
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(scroll)
		host.atmosphere_music_list = VBoxContainer.new()
		host.atmosphere_music_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(host.atmosphere_music_list)
		var inset := MarginContainer.new()
		inset.add_theme_constant_override("margin_left", 18)
		inset.add_theme_constant_override("margin_right", 18)
		inset.add_theme_constant_override("margin_top", 14)
		inset.add_theme_constant_override("margin_bottom", 12)
		inset.add_child(column)
		host.studio_music_dialog.add_child(inset)
		host.add_child(host.studio_music_dialog)
		_on_music_volume_changed(host.studio_music_volume * 100)
	_rebuild_music_track_list()
	host.studio_music_dialog.popup_centered(Vector2i(660, 470))

func _play_studio_music(index: int) -> void:
	if host.current_music_source_paths.is_empty(): return
	host.studio_music_track = posmod(index, host.current_music_source_paths.size())
	var stream := State.AudioFileLoader.load_stream(host.current_music_source_paths[host.studio_music_track], true)
	if stream == null:
		if host.toolbar_status_label: host.toolbar_status_label.text = "Не удалось прочитать аудио: " + host.current_music_source_paths[host.studio_music_track].get_file()
		return
	if not is_instance_valid(host.studio_music_player):
		host.studio_music_player = AudioStreamPlayer.new()
		host.studio_music_player.name = "StudioModeMusic"
		host.add_child(host.studio_music_player)
		host.studio_music_player.finished.connect(func():
			if host.studio_playtest_active: _play_studio_music(host.studio_music_track + 1)
		)
	host.studio_music_player.stream = stream
	host.studio_music_player.volume_db = linear_to_db(maxf(host.studio_music_volume, 0.0001))
	host.studio_music_player.play()

func _on_sky_browse_pressed() -> void:
	if host.sky_file_dialog:
		host.sky_file_dialog.popup_centered(Vector2(720, 420))

func _on_music_file_selected(path: String) -> void:
	if State.AudioFileLoader.load_stream(path, false) == null:
		if host.toolbar_status_label: host.toolbar_status_label.text = "Файл не является поддерживаемым аудио."
		return
	if not host.current_music_source_paths.has(path):
		host.current_music_source_paths.append(path)
	_refresh_atmosphere_path_labels()

func _on_music_files_selected(paths: PackedStringArray) -> void:
	var skipped: int = 0
	for path in paths:
		var clean_path: String = str(path).strip_edges()
		if clean_path.is_empty() or host.current_music_source_paths.has(clean_path):
			continue
		if State.AudioFileLoader.load_stream(clean_path, false) == null:
			skipped += 1
			continue
		host.current_music_source_paths.append(clean_path)
	if skipped > 0:
		push_warning("[Studio] Skipped %d unsupported audio file(s)." % skipped)
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Skipped %d unsupported audio file(s)" % skipped
	_refresh_atmosphere_path_labels()

func _remove_music_track_at(index: int) -> void:
	if index < 0 or index >= host.current_music_source_paths.size():
		return
	host.current_music_source_paths.remove_at(index)
	_refresh_atmosphere_path_labels()

func _on_sky_file_selected(path: String) -> void:
	host.current_sky_source_path = path
	_apply_editor_sky_preview()
	_refresh_atmosphere_path_labels()

func _on_music_clear_pressed() -> void:
	host.current_music_source_paths.clear()
	if is_instance_valid(host.studio_music_player): host.studio_music_player.stop()
	_refresh_atmosphere_path_labels()

func _on_sky_clear_pressed() -> void:
	host.current_sky_source_path = ""
	_apply_editor_sky_preview()
	_refresh_atmosphere_path_labels()

func _on_music_volume_changed(value: float) -> void:
	host.studio_music_volume = clampf(value / 100.0, 0, 1)
	if is_instance_valid(host.studio_music_player): host.studio_music_player.volume_db = linear_to_db(maxf(host.studio_music_volume, 0.0001))
	if host.atmosphere_music_volume_label:
		host.atmosphere_music_volume_label.text = "Volume: %d%%" % roundi(value)

func _get_default_mode_settings() -> Dictionary:
	return {
		"music_playlist": [],
		"music_volume": State.DEFAULT_MODE_MUSIC_VOLUME,
		"skybox_file": "",
		"roblox_sound_assets": [],
		"roblox_environment": {}
	}

func _apply_mode_settings_to_ui(settings: Dictionary, folder: String = "") -> void:
	host._restore_place_lighting()
	host._authored_mode.clear()
	for key in [State.PlaceLighting.KEY, State.WinterHuntRuntime.KEY]:
		if settings.get(key) is Dictionary:
			host._authored_mode[key] = settings[key].duplicate(true)
	var merged_settings := _get_default_mode_settings()
	for key in settings.keys():
		merged_settings[key] = settings[key]
	host.studio_music_volume = clampf(float(merged_settings.get("music_volume", State.DEFAULT_MODE_MUSIC_VOLUME)), 0, 1)
	host.studio_music_toggle_enabled = bool(merged_settings.get("music_toggle_enabled", false))
	if is_instance_valid(host.studio_music_toggle_check): host.studio_music_toggle_check.set_pressed_no_signal(host.studio_music_toggle_enabled)

	host.current_music_source_paths.clear()
	host.current_sky_source_path = ""
	host.current_imported_sound_assets.clear()
	host.current_roblox_environment_settings.clear()
	var music_playlist: Array = State.AudioFileLoader.imported_music_playlist(settings, folder)
	var skybox_file := str(merged_settings.get("skybox_file", "")).strip_edges()
	for music_file_variant in music_playlist:
		var music_file := str(music_file_variant).strip_edges()
		if not music_file.is_empty() and not folder.is_empty():
			host.current_music_source_paths.append(folder + "/" + music_file)
	if not skybox_file.is_empty() and not folder.is_empty():
		host.current_sky_source_path = folder + "/" + skybox_file
	var imported_sounds: Array = merged_settings.get("roblox_sound_assets", []) if merged_settings.get("roblox_sound_assets", []) is Array else []
	for sound_variant in imported_sounds:
		if sound_variant is Dictionary:
			host.current_imported_sound_assets.append((sound_variant as Dictionary).duplicate(true))
	if merged_settings.get("roblox_environment", {}) is Dictionary:
		host.current_roblox_environment_settings = (merged_settings.get("roblox_environment", {}) as Dictionary).duplicate(true)

	if host.atmosphere_music_volume_slider:
		host.atmosphere_music_volume_slider.set_value_no_signal(clampf(float(merged_settings.get("music_volume", State.DEFAULT_MODE_MUSIC_VOLUME)), 0.0, 1.0) * 100.0)
	_on_music_volume_changed(host.studio_music_volume * 100.0)
	_apply_editor_sky_preview()
	_refresh_atmosphere_path_labels()

func _refresh_atmosphere_path_labels() -> void:
	if host.atmosphere_music_path_edit:
		if host.current_music_source_paths.is_empty():
			host.atmosphere_music_path_edit.text = ""
		elif host.current_music_source_paths.size() == 1:
			host.atmosphere_music_path_edit.text = host.current_music_source_paths[0].get_file()
		else:
			host.atmosphere_music_path_edit.text = "%d tracks, %.1f MB" % [
				host.current_music_source_paths.size(),
				float(host._get_playlist_total_size_bytes(host.current_music_source_paths)) / 1048576.0
			]
		host.atmosphere_music_path_edit.placeholder_text = "No music selected"
	_rebuild_music_track_list()
	if host.atmosphere_sky_path_edit:
		host.atmosphere_sky_path_edit.text = host.current_sky_source_path.get_file() if not host.current_sky_source_path.is_empty() else ""
		host.atmosphere_sky_path_edit.placeholder_text = "No sky selected"

func _rebuild_music_track_list() -> void:
	if host.atmosphere_music_list == null:
		return
	for child in host.atmosphere_music_list.get_children():
		child.queue_free()
	if host.current_music_source_paths.is_empty():
		var empty_label := Label.new()
		empty_label.text = "Добавьте MP3, OGG или WAV. Треки будут играть по очереди."
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_label.add_theme_font_size_override("font_size", 11)
		empty_label.add_theme_color_override("font_color", Color(0.42, 0.46, 0.5, 1.0))
		host.atmosphere_music_list.add_child(empty_label)
		return
	for i in range(host.current_music_source_paths.size()):
		host.atmosphere_music_list.add_child(_create_music_track_row(i, host.current_music_source_paths[i]))

func _create_music_track_row(index: int, path: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size = Vector2(0, 28)

	var number_label := Label.new()
	number_label.text = "%02d" % (index + 1)
	number_label.custom_minimum_size = Vector2(28, 0)
	number_label.add_theme_font_size_override("font_size", 11)
	number_label.add_theme_color_override("font_color", Color(0.38, 0.42, 0.47, 1.0))
	row.add_child(number_label)

	var track_label := Label.new()
	track_label.text = path.get_file()
	track_label.clip_text = true
	track_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_label.add_theme_font_size_override("font_size", 11)
	track_label.add_theme_color_override("font_color", Color(0.12, 0.15, 0.18, 1.0))
	row.add_child(track_label)
	var listen := Button.new()
	listen.text = "▶"
	listen.tooltip_text = "Прослушать"
	listen.pressed.connect(_play_studio_music.bind(index))
	row.add_child(listen)

	var remove_button := Button.new()
	remove_button.text = "Remove"
	remove_button.custom_minimum_size = Vector2(72, 24)
	remove_button.focus_mode = Control.FOCUS_NONE
	remove_button.pressed.connect(_remove_music_track_at.bind(index))
	row.add_child(remove_button)
	return row

func _apply_editor_sky_preview() -> void:
	var env_node := host.get_node_or_null("SubViewportContainer/SubViewport/World3D/WorldEnvironment") as WorldEnvironment
	if env_node == null:
		env_node = host.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node == null:
		# Docked viewport: keep the current sky but restore authored Lighting.
		if not host.current_roblox_environment_settings.is_empty():
			host._apply_imported_roblox_environment_preview()
		return
	if env_node.environment == null:
		return
	if host.current_sky_source_path.is_empty():
		env_node.environment.sky = null
		if not host.current_roblox_environment_settings.is_empty():
			host._apply_imported_roblox_environment_preview()
		else:
			host._apply_roblox_procedural_sky_to_environment(env_node.environment, Color(0.52, 0.76, 0.96))
		return
	var image: Image = host._load_image_from_path(host.current_sky_source_path)
	if image == null:
		env_node.environment.sky = null
		env_node.environment.background_mode = Environment.BG_COLOR
		return
	var sky_texture := ImageTexture.create_from_image(image)
	var panorama_material := PanoramaSkyMaterial.new()
	panorama_material.panorama = sky_texture
	var sky := Sky.new()
	sky.sky_material = panorama_material
	env_node.environment.sky = sky
	env_node.environment.background_mode = Environment.BG_SKY
