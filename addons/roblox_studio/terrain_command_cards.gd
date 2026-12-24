@tool
extends RefCounted
## Local Terrain commands. Keep the existing Button, keyboard focus, label
## and connected action; the graphic is never a second click target.
const HINTS := {
	"ShowTerrainImport": "Preview a PNG or JPEG heightmap.\nA second image can set the surface materials.",
	"ShowTerrainGenerate": "Create a seeded landscape or use a quick preset.",
	"ClearTerrain": "Remove editable terrain after confirmation.\nParts stay in place.",
	"TerrainTool_select": "Drag a box to select terrain.\nMove the center or resize with the colored handles.",
	"TerrainTool_transform": "Move, resize or rotate the selected terrain.\nApply commits the preview as a single edit.",
	"TerrainTool_volume_fill": "Fill the box or replace only the source material.",
	"TerrainTool_sea_level": "Create or evaporate water inside a box.\nDry land is preserved.",
	"TerrainTool_add": "Draw terrain. Ctrl reverses, Shift smooths.\nHold B and drag to size the brush.",
	"TerrainTool_grow": "Raise or lower terrain. Hold Ctrl to reverse.\nHold Shift+B and drag to change strength.",
	"TerrainTool_smooth": "Blend ridges and hollows.\nHold Shift+B and drag to change strength.",
	"TerrainTool_paint": "Paint existing terrain or replace a material.\nHold B and drag to change brush size.",
	"TerrainTool_flatten": "Level existing terrain at a picked or fixed Y.\nHold Shift+B and drag to change strength."
}

