extends SceneTree
## -- --migration-test [--panel-range] [--panel-proof=<directory>]
## Empty ConfigFile and training arena only. All skills, parents and runes stay at I.

const SKIN := preload("res://scripts/hd2d/skill_folio.gd")
const UI := preload("res://scenes/workbench_ui.tscn")
const ENTRY := preload("res://scenes/entry_select_ui.tscn")
const STORE := preload("res://scripts/run/profile_store.gd")
const CHART := preload("res://scripts/skills/quality_skill_catalog.gd")
const MARKS := preload("res://scripts/upgrade/skill_quality_visual.gd")
const RUNES := preload("res://scripts/upgrade/quality_rune_panel.gd")
const CATALYST := preload("res://scripts/resonance_catalyst_panel.gd")
const BATTLE := preload("res://scripts/run/quality_battle.gd")
const IDS := ["sk_thunder_salt", "sk_copper_stamp", "sk_soul_needle", "sk_mist_flask", "sk_frost_powder"]
var _folder := ""
var _checks := 0
var _errors := 0


class PreviewOwner extends Node:
	var quality_battle := BATTLE.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--migration-test" in args:
		push_error("Use -- --migration-test")
		quit(2)
		return
	for arg in args:
		if arg.begins_with("--panel-proof="):
			_folder = arg.trim_prefix("--panel-proof=").replace("\\", "/")
			if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(_folder) != OK:
				push_error("A rendering device and a writable capture directory are required.")
				quit(2)
				return
	_run.call_deferred()


func _check(valid: bool, label: String) -> void:
	_checks += 1
	if not valid:
		_errors += 1
		push_error("HD2D_SKILL_PANELS " + label)


func _shot(label: String) -> void:
	for i in 3:
		await process_frame
	if not _folder.is_empty():
		await RenderingServer.frame_post_draw
		var name := label if SKIN.ART.enabled() else "classic-" + label
		_check(root.get_texture().get_image().save_png(_folder.path_join(name + ".png")) == OK, name)


func _run() -> void:
	var initial := SKIN.ART.enabled()
	var theme := root.theme
	if initial:
		root.theme = SKIN.F.theme()
	await _exercise(initial)
	if not SKIN.ART.DIRECTION.forced():
		SKIN.ART.DIRECTION.configure(not initial)
		root.theme = theme if initial else SKIN.F.theme()
		await _exercise(not initial)
		SKIN.ART.DIRECTION.configure(initial)
	root.theme = theme
	print("HD2D_SKILL_PANELS checks=%d failures=%d" % [_checks, _errors])
	quit(1 if _errors else 0)


func _exercise(hd: bool) -> void:
	await _book(hd)
	await _runes(hd)
	if "--panel-range" in OS.get_cmdline_user_args():
		await _practice(hd)


func _choose(page, id: String) -> void:
	for i in page.list.item_count:
		if page.list.get_item_metadata(i) == id:
			page.list.select(i)
			page.list.item_selected.emit(i)
			page.list.ensure_current_is_visible()
			return
	_check(false, "missing item " + id)


func _book(hd: bool) -> void:
	var profile := STORE.new()
	profile.setup(ConfigFile.new())
	var station = UI.instantiate()
	root.add_child(station)
	station.setup(null, profile)
	station.open()
	station.get_node("%Codex").pressed.emit()
	var page = station.skill_page
	var seal := SKIN.ART.instrument("sealed") if hd else null
	_check(page.list.item_count == 44, "fresh gallery")
	for i in page.list.item_count:
		_check(page.list.get_item_text(i) == "？？？" and page.list.get_item_icon(i) == seal, "sealed %d" % i)
	_choose(page, "sk_soul_needle")
	_check(page.slots.get_child(0).icon == seal and page.title.text == "？？？", "gift stays sealed")
	page.hint_button.pressed.emit()
	_check("魂针" not in page.costs.text and (not hd or page._portrait.texture == seal), "anonymous hint")
	await _shot("sealed")
	var entry = ENTRY.instantiate()
	root.add_child(entry)
	entry.setup(null, profile)
	entry.open()
	entry.confirm_button.pressed.emit()
	_check(entry.skill_page.visible and entry.skill_page.cards.has("sk_soul_needle")
		and "魂针" in entry.skill_page.cards["sk_soul_needle"].tooltip_text
		and SKIN.SPELLS.flask("sk_soul_needle") != null, "gift has a named bottle at the gate even before recipe discovery")
	entry.close()
	var stock := {}
	for id: String in CHART.ids():
		profile.record_crafted_skill(id)
		stock[id] = 3
	profile.save.set_value("quality_skills", "stock", stock)
	_check(profile.set_quality_loadout(IDS), "create known roster")
	var before := profile.snapshot()
	page.open(profile, true)
	for i in page.list.item_count:
		var id: String = page.list.get_item_metadata(i)
		_check(page.list.get_item_icon(i) == SKIN.SPELLS.texture(id), "known " + id)
	_choose(page, "sk_pulse_bandage")
	page.slots.get_child(2).pressed.emit()
	_check(not hd or page._portrait.texture == SKIN.SPELLS.texture("sk_pulse_bandage"), "detail")
	_check(page.current_view.visible and page.reactions.visible, "preview reaction")
	await _shot("codex")
	station.free()
	entry.open()
	entry.confirm_button.pressed.emit()
	var loadout = entry.skill_page
	_check(loadout.visible and loadout.cards.size() == 44 and loadout.draft == IDS, "all known bottles, selected order")
	for i in IDS.size():
		_check(CHART.title(IDS[i]) in loadout.slots[i].tooltip_text
			and SKIN.SPELLS.flask(IDS[i]) != null, "loadout %d" % i)
	_check(profile.snapshot() == before, "inspection does not change stock or order")
	await _shot("loadout")
	entry.free()


