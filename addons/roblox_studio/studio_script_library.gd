extends RefCounted

const Recipes = preload("res://addons/roblox_studio/studio_script_recipes.gd")
const Gameplay = preload("res://addons/roblox_studio/studio_gameplay_library.gd")
const CASCADIA_MONO_FONT = preload("res://assets/fonts/CascadiaMono.ttf")

static func entries() -> Array[Dictionary]:
	return [
		_entry("Персонаж · Двойной прыжок", "StarterPlayer > StarterCharacterScripts > LocalScript", "Считает запросы прыжка и сбрасывает счётчик при приземлении.", Recipes.plan_for_request("двойной прыжок", {})),
		_entry("Персонаж · Тройной прыжок", "StarterPlayer > StarterCharacterScripts > LocalScript", "maxJumps задаёт число прыжков до приземления. Меняйте существующий контроллер, чтобы не складывать обработчики.", Recipes.plan_for_request("тройной прыжок", {})),
		_entry("Персонаж · Полёт при удержании Space", "StarterPlayer > StarterCharacterScripts > LocalScript", "InputBegan/InputEnded управляют удержанием; Heartbeat меняет скорость HumanoidRootPart.", Recipes.plan_for_request("летать при удержании Space", {})),
		_entry("Инвентарь · Монета с баффами", "Workspace > BuffCoin (Tool) > Script + LocalScript", "Нажмите монету, затем выберите слот. Серверный Script меняет баффы; LocalScript владельца ограничивает падение. Unequipped возвращает прежние параметры. При копировании разместите оба скрипта отдельно внутри Tool.", Recipes.buff_coin_plan()),
		_entry("Инвентарь · Монета сразу в руке", "StarterPack > BuffCoin (Tool) > Script + LocalScript", "StarterPack хранит шаблон. Клиентский LocalScript экипирует копию через Humanoid:EquipTool; серверный Script применяет баффы. При копировании нужны оба скрипта.", Recipes.plan_for_request("монетка с баффами сразу в руках", {})),
		_entry("Оружие · Пистолет с прицелом", "StarterPack > Pistol > WeaponController (LocalScript)", "Прицел следует мыши. Raycast проверяет путь видимой пули, TakeDamage меняет здоровье Humanoid. Локальный пример; сетевой урон требует серверной проверки.", Gameplay.weapon_plan()),
		_entry("Оружие · РПГ", "StarterPack > RPG > WeaponController (LocalScript)", "Ракета вызывает Explosion. Чтобы деталь постройки могла разлетаться, установите ей атрибут Destructible=true. Статичные детали без атрибута сохраняют Anchored.", Gameplay.weapon_plan(true)),
		_entry("NPC · Зомби", "Workspace > Zombie (Model) > Chase (Script)", "Модель содержит Humanoid и HumanoidRootPart. Контроллер выбирает ближайшего игрока, идёт через MoveTo и атакует вблизи. Обход препятствий этим примером не реализован.", Gameplay.npc_plan()),
		_entry("GUI · Кнопка и очки", "StarterGui > ScoreGui > AddPoint > LocalScript", "Activated увеличивает IntValue в leaderstats и меняет надпись. Очки существуют в локальной сессии и отображаются в Tab.", Recipes.points_button_plan()),
		_part("События · Счётчик кликов", "ClickDetector передаёт Player. Атрибут Clicks хранит число нажатий.", "local part = script.Parent\nlocal detector = part:WaitForChild('ClickDetector')\npart:SetAttribute('Clicks', 0)\ndetector.MouseClick:Connect(function(player)\n    part:SetAttribute('Clicks', part:GetAttribute('Clicks') + 1)\n    print(player.Name, part:GetAttribute('Clicks'))\nend)", true),
		_part("События · Переключение двери", "Клик переключает столкновение и прозрачность детали.", "local door = script.Parent\nlocal open = false\ndoor.ClickDetector.MouseClick:Connect(function()\n    open = not open\n    door.CanCollide = not open\n    door.Transparency = open and 0.7 or 0\nend)", true),
		_part("События · Лечение при касании", "Touched получает деталь персонажа. Health изменяется у найденного Humanoid.", "script.Parent.Touched:Connect(function(hit)\n    local character = hit.Parent\n    local humanoid = character and character:FindFirstChildOfClass('Humanoid')\n    if humanoid then humanoid.Health = humanoid.MaxHealth end\nend)"),
		_part("События · Опасный блок с задержкой", "Флаг debounce исключает многократный урон в одном касании.", "local busy = false\nscript.Parent.Touched:Connect(function(hit)\n    if busy then return end\n    local humanoid = hit.Parent and hit.Parent:FindFirstChildOfClass('Humanoid')\n    if not humanoid then return end\n    busy = true\n    humanoid:TakeDamage(10)\n    task.wait(1)\n    busy = false\nend)"),
		_part("Движение · Вращение", "Heartbeat передаёт длительность кадра. CFrame.Angles задаёт угол в радианах.", "local part = script.Parent\ngame:GetService('RunService').Heartbeat:Connect(function(dt)\n    part.CFrame = part.CFrame * CFrame.Angles(0, dt, 0)\nend)"),
		_part("Движение · Tween платформы", "TweenService плавно изменяет Position; повторение -1 и Reverses=true двигают платформу туда и обратно.", "local part = script.Parent\nlocal info = TweenInfo.new(2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)\nlocal tween = game:GetService('TweenService'):Create(part, info, {Position = part.Position + Vector3.new(0, 5, 0)})\ntween:Play()"),
		_part("Terrain · Небольшой остров", "Создаёт объём Terrain рядом с началом координат. FillBlock принимает CFrame и размер в Roblox studs.", "local terrain = workspace.Terrain\nterrain:FillBlock(CFrame.new(0, 4, -32), Vector3.new(32, 8, 32), Enum.Material.Grass)\nterrain:FillBall(Vector3.new(0, 10, -32), 10, Enum.Material.Rock)"),
		_part("Звук · Проиграть у детали", "Создаёт пространственный Sound внутри детали. Вставьте ID доступного аудио; Play запускает звук рядом с блоком.", "local part = script.Parent\nlocal sound = Instance.new('Sound')\nsound.SoundId = 'rbxassetid://YOUR_AUDIO_ID'\nsound.Volume = 0.5\nsound.Looped = false\nsound.Parent = part\npart.ClickDetector.MouseClick:Connect(function()\n    sound:Play()\nend)", true),
		_part("Планировщик · Мигающий блок", "task.wait приостанавливает только этот скрипт. Цикл останавливается вместе с Play.", "local part = script.Parent\nwhile true do\n    part.Transparency = 0.7\n    task.wait(0.5)\n    part.Transparency = 0\n    task.wait(0.5)\nend"),
	]

