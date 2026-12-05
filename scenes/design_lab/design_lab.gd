extends Node
## Design lab root: one 3D diorama + the Mirror screens, with a debug-only dev bar to switch
## variant (D default; A/B/C kept for comparison), screen, locale length test and reduced motion.
## The dev bar is an overlay, hidden by default; F1 shows/hides it.
## Command-line (after "--"): --capture=<abs dir>  saves PNGs of every variant x screen, then quits.
##                            --variants=d         limits --capture to the listed variants (comma separated).
##                            --profile            prints measured frame times per variant, then quits.
##                            --drawcalls          prints draw calls per screen (Variant D), then quits.

const SCREENS: Dictionary = {
	"home": preload("res://scripts/ui/screens/home_screen.gd"),
	"express": preload("res://scripts/ui/screens/express_screen.gd"),
	"clarify": preload("res://scripts/ui/screens/clarify_screen.gd"),
	"world": preload("res://scripts/ui/screens/world_screen.gd"),
	"world_list": preload("res://scripts/ui/screens/world_list_screen.gd"),
	"suggestion": preload("res://scripts/ui/screens/suggestion_screen.gd"),
	"explore_intro": preload("res://scripts/ui/screens/explore_intro_screen.gd"),
	"branch": preload("res://scripts/ui/screens/branch_screen.gd"),
	"outcome": preload("res://scripts/ui/screens/outcome_screen.gd"),
	"safety": preload("res://scripts/ui/screens/safety_screen.gd"),
	"settings": preload("res://scripts/ui/screens/settings_screen.gd"),
}
const SCREEN_ORDER: Array[String] = ["home", "express", "clarify", "world", "world_list", "suggestion", "explore_intro", "branch", "outcome", "safety", "settings"]
const VARIANTS: Array[String] = ["d", "a", "b", "c"]
const DEFAULT_VARIANT: String = "d"
const LOCALES: Array[String] = ["en", "pseudo_bm"]

var app: AppState
var diorama: DioramaView
var ui_layer: CanvasLayer
var app_root: Control
var host: Control
var dev_bar: DevBar
var current: MirrorScreen
var current_id: String = ""
var current_args: Dictionary = {}
var history: Array[Array] = []
var _base_themes: Dictionary = {}


func _ready() -> void:
	Loc.load_locale("en")
	# Frontend talks only to MirrorService. Swap MockMirrorService for the backend implementation here.
	app = AppState.new(MockMirrorService.new())
	app.preset = _load_preset(DEFAULT_VARIANT)

	diorama = DioramaView.new()
	add_child(diorama)
	diorama.setup(app.service, app.preset)
	diorama.set_decor(app.decorations, app.local_set)
	diorama.set_music_box_sound(app.music_box_sound)
	diorama.object_tapped.connect(_on_world_tapped)
	diorama.object_double_tapped.connect(_on_world_double_tapped)
	app.diorama = diorama

	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	app_root = Control.new()
	app_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(app_root)
	host = Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app_root.add_child(host)

	if OS.is_debug_build():
		var dev_layer := CanvasLayer.new()
		dev_layer.layer = 10
		add_child(dev_layer)
		dev_bar = DevBar.new()
		dev_bar.lab = self
		dev_bar.screen_order = SCREEN_ORDER
		dev_bar.visible = false
		dev_layer.add_child(dev_bar)
		dev_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)

	app.navigate_requested.connect(go)
	app.back_requested.connect(back)
	app.prefs_changed.connect(_on_prefs_changed)
	app.quit_requested.connect(func() -> void: get_tree().quit())
	_apply_variant(DEFAULT_VARIANT)
	go("home")

	var cmd := OS.get_cmdline_user_args()
	var only: Array[String] = []
	for a0: String in cmd:
		if a0.begins_with("--variants="):
			for v: String in a0.trim_prefix("--variants=").split(",", false):
				only.append(v.strip_edges())
	for a: String in cmd:
		if a.begins_with("--capture="):
			_capture(a.trim_prefix("--capture="), only)
			return
		if a == "--drawcalls":
			_drawcalls()
			return
		if a.begins_with("--decor="):
			_decor_report(a.trim_prefix("--decor="), only)
			return
		if a.begins_with("--musicbox="):
			_music_box_report(a.trim_prefix("--musicbox="))
			return
		if a.begins_with("--objects="):
			_objects_report(a.trim_prefix("--objects="))
			return
		if a == "--profile":
			_profile()
			return


