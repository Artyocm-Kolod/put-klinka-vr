class_name Notice
extends Node3D
## Короткие подсказки и сообщения перед пользователем (Label3D следует за
## взглядом с запаздыванием, не закрывая центр поля зрения).

var _label: Label3D
var _timer := 0.0
var _head := Transform3D()


func _ready() -> void:
	_label = Label3D.new()
	_label.font = UITheme.font()
	_label.font_size = 44
	_label.pixel_size = 0.0011
	_label.outline_size = 10
	_label.outline_modulate = Color(0, 0, 0, 0.85)
	_label.modulate = UITheme.TEXT
	_label.width = 900.0
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.render_priority = 30
	_label.visible = false
	add_child(_label)


func show_text(text: String, seconds := 3.0, color := UITheme.TEXT) -> void:
	_label.text = text
	_label.modulate = color
	_label.visible = true
	_timer = seconds


func clear() -> void:
	_label.visible = false


func follow(head: Transform3D, delta: float) -> void:
	_head = head
	if not _label.visible:
		return
	_timer -= delta
	if _timer <= 0.0:
		_label.visible = false
		return
	var fwd := BodyMetrics.head_forward(head)
	var target := head.origin + fwd * 1.4 + Vector3.UP * 0.42
	_label.global_position = _label.global_position.lerp(target, clampf(delta * 4.0, 0.0, 1.0)) if _label.global_position.distance_to(target) < 2.0 else target
	_label.modulate.a = clampf(_timer * 2.0, 0.0, 1.0)
