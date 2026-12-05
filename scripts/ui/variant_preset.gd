class_name VariantPreset
extends Resource
## Lighting + palette preset for the 3D diorama. Geometry is identical across variants; only
## these values change. Values are fixed per variant and are NEVER driven by user content.

@export var id: String = "a"
@export var name_key: String = "dev.variant_a"
@export var sky_top: Color = Color("#0B1433")
@export var sky_horizon: Color = Color("#2A3F70")
@export var ground_bottom: Color = Color("#0A0F22")
@export var ambient: Color = Color("#5B6A9A")
@export var ambient_energy: float = 0.7
@export var sun_color: Color = Color("#C9D6FF")
@export var sun_energy: float = 0.9
@export var sun_rotation_deg: Vector3 = Vector3(-48, -35, 0)
@export var star_alpha: float = 1.0
@export var window_emission: Color = Color("#FFC46B")
@export var window_emission_energy: float = 1.6
@export var label_color: Color = Color("#FFF8EC")
@export var label_outline: Color = Color("#141A2E")
@export var accent: Color = Color("#FFC46B")
@export var paper: Color = Color("#F4EFE6")
@export var palette: Dictionary = {}


static func make(variant_id: String) -> VariantPreset:
	var p := VariantPreset.new()
	p.id = variant_id
	match variant_id:
		"d":  # Ink & Pastel: golden-hour daytime. Sky light blue -> lavender -> peach (top to bottom),
			# warm golden key light, cool ambient fill, slightly richer pastels. Fixed decor values.
			p.name_key = "dev.variant_d"
			p.sky_top = Color("#B4DDF6")
			p.sky_horizon = Color("#DCD0F4")
			p.ground_bottom = Color("#FFD8C2")
			p.ambient = Color("#C9D2F2")
			p.ambient_energy = 0.8
			p.sun_color = Color("#FFD596")
			p.sun_energy = 1.05
			p.sun_rotation_deg = Vector3(-38, 32, 0)
			p.star_alpha = 0.0
			p.window_emission = Color("#FFE19A")
			p.window_emission_energy = 0.3
			p.label_color = Color("#1F2240")
			p.label_outline = Color("#FFF8EE")
			p.accent = Color("#FFD45C")
			p.paper = Color("#FFFFFF")
			p.palette = {
				"grass": Color("#9EE4BC"), "grass2": Color("#86D8AA"), "dirt": Color("#EEC9AA"),
				"rock": Color("#C3B4F4"), "rock2": Color("#AB9CE8"), "wall": Color("#FFE8CC"),
				"roof": Color("#F7866A"), "roof_under": Color("#D96E58"), "door": Color("#B97C5E"),
				"window": Color("#FFE49A"), "stone": Color("#D1C8F0"), "trunk": Color("#B88A66"),
				"foliage": Color("#5FC090"), "foliage2": Color("#A6DC7A"), "water": Color("#6DD3C6"),
				"path": Color("#FBE2BE"), "plank": Color("#D9A57E"), "star": Color("#FFFFFF"),
				"node_ring": Color("#8E88B8"), "eye": Color("#1F2240"),
				"kip": Color("#F4B996"), "friend": Color("#B3CCF2"), "gran": Color("#A9DDA5"), "blanket": Color("#F2A7B0"),
			}
		"b":
			p.name_key = "dev.variant_b"
			p.sky_top = Color("#8FBCE6")
			p.sky_horizon = Color("#F8DCCB")
			p.ground_bottom = Color("#E9D7CF")
			p.ambient = Color("#D6DDEB")
			p.ambient_energy = 0.75
			p.sun_color = Color("#FFF2DE")
			p.sun_energy = 1.05
			p.sun_rotation_deg = Vector3(-52, 30, 0)
			p.star_alpha = 0.0
			p.window_emission = Color("#FFD9A0")
			p.window_emission_energy = 0.35
			p.label_color = Color("#1E2838")
			p.label_outline = Color("#FFFFFF")
			p.accent = Color("#3F5D8A")
			p.paper = Color("#FFFFFF")
			p.palette = {
				"grass": Color("#A8CF9A"), "grass2": Color("#94C08C"), "dirt": Color("#D4B596"),
				"rock": Color("#BBA9A2"), "rock2": Color("#A9978F"), "wall": Color("#F6ECDC"),
				"roof": Color("#DE9583"), "roof_under": Color("#B9786A"), "door": Color("#9C7458"),
				"window": Color("#F7E3B5"), "stone": Color("#C9C5CC"), "trunk": Color("#A07A5C"),
				"foliage": Color("#7DB592"), "foliage2": Color("#9CCB86"), "water": Color("#8FC6EA"),
				"path": Color("#E6D6BE"), "plank": Color("#C69C74"), "star": Color("#FFFFFF"),
				"node_ring": Color("#8C93A6"), "eye": Color("#2A2A33"),
				"kip": Color("#E8B08A"), "friend": Color("#A6C3E8"), "gran": Color("#9DC89A"), "blanket": Color("#E59C9C"),
			}
		"c":
			p.name_key = "dev.variant_c"
			p.sky_top = Color("#140D17")
			p.sky_horizon = Color("#47283A")
			p.ground_bottom = Color("#120B10")
			p.ambient = Color("#7A5C5A")
			p.ambient_energy = 0.62
			p.sun_color = Color("#FFC08A")
			p.sun_energy = 0.75
			p.sun_rotation_deg = Vector3(-30, 140, 0)
			p.star_alpha = 0.55
			p.window_emission = Color("#FFB04D")
			p.window_emission_energy = 2.2
			p.label_color = Color("#FFF1DE")
			p.label_outline = Color("#22150F")
			p.accent = Color("#F0A24E")
			p.paper = Color("#F7EBD9")
			p.palette = {
				"grass": Color("#5E7F4E"), "grass2": Color("#536F45"), "dirt": Color("#8D6A4C"),
				"rock": Color("#6D5A52"), "rock2": Color("#5C4B45"), "wall": Color("#D9BC92"),
				"roof": Color("#8E4532"), "roof_under": Color("#5F2F23"), "door": Color("#5C3B27"),
				"window": Color("#FFC36A"), "stone": Color("#8E8580"), "trunk": Color("#6B4931"),
				"foliage": Color("#3F6440"), "foliage2": Color("#5C7F3E"), "water": Color("#3E5F7A"),
				"path": Color("#B8996F"), "plank": Color("#8D6442"), "star": Color("#FFE7C4"),
				"node_ring": Color("#B39C86"), "eye": Color("#1C1414"),
				"kip": Color("#E9A774"), "friend": Color("#8FAED6"), "gran": Color("#86AE7C"), "blanket": Color("#C96F5F"),
			}
		_:
			p.id = "a"
			p.palette = {
				"grass": Color("#5E9361"), "grass2": Color("#4F8155"), "dirt": Color("#8E6E52"),
				"rock": Color("#6E5D5A"), "rock2": Color("#5D4E4D"), "wall": Color("#E3D3B3"),
				"roof": Color("#9A4E3E"), "roof_under": Color("#6A3328"), "door": Color("#6E4A33"),
				"window": Color("#FFD27A"), "stone": Color("#9C9AA8"), "trunk": Color("#6E4D35"),
				"foliage": Color("#2F6A4D"), "foliage2": Color("#5E914C"), "water": Color("#4C7FB8"),
				"path": Color("#C2A982"), "plank": Color("#9A7150"), "star": Color("#FFFFFF"),
				"node_ring": Color("#A9A7C2"), "eye": Color("#1E1E26"),
				"kip": Color("#E7A97F"), "friend": Color("#9DB8E6"), "gran": Color("#8FBE8C"), "blanket": Color("#D9837B"),
			}
	return p
