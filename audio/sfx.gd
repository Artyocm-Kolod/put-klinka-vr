extends Node
## Автозагрузка Sfx: синтезированные при запуске звуки (без внешних файлов)
## и пул проигрывателей. Звуки: дерево, сталь, мат, глухой удар, интерфейс,
## метроном, засчитанный удар.

const RATE := 22050
const POOL_SIZE := 10

var sounds: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _pool_i := 0
var _ui_player: AudioStreamPlayer


func _ready() -> void:
	_setup_buses()
	_generate_all()
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.unit_size = 4.0
		p.max_polyphony = 1
		add_child(p)
		_pool.append(p)
	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = &"SFX"
	add_child(_ui_player)
	if Store.has_signal("setting_changed"):
		Store.setting_changed.connect(_on_setting_changed)
	_apply_volumes()


func _setup_buses() -> void:
	for bus_name in ["SFX", "Swoosh"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key.begins_with("volume_"):
		_apply_volumes()


func _apply_volumes() -> void:
	var master := float(Store.get_setting("volume_master", 0.9))
	var sfx := float(Store.get_setting("volume_sfx", 1.0))
	var sw := float(Store.get_setting("volume_swoosh", 1.0))
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master, 0.0001)))
	var i_sfx := AudioServer.get_bus_index(&"SFX")
	var i_sw := AudioServer.get_bus_index(&"Swoosh")
	if i_sfx >= 0:
		AudioServer.set_bus_volume_db(i_sfx, linear_to_db(maxf(sfx, 0.0001)))
	if i_sw >= 0:
		AudioServer.set_bus_volume_db(i_sw, linear_to_db(maxf(sw, 0.0001)))


## Проиграть звук в точке. strength 0..1 влияет на громкость и высоту.
func play_at(kind: String, pos: Vector3, strength := 1.0) -> void:
	if not sounds.has(kind):
		return
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = sounds[kind]
	p.global_position = pos
	p.volume_db = linear_to_db(clampf(0.25 + 0.75 * strength, 0.05, 1.0))
	p.pitch_scale = randf_range(0.94, 1.06) * (0.92 + 0.12 * strength)
	p.play()


func play_ui(kind: String) -> void:
	if not sounds.has(kind):
		return
	_ui_player.stream = sounds[kind]
	_ui_player.pitch_scale = 1.0
	_ui_player.play()


# --- Синтез ------------------------------------------------------------------

func _generate_all() -> void:
	sounds["wood"] = _make_wood()
	sounds["steel"] = _make_steel()
	sounds["mat"] = _make_mat()
	sounds["thud"] = _make_thud()
	sounds["cut"] = _make_cut()
	sounds["ui_click"] = _make_tone([1800.0], 0.04, 0.012, 0.35)
	sounds["ui_ok"] = _make_chime([880.0, 1320.0], 0.09)
	sounds["ui_bad"] = _make_tone([180.0, 240.0], 0.18, 0.08, 0.35)
	sounds["metronome"] = _make_tone([1500.0, 2900.0], 0.05, 0.01, 0.6)
	sounds["metronome_accent"] = _make_tone([2000.0, 3600.0], 0.06, 0.012, 0.75)
	sounds["point"] = _make_chime([1046.5, 1568.0, 2093.0], 0.12)


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav


static func _noise_seq(n: int, seed_value: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var s := seed_value
	for i in range(n):
		s = (s * 1103515245 + 12345) & 0x7fffffff
		out[i] = float(s) / 1073741824.0 - 1.0
	return out


## Стук дерева о дерево: короткие затухающие моды + щелчок.
func _make_wood() -> AudioStreamWAV:
	var n := int(RATE * 0.16)
	var noise := _noise_seq(n, 7)
	var out := PackedFloat32Array()
	out.resize(n)
	var modes := [[720.0, 0.035, 0.5], [1270.0, 0.022, 0.35], [2150.0, 0.012, 0.2]]
	for i in range(n):
		var t := float(i) / RATE
		var s := 0.0
		for m in modes:
			s += sin(TAU * float(m[0]) * t) * exp(-t / float(m[1])) * float(m[2])
		s += noise[i] * exp(-t / 0.004) * 0.6
		out[i] = s * 0.8
	return _to_wav(out)


## Звон стали: негармонические парциалы с долгим затуханием.
func _make_steel() -> AudioStreamWAV:
	var n := int(RATE * 1.1)
	var noise := _noise_seq(n, 11)
	var out := PackedFloat32Array()
	out.resize(n)
	var partials := [[1180.0, 0.35, 0.35], [2710.0, 0.22, 0.25], [4120.0, 0.15, 0.18], [5630.0, 0.09, 0.12], [7300.0, 0.05, 0.08]]
	for i in range(n):
		var t := float(i) / RATE
		var s := 0.0
		for p in partials:
			s += sin(TAU * float(p[0]) * t + float(p[0]) * 0.001) * exp(-t / float(p[1])) * float(p[2])
		s += noise[i] * exp(-t / 0.006) * 0.5
		out[i] = s * 0.75
	return _to_wav(out)


## Разрез мата: хрусткий шум с быстрым спадом и низкий удар.
func _make_mat() -> AudioStreamWAV:
	var n := int(RATE * 0.22)
	var noise := _noise_seq(n, 23)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / RATE
		lp += (noise[i] - lp) * 0.35
		var crunch := (noise[i] - lp) * (0.6 + 0.4 * sin(t * 900.0)) * exp(-t / 0.05)
		var thump := sin(TAU * 140.0 * t) * exp(-t / 0.03) * 0.5
		out[i] = (crunch + thump) * 0.8
	return _to_wav(out)


## Рез мата: сухой шорох соломы, который быстро темнеет, и глухой толчок.
func _make_cut() -> AudioStreamWAV:
	var n := int(RATE * 0.3)
	var noise := _noise_seq(n, 57)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var low := 0.0
	for i in range(n):
		var t := float(i) / RATE
		lp += (noise[i] - lp) * lerpf(0.75, 0.2, minf(t / 0.12, 1.0))
		low += (lp - low) * 0.12
		var swish := (lp - low) * minf(t / 0.006, 1.0) * exp(-t / 0.07)
		out[i] = (swish * 1.1 + sin(TAU * 110.0 * t) * exp(-t / 0.035) * 0.45) * 0.9
	return _to_wav(out)


func _make_thud() -> AudioStreamWAV:
	var n := int(RATE * 0.25)
	var noise := _noise_seq(n, 31)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / RATE
		lp += (noise[i] - lp) * 0.08
		out[i] = (sin(TAU * 95.0 * t) * exp(-t / 0.06) * 0.7 + lp * exp(-t / 0.03) * 1.2) * 0.8
	return _to_wav(out)


func _make_tone(freqs: Array, dur: float, decay: float, vol: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / RATE
		var s := 0.0
		for f in freqs:
			s += sin(TAU * float(f) * t)
		var attack := minf(t / 0.002, 1.0)
		out[i] = s / freqs.size() * exp(-t / decay) * attack * vol
	return _to_wav(out)


func _make_chime(freqs: Array, step: float) -> AudioStreamWAV:
	var n := int(RATE * (step * freqs.size() + 0.35))
	var out := PackedFloat32Array()
	out.resize(n)
	for j in range(freqs.size()):
		var start := int(step * j * RATE)
		for i in range(start, n):
			var t := float(i - start) / RATE
			out[i] += sin(TAU * float(freqs[j]) * t) * exp(-t / 0.18) * 0.3 * minf(t / 0.003, 1.0)
	return _to_wav(out)