# Hand-drawn 24-unit symbols; the tones and motifs are independent of
# imported assets, remote catalogs and the user's editable material tints.
const HEAD := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="none" stroke="#344A60" stroke-width="1.55" stroke-linejoin="round" stroke-linecap="round">'
const SHAPES := {
	"ShowTerrainImport": '<path fill="#DDECF8" d="M3 3h11v10l-6 5H3Z"/><path fill="#8EBC67" d="m3 13 4-5 3 4 2-2 2 3-5 4H3Z"/><path stroke="#1774BC" stroke-width="2.5" d="M18 8v12m-4-4 4 4 4-4"/><circle cx="11" cy="6" r="1.4" fill="#F1BA45" stroke="none"/>',
	"ShowTerrainGenerate": '<path fill="#95A9BD" d="m6 20 7-14 9 14Z"/><path fill="#FCFEFF" d="m10 12 3-6 4 6-3-1-1 2Z"/><path fill="#8BC56E" d="m2 20 6-10 7 10Z"/><path stroke="#BC770E" stroke-width="1.8" d="M5 2v5M2.5 4.5h5M20 4v3m-1.5-1.5h3"/>',
	"ClearTerrain": '<path fill="#C9DDED" d="m3 14 10-11 8 7-9 10H9Z"/><path fill="#F79C92" d="m3 14 4-4 8 7-3 3H9Z"/><path d="M9 20h13"/><path stroke="#CE5644" d="M3 5h3M2 8h1"/>',
	"TerrainTool_select": '<path stroke="#1680CA" stroke-width="2" d="M3 7V3h4m4 0h3m4 0h3v4M3 11v3m0 4v3h4M21 11v1m-10 9h1"/><path fill="#DBEEFF" d="m9 8 13 7-6 1-2 6Z"/>',
	"TerrainTool_transform": '<path stroke="#529743" stroke-width="2.3" d="M12 14V2m-3 3 3-3 3 3"/><path stroke="#D25545" stroke-width="2.3" d="m12 14 9 5m-1-4 1 4-4 1"/><path stroke="#157ECB" stroke-width="2.3" d="M12 14 3 19m1-4-1 4 4 1"/><circle cx="12" cy="14" r="2.6" fill="#F3F7FB"/>',
	"TerrainTool_volume_fill": '<path fill="#DEEDF8" d="m3 12 8-8 8 8-8 8Z"/><path fill="#52A8E7" d="M3 12h16l-8 8Z"/><path d="m11 9-3-5"/><path fill="#65BEEB" stroke="#1D75AC" d="M20 14q-5 7 0 7t0-7Z"/>',
	"TerrainTool_sea_level": '<path fill="#9CDEF6" stroke="#1978B7" d="M2 12q2-3 5 0t5 0q3-3 5 0t5 0v8H2Z"/><path d="M5 5h15m-6 3 3-3-3-3"/><path stroke="#F2FAFF" d="M4 16q2-2 4 0t4 0q2-2 4 0t4 0"/>',
	"TerrainTool_add": '<path fill="#92BE69" d="M2 20q4-8 9-3t11-2v6H2Z"/><path fill="#FFD178" d="m7 15 1-5 9-8 4 4-9 8Z"/><path fill="#FFFAE8" d="m7 15 1-5 4 4Z"/><path d="m15 4 4 4"/>',
	"TerrainTool_grow": '<path fill="#88BA69" d="M2 20v-3q4 0 6-5t8 0q2 5 6 5v3Z"/><path fill="#FFE1A1" stroke="#985D0D" d="M12 2 7 7h3v6h4V7h3Z"/><path d="M8 17q4-2 8 0" stroke="#F8FBEF"/>',
	"TerrainTool_smooth": '<path d="m2 11 4-5 4 4 5-7 3 4 4-2" stroke="#8B9DAB"/><path fill="#98C875" d="M2 19C9 5 14 10 22 15v6H2Z"/><path stroke="#F0FFF5" d="M7 18q4-6 11-2"/>',
	"TerrainTool_paint": '<path fill="#F4BB58" d="m8 12 9-10q2-2 4 1t-1 4l-9 8Z"/><path fill="#D5E1EC" d="m7 10 5 5 3-3-5-5Z"/><path fill="#48A4D9" d="M7 10Q4 11 4 15q0 3-2 5 9 0 10-5Z"/><path stroke="#197CB9" stroke-width="2.2" d="M12 20h9"/>',
	"TerrainTool_flatten": '<path fill="#A8CD70" d="M2 20v-5h5l2-3h7l2 3h4v5Z"/><path fill="#FFDB88" d="M5 7h14v5H5Z"/><path stroke="#455A6C" stroke-width="2" d="M12 2v5m-4-4h8"/>'
}


static func _icon(key: String) -> Texture2D:
	var image := Image.new()
	if image.load_svg_from_string(HEAD + SHAPES[key] + "</g></svg>",2.0) != OK:
		return null
	image.resize(24,24,Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


static func _card(fill: Color, stroke: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = stroke
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 3
	style.content_margin_right = 3
	style.content_margin_top = 3
	style.content_margin_bottom = 2
	return style


static func decorate(grid: GridContainer) -> void:
	grid.add_theme_constant_override("h_separation",2)
	grid.add_theme_constant_override("v_separation",2)
	var normal := _card(Color.TRANSPARENT, Color.TRANSPARENT)
	var hover := _card(Color("#EDF2F7"),Color("#D7E0EA"))
	var active := _card(Color("#E0EFFD"),Color("#85B9E8"))
	var over_active := _card(Color("#D5EAFD"),Color("#5BA3DD"))
	for control in grid.get_children():
		var button := control as Button
		if button == null or not SHAPES.has(String(button.name)): continue
		var key := String(button.name)
		button.tooltip_text = HINTS[key]
		var picture := _icon(key)
		if picture == null: continue
		button.icon = picture
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_constant_override("v_separation",1)
		button.custom_minimum_size.y = 46
		button.add_theme_stylebox_override("normal",normal)
		button.add_theme_stylebox_override("hover",hover)
		button.add_theme_stylebox_override("pressed",active)
		button.add_theme_stylebox_override("hover_pressed",over_active)
		button.add_theme_color_override("font_hover_pressed_color", Color("#133D60"))
