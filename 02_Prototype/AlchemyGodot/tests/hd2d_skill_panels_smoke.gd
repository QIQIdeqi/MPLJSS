extends SceneTree
## -- --migration-test [--panel-range] [--panel-proof=<directory>]
## Empty ConfigFile and training arena only. All skills, parents and runes stay at I.

const SKIN := preload("res://scripts/hd2d/skill_folio.gd")
const UI := preload("res://scenes/workbench_ui.tscn")
const ENTRY := preload("res://scenes/entry_select_ui.tscn")
const STORE := preload("res://scripts/run/profile_store.gd")
const CHART := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/upgrade/quality_rune_panel.gd")
const CATALYST := preload("res://scripts/resonance_catalyst_panel.gd")
const BATTLE := preload("res://scripts/run/quality_battle.gd")
const IDS := ["sk_fireball", "sk_fireball_v1", "sk_soul_needle", "sk_mist_flask", "sk_ground_spike"]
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
		_check(root.get_texture().get_image().save_png(_folder.path_join(label + ".png")) == OK, label)


func _run() -> void:
	var theme := root.theme
	root.theme = SKIN.F.theme()
	await _book()
	await _runes()
	if "--panel-range" in OS.get_cmdline_user_args():
		await _practice()
	root.theme = theme
	print("HD2D_SKILL_PANELS checks=%d failures=%d" % [_checks, _errors])
	quit(1 if _errors else 0)


func _choose(page, id: String) -> void:
	for i in page.list.item_count:
		if page.list.get_item_metadata(i) == id:
			page.list.select(i)
			page.list.item_selected.emit(i)
			page.list.ensure_current_is_visible()
			return
	_check(false, "missing item " + id)


func _book() -> void:
	var profile := STORE.new()
	profile.setup(ConfigFile.new())
	var station = UI.instantiate()
	root.add_child(station)
	station.setup(null, profile)
	station.open()
	station.get_node("%Codex").pressed.emit()
	var page = station.skill_page
	var seal := SKIN.ART.instrument("sealed")
	_check(page.list.item_count == 200, "fresh gallery")
	for i in page.list.item_count:
		_check(page.list.get_item_text(i) == "？？？" and page.list.get_item_icon(i) == seal, "sealed %d" % i)
	_choose(page, "sk_soul_needle")
	_check(page.slots.get_child(0).icon == seal and page.title.text == "？？？", "gift stays sealed")
	page.hint_button.pressed.emit()
	_check("魂针" not in page.costs.text and page._portrait.texture == seal, "anonymous hint")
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
	_choose(page, "sk_renewal_flask_v2")
	page.slots.get_child(2).pressed.emit()
	_check(page._portrait.texture == SKIN.SPELLS.texture("sk_renewal_flask_v2"), "detail")
	_check(page.current_view.visible and page.reactions.visible, "preview reaction")
	_check(page.title.text == CHART.title("sk_renewal_flask_v2") and page.detail.text.contains("形体药剂"),"plain name and separate modifier")
	await _shot("codex")
	station.free()
	entry.open()
	entry.confirm_button.pressed.emit()
	var loadout = entry.skill_page
	_check(loadout.visible and loadout.cards.size() == 200 and loadout.draft == IDS, "all known bottles, selected order")
	for i in IDS.size():
		_check(CHART.title(IDS[i]) in loadout.slots[i].tooltip_text
			and SKIN.SPELLS.flask(IDS[i]) != null, "loadout %d" % i)
	_check(profile.snapshot() == before, "inspection does not change stock or order")
	await _shot("loadout")
	loadout._filter("star")
	loadout._filter_potion("shape")
	_check(loadout.cards.values().filter(func(b): return b.visible).size()==15 and loadout.cards["sk_fireball_v1"].visible and not loadout.cards["sk_fireball"].visible, "family intersects modifier")
	await _shot("shape-filter")
	loadout._filter_potion("")
	_check(loadout.cards.values().filter(func(b): return b.visible).size()==5 and loadout.cards["sk_fireball"].visible, "five base skills per family")
	loadout._filter_potion("*")
	loadout._filter("aether")
	await process_frame
	await process_frame
	var last: Button = loadout.cards[CHART.from_number(200)]
	loadout._scroll.ensure_control_visible(last)
	await process_frame
	_check(loadout._scroll.scroll_vertical > 0 and loadout._scroll.get_global_rect().encloses(last.get_global_rect()),
		"the 200th bottle can be scrolled fully into view")
	await _shot("rack-end")
	loadout._filter("")
	_check(loadout._scroll.scroll_vertical == 0 and loadout.cards[IDS[0]].visible and loadout.cards[IDS[1]].visible,
		"reset filter shows both a base and its shape variant")
	entry.free()


