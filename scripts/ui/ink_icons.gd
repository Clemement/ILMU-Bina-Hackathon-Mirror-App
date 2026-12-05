class_name InkIcons
extends RefCounted
## Simple outline icons (24-unit grid, 2.5 stroke, round caps). Rendered from SVG in white at 3x and
## tinted by the theme (Button icon_*_color, or TextureRect modulate), so they follow ink or light text.
## Objects and symbols only: no faces, mascots or characters.

const SHAPES: Dictionary = {
	"back": "<path d='M19 12H5'/><path d='M11 6l-6 6 6 6'/>",
	"help": "<circle cx='12' cy='12' r='9'/><path d='M9.6 9.4a2.5 2.5 0 1 1 3.6 2.3c-.7.4-1.2.9-1.2 1.7v.4'/><path d='M12 17v.1'/>",
	"phone": "<rect x='7' y='3' width='10' height='18' rx='2.5'/><path d='M11 17.5h2'/>",
	"not_test": "<path d='M5 12.5l4 4 9-9'/><path d='M4 4l16 16'/>",
	"trash": "<path d='M4 7h16'/><path d='M9.5 7V4.5h5V7'/><path d='M6.5 7l1 13h9l1-13'/><path d='M10.5 11v5'/><path d='M13.5 11v5'/>",
	"pencil": "<path d='M5 19l1-4L16 5l3 3L9 18z'/><path d='M14 7l3 3'/>",
	"shapes": "<circle cx='8' cy='8' r='4'/><rect x='13.5' y='13.5' width='6.5' height='6.5' rx='1.5'/><path d='M4.5 20l3.5-6 3.5 6z'/>",
	"bubble": "<path d='M5 5h14v10h-8l-5 4v-4H5z'/>",
	"island": "<path d='M3 19h18'/><path d='M5 19c1-4 4-6 7-6s6 2 7 6'/><path d='M15 13V9'/><path d='M15 4l3 5h-6z'/>",
	"gear": "<circle cx='12' cy='12' r='3'/><circle cx='12' cy='12' r='7'/><path d='M12 2.5v2'/><path d='M12 19.5v2'/><path d='M2.5 12h2'/><path d='M19.5 12h2'/>",
	"list": "<path d='M9 6h11'/><path d='M9 12h11'/><path d='M9 18h11'/><path d='M4.5 6h.1'/><path d='M4.5 12h.1'/><path d='M4.5 18h.1'/>",
	"recenter": "<circle cx='12' cy='12' r='7'/><circle cx='12' cy='12' r='1.5'/><path d='M12 2v3'/><path d='M12 19v3'/><path d='M2 12h3'/><path d='M19 12h3'/>",
	"book": "<path d='M12 6.5C10 5 7 4.5 4 5v13c3-.5 6 0 8 1.5 2-1.5 5-2 8-1.5V5c-3-.5-6 0-8 1.5z'/><path d='M12 6.5v13'/>",
	"door": "<path d='M14 4H6v16h8'/><path d='M10 12h10'/><path d='M17 9l3 3-3 3'/>",
	"people": "<circle cx='9' cy='8' r='3'/><path d='M3.5 19.5c.5-3 3-5 5.5-5s5 2 5.5 5'/><path d='M16 5.5a2.5 2.5 0 0 1 0 5'/><path d='M17 14.5c2 .6 3.2 2.3 3.5 5'/>",
	"eye": "<path d='M2.5 12S6 6 12 6s9.5 6 9.5 6-3.5 6-9.5 6-9.5-6-9.5-6z'/><circle cx='12' cy='12' r='3'/>",
	"plus": "<path d='M12 6v12'/><path d='M6 12h12'/>",
	"minus": "<path d='M6 12h12'/>",
	"info": "<circle cx='12' cy='12' r='9'/><path d='M12 11v6'/><path d='M12 7.5v.1'/>",
	"chevron": "<path d='M9 5l7 7-7 7'/>",
	"check": "<path d='M5 12.5l4.5 4.5L19 7'/>",
	"bridge": "<path d='M3 17c3-5 15-5 18 0'/><path d='M3 17h18'/><path d='M7.5 14v3'/><path d='M12 13v4'/><path d='M16.5 14v3'/>",
	"pause": "<path d='M9 6v12'/><path d='M15 6v12'/>",
	"close": "<path d='M6 6l12 12'/><path d='M18 6L6 18'/>",
	"sliders": "<path d='M4 7h9'/><path d='M17 7h3'/><circle cx='15' cy='7' r='2'/><path d='M4 17h3'/><path d='M11 17h9'/><circle cx='9' cy='17' r='2'/>",
	"chevron_left": "<path d='M15 5l-7 7 7 7'/>",
	"line_width": "<path d='M4 6h16' stroke-width='1.5'/><path d='M4 11.5h16' stroke-width='3'/><path d='M4 18h16' stroke-width='4.5'/>",
	"eraser": "<path d='M4 16l9-10 7 6-7 8H8z'/><path d='M9 11l7 6'/><path d='M13 20h7'/>",
	"lasso": "<path d='M7 5.5C9 4.5 12 4 15 4.8'/><path d='M18.5 6.5c1.5 1.4 2 3 1.2 4.6'/><path d='M17 13.5c-1.6 1-3.6 1.5-5.6 1.5'/><path d='M8 14.5c-2-.6-3.6-1.8-4-3.4'/><path d='M3.8 8.2c.2-.8.7-1.4 1.4-2'/><path d='M8.5 15c-2 .5-1.5 2.5 0 2.5 1.8 0 1 2.5-1.5 3.5'/>",
	"undo": "<path d='M9 5L4 10l5 5'/><path d='M4 10h10a5.5 5.5 0 0 1 0 11h-3'/>",
	"redo": "<path d='M15 5l5 5-5 5'/><path d='M20 10H10a5.5 5.5 0 0 0 0 11h3'/>",
	"move": "<path d='M12 3v18'/><path d='M3 12h18'/><path d='M9 6l3-3 3 3'/><path d='M9 18l3 3 3-3'/><path d='M6 9l-3 3 3 3'/><path d='M18 9l3 3-3 3'/>",
	"group": "<rect x='3' y='3' width='18' height='18' rx='3'/><rect x='7' y='7' width='5' height='5'/><rect x='12' y='12' width='5' height='5'/>",
	"ungroup": "<rect x='3' y='3' width='8' height='8' rx='1.5'/><rect x='13' y='13' width='8' height='8' rx='1.5'/>",
	"shape_star": "<path d='M12 3l2.6 5.8 6.4.6-4.8 4.3 1.4 6.3L12 16.7 6.4 20l1.4-6.3L3 9.4l6.4-.6z'/>",
	"shape_rectangle": "<rect x='3' y='6' width='18' height='12' rx='1'/>",
	"shape_circle": "<circle cx='12' cy='12' r='9'/>",
	"text": "<path d='M2.5 19L7.5 5l5 14'/><path d='M4.5 14h6'/><circle cx='17.5' cy='15.5' r='3'/><path d='M20.5 12.5v7'/>",
	"steps": "<path d='M4 19h5v-5h5V9h5V5'/>",
}

