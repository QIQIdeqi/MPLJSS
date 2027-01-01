extends SceneTree
## Test the real rack and the training archive projection with disposable saves.
const F := preload("res://tests/ai_prayer/fixture.gd")
const RACK := preload("res://scripts/alchemy/entry_rack.gd")
const TEXT := preload("res://scripts/hd2d/skill_caption.gd")
var errors := []
var checks := 0

class Arena extends Node:
	var source: RefCounted
	func practice_owner() -> RefCounted:
		return source

func _initialize() -> void:
	if not OS.has_feature("editor") or "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: errors.append(message)

func _click(b: Button) -> void:
	var at := b.get_global_transform_with_canvas()*(b.size*0.5)
	var motion := InputEventMouseMotion.new()
	motion.position=at
	motion.global_position=at
	root.push_input(motion,true)
	for down in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position=at
		mouse.global_position=at
		mouse.button_index=MOUSE_BUTTON_LEFT
		mouse.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		mouse.pressed=down
		root.push_input(mouse,true)

func _run() -> void:
	var path := F.directory()+"/rack.cfg"
	var p := F.stocked(path)
	var first := F.bottle(p,"凝霞","dawn","heavy")
	var copy := F.bottle(p,"微尘","dusk","heavy")
	var quick := F.bottle(p,"流火","plain","quick")
	p = F.reload_profile(path)
	check(p!=null and first!=copy and not first.is_empty() and not quick.is_empty(),"isolated creations")
	var stock := p.quality_skill_stock()
	check(stock.has(first) and stock.has(copy) and stock.has(quick),"physical bottles")
	check(p.quality_loadout()==["sk_soul_needle"] and p.set_quality_loadout([]),"reset only the synthetic starter preset")
	var before := FileAccess.get_sha256(path)
	var rack := RACK.new()
	root.add_child(rack)
	rack.size = Vector2(1440,810)
	rack.load_inventory(p)
	await process_frame
	await process_frame
	check(rack.cards.size()==stock.size() and rack.cards.has(first) and rack.cards.has(copy),"every stored bottle is a selectable card")
	check(rack._capacity==mini(5,rack.cards.size()-1),"rename cannot grant another slot")
	if rack.cards.has(first):
		check(rack.cards[first].tooltip_text.contains("凝霞") and not TEXT.description(first).is_empty(),"bound name and PR23 caption")
		_click(rack.cards[first])
		check(rack.draft==[first],"real click equip")
		_click(rack.cards[copy])
		check(rack.draft==[copy],"equivalent bottle replaces")
		rack.undo()
		check(rack.draft==[first],"undo equivalent change")
		_click(rack.cards[quick])
		check(rack.draft==[first,quick] and p.can_pack_skills(rack.draft),"distinct mechanics can coexist")
		rack._arm(copy)
		check(rack._plan(1).is_empty() and rack._plan(0)==[copy,quick],"drag never admits duplicate")
		rack.cancel_edit()
		rack._filter("tide")
		check(not rack.cards[first].visible,"native family filter")
		rack._filter("star")
		check(rack.cards[first].visible,"filter restores bottle")
		check(FileAccess.get_sha256(path)==before,"draft changes are local")
		check(p.set_quality_loadout(rack.draft),"save existing preset")
		check(F.reload_profile(path).quality_loadout()==[first,quick],"cold preset")
	rack.free()
	var arena := Arena.new()
	root.add_child(arena)
	before=FileAccess.get_sha256(path)
	arena.source = F.ARCHIVE.for_practice(path)
	check(arena.source!=null and arena.source.ids.size()==3,"all verified recipes learned")
	check(F.CATALOG.available_at(first,arena) and F.CATALOG.available_at(F.BASE,arena),"runtime ownership can resolve both")
	check(not arena.source.has_method("save_profile") and arena.source.save.get_sections()==PackedStringArray(["prayer_skills"]),"no inventory or campaign writer in practice")
	check(FileAccess.get_sha256(path)==before,"training is read only")
	var other := F.directory()+"/another.cfg"
	check(DirAccess.copy_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path(other))==OK,"cross-slot negative setup")
	arena.source=F.ARCHIVE.for_practice(other)
	check(arena.source==null and not F.CATALOG.available_at(first,arena),"no cross-slot projection")
	var missing := F.directory()+"/untouched.cfg"
	check(DirAccess.copy_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path(missing+".bak"))==OK,"backup setup")
	check(F.ARCHIVE.for_practice(missing)==null and not FileAccess.file_exists(missing),"no save repair from a training room")
	check(p.reserve_quality_skills([first]) and p.save_profile(),"last physical bottle spent")
	arena.source=F.ARCHIVE.for_practice(path)
	check(not p.quality_inventory_ids().has(first) and arena.source.ids.has(first),"can study spent recipe without restoring stock")
	var ref: Dictionary=p.save.get_value(F.ARCHIVE.SECTION,"records")[first]
	var broken := F.ARCHIVE.asset_path(F.ARCHIVE.scope(p),ref.sha)
	var file := FileAccess.open(broken,FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	arena.source=F.ARCHIVE.for_practice(path)
	check(arena.source!=null and arena.source.ids.size()==2 and not arena.source.ids.has(first),"quarantine only damaged asset")
	check(not F.CATALOG.available_at(first,arena) and F.CATALOG.available_at(quick,arena),"other owner cannot fill missing asset")
	check(F.CATALOG.ids().size()==200 and first not in F.CATALOG.ids(),"ordinary catalogue unchanged")
	arena.free()
	await process_frame
	print("PRAYER RACK checks=",checks," failed=",errors)
	quit(0 if errors.is_empty() else 1)