func _runes(hd: bool) -> void:
	var owner := PreviewOwner.new()
	root.add_child(owner)
	var battle := owner.quality_battle
	battle.setup(null, IDS)
	var runes := battle.runes
	var seen := {}
	var blank := ImageTexture.create_from_image(Image.create_empty(2, 2, false, Image.FORMAT_RGBA8))
	_check(SKIN.RUNES.texture("unknown", blank) == blank, "unknown fallback")
	_check((SKIN.RUNES.host_texture("magic_bolt", blank) != blank) == hd
		and SKIN.SPELLS.texture("magic_bolt", blank) == blank, "empty-roster bolt icon has no workshop recipe")
	_check(runes.hosts == IDS and not runes.slots.has("magic_bolt"), "equipped skills own all rune slots")
	for rune: String in runes.GENERAL + runes.SPECIAL:
		var texture := SKIN.RUNES.texture(rune, blank)
		var pixels := texture.get_image()
		var key := hash(pixels.get_data())
		_check(pixels.get_size() == Vector2i(96, 96) and pixels.detect_alpha() == Image.ALPHA_BLEND
			and not seen.has(key) and texture == SKIN.RUNES.texture(rune), "unique " + rune)
		seen[key] = true
	_check(seen.size() == 41, "all current reward glyphs in both presentation modes")
	runes.random.seed = 783
	battle.configure_talents({"c1": 1, "c2": 1, "c6": 1, "w7": 1}, "fixture", "split")
	var panel := RUNES.new()
	root.add_child(panel)
	_check(panel.open_for(runes) and runes.current_offers().size() == 3 and "split" in panel.cards, "three offers with the pinned rune")
	_check(not panel.column.has_node("Vial_magic_bolt") and not panel.column.has_node("RuneSlot_magic_bolt_1"), "no extra bolt selection")
	await _shot("rewards")
	panel._select("split")
	panel._target(runes.reward_actions("split")[0])
	await _shot("claim")
	panel._confirm()
	_check(runes.rank(IDS[0], "split") == 1 and not runes.has_pending(), "level I reward")
	runes.grant_bag("spare", "film")
	panel.open_for(runes)
	var slot := panel.column.find_child("RuneSlot_sk_thunder_salt_1", true, false) as Button
	var zone: Dictionary = slot.get_meta(&"zone", {}) if slot else {}
	var uid: String = runes.slots[IDS[0]][0]
	_check(zone.get("uid") == uid and zone.get("host") == IDS[0] and zone.get("slot") == 0
		and runes.instances.has(uid) and runes.instances[uid].rune == "split", "socket")
	await _shot("rune-bag")
	panel.close()
	panel.free()
	battle.catalyst_random.seed = 23
	_check(battle.grant_catalyst("tide") and CATALYST.present(owner, owner), "catalyst")
	var dialog = owner.get_node("CatalystPreview")
	await _shot("catalyst")
	dialog.discard.pressed.emit()
	_check(paused and not battle.catalyst.is_empty(), "discard needs confirmation")
	dialog.dismiss()
	_check(not paused and battle.active == IDS, "cancel keeps original roster")
	owner.free()


func _practice(hd: bool) -> void:
	var stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var controls = stage._build_panel
	var first := controls.picks[0] as OptionButton
	_check(first.item_count == 45, "all 44 practice entries plus empty")
	for i in range(1, first.item_count):
		var id: String = first.get_item_metadata(i)
		_check(first.get_item_icon(i) == MARKS.MARKS[CHART.quality(id)].icon, "quality " + id)
		if id == "sk_calcite_anvil":
			first.get_popup().index_pressed.emit(i)
	_check(stage.quality_battle.active == ["sk_calcite_anvil"], "one selected skill")
	_check(not hd or controls._pictures[0].texture == SKIN.SPELLS.texture("sk_calcite_anvil"), "practice thumbnail")
	await _shot("range")
	controls.tabs.current_tab = 1
	controls._select(controls.rune_menu, "split")
	controls._bind()
	_check(stage.quality_battle.runes.rank("sk_calcite_anvil", "split") == 1, "level I practice rune")
	await _shot("range-runes")
	controls.find_child("LegacyMode", true, false).pressed.emit()
	var legacy = stage._panel
	var button := legacy._skill_names[&"sk_blast_flask"] as Button
	_check(button.icon == MARKS.icon_for(&"sk_blast_flask"), "original quality mark")
	legacy._skill_toggles[&"sk_blast_flask"].pressed.emit()
	_check(stage.test_skills().runtime_for(&"sk_blast_flask").level == 1, "original single skill")
	await _shot("legacy")
	legacy._tabs.current_tab = 1
	var combo := legacy._combo_buttons[&"combo_furnace"] as Button
	_check(combo.icon == null and not combo.has_theme_stylebox_override("normal"), "independent combo")
	combo.pressed.emit()
	var skills = stage.test_skills()
	_check(skills.runtimes.size() == 2 and skills.runtimes.all(func(rt): return rt.level == 1)
		and skills.combo_rules.ready(&"combo_furnace"), "level I combo")
	await _shot("legacy-combo")
	stage.free()
	await process_frame
