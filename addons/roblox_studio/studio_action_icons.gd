extends RefCounted
## Original line drawings for actions without a packaged toolbar icon.
## The ribbon tints each white mask and retains its texture in Studio's cache.
const PATHS := {
	"Set Pivot Position": "M12 2v3M2 12h3M19 12h3M12 19v3M7 16a7 7 0 1 1 10 0L12 21zM12 8a3 3 0 1 1 0 6 3 3 0 0 1 0-6",
	"Reset Pivot": "M4 3v6h6M4 9a9 9 0 1 1 0 7M9 13h7m-3.5-3.5v7",
	"Resize": "M3 9V3h6M15 3h6v6M21 15v6h-6M9 21H3v-6M4 4l5 5m6 6 5 5m-16 0 5-5m6-6 5-5",
	"Effect": "M10 3c0 5-3 8-8 8 5 0 8 3 8 9 0-6 3-9 8-9-5 0-8-3-8-8zM18 2v5m-2.5-2.5h5M19 15v6m-3-3h6",
	"Attachment": "M12 2v5m0 10v5M2 12h5m10 0h5M12 5a7 7 0 1 1 0 14 7 7 0 1 1 0-14M12 11v2",
	"Constraint": "M3 4v16M21 4v16M6 12h12M9 9l-3 3 3 3m6-6 3 3-3 3",
	"Weld": "M10 6l2-2a5 5 0 0 1 7 7l-4 4a5 5 0 0 1-7 0M14 18l-2 2a5 5 0 0 1-7-7l4-4a5 5 0 0 1 7 0",
	"Ungroup": "M3 3h7v7H3zM14 14h7v7h-7zM15 3h6v6m0-6-6 6M3 15v6h6m-6 0 6-6",
	"Collide": "M2 7h7v10H2zM15 7h7v10h-7zM10 2l2 3 2-3M10 22l2-3 2 3M12 9v6",
	"Settings": "M3 6h7m4 0h7M3 12h2m4 0h12M3 18h12m4 0h2M10 4h4v4h-4zM5 10h4v4H5zM15 16h4v4h-4z",
	"Setup": "M10 3a3 3 0 1 1 0 6 3 3 0 1 1 0-6zM3 19v-2a6 5 0 0 1 10-4m0 4 3 3 6-8",
	"Accessory": "M5 13l2-9 5 2 5-2 2 9M6 10q6 3 12 0M5 13q7 3 14 0l3 3q-10 6-20 0z",
	"Adapt": "M4 10V4h6M14 4h6v6M4 14v6h6M14 20h6v-6M12 7a2 2 0 1 1 0 4 2 2 0 1 1 0-4M8 16q4-6 8 0",
	"Clip Editor": "M3 8h18v13H3zM3 8L2 4l17-2 1 4M7 4l2 3m4-4 2 3M10 12l5 3-5 3z",
	"Frame": "M3 7V3h4m10 0h4v4m0 10v4h-4M3 17v4h4M7 7h10v10H7z",
	"Label": "M4 8V4h16v4M12 5v15M8 20h8",
	"Button": "M9 17H3V5h18v9m-10-4 9 5-4 1 3 5-2 1-3-5-3 3z",
	"Input": "M9 6H2v12h7M15 6h7v12h-7M10 3h4m-2 0v18m-2 0h4",
	"Image": "M3 3h18v18H3zM3 17l5-5 4 4 4-5 5 6M14 6a1.5 1.5 0 1 1 0 3 1.5 1.5 0 1 1 0-3",
	"Image Button": "M9 19H2V3h19v8M2 14l5-5 4 4 3-3M16 7a1 1 0 1 0 0 .1M13 13l1.5 9 2.5-3 3.5 3 1.5-2-3-3 3-2z",
	"Scroll": "M3 3h18v18H3zM15 3v18M6 7h6m-6 4h6m-6 4h4m8-7v5",
	"Canvas Group": "M2 7l10-5 10 5-10 5zM2 12l10 5 10-5M2 17l10 5 10-5",
	"UI Scale": "M3 12h9v9H3zM15 9l6-6m-6 0h6v6M3 7V3h4m10 18h4v-4",
	"Padding": "M3 3h18v18H3zM8 8h8v8H8zM3 12h2m14 0h2M12 3v2m0 14v2",
	"Align": "M3 3v18M7 5h14v5H7zM7 14h9v5H7z",
	"Viewport": "M2 3h20v18H2zM7 9l5-3 5 3v6l-5 3-5-3zM7 9l5 3 5-3m-5 3v6",
	"Appearance": "M3 3h15v6H3zM18 6h3v7h-9v3M10 16h4v6h-4z",
	"List": "M4 5h1m4 0h11M4 12h1m4 0h11M4 19h1m4 0h11",
	"Grid": "M3 3h18v18H3zM9 3v18m6-18v18M3 9h18M3 15h18",
	"Page": "M5 2h10l4 4v15H5zM14 3v5h5M8 13h8m-8 4h6",
	"Drag": "M8 5h1m6 0h1M8 12h1m6 0h1M8 19h1m6 0h1",
	"Corner": "M3 20V4h17M8 20v-3a9 9 0 0 1 9-9h3",
	"Stroke": "M3 3h18v18H3zM7 7h10v10H7z",
	"Back": "M21 12H3m8-8-8 8 8 8",
	"Forward": "M3 12h18m-8-8 8 8-8 8",
	"Format": "M3 4h18M8 9h10M8 15h10M3 20h18M3 10l2 2-2 2",
	"Find": "M10 3a7 7 0 1 1 0 14 7 7 0 1 1 0-14M15 15l6 6",
	"Go To Line": "M10 5h11m-11 7h11m-11 7h11M2 12h5m-3-3 3 3-3 3",
	"Output": "M3 4h18v16H3zM3 8h18M6 11l3 3-3 3m6 0h6",
	"Breakpoints": "M6 9a3 3 0 1 1 0 6 3 3 0 1 1 0-6M12 5h9m-9 7h9m-9 7h9",
	"Analysis": "M5 3h14v9M5 3v18h6M8 7h8m-8 4h4m1 6 3 3 6-7",
	"Manager": "M3 10V4h6q0-5 4-2 1 1 0 2h7v6q5 0 2 4-1 1-2 0v6h-6q1-5-4-4-2 1-1 4H3v-6q5 1 4-3-1-2-4-1z",
	"Folder": "M2 5h7l3 3h10v12H2zM2 11h20",
	"Проверить карту": "M2 5l7-3 6 3 7-3v10M9 2v16l-7 3V5m7 13 3 2M15 5v6M14 17l3 3 5-6",
	"Boblox": "M3 7l14-4v4M3 7h18v13H3zM21 12h-6v4h6",
	"Colliders": "M3 7l9-5 9 5v10l-9 5-9-5zM3 7l9 5 9-5m-9 5v10M3 17l9-5",
	"Focus": "M2 8V2h6m8 0h6v6M2 16v6h6m8 0h6v-6M12 8a4 4 0 1 1 0 8 4 4 0 1 1 0-8",
}

static func make(label_: String, _color: Color) -> Texture2D:
	if not PATHS.has(label_): return null
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="%s" fill="none" stroke="#fff" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/></svg>' % PATHS[label_]
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK: return null
	return ImageTexture.create_from_image(image)
