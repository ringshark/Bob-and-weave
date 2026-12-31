class_name HitFx
extends Node
## Makes hits feel heavy: a tiny freeze of time, a thud and a phone buzz.
## Sounds are made in code, so the project needs no sound files.

static var instance: HitFx

var enabled_freeze := true
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _thud: AudioStreamWAV
var _block: AudioStreamWAV
var _bell: AudioStreamWAV
var _freeze_left := 0.0
var _since_hit := 9.0           # real seconds since the last punch landed

const COMBO_GAP := 0.6          # punches landing closer together than this are a combination


func _ready() -> void:
	instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_thud = _make_thud()
	_block = _make_block()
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
## blocked: a duller tap with almost no freeze.
func impact(strength: float, landed_by_player: bool, blocked := false) -> void:
	strength = clampf(strength, 0.0, 1.0)
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	if blocked:
		p.stream = _block
		p.pitch_scale = randf_range(0.95, 1.1)
		p.volume_db = -12.0
	else:
		p.stream = _thud
		p.pitch_scale = lerpf(1.25, 0.75, strength) * randf_range(0.95, 1.05)
		p.volume_db = lerpf(-6.0, 2.0, strength)
	p.play()
	if enabled_freeze:
		var freeze := 0.0 if blocked else lerpf(0.03, 0.11, strength)
		# Inside a combination, barely pause: stopping on every punch would
		# break the rhythm of the thumb.
		if _since_hit < COMBO_GAP:
			freeze *= 0.3
		_since_hit = 0.0
		if freeze > 0.012:
			_freeze_left = maxf(_freeze_left, freeze)
			Engine.time_scale = 0.03
	if landed_by_player and not blocked and strength > 0.03:
		Input.vibrate_handheld(int(lerpf(25, 70, strength)))


## Shows where a punch landed: a bright burst and sparks for a clean hit,
## a small grey puff for a block, and (for your punches) a word that floats
## up: HEAD, BODY or BLOCKED.
func show_hit(where: Vector3, zone: String, strength: float, by_player: bool) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var blocked := zone == "guard"
	var col := Color(1.0, 0.95, 0.75)
	if zone == "body":
		col = Color(1.0, 0.65, 0.3)
	elif blocked:
		col = Color(0.75, 0.8, 0.9)
	# Burst: a glowing ball that pops outward and fades.
	var burst := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 12
	sm.rings = 6
	burst.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.no_depth_test = true
	m.albedo_color = col
	burst.material_override = m
	burst.position = where
	scene.add_child(burst)
	var size := 1.0 if blocked else lerpf(2.6, 5.0, strength)
	var tw := burst.create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(burst, "scale", Vector3.ONE * size, 0.16).from(Vector3.ONE * 0.5)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.2).from(0.95 if not blocked else 0.5)
	tw.chain().tween_callback(burst.queue_free)
	# Sparks (sweat spray) for clean hits.
	if not blocked:
		var sp := CPUParticles3D.new()
		sp.one_shot = true
		sp.explosiveness = 1.0
		sp.amount = int(lerpf(8, 22, strength))
		sp.lifetime = 0.35
		sp.spread = 70.0
		sp.direction = Vector3.UP
		sp.initial_velocity_min = 1.2
		sp.initial_velocity_max = lerpf(2.5, 4.5, strength)
		sp.gravity = Vector3(0, -6, 0)
		sp.scale_amount_min = 0.6
		sp.scale_amount_max = 1.2
		var qm := QuadMesh.new()
		qm.size = Vector2(0.025, 0.025)
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		pm.albedo_color = col
		pm.vertex_color_use_as_albedo = false
		qm.material = pm
		sp.mesh = qm
		sp.position = where
		scene.add_child(sp)
		sp.restart()
		get_tree().create_timer(1.0, true, false, true).timeout.connect(sp.queue_free)
	# Floating word, only for your own punches, so you always know what landed.
	if by_player:
		var l := Label3D.new()
		l.text = "BLOCKED" if blocked else ("BODY" if zone == "body" else ("HIT" if zone == "bag" else "HEAD"))
		if not blocked and strength > 0.6:
			l.text += "!"
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0011
		l.font_size = 64
		l.outline_size = 14
		l.modulate = Color(0.8, 0.85, 0.95) if blocked else Color(1.0, 0.9, 0.35)
		l.outline_modulate = Color(0, 0, 0, 0.9)
		scene.add_child(l)
		l.global_position = where + Vector3(0, 0.18, 0)
		var lt := l.create_tween().set_ignore_time_scale(true).set_parallel(true)
		lt.tween_property(l, "global_position:y", l.global_position.y + 0.25, 0.7)
		lt.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.25)
		lt.chain().tween_callback(l.queue_free)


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
	_since_hit += delta / maxf(Engine.time_scale, 0.0001)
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


static func _make_block() -> AudioStreamWAV:
	# A short, dull leather tap.
	var rate := 22050
	var n := int(rate * 0.09)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / rate
		phase += TAU * 220.0 / rate
		s[i] = (sin(phase) * 0.5 + randf_range(-1.0, 1.0) * 0.35) * exp(-t * 55.0) * 0.8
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
