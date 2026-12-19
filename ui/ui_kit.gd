class_name UIKit
extends RefCounted
## Конструкторы элементов интерфейса, удобных для VR: крупные кнопки,
## переключатели «◀ значение ▶» вместо выпадающих списков, ползунки.


static func vbox(sep := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v


static func hbox(sep := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return h


static func panel(margin := 28) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sb := UITheme._box(UITheme.BG, 22, 2, Color(0.35, 0.28, 0.22), margin)
	p.add_theme_stylebox_override("panel", sb)
	return p


static func label(text: String, size := 30, color := UITheme.TEXT, wrap := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func title(text: String, sub := "") -> VBoxContainer:
	var v := vbox(2)
	v.add_child(label(text, 46, UITheme.GOLD, false))
	if sub != "":
		v.add_child(label(sub, 24, UITheme.TEXT_DIM))
	var line := ColorRect.new()
	line.color = UITheme.ACCENT
	line.custom_minimum_size = Vector2(0, 3)
	v.add_child(line)
	return v


static func rich(bbcode: String, size := 27) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.text = bbcode
	r.fit_content = true
	r.scroll_active = false
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r


static func button(text: String, cb: Callable, height := 74, size := 32) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_size_override("font_size", size)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	return b


## Строка выбора: подпись слева, «◀ значение ▶» справа.
## options — массив пар [значение, подпись].
static func selector(caption: String, options: Array, current: Variant, on_change: Callable) -> HBoxContainer:
	var row := hbox(10)
	var cap := label(caption, 28, UITheme.TEXT, false)
	cap.size_flags_stretch_ratio = 1.2
	row.add_child(cap)
	var idx := 0
	for i in range(options.size()):
		if options[i][0] == current:
			idx = i
	var value := label(str(options[idx][1]), 28, UITheme.GOLD, false)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.custom_minimum_size = Vector2(260, 0)
	value.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var state := {"i": idx}
	var step := func(d: int) -> void:
		state["i"] = (int(state["i"]) + d + options.size()) % options.size()
		var opt: Array = options[state["i"]]
		value.text = str(opt[1])
		on_change.call(opt[0])
	var left := button("◀", func() -> void: step.call(-1), 62, 28)
	left.custom_minimum_size = Vector2(72, 62)
	left.size_flags_horizontal = Control.SIZE_SHRINK_END
	var right := button("▶", func() -> void: step.call(1), 62, 28)
	right.custom_minimum_size = Vector2(72, 62)
	right.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(left)
	row.add_child(value)
	row.add_child(right)
	return row


## Ползунок с подписью и значением. fmt — формат значения ("%d%%").
static func slider(caption: String, min_v: float, max_v: float, step_v: float, value: float,
		on_change: Callable, fmt := "%.0f", scale_display := 1.0) -> HBoxContainer:
	var row := hbox(10)
	var cap := label(caption, 28, UITheme.TEXT, false)
	row.add_child(cap)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.value = value
	s.custom_minimum_size = Vector2(340, 56)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	var val := label(fmt % (value * scale_display), 28, UITheme.GOLD, false)
	val.custom_minimum_size = Vector2(110, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void:
		val.text = fmt % (v * scale_display)
		on_change.call(v))
	row.add_child(s)
	row.add_child(val)
	return row


static func spacer(h := 10) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


static func scroll(child: Control) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(child)
	return sc
