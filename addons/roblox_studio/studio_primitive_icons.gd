extends RefCounted
## Compact, original vector silhouettes; no externally sourced icon files.
const LABELS := {"Box": "Block", "Sphere": "Sphere", "Wedge": "Wedge", "CornerWedge": "Corner Wedge", "Cylinder": "Cylinder"}
const PATHS := {
	"Box": '<path fill="#C5AEFA" d="M2 7 12 2 22 7 12 12Z"/><path fill="#9370E0" d="M2 7 12 12 12 22 2 17Z"/><path fill="#633EB6" d="M12 12 22 7 22 17 12 22Z"/>',
	"Sphere": '<circle cx="12" cy="12" r="10" fill="#6944BE"/><circle cx="10.5" cy="10" r="8.1" fill="#9977E6"/><ellipse cx="8" cy="7.5" rx="3" ry="2.4" fill="#D6C6FC"/>',
	"Wedge": '<path fill="#9068D9" d="M2 7 12 21 2 16Z"/><path fill="#C5AEFA" d="M2 7 12 2 22 16 12 21Z"/><path fill="#6944BE" d="M12 21 22 16 22 17 12 22Z"/>',
	"CornerWedge": '<path fill="#C5AEFA" d="M3 3 21 15 11 21Z"/><path fill="#8B61D4" d="M3 3 11 21 2 16Z"/><path fill="#6841B7" d="M3 3 21 15 13 10Z"/>',
	"Cylinder": '<path fill="#9774E6" d="M4 6H20V18C20 23 4 23 4 18Z"/><path fill="#6841B7" d="M15 7H20V18Q20 21 15 21.5Z"/><ellipse cx="12" cy="6" rx="8" ry="4" fill="#C5AEFA"/>',
}


static func icon(host: Node, shape: String) -> Texture2D:
	var key := "primitive:" + shape
	if not host.studio_toolbar_icon_cache.has(key):
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">%s</svg>' % PATHS.get(shape, PATHS.Box)
		var image := Image.new()
		if image.load_svg_from_string(svg) != OK:
			return host._get_toolbar_icon("Part", Color.WHITE)
		host.studio_toolbar_icon_cache[key] = ImageTexture.create_from_image(image)
	return host.studio_toolbar_icon_cache[key]


static func select(host: Node, button: Button, shape: String) -> void:
	host.set_meta("studio_default_primitive", shape)
	button.set_meta("primitive_icon", icon(host, shape))
	button.tooltip_text = "Insert %s" % str(LABELS.get(shape, "Part"))
	var view := button.get_node_or_null("RibbonButtonContent/RibbonIconTile/RibbonIcon") as TextureRect
	if view != null:
		view.texture = button.get_meta("primitive_icon")
		view.self_modulate = Color.WHITE
