extends RefCounted

# Only change the group mix; leave per-player gain (including surface-specific
# footsteps) alone. The authored default_bus_layout routes both groups to Master.
const CHANNELS := {
	"master": [&"Master", "总音量", "同步调整音乐和音效"],
	"music": [&"Music", "音乐", "主菜单、村庄、野外与首领战的背景音乐"],
	"sfx": [&"SFX", "音效", "脚步、天气、战斗与炼金音效"],
}

static func _percent(settings: Node, key: String) -> int:
	var raw: Variant = settings.read_value("audio", key, 100)
	if raw is int or (raw is float and is_finite(raw)):
		return clampi(int(raw), 0, 100)
	return 100

static func apply(settings: Node) -> void:
	for key: String in CHANNELS:
		var idx := AudioServer.get_bus_index(CHANNELS[key][0])
		if idx < 0:
			push_error("Missing audio bus: %s" % CHANNELS[key][0])
			continue
		var percent := _percent(settings, key)
		# Mute at 0 rather than sending -INF to the mixer.
		if percent > 0:
			AudioServer.set_bus_volume_db(idx, linear_to_db(percent / 100.0))
		AudioServer.set_bus_mute(idx, percent == 0)

static func create_tab(settings: Node) -> Control:
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 24)
	for key: String in CHANNELS:
		var group := VBoxContainer.new()
		panel.add_child(group)
		var row := HBoxContainer.new()
		group.add_child(row)
		var title := Label.new()
		title.text = CHANNELS[key][1]
		title.custom_minimum_size.x = 108
		row.add_child(title)
		var slider := HSlider.new()
		slider.name = key
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size.y = 36
		slider.accessibility_name = title.text
		slider.scrollable = false
		slider.value = _percent(settings, key)
		row.add_child(slider)
		var amount := Label.new()
		amount.custom_minimum_size.x = 76
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		amount.text = "%d%%" % slider.value
		row.add_child(amount)
		var hint := Label.new()
		hint.text = CHANNELS[key][2]
		hint.add_theme_font_size_override("font_size", 16)
		hint.modulate.a = 0.72
		group.add_child(hint)
		slider.value_changed.connect(func(value: float) -> void:
			amount.text = "%d%%" % value
			settings.write_value("audio", key, int(value))
		)
	return panel
