class_name WristMenu
extends Panel3D
## Меню на запястье неведущей руки. Появляется, когда пользователь
## поворачивает тыльную сторону запястья к лицу.

var app: Node
var hand: HandState
var _shown := 0.0


func init(a: Node, h: HandState) -> void:
	app = a
	hand = h
	setup(Vector2i(560, 380), 0.17)
	var root := UIKit.panel(16)
	var v := UIKit.vbox(10)
	v.add_child(UIKit.label("Путь клинка", 26, UITheme.GOLD, false))
	v.add_child(UIKit.button("≡  Меню", func() -> void: app.call("open_menu"), 64, 28))
	v.add_child(UIKit.button("Оружие на стойку", func() -> void: app.call("return_weapons"), 64, 26))
	v.add_child(UIKit.button("Центровка", func() -> void: app.call("recenter"), 64, 26))
	root.add_child(v)
	set_content(root)
	set_active(false)


func update_pose(head: Transform3D, delta: float) -> void:
	if hand == null or not hand.tracked:
		set_active(false)
		return
	# над тыльной стороной запястья, повернута к лицу
	var hx := hand.xform
	var outward := hx.basis.x.normalized() * (-1.0 if hand.side == HandState.LEFT else 1.0)
	var pos := hx.origin + outward * 0.05 + hx.basis.y.normalized() * 0.09
	var to_head := (head.origin - pos).normalized()
	var facing := outward.dot(to_head)
	var looking := (-head.basis.z).dot((pos - head.origin).normalized())
	var want := facing > 0.55 and looking > 0.75
	_shown = clampf(_shown + (delta * 6.0 if want else -delta * 6.0), 0.0, 1.0)
	set_active(_shown > 0.5)
	if visible:
		global_transform = Transform3D(Basis.looking_at(-to_head, Vector3.UP), pos + to_head * 0.02)
