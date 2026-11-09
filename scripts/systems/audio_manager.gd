extends Node
## Autoload "Sfx": all sound effects and the ambience are synthesised at start-up from
## simple waveforms, so the project needs no audio assets. Swap in real files later by
## replacing entries of `_sounds` with loaded AudioStreams.

const RATE := 22050

var enabled: bool = true
var _sounds: Dictionary = {}
var _pool: Array = []
var _pool_index: int = 0
var _ambience: AudioStreamPlayer = null


func _ready() -> void:
	_build_sounds()
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)
	_ambience = AudioStreamPlayer.new()
	_ambience.stream = _make_ambience()
	_ambience.volume_db = -26.0
	add_child(_ambience)


func play(sound: String, volume_db: float = -8.0, pitch: float = 1.0) -> void:
	if not enabled or not _sounds.has(sound) or _pool.is_empty():
		return
	var p: AudioStreamPlayer = _pool[_pool_index]
	_pool_index = (_pool_index + 1) % _pool.size()
	p.stream = _sounds[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func start_ambience() -> void:
	if enabled and _ambience != null and not _ambience.playing:
		_ambience.play()


func stop_ambience() -> void:
	if _ambience != null:
		_ambience.stop()


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		stop_ambience()


# ------------------------------------------------------------------ synthesis
func _to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	return s


func _tone(freq: float, dur: float, vol: float, decay: float, wave: String = "sine", start: float = 0.0, into: PackedFloat32Array = PackedFloat32Array()) -> PackedFloat32Array:
	var n: int = int(dur * RATE)
	var offset: int = int(start * RATE)
	if into.size() < offset + n:
		into.resize(offset + n)
	for i in n:
		var t: float = float(i) / RATE
		var phase: float = fmod(t * freq, 1.0)
		var v: float
		match wave:
			"square":
				v = 1.0 if phase < 0.5 else -1.0
			"saw":
				v = phase * 2.0 - 1.0
			_:
				v = sin(TAU * phase)
		var env: float = exp(-t * decay) * minf(1.0, t * 400.0)
		into[offset + i] += v * vol * env
	return into


func _noise(dur: float, vol: float, decay: float, smooth: float) -> PackedFloat32Array:
	var n: int = int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var last: float = 0.0
	for i in n:
		var t: float = float(i) / RATE
		last = lerpf(rng.randf_range(-1.0, 1.0), last, smooth)
		out[i] = last * vol * exp(-t * decay)
	return out


func _build_sounds() -> void:
	_sounds["click"] = _to_stream(_tone(880.0, 0.05, 0.35, 60.0, "square"))
	_sounds["blip"] = _to_stream(_tone(1300.0, 0.02, 0.18, 120.0, "square"))
	_sounds["step"] = _to_stream(_noise(0.07, 0.5, 45.0, 0.82))
	_sounds["open"] = _to_stream(_sweep(300.0, 700.0, 0.16, 0.3))
	_sounds["close"] = _to_stream(_sweep(700.0, 300.0, 0.14, 0.3))
	_sounds["error"] = _to_stream(_tone(150.0, 0.2, 0.4, 9.0, "saw"))
	var pick: PackedFloat32Array = PackedFloat32Array()
	pick = _tone(659.0, 0.18, 0.3, 9.0, "sine", 0.0, pick)
	pick = _tone(880.0, 0.18, 0.3, 9.0, "sine", 0.08, pick)
	pick = _tone(1319.0, 0.3, 0.3, 7.0, "sine", 0.16, pick)
	_sounds["pickup"] = _to_stream(pick)
	var ded: PackedFloat32Array = PackedFloat32Array()
	ded = _tone(523.0, 0.35, 0.3, 6.0, "sine", 0.0, ded)
	ded = _tone(784.0, 0.5, 0.3, 5.0, "sine", 0.12, ded)
	ded = _tone(1046.0, 0.6, 0.18, 4.0, "sine", 0.12, ded)
	_sounds["deduce"] = _to_stream(ded)
	var win: PackedFloat32Array = PackedFloat32Array()
	for k in 4:
		win = _tone([523.0, 659.0, 784.0, 1046.0][k], 0.5, 0.25, 5.0, "sine", 0.12 * k, win)
	_sounds["success"] = _to_stream(win)


func _sweep(f0: float, f1: float, dur: float, vol: float) -> PackedFloat32Array:
	var n: int = int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i in n:
		var u: float = float(i) / n
		phase += TAU * lerpf(f0, f1, u) / RATE
		out[i] = sin(phase) * vol * sin(PI * u)
	return out


func _make_ambience() -> AudioStreamWAV:
	## A quiet looping night-time hum: low drone plus soft rain-like noise.
	var seconds: int = 6
	var n: int = seconds * RATE
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var last: float = 0.0
	for i in n:
		var t: float = float(i) / RATE
		var drone: float = sin(TAU * 55.0 * t) * 0.35 + sin(TAU * 82.5 * t) * 0.2 + sin(TAU * 110.0 * t) * 0.1
		drone *= 0.75 + 0.25 * sin(TAU * t / seconds)
		last = lerpf(rng.randf_range(-1.0, 1.0), last, 0.88)
		out[i] = drone * 0.5 + last * 0.35
	var s: AudioStreamWAV = _to_stream(out)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = n
	return s