func _runes() -> void:
	var owner := PreviewOwner.new()
	root.add_child(owner)
	var battle := owner.quality_battle
	battle.setup(null, IDS)
	var runes := battle.runes
	var seen := {}
	var blank := ImageTexture.create_from_image(Image.create_empty(2, 2, false, Image.FORMAT_RGBA8))
	_check(SKIN.RUNES.texture("unknown", blank) == blank, "unknown fallback")
	_check(SKIN.RUNES.host_texture("magic_bolt", blank) != blank
		and SKIN.SPELLS.texture("magic_bolt", blank) == blank, "empty-roster bolt icon has no workshop recipe")
	_check(runes.hosts == IDS and not runes.slots.has("magic_bolt"), "equipped skills own all rune slots")
	for rune: String in runes.GENERAL + runes.SPECIAL:
		var texture := SKIN.RUNES.texture(rune, blank)
		var pixels := texture.get_image()
		var key := hash(pixels.get_data())
		_check(pixels.get_size() == Vector2i(96, 96) and pixels.detect_alpha() == Image.ALPHA_BLEND
			and not seen.has(key) and texture == SKIN.RUNES.texture(rune), "unique " + rune)
		seen[key] = true
	_check(seen.size() == 36, "all current reward glyphs")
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
	runes.grant_bag("spare", "concentrate")
	panel.open_for(runes)
	var slot := panel.column.find_child("RuneSlot_sk_fireball_1", true, false) as Button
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


func _practice() -> void:
	var stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var ui = stage._build_panel
	var roster := ["sk_fireball","sk_fireball_v1","sk_fire_hammer","sk_ground_spike_v5","sk_soul_needle_v8"]
	var badges := {}
	for kind: String in SKIN.SPELLS.ORIGINS:
		var icon := SKIN.SPELLS.badge(kind)
		badges[hash(icon.get_image().get_data())] = kind
		_check(SKIN.SPELLS.badge(kind) == icon and icon.get_size() == Vector2(20,20), "reusable menu badge " + kind)
	_check(badges.size()==4, "all four recipe marks are visually distinct")
	for i in roster.size():
		var slot: OptionButton = ui.picks[i]
		var id: String = roster[i]
		var row := CHART.number(id)
		slot.get_popup().index_pressed.emit(row)
		_check(slot.text==CHART.title(id) and slot.get_item_metadata(slot.selected)==id and slot.get_item_icon(row)==SKIN.SPELLS.texture(id), "rack icon in skill selector " + id)
	_check(stage.quality_battle.active == roster, "slot edits update the battle immediately")
	await _shot("range")
	if not _folder.is_empty():
		ui.picks[0].show_popup()
		await _shot("range-menu")
		ui.picks[0].get_popup().hide()
	ui.slot_states[1].pressed.emit()
	var hosts: OptionButton = ui.practice.host_menu
	for i in 200:
		var id := CHART.from_number(i+1)
		_check(hosts.get_item_text(i)==CHART.title(id) and hosts.get_item_icon(i)==SKIN.SPELLS.texture(id), "icon and bare skill name in rune practice " + id)
	ui.practice.choices["split"].pressed.emit()
	_check(ui.practice.host=="sk_fireball_v1","equip shape-modified skill")
	_check(stage.quality_battle.active == ["sk_fireball_v1"] and stage.quality_battle.runes.rank("sk_fireball_v1","split") == 1,"level I practice rune")
	await _shot("range-runes")
	stage.free()
	await process_frame
