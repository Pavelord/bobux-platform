extends RefCounted
## Original two-tone tool glyphs. Each path is authored in a 24 x 24 grid;
## colors encode the operation, not a tint over an already colored image.
const TOOLS := {
	"Select": '<path fill="#535860" d="M3 2 22 11l-9 2-3 9Z"/><path fill="#fff" d="m6 6 10 4-5 1-1 5Z"/>',
	"Move": '<path d="M12 2v20M2 12h20M8.5 5.5 12 2l3.5 3.5M18.5 8.5 22 12l-3.5 3.5M8.5 18.5 12 22l3.5-3.5M5.5 8.5 2 12l3.5 3.5" stroke="#525961" stroke-width="1.8"/>',
	"Scale": '<path d="M5 5h14v14H5Z" fill="#F6F7F9" stroke="#656B74" stroke-width="1.4"/><g fill="#4B525B"><circle cx="5" cy="5" r="2.5"/><circle cx="19" cy="5" r="2.5"/><circle cx="5" cy="19" r="2.5"/><circle cx="19" cy="19" r="2.5"/></g>',
	"Rotate": '<path d="M20 14a8 8 0 1 1-2-7M18 2v6h-6" stroke="#535860" stroke-width="2"/><circle fill="#535860" cx="12" cy="12" r="1.8"/>',
	"Transform": '<path d="M6 3v15h15M3 6l3-3 3 3m9 9 3 3-3 3M5 11a8 8 0 0 1 8 8" stroke="#525961" stroke-width="1.6"/><path fill="#646C75" d="M14 4h6v6h-6Z"/>',
	"Geometric": '<path d="m2 10 10-6 10 6-10 6ZM2 14l10 6 10-6" stroke="#525961" stroke-width="1.45"/><path fill="#707A87" d="m6.5 10 5.5-3 5.5 3-5.5 3Z"/>',
	"Terrain": '<path fill="#4DA875" d="m1 19 6-11 3 4 5-9 8 16Z"/><path fill="#2D8057" d="m15 3 8 16h-9l3-4-3-3 2-2Z"/><path fill="#9FD9AC" d="m2 19 5-11 1 7 3 4Z"/><path fill="#E0F5F1" d="m12 8 3-5 3 5-3-1Z"/>',
	"Character": '<rect x="8" y="1" width="8" height="6" rx="1.5" fill="#F3BE54"/><path fill="#DD8C26" d="M3 8h4v8H3ZM17 8h4v8h-4ZM8 8h8v8H8ZM8 17h3.5v5H8ZM12.5 17H16v5h-3.5Z"/><path fill="#F4B348" d="M8 8h8v5H8Z"/>',
	"GUI": '<rect x="1.5" y="3" width="21" height="17.5" rx="2" fill="#D277A3"/><path d="M4 8h16v10H4Z" fill="#FCE9F3"/><path d="M6 10h5v6H6ZM13 10h5v2h-5ZM13 14h5v2h-5Z" fill="#BC588E"/><path d="M4 5.5h2" stroke="#fff"/>',
	"Local": '<path d="M5 2h10l4 4v15H5Z" fill="#F1F7FF" stroke="#3678BB" stroke-width="1.7"/><path d="M14 2v5h5M8 15h8M9 18h6" stroke="#3678BB" stroke-width="1.6"/><circle cx="12" cy="11" r="2" fill="#3678BB"/>',
	"Module": '<path d="M5 2h10l4 4v15H5Z" fill="#F4F1FF" stroke="#7456AA" stroke-width="1.7"/><path d="M14 2v5h5M8 11l4-2 4 2v5l-4 2-4-2Zm0 0 4 2 4-2m-4 2v5" stroke="#7456AA" stroke-width="1.45"/>',
	"Templates": '<path d="M2 16V3h12M6 19V6h12" stroke="#767E88" stroke-width="1.7"/><rect x="10" y="9" width="12" height="13" rx="1.5" stroke="#767E88" stroke-width="1.6" fill="#F9FAFD"/><path d="M14.5 13 12 15.5l2.5 2.5m3-5 2.5 2.5-2.5 2.5" stroke="#3B75BC" stroke-width="1.6"/>',
	"Script": '<path d="M5 2h10l4 4v16H5Z" fill="#97B64E"/><path d="M15 2v5h4" fill="#607C2A"/><path d="M8 10h8m-8 3h6m-6 3h8" stroke="#fff" stroke-width="1.45"/>',
	"Import": '<path fill="#EBAB48" d="M2 5h7l2 2h11v14H2Z"/><path fill="#F1C977" d="M2 10h20v11H2Z"/><path stroke="#514838" stroke-width="1.7" d="M15 2v13m-4-4 4 4 4-4"/>',
	"Material": '<circle cx="12" cy="12" r="10" fill="#70747B"/><path d="M4 18 18 4a10 10 0 0 0-14 14" fill="#C5C9CE"/><path d="M8 19 19 8M12 20l8-8" stroke="#A8ADB4" stroke-width="1.6"/>',
	"Group": '<path d="M8 2H2v6m14-6h6v6M2 16v6h6m14-6v6h-6" stroke="#626A73" stroke-width="1.6"/><path d="M6 6h7v7H6Z" fill="#818995"/><path d="M11 11h7v7h-7Z" stroke="#fff" fill="#545D67"/>',
	"Lock": '<rect x="4" y="10" width="16" height="12" rx="2" fill="#676D76"/><path d="M7 10V7a5 5 0 0 1 10 0v3" stroke="#555B65" stroke-width="1.8"/><path d="M12 14v4" stroke="#fff" stroke-width="2"/>',
	"Anchor": '<g stroke="#535B65" stroke-width="1.7"><circle cx="12" cy="5" r="2.7"/><path d="M12 8v13M8 10h8M3 14c1 9 17 9 18 0M2 17l1-4 3 2m12 0 3-2 1 4"/></g>',
	"Explorer": '<path d="M5 4v14h5M5 11h5" stroke="#5B6472" stroke-width="1.5"/><path fill="#656D78" d="M2 2h7v5H2Zm9 7h10v4H11Zm0 7h10v4H11Z"/>',
	"Properties": '<rect x="3" y="2.5" width="18" height="19" rx="2" stroke="#525A64" stroke-width="1.5"/><path d="M5 7h14M5 12h14M5 17h14" stroke="#626C78" stroke-width="1.4"/><path fill="#525A64" d="M8 5h3v4H8Zm6 5h3v4h-3Zm-5 5h3v4H9Z"/>',
	"Toolbox": '<path d="M8 7V4h8v3" stroke="#555B64" stroke-width="2"/><rect x="2" y="7" width="20" height="14" rx="2" fill="#666F79"/><path d="M2 13h20M8 12v3m8-3v3" stroke="#fff" stroke-width="1.4"/>',
	"Assets": '<path d="M2 4h7l2 3h11v13H2Z" fill="#757F8B"/><path d="M7 10h12v8H7Z" fill="#fff"/><path d="m8 17 4-5 2 2 2-2 2 5Z" fill="#758497"/>',
}
const TEST := {
	"Play": '<path fill="#3379EB" d="M4 2v20l17-10Z"/>',
	"Pause": '<path fill="#616974" d="M5 3h5v18H5Zm9 0h5v18h-5Z"/>',
	"Stop": '<rect width="17" height="17" x="3.5" y="3.5" rx="2" fill="#DD5151"/>',
	"Reset": '<path d="M19 8a8 8 0 1 0 1 7M19 3v6h-6" stroke="#666E7B" stroke-width="2.4"/>',
	"Record": '<circle cx="12" cy="12" r="8" stroke="#606773" stroke-width="1.8"/><circle cx="12" cy="12" r="4.3" fill="#606773"/>',
}

static func texture(host: Node, action: String) -> Texture2D:
	var markup: String = TOOLS.get(action, TEST.get(action,""))
	if markup.is_empty(): return null
	var key := "studio-tool:" + action
	if not host.studio_toolbar_icon_cache.has(key):
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke-linecap="round" stroke-linejoin="round">' + markup + '</svg>'
		var image := Image.new()
		if image.load_svg_from_string(svg, 2.0) != OK: return null
		host.studio_toolbar_icon_cache[key] = ImageTexture.create_from_image(image)
	return host.studio_toolbar_icon_cache[key]
