class_name Gym
extends CanvasLayer
## The gym screen between career fights: your stats on the left with a training
## button for each, the next opponent on the right, and the FIGHT button.

signal fight_pressed
signal menu_pressed

var career: Career

var _root: Control
var _erase_armed := false


func setup(c: Career) -> void:
	career = c
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.10)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_rebuild()


func _rebuild() -> void:
	if _root:
		_root.queue_free()
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Extra room at the sides for the iPhone notch.
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 64)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	_root = margin

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 24)
	page.add_child(header)
	header.add_child(_text("THE GYM", 40))
	var record := _text(career.record_text(), 22, 0.7)
	record.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	record.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(record)
	var erase := _button("Tap again to erase career" if _erase_armed else "Start over", 18, Vector2(150, 52))
	erase.modulate = Color(1, 0.6, 0.6) if _erase_armed else Color(1, 1, 1, 0.55)
	erase.pressed.connect(_on_erase)
	header.add_child(erase)
	var menu := _button("Menu", 22, Vector2(130, 52))
	menu.pressed.connect(func(): menu_pressed.emit())
	header.add_child(menu)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(columns)
	_build_you(columns)
	_build_opponent(columns)

	var ladder := HBoxContainer.new()
	ladder.alignment = BoxContainer.ALIGNMENT_CENTER
	ladder.add_theme_constant_override("separation", 30)
	page.add_child(ladder)
	for i in Career.LADDER.size():
		var who: String = Career.LADDER[i].name
		var tag := "BEATEN" if i < career.rung else ("NEXT" if i == career.rung else "")
		var l := _text("%d. %s  %s" % [i + 1, who, tag], 19, 1.0 if i == career.rung else 0.45)
		ladder.add_child(l)


func _build_you(columns: Control) -> void:
	var box := _panel(columns, 1.25)
	box.add_child(_text("YOU", 30))
	var left := "Training sessions left: %d" % career.sessions
	if career.sessions == 0:
		left = "No training left. Fight to earn more."
	var s := _text(left, 22)
	s.modulate = Color(1, 0.85, 0.35) if career.sessions > 0 else Color(1, 1, 1, 0.6)
	box.add_child(s)
	for stat in Career.STATS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		box.add_child(row)
		row.add_child(_stat_row(stat, career.levels[stat]))
		var b := _button("%s  +1" % Career.DRILL_NAMES[stat], 22, Vector2(230, 72))
		b.disabled = not career.can_train(stat)
		b.pressed.connect(_on_train.bind(stat))
		row.add_child(b)


func _build_opponent(columns: Control) -> void:
	var box := _panel(columns, 1.0)
	if career.is_champion():
		box.add_child(_text("CHAMPION OF THE WORLD", 34))
		var t := _text("You cleared the ladder. Start over to do it again, or keep fighting Granite for fun.", 22, 0.8)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(t)
	else:
		box.add_child(_text("NEXT FIGHT  (%d of %d)" % [career.rung + 1, Career.LADDER.size()], 20, 0.6))
	var them := career.next_opponent()
	box.add_child(_text('%s  "%s"' % [them.name, them.nick], 28))
	if not career.is_champion():
		var style := _text(them.style, 20, 0.8)
		style.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(style)
		for stat in Career.STATS:
			box.add_child(_stat_row(stat, them[stat]))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var fight := _button("FIGHT", 36, Vector2(0, 92))
	fight.pressed.connect(func(): fight_pressed.emit())
	box.add_child(fight)


func _on_train(stat: String) -> void:
	_erase_armed = false
	if career.train(stat):
		_rebuild()


func _on_erase() -> void:
	if _erase_armed:
		career.start_over()
	_erase_armed = not _erase_armed
	_rebuild()


func _panel(parent: Control, stretch: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = stretch
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.05)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	return box


func _stat_row(stat: String, level: int) -> Control:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 10)
	var name_label := _text(Career.STAT_NAMES[stat], 20)
	name_label.custom_minimum_size.x = 110
	row.add_child(name_label)
	var bar := LevelBar.new()
	bar.level = level
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var n := _text(str(level), 22)
	n.custom_minimum_size.x = 30
	row.add_child(n)
	return row


func _text(text: String, size: int, alpha := 1.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.self_modulate = Color(1, 1, 1, alpha)
	return l


func _button(text: String, size: int, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	return b


class LevelBar extends Control:
	var level := 1

	func _init() -> void:
		custom_minimum_size = Vector2(150, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var gap := 3.0
		var w := (size.x - gap * (Career.MAX_LEVEL - 1)) / Career.MAX_LEVEL
		for i in Career.MAX_LEVEL:
			var col := Color(0.95, 0.72, 0.25) if i < level else Color(1, 1, 1, 0.12)
			draw_rect(Rect2(i * (w + gap), 0, w, size.y), col)