static var _cache: Dictionary = {}


static func texture(kind: String) -> Texture2D:
	if _cache.has(kind):
		return _cache[kind]
	var body: String = SHAPES.get(kind, SHAPES["info"])
	var stroke := 2.5
	if kind.begins_with("symbol_"):  # the canvas drawing itself, so icon and result match
		body = _symbol_body(kind.trim_prefix("symbol_"))
		stroke = 1.7
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#FFFFFF' stroke-width='%s' stroke-linecap='round' stroke-linejoin='round'>%s</svg>" % [stroke, body]
	var img := Image.new()
	var err := img.load_svg_from_string(svg, 3.0)
	var tex: Texture2D = null
	if err == OK:
		tex = ImageTexture.create_from_image(img)
	_cache[kind] = tex
	return tex


## Scaled to fill the 24 grid whatever the drawing's own extent.
static func _symbol_body(id: String) -> String:
	var lines := CanvasBuffer.unit_lines(id)
	var box := Rect2(lines[0][0], Vector2.ZERO)
	for line: PackedVector2Array in lines:
		for p: Vector2 in line:
			box = box.expand(p)
	var scale := 22.0 / maxf(box.size.x, box.size.y)
	var body := ""
	for line2: PackedVector2Array in lines:
		var d := ""
		for i in line2.size():
			var q := (line2[i] - box.get_center()) * scale + Vector2(12, 12)
			d += "%s%.2f %.2f" % ["M" if i == 0 else "L", q.x, q.y]
		if line2.size() == 1:
			d += "l0.1 0"
		body += "<path d='%s'/>" % d
	return body