static func _entry(title: String, location: String, description: String, plan: Dictionary) -> Dictionary:
	var sources: Array[Dictionary] = []
	var paths := {}
	for action in plan.get("actions", []):
		var parent := str(action.get("parent", "Workspace"))
		if parent.begins_with("action:"): parent = str(paths.get(parent.trim_prefix("action:"), parent))
		if action.has("id"): paths[str(action.id)] = parent + " > " + str(action.get("name", action.id))
		if action.get("type") == "create_script":
			sources.append({"name": str(action.get("name", "Controller")), "class": str(action.get("script_type", "Script")), "parent": parent, "source": str(action.get("source", ""))})
	# Separate execution contexts must never be concatenated into one copied file.
	return {"title": title, "location": location, "description": description, "source": sources[0].source if not sources.is_empty() else "", "scripts": sources, "plan": plan}

static func _part(title: String, description: String, source: String, detector: bool = false) -> Dictionary:
	var actions: Array = [{"type": "create_part", "id": "example", "name": "ExamplePart", "size": [6, 1, 6], "anchored": true, "color": "#448AD4"}]
	if detector: actions.append({"type": "create_instance", "class": "ClickDetector", "parent": "action:example", "name": "ClickDetector"})
	actions.append({"type": "create_script", "name": "Controller", "parent": "action:example", "script_type": "Script", "source": source})
	return _entry(title, "Workspace > ExamplePart > Controller (Script)", description, {"actions": actions})