# --- variants / prefs -------------------------------------------------------------------

func _load_preset(id: String) -> VariantPreset:
	var path := "res://scenes/design_lab/presets/variant_%s.tres" % id
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is VariantPreset:
			return res
	return VariantPreset.make(id)


func _load_theme(id: String) -> Theme:
	if _base_themes.has(id):
		return _base_themes[id]
	var path := "res://assets/ui/themes/variant_%s.tres" % id
	var th: Theme = null
	if ResourceLoader.exists(path):
		th = load(path) as Theme
	if th == null:
		th = ThemeFactory.build(id)
	_base_themes[id] = th
	return th


func _apply_variant(id: String) -> void:
	app.variant_id = id
	app.preset = _load_preset(id)
	diorama.apply_preset(app.preset)
	var th := ThemeFactory.scaled(_load_theme(id), app.text_scale)
	ThemeFactory.apply_motion(th, app.reduced_motion)
	app_root.theme = th
	UiKit.button_min_h = th.get_constant("button_min_height", "MirrorMetrics")
	UiKit.ink = th.get_color("font_color", "Label")
	RenderingServer.set_default_clear_color(app.preset.ground_bottom)
	if dev_bar != null:
		dev_bar.sync()


func set_variant(id: String) -> void:
	_apply_variant(id)
	_rebuild()


func set_locale(code: String) -> void:
	app.locale = code
	Loc.load_locale(code)
	diorama.rebuild_nodes()
	_rebuild()
	if dev_bar != null:
		dev_bar.rebuild()


func _on_prefs_changed() -> void:
	diorama.set_reduced_motion(app.reduced_motion)
	diorama.rig.reduced_motion = app.reduced_motion
	if app.reduced_motion:
		diorama.reset_motion()
	diorama.set_low_graphics(app.low_graphics)
	diorama.set_decor(app.decorations, app.local_set)
	diorama.set_music_box_sound(app.music_box_sound)
	if diorama.calm != app.hide_intense:
		diorama.set_calm(app.hide_intense)
	_apply_variant(app.variant_id)
	_rebuild()


func reset_fixture() -> void:
	app.reset_demo()
	history.clear()
	go("home")


# --- navigation -------------------------------------------------------------------------

func go(id: String, args: Dictionary = {}) -> void:
	if not SCREENS.has(id):
		push_error("Unknown screen " + id)
		return
	if current_id != "" and current_id != id:
		history.append([current_id, current_args])
		if history.size() > 30:
			history.pop_front()
	_show(id, args, true)


func back() -> void:
	if history.is_empty():
		_show("home", {}, true)
		return
	var prev: Array = history.pop_back()
	_show(str(prev[0]), prev[1], true)


func _rebuild() -> void:
	if current_id != "":
		_show(current_id, current_args, false)


func _show(id: String, args: Dictionary, animate: bool) -> void:
	if current != null:
		current.queue_free()
	current_id = id
	current_args = args
	var s: MirrorScreen = (SCREENS[id] as GDScript).new()
	host.add_child(s)
	s.setup(app, args)
	current = s
	diorama.frame(s.camera_mode(), animate)
	get_viewport().disable_3d = s.covers_world()
	s.after_framing()
	if animate and not app.reduced_motion:
		s.modulate.a = 0.0
		create_tween().tween_property(s, "modulate:a", 1.0, 0.18)
	if dev_bar != null:
		dev_bar.sync()


func _on_world_tapped(id: String) -> void:
	if current != null and current.camera_mode() in ["world", "start"]:
		current.on_world_tapped(id)


func _on_world_double_tapped(id: String) -> void:
	if current != null and current.camera_mode() == "world":
		current.on_world_double_tapped(id)


## Android back button and Esc: the screen gets first refusal, then history.
func request_back() -> void:
	if current == null or not current.handle_back():
		back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		request_back()


# --- capture + profiling (desktop debug tooling) ----------------------------------------

func _wait_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_F1:
		toggle_dev_bar()
		get_viewport().set_input_as_handled()
	elif k != null and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		request_back()


func toggle_dev_bar() -> void:
	if dev_bar != null:
		dev_bar.visible = not dev_bar.visible


