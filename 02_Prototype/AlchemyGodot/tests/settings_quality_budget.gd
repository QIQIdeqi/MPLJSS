extends SceneTree
const PROFILE := preload("res://scripts/settings/quality_profile.gd")
const ARRIVAL := preload("res://scripts/world_events/enemy_arrival_fx.gd")
var checks := 0
var failed := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(what)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var presets := PROFILE.PRESETS.values()
	check(PROFILE.decode(null) == presets[2], "missing quality uses authored scene")
	for i in presets.size():
		var q: Dictionary = presets[i]
		var previous := {}
		for k in PROFILE.LEGACY_KEYS:
			previous[k] = i if k == "reflection" else q[k]
		check(PROFILE.decode(previous) == q, "legacy preset %d upgrades" % i)
		check(PROFILE.decode(PROFILE.encode(q)) == q, "round trip")
		var budget := PROFILE.resolve(q, "forward_plus")
		check(budget.is_read_only() and budget.tier == i, "read-only, correctly tagged budget")
		check(budget.puddle_scale == [0.0,0.75,1.0][i], "reflection target")
		check(budget.focus_strength == i * 0.5, "lens")
		check(PROFILE.resolve(q,"gl_compatibility").focus_strength == 0.0, "GL disables unsupported DOF")
		for channel in ["ambient_density","light_density","decorative_density","loot_density"]:
			var count := 0
			var nested := true
			var d: float = budget[channel]
			for id in range(-2048,2048):
				if PROFILE.keep(id, d):
					count += 1
					nested = nested and PROFILE.keep(id, maxf(d,0.65))
			check(absf(float(count)/4096.0 - d) < 0.035 and nested, "stable visual sample %s %d, kept %d" % [channel,i,count])
	check(PROFILE.decode({"reflection":0}).reflection == 1, "old low remains low")
	check(PROFILE.decode({"reflection":0,"format":2}).reflection == 0, "new off")
	check(PROFILE.decode({"reflection":true,"light":99,"weather":-1}) == presets[2], "invalid")
	var custom: Dictionary = presets[2].duplicate()
	custom.focus = 0
	check(PROFILE.preset_index(custom,"gl_compatibility") == 2 and PROFILE.preset_index(custom,"mobile") == 3, "only visible options affect preset label")
	check(not PROFILE.keep(0,0.0) and PROFILE.keep(0,1.0), "exact endpoints")
	for dust in [false, true]:
		var mesh := ARRIVAL._build_ink(dust)
		check(mesh.get_surface_count() == 1, "one visual batch per arrival layer")
		var bounds := mesh.get_aabb()
		check(bounds.size.x > 55.0 and bounds.size.y > 50.0 and bounds.size.x < 75.0,
			"arrival footprint retained")
	var settings := root.get_node("GameSettings")
	var tab: Control = settings.create_tab("graphics")
	root.add_child(tab)
	var items := tab.find_children("*", "OptionButton", true, false)
	var picker: OptionButton
	for opt: OptionButton in items:
		if opt.item_count > 0 and opt.get_item_text(0) == "流畅":
			picker = opt
			break
	if picker:
		for index in [0,1,2]:
			picker.item_selected.emit(index)
			check(PROFILE.current().tier == index, "select actual UI profile " + str(index))
		items.back().item_selected.emit(1)
		check(PROFILE.current().decorative_density == 0.65 and picker.selected == 3, "customize effects")
		settings.reset_section("graphics")
		check(PROFILE.current().tier == 2, "restore authored profile")
	else:
		check(false, "preset missing")
	print("QUALITY PROFILE %d/%d" % [checks-failed,checks])
	quit(1 if failed else 0)
