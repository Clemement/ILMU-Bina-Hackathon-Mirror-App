class_name MusicBox
extends Node3D
## A small carousel music box: the only interactive decor. A single tap toggles play / pause.
## It is never a user object: no Focus, no label, not in the List view, not in saved world data.
## Two draw calls (body + one MultiMesh of 4 horses), both with the shared decor material.
## Playing: slow spin and a gentle horse bob; with reduced motion it holds still and only plays.
## Sound fades in / out over FADE seconds and loops seamlessly (the tune is imported with a
## forward loop). It stops when the World screen is left, the Exit sheet opens or the app is
## backgrounded (see DioramaView.frame, WorldScreen.open_menu and _notification).

const TUNE: AudioStream = preload("res://assets/audio/music_box_tune.wav")
const PICK_ID: String = "decor:music_box"
const FADE: float = 0.5
const SPIN_SPEED: float = 0.45  ## rad/s
const BOB_HEIGHT: float = 0.03
const BOB_SPEED: float = 2.0
const VOLUME_DB: float = -6.0
const PICK_RADIUS: float = 0.42

var playing: bool = false
var sound_enabled: bool = true
var reduced_motion: bool = false

var player: AudioStreamPlayer3D
var _spin: Node3D
var _body: MeshInstance3D
var _horses: MultiMeshInstance3D
var _body_b: MeshBuilder
var _horse_b: MeshBuilder
var _gain: float = 0.0
var _bob: Array[float] = [0.0, 0.0, 0.0, 0.0]  ## current horse heights (headless MultiMeshes do not read back)
var _time: float = 0.0
var _available: bool = true
var _has_spot: bool = false


func setup(mat: Material, pal: Dictionary) -> void:
	name = "music_box"
	_spin = Node3D.new()
	add_child(_spin)
	_body_b = MeshBuilder.new()
	DecorShapes.music_box_body(_body_b)
	_horse_b = MeshBuilder.new()
	DecorShapes.music_box_horse(_horse_b)
	_body = MeshInstance3D.new()
	_body.name = "carousel"
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin.add_child(_body)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 4
	_horses = MultiMeshInstance3D.new()
	_horses.name = "horses"
	_horses.multimesh = mm
	_horses.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin.add_child(_horses)
	player = AudioStreamPlayer3D.new()
	player.name = "tune"
	player.stream = TUNE
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.unit_size = 12.0
	player.panning_strength = 0.4
	player.volume_db = -80.0
	player.position = Vector3(0, 0.3, 0)
	add_child(player)
	apply_palette(mat, pal)
	_pose_horses()
	_update_visible()
	set_process(false)


func apply_palette(mat: Material, pal: Dictionary) -> void:
	_body.mesh = DecorShapes.to_mesh(_body_b, pal, mat)
	_horses.multimesh.mesh = DecorShapes.to_mesh(_horse_b, pal, mat)


## Moves to a placer spot ({} hides it). Hidden means silent.
func place(spot: Dictionary) -> void:
	_has_spot = not spot.is_empty()
	if _has_spot:
		transform = spot.xf
	_update_visible()


## Decorations "none" hides the music box along with every other prop.
func set_available(on: bool) -> void:
	_available = on
	_update_visible()


func _update_visible() -> void:
	visible = _available and _has_spot
	if not visible and playing:
		stop(true)


func is_shown() -> bool:
	return visible


func toggle() -> void:
	if playing:
		stop()
	else:
		play()


func play() -> void:
	if not visible:
		return
	playing = true
	if sound_enabled:
		_start_audio()
	set_process(true)


## Pauses (keeps the place in the tune). `immediate` skips the fade (app backgrounded).
func stop(immediate: bool = false) -> void:
	playing = false
	if immediate:
		_gain = 0.0
		_silence()
	set_process(true)


func set_sound_enabled(on: bool) -> void:
	sound_enabled = on
	if on and playing:
		_start_audio()
	set_process(true)


func set_reduced_motion(on: bool) -> void:
	reduced_motion = on
	if on:
		_pose_horses()


## True while sound is (or is fading) on.
func audio_active() -> bool:
	return player.playing and not player.stream_paused


func motion_active() -> bool:
	return playing and not reduced_motion and visible


func spin_angle() -> float:
	return _spin.rotation.y


func horse_offsets() -> Array[float]:
	return _bob.duplicate()


func gain() -> float:
	return _gain


func pick_center() -> Vector3:
	return global_transform * Vector3(0, 0.36, 0)


func _start_audio() -> void:
	if player.stream_paused:
		player.stream_paused = false
	if not player.playing:
		player.play()


func _silence() -> void:
	player.volume_db = -80.0
	if player.playing:
		player.stream_paused = true


func _process(delta: float) -> void:
	var target := 1.0 if playing and sound_enabled else 0.0
	_gain = move_toward(_gain, target, delta / FADE)
	if _gain <= 0.0 and target == 0.0:
		_silence()
	else:
		player.volume_db = VOLUME_DB + linear_to_db(maxf(_gain, 0.0001))
	if motion_active():
		_time += delta
		_spin.rotation.y = wrapf(_spin.rotation.y - delta * SPIN_SPEED, -PI, PI)
		_pose_horses()
	if not playing and _gain <= 0.0:
		set_process(false)


## Horses on their poles, facing along the turn. Rest pose with no time / reduced motion.
func _pose_horses() -> void:
	if _horses == null:
		return
	var still := reduced_motion or not playing
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI / 4.0
		var y := 0.0 if still else sin(_time * BOB_SPEED + float(i) * PI * 0.5) * BOB_HEIGHT
		_bob[i] = y
		var pos := Vector3(cos(a), 0, sin(a)) * DecorShapes.MB_HORSE_RING + Vector3(0, y, 0)
		# Basis(UP, yaw) maps +X to (cos yaw, 0, -sin yaw); the horse looks along the tangent.
		_horses.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -a - PI * 0.5), pos))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		stop(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and OS.has_feature("mobile"):
		stop(true)


# --- budget ---------------------------------------------------------------------------------

func triangle_count() -> int:
	return _body_b.triangle_count() + _horse_b.triangle_count() * 4 if visible else 0


func draw_calls() -> int:
	return 2 if visible else 0
