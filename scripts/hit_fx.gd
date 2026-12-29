class_name HitFx
extends Node
## Makes hits feel heavy: a tiny freeze of time, a thud and a phone buzz.
## Sounds are made in code, so the project needs no sound files.

static var instance: HitFx

var enabled_freeze := true
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _thud: AudioStreamWAV
var _bell: AudioStreamWAV
var _freeze_left := 0.0


func _ready() -> void:
	instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_thud = _make_thud()
	_bell = _make_bell()
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if instance == self:
		instance = null


## strength: 0 = light jab, 1 = huge shot. landed_by_player: buzz the phone.
func impact(strength: float, landed_by_player: bool) -> void:
	strength = clampf(strength, 0.0, 1.0)
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _thud
	p.pitch_scale = lerpf(1.25, 0.75, strength) * randf_range(0.95, 1.05)
	p.volume_db = lerpf(-10.0, 0.0, strength)
	p.play()
	if enabled_freeze:
		_freeze_left = maxf(_freeze_left, lerpf(0.025, 0.11, strength))
		Engine.time_scale = 0.05
	if landed_by_player and strength > 0.05:
		Input.vibrate_handheld(int(lerpf(20, 60, strength)))


func bell(times := 1) -> void:
	for i in times:
		var p := _players[_next]
		_next = (_next + 1) % _players.size()
		p.stream = _bell
		p.pitch_scale = 1.0
		p.volume_db = -6.0
		get_tree().create_timer(i * 0.35, true, false, true).timeout.connect(p.play)


func _process(delta: float) -> void:
	# delta here is scaled by time_scale, so measure the freeze in real time.
	if _freeze_left > 0.0:
		_freeze_left -= delta / maxf(Engine.time_scale, 0.0001)
		if _freeze_left <= 0.0:
			Engine.time_scale = 1.0


static func _to_wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


static func _make_thud() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.22)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / rate
		var f := lerpf(120.0, 55.0, minf(t / 0.12, 1.0))
		phase += TAU * f / rate
		var body := sin(phase) * exp(-t * 16.0)
		var slap := randf_range(-1.0, 1.0) * exp(-t * 70.0) * 0.6
		s[i] = (body * 0.9 + slap) * 0.9
	return _to_wav(s, rate)


static func _make_bell() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 1.2)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / rate
		var v := sin(TAU * 880.0 * t) * 0.5 + sin(TAU * 1760.0 * t * 1.003) * 0.3 + sin(TAU * 2640.0 * t) * 0.15
		s[i] = v * exp(-t * 3.5) * 0.8
	return _to_wav(s, rate)