func _capture(dir: String, only: Array[String] = []) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	if dev_bar != null:
		dev_bar.visible = false  # clean screenshots
	app.set_pref("reduced_motion", true)  # deterministic stills
	var variants: Array[String] = only if not only.is_empty() else VARIANTS
	for v: String in variants:
		set_variant(v)
		app.reset_demo()
		for sid: String in SCREEN_ORDER:
			var args: Dictionary = {}
			if sid == "express":
				args = {"mode": "draw"}
			if sid == "outcome":
				args = {"branch": "ask"}
			if sid == "clarify":
				app.canvas.reset()
			go(sid, args)
			await _wait_frames(6)
			_save_shot(dir, "%s_%02d_%s" % [v, SCREEN_ORDER.find(sid) + 1, sid])
		for es: Array in EXPRESS_STATES:
			await _enter_express_state(str(es[0]))
			_save_shot(dir, "%s_02%s" % [v, es[1]])
		for state: Array in WORLD_STATES:
			await _enter_world_state(str(state[0]))
			_save_shot(dir, "%s_05%s" % [v, state[1]])
	# Long-string locale test on the densest screens.
	set_locale("pseudo_bm")
	for v2: String in variants:
		set_variant(v2)
		for sid2: String in ["home", "express", "clarify", "branch", "safety"]:
			go(sid2, {"mode": "draw"} if sid2 == "express" else {})
			await _wait_frames(6)
			_save_shot(dir, "%s_pseudo_%s" % [v2, sid2])
	print("CAPTURE_DONE ", dir)
	get_tree().quit()


const WORLD_STATES: Array[Array] = [
	["highlight", "b_highlight_hint"], ["focus_exam", "c_focus_exam_pressure"], ["focus_unnamed", "d_focus_unnamed"],
	["exit_sheet", "e_exit_sheet"], ["edit", "f_edit_panel"],
]


const EXPRESS_STATES: Array[Array] = [
	["drawn", "a_drawn"], ["lasso", "b_lasso"], ["shapes", "c_shapes"], ["symbols", "c2_symbols"], ["colour", "d_colour"],
	["width", "e_width"], ["clear", "f_clear_confirm"], ["empty", "g_empty"], ["clarify", "h_clarify"], ["clarify_after", "i_clarify_after"], ["star_drag", "j_star_mid_drag"], ["star_active", "k_star_handles"], ["lasso_scribble", "l_lasso_scribble"],
]


