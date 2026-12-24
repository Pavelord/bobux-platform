extends RefCounted
## Shared desktop chrome states measured against the native light Studio shell.
const SURFACE := Color("#F6F6F7")
const TEXT := Color("#33363A")
const HOVER := Color("#E5E6E8")
const ACTIVE := Color("#DADDE2")

static func install(host: Control) -> void:
	var theme_ := host.theme.duplicate() as Theme if host.theme != null else Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "Arial"])
	theme_.default_font = font
	theme_.default_font_size = 12
	# Newly created popups must inherit the Studio palette as well. Styling
	# only their launcher left native Godot dark surfaces inside light panels.
	for type_ in ["Button","OptionButton","MenuButton","CheckBox","CheckButton","Label","LineEdit","SpinBox","PopupMenu","TabBar"]:
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_uneditable_color"]:
			theme_.set_color(state,type_,TEXT)
		theme_.set_color("font_disabled_color",type_,Color("#94989D"))
	var popup := StyleBoxFlat.new()
	popup.bg_color=Color.WHITE
	popup.border_color=Color("#BFC3C8")
	popup.set_border_width_all(1)
	popup.set_corner_radius_all(3)
	popup.set_content_margin_all(4)
	theme_.set_stylebox("panel","PopupMenu",popup)
	theme_.set_stylebox("hover","PopupMenu",tool_style(false,true))
	theme_.set_color("font_accelerator_color","PopupMenu",Color("#85898D"))
	theme_.set_constant("v_separation","PopupMenu",4)
	for type_ in ["Button","OptionButton"]:
		for state in ["normal","hover","pressed","disabled"]:
			var button := StyleBoxFlat.new()
			button.bg_color=Color.WHITE if state=="normal" else (ACTIVE if state=="pressed" else SURFACE)
			button.border_color=Color("#C5C8CD")
			button.set_border_width_all(1)
			button.set_corner_radius_all(2)
			button.content_margin_left=6
			button.content_margin_right=6
			theme_.set_stylebox(state,type_,button)
	for type_ in ["AcceptDialog","PopupPanel","TabContainer"]:
		theme_.set_stylebox("panel",type_,popup)
	for state in ["normal","hover","pressed","disabled","focus"]:
		theme_.set_stylebox(state,"CheckBox",StyleBoxEmpty.new())
	for state in ["normal","read_only","focus"]:
		var field:=StyleBoxFlat.new()
		field.bg_color=Color("#F6F6F7") if state=="read_only" else Color.WHITE
		field.border_color=Color("#338BE0") if state=="focus" else Color("#BFC3C8")
		field.set_border_width_all(1)
		field.set_corner_radius_all(2)
		field.content_margin_left=5
		field.content_margin_right=5
		field.content_margin_top=3
		field.content_margin_bottom=3
		theme_.set_stylebox(state,"LineEdit",field)
	theme_.set_color("caret_color","LineEdit",TEXT)
	theme_.set_color("font_placeholder_color","LineEdit",Color("#81858B"))
	theme_.set_icon("checked","CheckBox",svg('<rect x="1" y="1" width="12" height="12" fill="#5e6268" stroke="#5e6268"/><path d="m3 7 2.5 2.5L11 4" fill="none" stroke="#fff" stroke-width="1.4"/>'))
	theme_.set_icon("unchecked","CheckBox",svg('<rect x="1" y="1" width="12" height="12" fill="#fff" stroke="#a5a9ae"/>'))
	theme_.set_icon("arrow","Tree",svg('<path d="m3 5 4 4 4-4Z" fill="#24272b"/>'))
	theme_.set_icon("arrow_collapsed","Tree",svg('<path d="m5 3 4 4-4 4Z" fill="#24272b"/>'))
	var tooltip := StyleBoxFlat.new()
	tooltip.bg_color = Color("#FFFFFE")
	tooltip.border_color = Color("#B9BDC3")
	tooltip.set_border_width_all(1)
	tooltip.set_content_margin_all(6)
	theme_.set_stylebox("panel", "TooltipPanel", tooltip)
	theme_.set_color("font_color", "TooltipLabel", TEXT)
	theme_.set_color("font_shadow_color", "TooltipLabel", Color.TRANSPARENT)
	theme_.set_color("font_outline_color", "TooltipLabel", Color.TRANSPARENT)
	theme_.set_constant("outline_size", "TooltipLabel", 0)
	style_window(theme_)
	host.theme = theme_

static func style_window(theme_:Theme) -> void:
	for state in ["embedded_border","embedded_unfocused_border"]:
		var border:=ThemeDB.get_default_theme().get_stylebox(state,"Window").duplicate() as StyleBoxFlat
		if border!=null:
			border.bg_color=SURFACE
			border.border_color=Color("#BFC3C8")
			theme_.set_stylebox(state,"Window",border)
	theme_.set_color("title_color","Window",TEXT)
	theme_.set_constant("title_outline_size","Window",0)
	theme_.set_icon("close","Window",svg('<path d="m3 3 8 8M11 3l-8 8" stroke="#444" stroke-width="1.3"/>'))
	theme_.set_icon("close_pressed","Window",svg('<path d="m3 3 8 8M11 3l-8 8" stroke="#222" stroke-width="1.6"/>'))

static func svg(body: String) -> Texture2D:
	var image_ := Image.new()
	if image_.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="14" height="14" viewBox="0 0 14 14">'+body+'</svg>')!=OK: return null
	return ImageTexture.create_from_image(image_)

static func tool_style(active: bool, hover: bool = false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = HOVER if hover else (ACTIVE if active else Color.TRANSPARENT)
	box.set_corner_radius_all(3)
	box.set_border_width_all(0)
	box.set_content_margin_all(0)
	return box

static func icon_color(label_: String, _active: bool) -> Color:
	match label_:
		"Terrain": return Color("#7B9389")
		"Character": return Color("#D3A873")
		"GUI": return Color("#B28A9D")
		"Script": return Color("#9CA774")
		_: return Color("#626871")
