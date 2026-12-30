class_name Hud
extends CanvasLayer
## On-screen info: stamina bars, the round clock, big messages and the count.
## There is no health bar on purpose: you read damage from how the boxers move.

signal menu_pressed

var you_bars: StaminaBars
var them_bars: StaminaBars
var clock_label: Label
var banner: Label
var sub_banner: Label
var hint: Label
var popup: Label
var _popup_time := 0.0
var _hurt: ColorRect
var _hurt_time := 0.0
var _banner_time := -1.0
var _you: Boxer
var _them: Boxer


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Red flash at the screen edges when you take a clean shot.
	_hurt = ColorRect.new()
	_hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nuniform float amount = 0.0;\nvoid fragment() {\n\tvec2 d = abs(UV - 0.5) * 2.0;\n\tfloat edge = smoothstep(0.72, 1.0, max(d.x, d.y));\n\tCOLOR = vec4(0.9, 0.05, 0.05, edge * amount);\n}"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_hurt.material = mat
	root.add_child(_hurt)

	you_bars = StaminaBars.new()
	you_bars.title = "YOU"
	you_bars.position = Vector2(24, 18)
	root.add_child(you_bars)

	them_bars = StaminaBars.new()
	them_bars.title = "CPU"
	them_bars.right_aligned = true
	them_bars.anchor_left = 1.0
	them_bars.anchor_right = 1.0
	them_bars.offset_left = -24 - StaminaBars.WIDTH
	them_bars.offset_right = -24
	them_bars.offset_top = 18
	them_bars.offset_bottom = 66
	root.add_child(them_bars)

	clock_label = _label(root, 30, 0.0, 12)
	banner = _label(root, 72, 0.5, -150)
	sub_banner = _label(root, 28, 0.5, -50)
	popup = _label(root, 40, 0.0, 100)
	popup.modulate = Color(1, 0.85, 0.3)
	hint = _label(root, 18, 0.0, 150)
	hint.modulate = Color(1, 1, 1, 0.6)

	var menu := Button.new()
	menu.text = "Menu"
	menu.flat = false
	menu.add_theme_font_size_override("font_size", 18)
	menu.anchor_left = 0.5
	menu.anchor_right = 0.5
	menu.offset_left = -40
	menu.offset_right = 40
	menu.offset_top = 56
	menu.offset_bottom = 92
	menu.modulate = Color(1, 1, 1, 0.55)
	menu.focus_mode = Control.FOCUS_NONE
	menu.pressed.connect(func(): menu_pressed.emit())
	root.add_child(menu)


func _label(parent: Control, size: int, v_anchor: float, y: float) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = v_anchor
	l.anchor_bottom = v_anchor
	l.offset_top = y
	l.offset_bottom = y + size * 1.5
	parent.add_child(l)
	return l


func show_banner(text: String, sub := "", seconds := -1.0) -> void:
	banner.text = text
	sub_banner.text = sub
	_banner_time = seconds


func flash_hurt(strength: float) -> void:
	_hurt_time = maxf(_hurt_time, lerpf(0.2, 0.4, strength))


## Whose stamina the two bars show. `them` is null on the heavy bag.
func watch(you: Boxer, them: Boxer) -> void:
	_you = you
	_them = them
	them_bars.visible = them != null
	if them:
		them_bars.title = them.display_name.to_upper()


## A button in the middle of the screen, shown a moment after a fight ends so
## a thumb that was still punching can't press it by accident.
func show_continue(text: String, pressed: Callable) -> void:
	await get_tree().create_timer(1.2).timeout
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 30)
	b.focus_mode = Control.FOCUS_NONE
	b.anchor_left = 0.5
	b.anchor_right = 0.5
	b.anchor_top = 0.5
	b.anchor_bottom = 0.5
	b.offset_left = -180
	b.offset_right = 180
	b.offset_top = 10
	b.offset_bottom = 96
	b.pressed.connect(pressed)
	add_child(b)


func show_popup(text: String) -> void:
	popup.text = text
	_popup_time = 1.2
	popup.modulate.a = 1.0


func set_clock(round_num: int, rounds: int, seconds: float) -> void:
	var s := int(ceil(maxf(seconds, 0.0)))
	clock_label.text = "Round %d/%d   %d:%02d" % [round_num, rounds, s / 60, s % 60]


func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.0001)
	if _you:
		you_bars.set_values(_you.stamina, _you.stamina_long)
	if _them:
		them_bars.set_values(_them.stamina, _them.stamina_long)
	if _banner_time > 0.0:
		_banner_time -= dt
		if _banner_time <= 0.0:
			banner.text = ""
			sub_banner.text = ""
	if _hurt:
		_hurt_time = maxf(_hurt_time - dt, 0.0)
		(_hurt.material as ShaderMaterial).set_shader_parameter("amount", clampf(_hurt_time / 0.3, 0.0, 1.0) * 0.4)
	if _popup_time > 0.0:
		_popup_time -= dt
		popup.modulate.a = clampf(_popup_time / 0.4, 0.0, 1.0)


class StaminaBars extends Control:
	const WIDTH := 300.0
	var title := ""
	var right_aligned := false
	var short_value := 100.0
	var long_value := 100.0

	func _init() -> void:
		custom_minimum_size = Vector2(WIDTH, 48)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(s: float, l: float) -> void:
		if absf(s - short_value) > 0.2 or absf(l - long_value) > 0.2:
			short_value = s
			long_value = l
			queue_redraw()

	func _draw() -> void:
		var font := get_theme_default_font()
		var align := HORIZONTAL_ALIGNMENT_RIGHT if right_aligned else HORIZONTAL_ALIGNMENT_LEFT
		draw_string(font, Vector2(0, 16), title, align, WIDTH, 18, Color(1, 1, 1, 0.9))
		var bar_y := 24.0
		draw_rect(Rect2(0, bar_y, WIDTH, 14), Color(0, 0, 0, 0.55))
		# Long-term stamina: the most the short bar can refill to.
		var lw := WIDTH * long_value / 100.0
		var sw := WIDTH * short_value / 100.0
		var lx := WIDTH - lw if right_aligned else 0.0
		var sx := WIDTH - sw if right_aligned else 0.0
		draw_rect(Rect2(lx, bar_y, lw, 14), Color(0.25, 0.32, 0.25, 0.9))
		var col := Color(0.3, 0.85, 0.35) if short_value > 30.0 else Color(0.95, 0.55, 0.15)
		draw_rect(Rect2(sx, bar_y + 2, sw, 10), col)