static func open(owner: Node, insert_example: Callable = Callable()) -> AcceptDialog:
	var dialog := AcceptDialog.new()
	dialog.title = "Learn · Библиотека Lua"
	dialog.size = Vector2i(960, 650)
	dialog.min_size = Vector2i(500, 400)
	owner.add_child(dialog)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dialog.add_child(layout)
	var search := LineEdit.new()
	search.placeholder_text = "Поиск: Tool, GUI, прыжок, события…"
	layout.add_child(search)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(split)
	var list := ItemList.new()
	list.custom_minimum_size.x = 275
	split.add_child(list)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(details)
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(help)
	var script_picker := OptionButton.new()
	script_picker.name = "LearnScriptPicker"
	details.add_child(script_picker)
	var source_location := Label.new()
	source_location.name = "ScriptLocation"
	source_location.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(source_location)
	var code := CodeEdit.new()
	code.editable = false
	code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var highlighter := CodeHighlighter.new()
	for keyword in ["and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while"]:
		highlighter.add_keyword_color(keyword, Color("#0451A5"))
	for builtin in ["game", "workspace", "script", "Instance", "Vector3", "CFrame", "Color3", "Enum", "task", "TweenInfo", "print", "warn", "math", "string", "table"]:
		highlighter.add_keyword_color(builtin, Color("#267F99"))
	highlighter.add_color_region("'", "'", Color("#A31515"))
	highlighter.add_color_region("\"", "\"", Color("#A31515"))
	highlighter.add_color_region("--[[", "]]", Color("#008000"), false)
	highlighter.add_color_region("--", "", Color("#008000"), true)
	highlighter.number_color = Color("#098658")
	highlighter.symbol_color = Color("#333333")
	code.syntax_highlighter = highlighter
	code.add_theme_font_override("font", CASCADIA_MONO_FONT)
	code.add_theme_font_size_override("font_size", 14)
	code.add_theme_color_override("background_color", Color("#FFFFFF"))
	code.add_theme_color_override("font_color", Color("#202124"))
	code.add_theme_color_override("line_number_color", Color("#7A828C"))
	code.add_theme_color_override("current_line_color", Color("#F3F6FA"))
	code.add_theme_color_override("selection_color", Color("#B7D7F8"))
	code.gutters_draw_line_numbers = true
	code.highlight_current_line = true
	code.indent_size = 4
	code.indent_use_spaces = true
	code.minimap_draw = true
	details.add_child(code)
	var buttons := HBoxContainer.new()
	details.add_child(buttons)
	var copy := Button.new()
	copy.text = "Копировать Lua"
	copy.pressed.connect(func(): DisplayServer.clipboard_set(code.text))
	buttons.add_child(copy)
	var insert := Button.new()
	insert.text = "Добавить пример в Studio"
	insert.visible = insert_example.is_valid()
	buttons.add_child(insert)
	var items := entries()
	var current_scripts: Array = []
	var show_source := func(index: int):
		if index < 0 or index >= current_scripts.size(): return
		var source: Dictionary = current_scripts[index]
		code.text = source.source
		source_location.text = source.parent + " > " + source.name + " (" + source["class"] + ")"
	script_picker.item_selected.connect(show_source)
	var select := func(index: int):
		var entry: Dictionary = items[int(list.get_item_metadata(index))]
		help.text = entry.location + "\n\n" + entry.description + "\n\nSave сохраняет код. Play запускает его; ошибки отображаются в Output."
		current_scripts.clear()
		current_scripts.append_array(entry.scripts)
		script_picker.clear()
		for source in current_scripts:
			script_picker.add_item(source["class"] + " · " + source.name)
		script_picker.visible = current_scripts.size() > 1
		show_source.call(0)
	list.item_selected.connect(select)
	var filter := func(query: String):
		list.clear()
		for index in range(items.size()):
			var entry: Dictionary = items[index]
			if query.is_empty() or (entry.title + " " + entry.location + " " + entry.description).to_lower().contains(query.to_lower()):
				list.add_item(entry.title)
				list.set_item_metadata(list.item_count - 1, index)
		insert.disabled = list.item_count == 0
		if list.item_count > 0:
			list.select(0)
			select.call(0)
	search.text_changed.connect(filter)
	insert.pressed.connect(func():
		if list.get_selected_items().is_empty(): return
		var entry: Dictionary = items[int(list.get_item_metadata(list.get_selected_items()[0]))]
		insert_example.call(entry.plan.actions.duplicate(true))
	)
	filter.call("")
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.85)
	return dialog
