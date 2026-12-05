class_name OrbitCamera
extends Node3D
## Bounded orbit / pinch-zoom camera rig with tap detection. Touch on device, mouse on desktop.
## Emulated mouse events (from touch) are ignored here so touches are not handled twice.

signal tapped(screen_pos: Vector2)
## Second tap close in time and place to the first. It replaces the second `tapped`.
signal double_tapped(screen_pos: Vector2)

const PITCH_MIN: float = 12.0
const PITCH_MAX: float = 62.0
const DIST_MIN: float = 6.0
const DIST_MAX: float = 19.0
const TAP_SLOP_PX: float = 12.0
const TAP_MAX_MS: int = 450
const DOUBLE_TAP_MS: int = 350
const DOUBLE_TAP_SLOP_PX: float = 40.0

var camera: Camera3D
var input_enabled: bool = false
var reduced_motion: bool = false
var target: Vector3 = Vector3(0, 0.2, 0)
var yaw: float = 28.0
var pitch: float = 30.0
var distance: float = 14.0
var home: Dictionary = {}
## Taps still register, but the user cannot orbit or zoom (used by the Focus close-up).
var orbit_locked: bool = false

var _touches: Dictionary = {}
var _press_pos: Vector2 = Vector2.ZERO
var _press_ms: int = 0
var _moved: bool = false
var _mouse_down: bool = false
var _pinch_start: float = 0.0
var _pinch_dist_start: float = 0.0
var _tween: Tween
var _last_tap_ms: int = -100000
var _last_tap_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 36.0
	camera.keep_aspect = Camera3D.KEEP_HEIGHT  # landscape: fit by height
	camera.near = 0.1
	camera.far = 200.0
	add_child(camera)
	_apply()


## Sets the screen's home framing (what recenter returns to) and moves there.
func set_view(p_target: Vector3, p_yaw: float, p_pitch: float, p_dist: float, v_offset: float, animate: bool, h_offset: float = 0.0) -> void:
	home = {"target": p_target, "yaw": p_yaw, "pitch": p_pitch, "dist": p_dist, "v": v_offset, "h": h_offset}
	go_to(home, animate)


func current_view() -> Dictionary:
	return {"target": target, "yaw": yaw, "pitch": pitch, "dist": distance, "v": camera.v_offset, "h": camera.h_offset}


## Moves to a view without changing home. Instant when not animating or with reduced motion.
func go_to(view: Dictionary, animate: bool, seconds: float = 0.6, trans: Tween.TransitionType = Tween.TRANS_SINE, ease_type: Tween.EaseType = Tween.EASE_IN_OUT) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	if not animate or reduced_motion or not is_inside_tree():
		target = view.target
		yaw = view.yaw
		pitch = view.pitch
		distance = view.dist
		if camera != null:
			camera.v_offset = view.v
			camera.h_offset = view.h
		_apply()
		return
	_tween = create_tween().set_parallel(true).set_trans(trans).set_ease(ease_type)
	_tween.tween_property(self, "target", view.target, seconds)
	_tween.tween_property(self, "yaw", view.yaw, seconds)
	_tween.tween_property(self, "pitch", view.pitch, seconds)
	_tween.tween_property(self, "distance", view.dist, seconds)
	_tween.tween_property(camera, "v_offset", view.v, seconds)
	_tween.tween_property(camera, "h_offset", view.h, seconds)
	_tween.chain().tween_callback(_apply)


func is_tweening() -> bool:
	return _tween != null and _tween.is_valid()


func recenter() -> void:
	if not home.is_empty():
		go_to(home, true)


## Drops the pending first tap, so a state change cannot turn the next tap into a double tap.
func forget_tap() -> void:
	_last_tap_ms = -100000


func _process(_delta: float) -> void:
	if _tween != null and _tween.is_running():
		_apply()


## Re-places the camera after target / yaw were changed directly (start screen turntable).
func apply_now() -> void:
	_apply()


func _apply() -> void:
	var rot := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-pitch))
	var offset := rot * Vector3(0, 0, distance)
	global_position = target + offset
	if camera != null:
		look_at(target, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			if _touches.size() == 1:
				_begin_press(t.position)
			elif _touches.size() == 2:
				_moved = true
				_pinch_start = _pinch_span()
				_pinch_dist_start = distance
		else:
			_touches.erase(t.index)
			if _touches.is_empty():
				_end_press(t.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() >= 2:
			var span := _pinch_span()
			if _pinch_start > 1.0 and span > 1.0:
				distance = _pinch_dist_start * _pinch_start / span
				_apply()
		else:
			_drag(d.relative, d.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_down = mb.pressed
			if mb.pressed:
				_begin_press(mb.position)
			else:
				_end_press(mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and not orbit_locked:
			distance = clampf(distance * 0.92, DIST_MIN, DIST_MAX)
			_apply()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and not orbit_locked:
			distance = clampf(distance * 1.08, DIST_MIN, DIST_MAX)
			_apply()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION or not _mouse_down:
			return
		_drag(mm.relative, mm.position)


func _pinch_span() -> float:
	var pts: Array = _touches.values()
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


func _begin_press(pos: Vector2) -> void:
	_press_pos = pos
	_press_ms = Time.get_ticks_msec()
	_moved = false


func _end_press(pos: Vector2) -> void:
	if not _moved and pos.distance_to(_press_pos) < TAP_SLOP_PX and Time.get_ticks_msec() - _press_ms < TAP_MAX_MS:
		register_tap(pos, Time.get_ticks_msec())


## Public so tests can drive the single/double tap decision with explicit times.
func register_tap(pos: Vector2, now_ms: int) -> void:
	if now_ms - _last_tap_ms <= DOUBLE_TAP_MS and pos.distance_to(_last_tap_pos) <= DOUBLE_TAP_SLOP_PX:
		forget_tap()
		double_tapped.emit(pos)
		return
	_last_tap_ms = now_ms
	_last_tap_pos = pos
	tapped.emit(pos)


func _drag(rel: Vector2, pos: Vector2) -> void:
	if pos.distance_to(_press_pos) > TAP_SLOP_PX:
		_moved = true
	if orbit_locked:
		return
	yaw -= rel.x * 0.35
	pitch = clampf(pitch + rel.y * 0.25, PITCH_MIN, PITCH_MAX)
	_apply()
