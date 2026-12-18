extends Control
# A decoration anchored to the actual clickable target. Never capture input or focus.
static func point(previous:Control,target:Control) -> Control:
	if is_instance_valid(previous):
		if previous.get_parent()==target: return previous
		previous.hide()
		previous.queue_free()
	if not is_instance_valid(target): return null
	var marker:=new()
	marker.name="GuideArrow"
	marker.mouse_filter=MOUSE_FILTER_IGNORE
	marker.focus_mode=FOCUS_NONE
	target.add_child(marker)
	marker.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	marker.z_index=4
	marker.set_process(not preload("res://scripts/settings/graphics.gd").workshop_low_flash(marker.get_node_or_null("/root/GameSettings")))
	return marker

# Optional hints use the same control on both pages. Toggling never moves focus.
static func make_toggle(parent:Control,at:Vector2,refresh:Callable) -> Button:
	var button:=preload("res://scripts/hd2d/regions/entry_folio.gd").action(parent,Rect2(at,Vector2(162,44)),"提示箭头  H")
	button.name="GuideToggle"
	button.focus_mode=FOCUS_NONE
	button.toggle_mode=true
	button.hide()
	button.toggled.connect(func(_enabled): refresh.call())
	return button

static func display(button:Button,previous:Control,target:Control) -> Control:
	button.visible=is_instance_valid(target)
	button.text="收起箭头  H" if button.button_pressed else "显示箭头  H"
	return point(previous,target if button.button_pressed else null)

static func toggle_key(button:Button,event:InputEvent) -> bool:
	if button.is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_H:
		button.button_pressed=not button.button_pressed
		button.get_viewport().set_input_as_handled()
		return true
	return false

var age:=0.0
func _process(delta):
	age+=delta
	queue_redraw()
	if age>=3.5: set_process(false)

func _draw():
	var wave:=sin(age*TAU)*0.5+0.5
	var rect:=Rect2(Vector2.ZERO,size).grow(-2)
	draw_style_box(_rim(wave),rect)
	var center:=Vector2(size.x-17,16+wave*3)
	var points:=PackedVector2Array()
	for offset in [Vector2(-4,-14),Vector2(4,-14),Vector2(4,-7),Vector2(10,-7),Vector2(0,4),Vector2(-10,-7),Vector2(-4,-7)]:
		points.append(center+offset)
	draw_colored_polygon(points,Color("67ffe3"))
	points.append(points[0])
	draw_polyline(points,Color("34200e"),4.0,true)
	draw_polyline(points,Color("ffe198"),1.3,true)

var frame:=StyleBoxFlat.new()
func _rim(wave:float) -> StyleBoxFlat:
	frame.draw_center=false
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(7)
	frame.border_color=Color("ffdf8b").lerp(Color("70ffe7"),wave)
	frame.shadow_color=Color(0.95,0.7,0.22,0.32)
	frame.shadow_size=4
	return frame
