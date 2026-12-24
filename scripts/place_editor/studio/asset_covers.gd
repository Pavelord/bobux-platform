extends RefCounted
## Compact vector covers for the local Studio primitives and bundled models.
## These are affordances, not purported renders of user-supplied meshes.
const Primitives := preload("res://addons/roblox_studio/studio_primitive_icons.gd")
const GLYPHS := {
	"Arch": '<path d="M5 20V5H19V20M4 5H20" stroke="#B6A183" stroke-width="4"/><path d="M6 20V7M20 20V6" stroke="#89745B"/>',
	"Chair": '<path d="M6 20V4H18V20M6 11H18" stroke="#804C2B" stroke-width="2"/><path d="M5 4H19V9H5ZM3 12H21V15H3Z" fill="#BA824E" stroke="#87502E"/>',
	"Coin": '<ellipse cx="12" cy="12" rx="8" ry="9" fill="#E5A525" stroke="#C8891B"/><ellipse cx="11" cy="11.5" rx="7" ry="8.5" fill="#FAD15C" stroke="#DB9E25"/><path d="m11 7 3.5 4.5-3.5 4.5-3.5-4.5z" fill="#FFF6C1"/>',
	"Crate": '<path d="M4 5H20V20H4Z" fill="#C68E55" stroke="#975B2A" stroke-width="2"/><path d="M5 6L19 19M5 19L19 6" stroke="#8B552D" stroke-width="2"/>',
	"Door": '<path d="M5 21V3H19V21" stroke="#70432B" stroke-width="2" fill="#B07044"/><path d="M8 6H16V10H8Z" stroke="#8E5333"/><circle cx="16" cy="14" r="1.3" fill="#FFD866"/>',
	"Hammer": '<path d="M6 20 16 7" stroke-width="4" stroke="#A86F41"/><path d="M9 5 13 2 22 9 18 14Z" fill="#707C8D"/><path d="M9 5 18 13" stroke="#4F5866" stroke-width="2"/>',
	"Ladder": '<path d="M6 3V21M18 3V21M6 5H18M6 10H18M6 15H18M6 20H18" stroke="#70849A" stroke-width="1.9"/>',
	"Lamp": '<path d="M12 12V20M8 20H16" stroke="#555F70" stroke-width="2"/><circle cx="12" cy="8" r="5.6" fill="#FFDA70" stroke="#E7B342"/><circle cx="10.5" cy="6.7" r="1.5" fill="#FFF4BB"/>',
	"Stairs": '<path d="M2 19V15H7V11H12V7H17V3H22V19Z" fill="#BD884F" stroke="#916034"/><path d="M3 16H21M8 12H21M13 8H21" stroke="#E3B278"/>',
	"Table": '<path d="M5 10V20M19 10V20" stroke="#81512A" stroke-width="2.6"/><path d="M2 7H22V11H2Z" fill="#B97B47" stroke="#895A30"/><path d="M3 8H21" stroke="#D49965"/>',
	"Tree": '<path d="M12 12V21" stroke="#91623F" stroke-width="3"/><ellipse cx="12" cy="12" rx="8" ry="5.6" fill="#308C4F"/><circle cx="12" cy="8" r="5.8" fill="#4AB669"/><circle cx="10" cy="6" r="2" fill="#79D883"/>',
	"Audio": '<path d="M9 17V6L19 4V15" stroke="#188980" stroke-width="2"/><path d="M9 6L19 4V7L9 9Z" fill="#188980"/><ellipse cx="6.5" cy="17" rx="3.5" ry="2.8" fill="#25ABA0"/><ellipse cx="16.5" cy="15" rx="3.5" ry="2.8" fill="#25ABA0"/>',
	"Mesh": '<path d="M3 7 12 2 21 7 21 17 12 22 3 17Z" fill="#D6E4FF" stroke="#4477C1"/><path d="M3 7L12 12 21 7M12 22V12L12 2M3 17 12 12 21 17" stroke="#4477C1"/>',
	"Image": '<rect x="3" y="4" width="18" height="16" rx="2" fill="#CCE5FF" stroke="#7BA6D7"/><path d="M4 18L9 10 14 15 17 12 20 18Z" fill="#5A97D4"/><circle cx="16" cy="8" r="2" fill="#FFF5B7"/>',
	"Video": '<rect x="2" y="5" width="20" height="14" rx="2.5" fill="#7083B5"/><path d="M10 8L16 12 10 16Z" fill="#FFF"/>',
	"Place": '<path d="m2 14 10-6 10 6-10 6z" fill="#73B28C"/><path d="m6 11 6-3 6 3v4l-6 3-6-3z" fill="#5685D1"/><path d="M6 11V7L12 4 18 7V11L12 14Z" fill="#B2CDFD"/>',
	"Model": '<path d="M3 16 12 11 21 16 12 21Z" fill="#497CC4"/><path d="M3 12 12 7 21 12 12 17Z" fill="#71A0DB"/><path d="M3 8 12 3 21 8 12 13Z" fill="#9EC4FB"/>',
}

var covers := {}

func cover(row: Dictionary, fallback: Texture2D) -> Texture2D:
	var key := str(row.type)
	if row.entry.get("action") == "builtin_model":
		key = str(row.entry.value)
	elif row.entry.get("action") == "insert_shape":
		key = str(row.entry.value)
	if covers.has(key):
		return covers[key]
	var svg := str(GLYPHS.get(key, Primitives.PATHS.get(key, "")))
	if svg == "":
		return fallback
	var image := Image.new()
	var source := '<svg xmlns="http://www.w3.org/2000/svg" width="144" height="144" viewBox="0 0 32 32"><rect x=".2" y=".2" width="31.6" height="31.6" rx="2" fill="#F2F4F7" stroke="#E2E6EC" stroke-width=".25"/><g transform="translate(4 4)" stroke-linejoin="round" stroke-linecap="round" fill="none">%s</g></svg>'
	if image.load_svg_from_string(source % svg) != OK:
		return fallback
	covers[key] = ImageTexture.create_from_image(image)
	return covers[key]
