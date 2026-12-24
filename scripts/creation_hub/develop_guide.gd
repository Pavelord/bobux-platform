extends VBoxContainer
## Reuse the built-in guide as a reference page, never the old secondary
## dashboard. Topic buttons and text search share one selected article.
const UI := preload("res://scripts/creation_hub/develop_ui.gd")
const Topics := preload("res://scripts/creation_hub/studio_guide_data.gd")
var _body := BoxContainer.new()
var _index := ItemList.new()
var _text := RichTextLabel.new()
var _search: LineEdit
var _source := Topics.get_topics()
var _chosen := 0

func setup(_shell: Control) -> void:
	name = "DevelopGuide"
	add_theme_constant_override("separation", 14)
	UI.label(self, "Studio Guide", 27)
	_search = UI.field(self, "GuideSearch", "Find a topic or shortcut")
	_search.text_changed.connect(_refresh)
	add_child(_body)
	_body.add_theme_constant_override("separation", 16)
	_index.name = "GuideTopics"
	_index.add_theme_font_size_override("font_size", 14)
	_index.add_theme_constant_override("v_separation", 14)
	_index.add_theme_stylebox_override("panel", UI.surface(UI.SIDE, 6, 12))
	_index.item_selected.connect(_select)
	_body.add_child(_index)
	var paper := UI.card(_body, UI.PANEL, 20)
	_text.name = "GuideArticle"
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.selection_enabled = true
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("normal_font_size", 16)
	_text.add_theme_constant_override("line_separation", 6)
	paper.add_child(_text)
	_refresh("")

func layout(width: float) -> void:
	_body.vertical = width < 730
	_index.custom_minimum_size = Vector2(0, 164) if _body.vertical else Vector2(265, 476)
	_index.size_flags_horizontal = SIZE_EXPAND_FILL if _body.vertical else SIZE_SHRINK_BEGIN

func _refresh(value: String) -> void:
	_index.clear()
	var query := value.strip_edges().to_lower()
	var target := 0
	for i in _source.size():
		var topic: Dictionary = _source[i]
		if not query.is_empty() and not query in (str(topic.title) + " " + str(topic.body)).to_lower(): continue
		var row := _index.add_item(str(topic.title))
		_index.set_item_metadata(row, i)
		if _chosen == i: target = row
	if _index.item_count == 0:
		_text.text = "No matching topics."
		return
	_index.select(target)
	_index.ensure_current_is_visible()
	_select(target)

func _select(i: int) -> void:
	_chosen = int(_index.get_item_metadata(i))
	_text.text = str(_source[_chosen].body)
