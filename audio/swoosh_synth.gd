class_name SwooshSynth
extends AudioStreamPlayer3D
## Процедурный звук рассекания воздуха. Громкость и высота зависят от скорости
## рабочей части клинка, тембр — от положения лезвия:
##   лезвие точно по траектории — короткий резкий свист (узкая полоса + тон);
##   удар плашмя — глухое широкополосное «ш-ш-ух» ниже по высоте.

const MIX_RATE := 22050.0
const SPEED_MIN := 3.0
const SPEED_FULL := 14.0

var weapon: Weapon
var _playback: AudioStreamGeneratorPlayback
var _amp := 0.0
var _target_amp := 0.0
var _fc := 400.0
var _target_fc := 400.0
var _tone := 0.0
var _target_tone := 0.0
var _q_inv := 1.0
var _lp := 0.0
var _bp := 0.0
var _phase := 0.0
var _seed := 22222
var _buf := PackedVector2Array()
var gain := 1.0


func setup(w: Weapon) -> void:
	weapon = w
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.08
	stream = gen
	bus = &"Swoosh" if AudioServer.get_bus_index(&"Swoosh") >= 0 else &"Master"
	unit_size = 3.0
	max_db = 3.0
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	panning_strength = 1.0


func _ready() -> void:
	if stream:
		play()
		_playback = get_stream_playback() as AudioStreamGeneratorPlayback


## Внешнее управление (для тестов и призрака): скорость м/с, качество лезвия 0..1.
func drive(speed: float, quality: float) -> void:
	var s := clampf((speed - SPEED_MIN) / (SPEED_FULL - SPEED_MIN), 0.0, 1.0)
	_target_amp = s * s * (0.55 + 0.45 * quality) * gain
	_target_fc = lerpf(260.0, 520.0, 1.0 - quality) + speed * lerpf(60.0, 150.0, quality)
	_target_fc = clampf(_target_fc, 180.0, 3600.0)
	_target_tone = quality * quality * quality * s
	_q_inv = lerpf(1.6, 0.12, quality)


func _process(_delta: float) -> void:
	if weapon and weapon.is_held():
		var st := BladeMath.monouchi_state(weapon.spec, weapon.global_transform, weapon.linear_velocity, weapon.angular_velocity)
		drive(st["speed"], st["quality"])
	elif weapon:
		drive(0.0, 0.0)
	_fill()


func _fill() -> void:
	if _playback == null:
		if playing:
			_playback = get_stream_playback() as AudioStreamGeneratorPlayback
		return
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	if _amp < 0.0005 and _target_amp < 0.0005:
		# тишина — заполняем нулями без синтеза
		_buf.resize(frames)
		_buf.fill(Vector2.ZERO)
		_playback.push_buffer(_buf)
		return
	_buf.resize(frames)
	var k := 1.0 - exp(-1.0 / (MIX_RATE * 0.012))
	var fc_k := 1.0 - exp(-1.0 / (MIX_RATE * 0.02))
	for i in range(frames):
		_amp += (_target_amp - _amp) * k
		_fc += (_target_fc - _fc) * fc_k
		_tone += (_target_tone - _tone) * k
		_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
		var noise := float(_seed) / 1073741824.0 - 1.0
		var f1 := 2.0 * sin(PI * _fc / MIX_RATE)
		_lp += f1 * _bp
		var hp := noise - _lp - _q_inv * _bp
		_bp += f1 * hp
		_phase = fmod(_phase + TAU * _fc * 1.5 / MIX_RATE, TAU)
		var s := (_bp * (0.6 + 0.4 * _q_inv) + sin(_phase) * _tone * 0.35) * _amp
		_buf[i] = Vector2(s, s)
	_playback.push_buffer(_buf)