## Puts a fresh Express canvas into one of its states, with synthetic strokes.
func _enter_express_state(state: String) -> void:
	app.reset_demo()
	app.ink_color = Color("#1F2240")
	app.ink_width = 0.008
	go("home")
	go("express", {"mode": "draw"})
	await _wait_frames(3)
	var e: Control = current
	if state != "empty":
		var inks: Array[String] = ["#1F2240", "#2F5DA8", "#2F7A4F"]
		for k in 3:
			var st := CanvasBuffer.Stroke.new()
			var pts := PackedVector2Array()
			for i in 25:
				var t := float(i) / 24.0
				pts.append(Vector2(0.18 + 0.24 * k + 0.12 * t, 0.42 + 0.12 * sin(t * TAU + k)))
			st.points = pts
			st.color = Color.html(inks[k])
			st.width = 0.008
			app.canvas.add_stroke(st)
		var star := CanvasBuffer.Stroke.new()
		star.stamp = "star"
		star.width = 0.008
		star.extent = Vector2(0.12, 0.25)
		star.color = Color("#6A4C9C")
		star.points = PackedVector2Array([Vector2(0.84, 0.3)])
		app.canvas.add_stroke(star)
	match state:
		"star_drag", "star_active":
			e._set_tool("stamp")
			e._close_popovers()
			e.canvas.stamp_id = "star"
			e.canvas.press(Vector2(0.46, 0.52) * e.canvas.size)
			e.canvas.drag(Vector2(0.66, 0.84) * e.canvas.size)
			if state == "star_active":
				e.canvas.release()
		"lasso_scribble":
			app.canvas.reset()
			for part in 2:
				var sc := CanvasBuffer.Stroke.new()
				var pts2 := PackedVector2Array()
				for i3 in 90:
					var u := float(i3) / 89.0
					pts2.append(Vector2(0.22 + 0.2 * u + 0.07 * sin(u * 31.0), 0.5 + 0.16 * cos(u * 23.0)) if part == 0 						else Vector2(0.62 + 0.2 * u, 0.55 + 0.1 * sin(u * 9.0)))
				sc.points = pts2
				sc.color = Color("#1F2240") if part == 0 else Color("#2F5DA8")
				sc.width = 0.008
				app.canvas.add_stroke(sc)
			e._set_tool("lasso")
			var ring: Array[Vector2] = [Vector2(0.1, 0.22), Vector2(0.52, 0.2), Vector2(0.53, 0.8), Vector2(0.12, 0.82), Vector2(0.1, 0.24)]
			e.canvas.press(ring[0] * e.canvas.size)
			for i4 in range(1, ring.size()):
				for step2 in 8:
					e.canvas.drag(ring[i4 - 1].lerp(ring[i4], float(step2 + 1) / 8.0) * e.canvas.size)
			e.canvas.release()
		"lasso":
			e.tool_buttons["lasso"].button_pressed = true
			e._set_tool("lasso")
			var loop: Array[Vector2] = [Vector2(0.13, 0.28), Vector2(0.4, 0.22), Vector2(0.59, 0.38), Vector2(0.55, 0.66), Vector2(0.3, 0.7), Vector2(0.14, 0.58)]
			e.canvas.press(loop[0] * e.canvas.size)
			for i2 in range(1, loop.size()):
				for step in 8:
					e.canvas.drag(loop[i2 - 1].lerp(loop[i2], float(step + 1) / 8.0) * e.canvas.size)
			e.canvas.release()
		"shapes":
			e._set_tool("stamp")
		"symbols":
			e._set_tool("stamp")
			e._show_stamp_tab("symbols")
		"clarify", "clarify_after":
			app.canvas.select_in_loop(PackedVector2Array([Vector2(0.1, 0.1), Vector2(0.6, 0.1), Vector2(0.6, 0.9), Vector2(0.1, 0.9)]))
			app.canvas.group_selection()
			app.canvas.clear_selection()
			go("clarify", {"source": "drawing"})
			await _wait_frames(3)
			if state == "clarify_after":
				current.skip_button.pressed.emit()
		"colour", "width":
			e._toggle_popover(state)
		"clear":
			e._ask_clear()
	await _wait_frames(8)


## Puts a fresh world screen into one of its states (captures and draw-call counts).
func _enter_world_state(state: String) -> void:
	app.reset_demo()
	go("home")
	go("world")
	await _wait_frames(3)
	match state:
		"highlight":
			current.on_world_tapped("n3")
		"focus_exam":
			current.on_world_double_tapped("n3")
		"focus_unnamed":
			current.on_world_double_tapped("n4")
		"exit_sheet":
			current.handle_back()
		"edit":
			current.on_world_double_tapped("n3")
			current.open_edit()
	await _wait_frames(8)


