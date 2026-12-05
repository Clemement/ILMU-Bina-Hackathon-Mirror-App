extends SceneTree
## Dev tool: renders the music box's ORIGINAL tune once to res://assets/audio/music_box_tune.wav.
## The melody below was written for this project (major pentatonic, 3/4, 70 BPM, 12 bars); it is
## not taken from or modelled on any existing song. Bell tone: a few slightly inharmonic partials
## with a soft attack and exponential decay. Tails that run past the last bar wrap around to the
## start, so the file loops seamlessly.
## Run: godot --headless --path . --script res://scripts/tools/render_music_box_tune.gd

const OUT: String = "res://assets/audio/music_box_tune.wav"
const RATE: int = 22050
const BPM: float = 70.0
const BEATS_PER_BAR: int = 3

## [note name, beats]. One line per bar.
const MELODY: Array = [
	["E5", 1], ["G5", 1], ["A5", 1],
	["G5", 2], ["E5", 1],
	["D5", 1], ["E5", 1], ["G5", 1],
	["C5", 3],
	["A5", 1], ["C6", 1], ["A5", 1],
	["G5", 2], ["E5", 1],
	["G5", 1], ["A5", 1], ["D5", 1],
	["E5", 3],
	["C6", 1], ["A5", 1], ["G5", 1],
	["A5", 2], ["G5", 1],
	["E5", 1], ["D5", 1], ["E5", 1],
	["C5", 3],
]
## Sparse bass: [bar index, note]. Downbeats of alternate bars only.
const BASS: Array = [[0, "C3"], [2, "G2"], [4, "A2"], [6, "G2"], [8, "A2"], [10, "G2"], [11, "C3"]]
const BARS: int = 12

const NAMES: Dictionary = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


static func freq(note: String) -> float:
	var midi := 12 * (int(note.substr(1)) + 1) + int(NAMES[note.substr(0, 1)])
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)


## Adds one bell note into `buf`, wrapping at the end for a seamless loop, and returns the buffer.
static func bell(buf: PackedFloat32Array, start: int, f: float, amp: float, decay_s: float) -> PackedFloat32Array:
	var n := buf.size()
	var length := int(decay_s * 4.0 * RATE)
	var partials: Array[Vector2] = [Vector2(1.0, 1.0), Vector2(2.0, 0.42), Vector2(3.01, 0.16), Vector2(4.17, 0.07)]
	var attack := int(0.006 * RATE)
	for i in length:
		var t := float(i) / RATE
		var env := exp(-t / decay_s) * (minf(1.0, float(i) / attack))
		if i > attack and env < 0.0005:
			break
		var s := 0.0
		for p: Vector2 in partials:
			# Higher partials fade faster, which gives the soft "ting" then a round hum.
			s += sin(TAU * f * p.x * t) * p.y * exp(-t * (p.x - 1.0) * 1.8)
		buf[(start + i) % n] += s * env * amp
	return buf


func _initialize() -> void:
	var beat := 60.0 / BPM
	var total := int(round(BARS * BEATS_PER_BAR * beat * RATE))
	var buf := PackedFloat32Array()
	buf.resize(total)
	var t_beats := 0.0
	for m: Array in MELODY:
		buf = bell(buf, int(round(t_beats * beat * RATE)), freq(str(m[0])), 0.5, 0.75)
		t_beats += float(m[1])
	assert(is_equal_approx(t_beats, BARS * BEATS_PER_BAR), "melody must fill the bars exactly")
	for b: Array in BASS:
		buf = bell(buf, int(round(int(b[0]) * BEATS_PER_BAR * beat * RATE)), freq(str(b[1])) * 2.0, 0.2, 1.1)
	var peak := 0.0
	for v: float in buf:
		peak = maxf(peak, absf(v))
	var gain := 0.7 / maxf(peak, 0.0001)  # about -3 dB
	var bytes := PackedByteArray()
	bytes.resize(total * 2)
	for i in total:
		bytes.encode_s16(i * 2, int(clampf(buf[i] * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/audio"))
	var err := wav.save_to_wav(OUT)
	print("TUNE %s err=%d samples=%d seconds=%.2f bytes=%d" % [OUT, err, total, float(total) / RATE, bytes.size()])
	quit(0 if err == OK else 1)
