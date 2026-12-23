extends "res://ui/combat/rune_draft_view.gd"
## AI 编成与原版魔法弹各有归属。沿用原符文逻辑，只在独立场景校正标题。
var equipped := 0

func install_on(target, count: int) -> void:
	equipped = count
	panel = target
	var old: Control = panel.column
	panel.root_control.remove_child(old)
	old.queue_free()
	name = "RuneDraft"
	panel.column = self
	panel.root_control.add_child(self)
	panel._layout()

func _heading(label: String, sub: String) -> void:
	var context := "AI 炼金 · 编入 %d 招" % equipped
	super._heading(label,sub.replace("空编出战",context))