func _drawcalls() -> void:
	if dev_bar != null:
		dev_bar.visible = false
	app.set_pref("reduced_motion", true)
	var ids: Array = SCREEN_ORDER.duplicate()
	for state: Array in WORLD_STATES:
		ids.append("world:" + str(state[0]))
	for es: Array in EXPRESS_STATES:
		ids.append("express:" + str(es[0]))
	for sid: String in ids:
		if sid.begins_with("world:"):
			await _enter_world_state(sid.trim_prefix("world:"))
		elif sid.begins_with("express:"):
			await _enter_express_state(sid.trim_prefix("express:"))
		else:
			app.reset_demo()
			go(sid, {"mode": "draw"} if sid == "express" else ({"branch": "ask"} if sid == "outcome" else {}))
			await _wait_frames(11)
		print("DC %s total=%d 3d=%d" % [sid, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()


const DECOR_STATES: Array[Array] = [
	["none", false, false], ["light", false, false], ["light", true, false], ["cozy", false, false], ["cozy", true, false],
	["light", false, true], ["cozy", true, true],
]


## World captures at each decoration level (+ Local set, + low graphics) and a Focus close-up,
## with measured draw calls and primitives for each. Usage: -- --decor=<abs dir> [--variants=d]
func _decor_report(dir: String, only: Array[String]) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	if dev_bar != null:
		dev_bar.visible = false
	app.set_pref("reduced_motion", true)
	var variants: Array[String] = ["d"]
	if not only.is_empty():
		variants = only
	for v: String in variants:
		set_variant(v)
		for st: Array in DECOR_STATES:
			app.set_pref("decorations", str(st[0]))
			app.set_pref("local_set", bool(st[1]))
			app.set_pref("low_graphics", bool(st[2]))
			await _enter_world_state("browse")
			var name := "%s_decor_%s%s%s" % [v, st[0], "_local" if st[1] else "", "_lowgfx" if st[2] else ""]
			_save_shot(dir, name)
			_print_decor(name)
		app.set_pref("low_graphics", false)
		for st2: Array in [["light", false], ["cozy", true]]:
			app.set_pref("decorations", str(st2[0]))
			app.set_pref("local_set", bool(st2[1]))
			for target: String in ["focus_exam", "focus_unnamed"]:
				await _enter_world_state(target)
				var name2 := "%s_decor_%s%s_%s" % [v, st2[0], "_local" if st2[1] else "", target]
				_save_shot(dir, name2)
				_print_decor(name2)
	app.set_pref("decorations", "light")
	app.set_pref("local_set", false)
	go("settings")
	await _wait_frames(6)
	_save_shot(dir, "%s_decor_settings" % variants[0])
	print("DECOR_DONE ", dir)
	get_tree().quit()


## Music box captures (Variant D, Light): idle, playing (after ~1.5 s of spin) and a close-up,
## each with measured draw calls / primitives, plus the same view with the music box hidden.
## Usage: -- --musicbox=<abs dir> (no spaces in the path)
func _music_box_report(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	if dev_bar != null:
		dev_bar.visible = false
	set_variant("d")
	app.set_pref("reduced_motion", false)
	app.set_pref("decorations", "light")
	app.set_pref("local_set", false)
	app.set_pref("low_graphics", false)
	await _enter_world_state("browse")
	await get_tree().create_timer(1.5).timeout  # camera settles
	var mb := diorama.decor.music_box
	print("MUSICBOX at %s body+horses=%d triangles, %d draw calls" % [str(mb.position), mb.triangle_count(), mb.draw_calls()])
	mb.visible = false
	await _wait_frames(4)
	_print_decor("d_musicbox_hidden")
	mb.visible = true
	await _wait_frames(4)
	_save_shot(dir, "d_musicbox_idle")
	_print_decor("d_musicbox_idle")
	mb.play()
	await get_tree().create_timer(1.5).timeout
	_save_shot(dir, "d_musicbox_playing")
	_print_decor("d_musicbox_playing")
	diorama.rig.set_view(mb.position + Vector3(0, 0.3, 0), 2.0, 20.0, 2.4, 0.0, false)
	await get_tree().create_timer(1.0).timeout
	_save_shot(dir, "d_musicbox_closeup")
	_print_decor("d_musicbox_closeup")
	mb.stop(true)
	print("MUSICBOX_DONE ", dir)
	get_tree().quit()


## Start screen, first-run sheet, Aa / objects and the livelier world (Variant D, Light, motion on).
## Draws a scribble, a star and a rock symbol, turns each group into an object ("My drawing") and
## captures the canvas, the world and a Focus close-up of the sculpture.
## Usage: -- --objects=<abs dir> (no spaces in the path)
func _objects_report(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	if dev_bar != null:
		dev_bar.visible = false
	set_variant("d")
	app.set_pref("reduced_motion", false)
	app.set_pref("decorations", "light")
	app.set_pref("local_set", false)
	app.set_pref("low_graphics", false)
	# New user: empty world, privacy sheet not seen yet
	app.service.delete_all_data()
	app.set_pref("privacy_seen", false)
	app.set_pref("reduced_motion", false)
	go("home")
	await get_tree().create_timer(2.0).timeout
	_save_shot(dir, "obj_01_start_new_user")
	_print_decor("obj_01_start_new_user")
	current.draw_button.pressed.emit()
	await get_tree().create_timer(0.6).timeout
	_save_shot(dir, "obj_02_first_run_sheet")
	current.got_it_button.pressed.emit()
	await _wait_frames(6)
	# Canvas: a two-colour scribble, a star and a rock symbol
	var cv: CanvasBuffer = app.canvas
	var a := _obj_stroke([], Color("#E07A5F"), 0.014)
	for i in 28:
		a.points.append(Vector2(0.12 + i * 0.008, 0.35 + (0.09 if i % 2 == 0 else -0.07) + sin(i * 0.4) * 0.04))
	cv.add_stroke(a)
	var b := _obj_stroke([], Color("#3D5A80"), 0.01)
	for i in 30:
		var t := TAU * float(i) / 29.0 * 1.6
		b.points.append(Vector2(0.24 + cos(t) * 0.07, 0.62 + sin(t) * 0.12))
	cv.add_stroke(b)
	b.group = a.group
	var star := _obj_stroke([Vector2(0.55, 0.45)], Color("#F2CC8F"), 0.01)
	star.stamp = "star"
	star.extent = Vector2(0.16, 0.34)
	star.picked = true
	cv.add_stroke(star)
	var rock := _obj_stroke([Vector2(0.8, 0.5)], Color("#B8B4C8"), 0.01)
	rock.stamp = "rock"
	rock.extent = Vector2(0.16, 0.3)
	cv.add_stroke(rock)
	current._refresh()
	await _wait_frames(6)
	_save_shot(dir, "obj_03_canvas")
	var made: Array[String] = []
	for g: int in [a.group, star.group, rock.group]:
		var r := app.service.create_node_from_clarification({"source": "drawing", "choice": "unsure", "stroke_group": cv.group_payload(g)})
		made.append(str((r.node as Dictionary).id))
	go("world")
	await get_tree().create_timer(1.5).timeout
	_save_shot(dir, "obj_04_world")
	_print_decor("obj_04_world")
	for id: String in made:
		print("OBJECT %s asset=%s tris=%d" % [id, diorama.object_asset(id), diorama.object_triangles(id)])
	current.enter_focus(made[0])
	await get_tree().create_timer(1.5).timeout
	_save_shot(dir, "obj_05_focus_sculpture")
	_print_decor("obj_05_focus_sculpture")
	# Returning user: the saved demo world turns on the start screen
	app.reset_demo()
	go("home")
	await get_tree().create_timer(2.0).timeout
	_save_shot(dir, "obj_06_start_saved_world")
	_print_decor("obj_06_start_saved_world")
	# World close-up with life: pond, flowers, swaying grass
	go("world")
	await _wait_frames(6)
	diorama.rig.set_view(Vector3(0.7, 0.2, 0.9), 40.0, 22.0, 3.6, 0.0, false)
	await get_tree().create_timer(2.0).timeout
	_save_shot(dir, "obj_07_world_closeup")
	_print_decor("obj_07_world_closeup")
	print("OBJECTS_DONE ", dir)
	get_tree().quit()


func _obj_stroke(pts: Array, col: Color, width: float) -> CanvasBuffer.Stroke:
	var s := CanvasBuffer.Stroke.new()
	s.points = PackedVector2Array(pts)
	s.color = col
	s.width = width
	s.picked = true
	return s


func _print_decor(name: String) -> void:
	var vp := get_viewport()
	print("DECOR %s decor_types=%d decor_tris=%d | measured: 3d_draw_calls=%d 3d_primitives=%d total_draw_calls=%d total_primitives=%d" % [
		name, diorama.decor.draw_calls(), diorama.decor_triangles(),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _save_shot(dir: String, name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(name + ".png"))


func _profile() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	app.set_pref("reduced_motion", true)  # instant camera framing; motion itself is not what we measure here
	var lines: Array[String] = []
	lines.append("renderer=%s adapter=%s / %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()])
	lines.append("window=%s" % str(get_viewport().get_visible_rect().size))
	for v: String in VARIANTS:
		set_variant(v)
		for sid: String in ["world", "outcome"]:
			go(sid, {"branch": "ask"} if sid == "outcome" else {})
			await get_tree().create_timer(1.0).timeout
			await _wait_frames(10)
			var times: Array[float] = []
			var t_prev := Time.get_ticks_usec()
			for i in 600:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				times.append(float(now - t_prev) / 1000.0)
				t_prev = now
			times.sort()
			var total := 0.0
			for t: float in times:
				total += t
			var vp := get_viewport()
			lines.append("variant=%s screen=%s frames=%d avg_ms=%.3f p50_ms=%.3f p95_ms=%.3f max_ms=%.3f draw_calls_total=%d primitives_total=%d objects=%d" % [
				v, sid, times.size(), total / times.size(), times[times.size() / 2], times[int(times.size() * 0.95)], times[times.size() - 1],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			])
			lines.append("  3d_visible draw_calls=%d primitives=%d objects=%d" % [
				vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
				vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
				vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME),
			])
	for l: String in lines:
		print("PROFILE ", l)
	get_tree().quit()
