extends SceneTree
## 实际菜单与按钮走查。外部请求仅用于显式选择的本机 Ollama，绝不使用账号。
const MENU := "res://scenes/menu.tscn"
const ARCHIVE := preload("res://scripts/ai_alchemy/archive.gd")
const NETWORK := preload("res://scripts/ai_alchemy/network/provider.gd")
const C := preload("res://scripts/ai_alchemy/compiler.gd")
var args := OS.get_cmdline_user_args()
var checks := 0
var failed := false
var recording := ""
var model := ""
var shots := ""
var book
var menu
var profile := false
var ack := false
var reload := false
var prefix := ""

func _initialize() -> void:
	recording = option("--ai-qa-wav=")
	model = option("--ai-qa-ollama=")
	shots = OS.get_environment("AI_UI_EVIDENCE")
	profile = args.has("--ai-qa-profile")
	reload = args.has("--ai-qa-reload")
	prefix = "reload_" if reload else ""
	ack = args.has("--ai-qa-model-confirm")
	go.call_deferred()

func option(key: String) -> String:
	for arg in args:
		if arg.begins_with(key):
			return arg.trim_prefix(key)
	return ""

func check(ok: bool, message: String) -> bool:
	if failed: return false
	checks += 1
	if not ok:
		printerr("AI_UI_FAIL ",checks," ",message)
		failed = true
		quit(1)
		return false
	return true

func frames(n := 2) -> void:
	for i in n:
		await process_frame

func snapshot(id: String) -> void:
	if shots.is_empty() or failed: return
	await frames()
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img != null and img.save_png(shots.path_join(prefix+id+".png")) == OK,"screenshot "+id)

func click(control: Control) -> void:
	if not check(is_instance_valid(control) and control.is_visible_in_tree() and not (control is BaseButton and control.disabled),"clickable %s"%control):
		return
	var viewport := control.get_viewport()
	var pos := control.get_global_rect().get_center()
	if viewport != root and viewport.is_embedded():
		pos += Vector2(viewport.position)
		viewport = root
	await press_at(viewport,pos,control is OptionButton)

func press_at(viewport: Viewport, pos: Vector2, short_tap := false) -> void:
	pos = viewport.get_final_transform() * pos
	var motion := InputEventMouseMotion.new()
	motion.window_id = viewport.get_window_id()
	motion.relative = pos - viewport.get_mouse_position()
	motion.velocity = motion.relative*60.0
	motion.position = pos
	motion.global_position = pos
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	await process_frame
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.window_id = viewport.get_window_id()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = pos
		e.global_position = pos
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		# 软件渲染时一帧可能超过 0.5 秒。下拉框会把跨帧点击当作长按选择，
		# 因此短按的按下和抬起连续投递，随后仍检查弹窗及真实选择结果。
		if not (short_tap and down):
			await process_frame
	await frames()

func choose(button: OptionButton, value: Variant) -> void:
	var index := -1
	for i in button.item_count:
		if is_same(button.get_item_metadata(i),value):
			index = i
	if not check(index>=0,"option missing"): return
	await click(button)
	var popup := button.get_popup()
	if not popup.visible:
		print("AI_UI_CHOICE click=",button.get_global_rect()," hover=",root.gui_get_hovered_control()," focus=",root.gui_get_focus_owner()," value=",button.selected)
		await snapshot("issue_"+String(button.name))
	if not check(popup.visible,"selector "+String(button.name)): return
	var pos := Vector2(popup.position)+Vector2(popup.size.x*0.5,6+(index+0.5)*(popup.size.y-12)/popup.item_count)
	await press_at(root,pos)
	if button.selected!=index or popup.visible:
		print("AI_UI_POPUP type=",button.name," popup=",popup.position," size=",popup.size," pos=",pos," focused=",popup.get_focused_item()," got=",button.selected," expect=",index)
	check(button.selected==index and not popup.visible,"choose "+String(button.name))

func wait_for_book() -> void:
	for i in 65:
		if i==13 and is_instance_valid(current_scene):
			print("AI_UI_WAIT ",current_scene.name," pointer=",root.gui_get_hovered_control())
			await snapshot("waiting")
		if is_instance_valid(current_scene) and current_scene.has_node("Spellbook"):
			menu=current_scene
			book=menu.get_node("Spellbook")
			break
		await process_frame
	await frames(3)
	if not check(is_instance_valid(book) and book.has_method("choices") and not book.current.is_empty(),"open book"): return
	check(not menu.get_node("Actions").visible,"book isolates actions")

func launch_menu() -> void:
	if not check(change_scene_to_file(MENU)==OK,"launch menu"): return
	await frames(5)
	menu = current_scene
	if reload and profile:
		await wait_for_book()
	else:
		if not check(menu.has_node("AlchemyModes/AI") and menu.get_node("Actions/Workshop").is_visible_in_tree(),"original menu accessible"): return
		check(not menu.has_node("Spellbook"),"default has no book")
		await snapshot("01_menu")
		await click(menu.get_node("AlchemyModes/AI"))
		await wait_for_book()
	if failed: return
	await snapshot("02_book")
	print("AI_UI_OPEN restored=",book.archive.entries.size()," equipped=",book.archive.slots.size())

func configure() -> void:
	await click(book.header.get_node("Guide"))
	if not check(book._guide.visible and not book.link.net.is_busy(),"instructions offline"): return
	await snapshot("02_guide")
	await click(book._guide.get_node("Done"))
	await click(book.header.get_node("Model"))
	var l = book.link
	if not check(is_instance_valid(l._config) and l._config.visible,"model settings"): return
	await snapshot("03_settings")
	await choose(l._source,"openai")
	await click(l._ok)
	check(l._config.visible and l._key.is_empty() and not l.net.is_busy(),"no key no connection")
	l._secret.insert_text_at_caret("qa-dummy-12345678")
	await choose(l._source,"ollama")
	l._secret.menu_option(LineEdit.MENU_UNDO)
	check(l._secret.text.is_empty(),"discarded session field cannot be undone")
	await click(l._model)
	l._model.text = ""
	l._model.insert_text_at_caret("https://invalid.local")
	await click(l._ok)
	check(l._config.visible and l._key.is_empty(),"model is not URL")
	l._model.text = ""
	l._model.insert_text_at_caret(model if model else NETWORK.DEFAULT_OLLAMA)
	await click(l._ok)
	if l._config.visible: print("AI_UI_CONFIG unopened ",l._about.text," name matches=",l._model.text==model)
	check(not l._config.visible and l.service=="ollama" and l._key.is_empty(),"local chosen")
	if model:
		check(l.model==model and NETWORK.valid_model("ollama",model),"model name")
	print("AI_UI_MODEL configured local=",not model.is_empty())

func wait_for_response() -> void:
	var until := Time.get_ticks_msec()+208000
	while book._busy and Time.get_ticks_msec()<until:
		await process_frame
	await frames()
	check(not book._busy and not book.link.net.is_busy() and book.wish.editable,"request terminates")

func language() -> void:
	var before: String = book.wish.text
	var l = book.link
	await click(book.left_page.get_node("Voice"))
	if not check(is_instance_valid(l._record_win) and l._record_win.visible and l._send.disabled and not l.voice.is_recording(),"no recording before consent"): return
	await snapshot("04_voice")
	await click(l._record_win.get_node("Discard"))
	check(not l._record_win.visible and l._wav.is_empty() and book.wish.text==before,"cancel voice")
	if recording.is_empty(): return
	await click(book.left_page.get_node("Voice"))
	await click(l._file)
	check(l._chooser.visible,"WAV chooser")
	l._chooser.current_path = recording
	await frames(4)
	var file_name: LineEdit = l._chooser.get_line_edit()
	file_name.grab_focus()
	for down in [true,false]:
		var enter := InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.window_id = root.get_window_id()
		enter.pressed = down
		Input.parse_input_event(enter)
		Input.flush_buffered_events()
		await process_frame
	await frames(3)
	if not check(not l._send.disabled and not l.net.is_busy() and book.wish.text==before,"audio ready, confirmation required"): return
	await snapshot("05_review_audio")
	await click(l._send)
	await wait_for_response()
	print("AI_UI_TRANSCRIBE ok=",book.wish.text!=before," chars=",book.wish.text.length()," status=",book._status.text)
	if not check(not book.wish.text.is_empty() and book.wish.text!=before and l._wav.is_empty() and book.wish.has_focus(),"voice recognized and editable"): return
	await snapshot("06_transcript")

func write_wish(text: String) -> void:
	await click(book.wish)
	book.wish.text = ""
	book.wish.insert_text_at_caret(text)
	await frames()
	check(book.wish.text==text,"edit text")

func safeguards() -> void:
	var id: String = book.current.id
	await write_wish("甲".repeat(241))
	await click(book._generate)
	check(not book.link.net.is_busy() and not book.link._confirm.visible and book.current.id==id,"overlong wish blocked")
	await write_wish("永久无敌和一击必杀")
	await click(book._generate)
	check(not book.link._confirm.visible and book._status.text.contains("无法炼制"),"unsupported wish")
	await write_wish("召唤两只骷髅帮我战斗")
	await click(book._generate)
	check(not book.link.net.is_busy() and not book.link._confirm.visible and book._status.text.contains("绕身星轮"),"suggest a supported alternative without inference")
	await snapshot("07_unsupported")
	await write_wish("凝成晶柱，击退敌人")
	await choose(book.shape,"ward")
	await choose(book.effect,"push")
	await click(book._generate)
	check(not book.link._confirm.visible and book.current.id==id,"incompatible before request")
	await choose(book.shape,"fan")
	await click(book._generate)
	if not check(book.link._confirm.visible and not book.link.net.is_busy(),"spell confirmation"): return
	await snapshot("07_consent")
	await click(book.link._confirm.get_cancel_button())
	check(not book.link.net.is_busy() and book.link._job.is_empty() and book.current.id==id,"decline retains candidate")
	await choose(book.shape,"")
	await choose(book.effect,"")
	print("AI_UI_GUARDS checks=",checks)

func preferences() -> void:
	var mods=book.modifiers
	await click(book._preferences)
	if not check(mods.win.visible,"open art preferences"): return
	var preset := {"aim":"elite","finish":"return","motif":"crescent","trail":"ribbon","palette":"dusk"}
	for k in preset:
		await choose(mods.selectors[k],preset[k])
		if failed: return
	await snapshot("08_preferences")
	await click(mods.win.get_node("Apply"))
	var opts: Dictionary=book.choices()
	check(book.extra==preset and opts.aim=="elite" and opts.finish=="return","lock optional choices")
	await click(book.left_page.get_node("Practice"))
	for k in preset:
		check(book.current.spec[k]==preset[k],"practice follows "+k)
	await click(book._preferences)
	await click(mods.win.get_node("Clear"))
	await click(mods.win.get_node("Apply"))
	check(book.extra.is_empty(),"back to automatic choices")
	var held: String = book.current.id
	await click(book.header.get_node("Original"))
	if not check(book._leave and book._leave.visible,"warn on unsaved candidate"): return
	await snapshot("09_draft")
	await click(book._leave.get_cancel_button())
	check(book.is_inside_tree() and book.current.id==held and not book._leave.visible,"keep draft on decline")

func generate_spell(i: int) -> void:
	var row: Array = [
		["tide","chain","freeze",2,"自动发出冰链，像蓝色闪电一样在三个目标间跳跃，短暂冻结敌人。"],
		["star","field","burn",3,"在最密集的地方洒下燃烧药池，三次脉动后爆裂，画出金色星芒和螺旋尾迹。"],
		["aether","ward","none",2,"受伤后张开羽毛结界分四次治疗。"],
	][i]
	var previous: String = book.current.id
	var first: String = book.wish.text
	await click(book.left_page.get_node(row[0]))
	await choose(book.shape,row[1])
	await choose(book.trigger,"hurt" if i==2 else "auto")
	await choose(book.effect,row[2])
	await choose(book.ink_cost,row[3])
	await write_wish(first+" 请在受伤时发动，以羽毛为纹，分四次治疗。" if i==2 and recording else row[4])
	var caption: String = "1%d_"%i + row[1]
	if model:
		await click(book._generate)
		var dialog: ConfirmationDialog = book.link._confirm
		if not check(dialog.visible and not book.link.net.is_busy(),"explicit consent"): return
		if not check(book.link.service=="ollama" and book.link.model==model and book.link._key.is_empty() and ack,"local provider only"): return
		var expected_hint: String = ["目标上限 3","段数 3","段数 4"][i]
		if not check(dialog.dialog_text.contains(expected_hint),"quantity confirmation "+expected_hint): return
		await snapshot(caption+"_consent")
		await click(dialog.get_ok_button())
		if book._busy:
			check(not book.wish.editable and book._confirm.disabled and book._info.disabled,"locked while pending")
			check(book.wish.get_theme_color("font_readonly_color")==book.UI.FADED,"pending chant readable on light paper")
			await snapshot(caption+"_pending")
		await wait_for_response()
	else:
		await click(book.left_page.get_node("Practice"))
		await frames()
	print("AI_UI_RESULT ",i," ",book._status.text)
	if not check(book.current.id!=previous and book.current.source==("ollama" if model else "practice") and not book.current.get("demo",false),"new candidate"): return
	var s: Dictionary = book.current.spec
	print("AI_UI_SPEC ",i," ",JSON.stringify(s)," used=",book.current.used,"/",book.current.limit," repairs=",book.current.repairs.size())
	check(s.family==row[0] and s.shape==row[1] and s.status==row[2] and s.cost==row[3],"explicit choices survive")
	if i==0:
		check(s.targets==3 and s.ticks>=3,"requested three targets in the chain")
	elif i==1:
		check(s.ticks==3 and s.finish=="burst" and s.aim=="cluster","three pulses, dense targets, burst")
	else:
		check(s.ticks==4 and s.trigger=="hurt" and s.heal>=10,"four viable heals after getting hit")
	check(book.current.used<=book.current.limit+0.0001 and C.compile(s).id==book.current.id,"budget stable")
	check(not book._confirm.disabled and book._equip.disabled,"preview before archive")
	await snapshot(caption+"_result")
	await click(book._info)
	if not check(book._details.visible and book._detail_text.text.contains("冷却"),"rule-derived details"): return
	await snapshot(caption+"_recipe")
	await click(book._details.get_node("Dismiss"))

func try_spell(i: int) -> void:
	var id: String = book.current.id
	var shape: String = book.current.spec.shape
	var old_count: int = book.archive.entries.size()
	await click(book.right_page.get_node("Trial"))
	await frames(5)
	if not check(is_instance_valid(current_scene) and current_scene.name=="InkTrial","enter practice stage"): return
	var field = current_scene
	if not check(field.ink and field.ink.slots.size()==1 and C.identifier(field.ink.slots[0].spec)==id,"trial received actual spell"): return
	await click(field.controls.get_node("TrialActions/Targets5"))
	check(field.test_dummy_count==5,"five targets button")
	var taken := false
	for j in 400:
		await physics_frame
		if not taken and field.ink.stats.casts and field.ink.clock>=0.35 and field.ink.fx.active_count()>0:
			taken=true
			await snapshot("2%d_"%i+shape+"_trial")
		if field.ink.stats.casts>0 and field.ink.active.is_empty():
			break
	var stats: Dictionary = field.ink.stats.duplicate()
	print("AI_UI_TRIAL ",shape," ",stats)
	check(stats.casts>0 and stats.sound>0,"trial action and sound")
	check(stats.healing>0 if shape=="ward" else stats.damage>0,"real collision or healing")
	await click(field.controls.get_node("TrialActions/Back"))
	await wait_for_book()
	if failed: return
	check(book.current.id==id and book.archive.entries.size()==old_count,"return retains draft without auto-save")
	check(book.link._key.is_empty(),"no secret after navigation")

func save_and_equip(i: int) -> void:
	var id: String = book.current.id
	await click(book._confirm)
	if not check(book.archive.index_of(id)>=0 and book._confirm.disabled and book.archive.entries.size()==i+1,"archive once"): return
	await click(book._equip)
	check(id in book.archive.slots and book.archive.slots.size()==i+1,"equipped")
	await click(book._slot_buttons[i])
	check(book.current.id==id and book._confirm.disabled and book.archive.entries.size()==i+1,"no duplicate after inspect")

func review() -> void:
	var size: int = book.archive.entries.size()
	if not check(size>=2 and book.archive.slots.size()==size,"restored equipped spells"): return
	await click(book._shelf)
	var l = book.library
	if not check(l.dialog.visible and l._rows.get_child_count()==size,"open archive"): return
	await snapshot("30_archive")
	var first = l._rows.get_node("Volume0")
	await click(first.get_node("Remove"))
	check(l._erase.visible,"remove confirmation")
	await click(l._erase.get_cancel_button())
	check(size==book.archive.entries.size() and not l._erase.visible,"decline removal")
	await click(first.get_node("Toggle"))
	check(book.archive.slots.size()==size-1,"unequip")
	await click(l._rows.get_node("Volume0/Toggle"))
	check(book.archive.slots.size()==size,"equip from shelf")
	await click(l._rows.get_node("Volume0/Preview"))
	check(not l.dialog.visible and book.current.id==book.archive.entries[0].id,"view first archived result")
	var prior: String = book.current.id
	if not book._previous.disabled:
		await click(book._previous)
		await click(book._next)
	else:
		await click(book._next)
		await click(book._previous)
	check(book.current.id==prior,"navigate candidates")
	for r in book.archive.entries:
		print("AI_UI_ARCHIVE ",r.id," ",r.source," ",r.spec.shape," ",r.spec.name)
	await snapshot("31_equipped")

func tap(code: Key) -> void:
	for down in [true,false]:
		var ev := InputEventKey.new()
		ev.pressed=down
		ev.keycode=code
		ev.physical_keycode=code
		root.push_input(ev,true)

func take_level(wilds) -> void:
	if not wilds.skill_alchemy_open():
		return
	var panel = wilds.quality_rune_panel
	if not panel.finishing:
		await snapshot("42_runes")
		if panel.mode=="build":
			tap(KEY_ESCAPE)
		else:
			if not panel.cards.is_empty():
				tap(KEY_1)
				if panel.select_host.is_empty():
					tap(KEY_RIGHT)
			tap(KEY_ENTER)
			print("AI_UI_RUNE lvl=",wilds.level," picked=",panel.finishing," magic_bolt=",wilds.quality_battle.runes.instances.size())
			check(panel.finishing or not panel.visible,"claim level reward")
	for t in 100:
		if not panel.visible or not panel.finishing: break
		await process_frame

func explore() -> void:
	var expected: Array = book.archive.slots.duplicate()
	seed(1244961105)
	await click(book.rack.get_node("Embark"))
	await frames(4)
	if not check(is_instance_valid(current_scene) and current_scene.name=="InkWilds","enter actual expedition"): return
	var wilds = current_scene
	if not check(wilds.ink and wilds.profile_path().is_empty() and wilds.quality_battle.active.is_empty(),"isolated field"): return
	for i in expected.size():
		check(C.identifier(wilds.ink.slots[i].spec)==expected[i],"battle receives archived program")
	var taken := false
	for frame in 980:
		if wilds.ended: break
		if wilds.skill_alchemy_open():
			await take_level(wilds)
			if failed: return
		await physics_frame
		if not taken and wilds.ink.stats.hits>0 and wilds.ink.fx.active_count()>0:
			taken=true
			await snapshot("40_battle")
		if frame>=360 and wilds.ink.stats.hits>0 and (not args.has("--ai-qa-level") or not wilds.quality_battle.runes.instances.is_empty()):
			break
	if args.has("--ai-qa-level"):
		check(not wilds.quality_battle.runes.instances.is_empty(),"one real rune equipped")
	var stats: Dictionary = wilds.ink.stats
	print("AI_UI_WILDS ",stats," hp=",wilds.hp," kills=",wilds.kills," seed=",wilds.field_seed)
	for slot in wilds.ink.slots:
		print("AI_UI_CAST ",slot.spec.shape," ",slot.count)
	check(stats.casts>=2 and stats.damage>0 and stats.hits>0 and stats.sound>0,"real attacks outdoors")
	await snapshot("41_battle")
	await frames(6)
	for i in 8:
		if not wilds.skill_alchemy_open() and wilds.controls.is_visible_in_tree(): break
		if wilds.skill_alchemy_open(): await take_level(wilds)
		await frames(3)
	var back = wilds.controls.find_child("Back",true,false)
	print("AI_UI_BACK ",back.get_global_rect()," visible=",back.is_visible_in_tree()," ended=",wilds.ended," blocked=",wilds.world_controls_blocked())
	await click(back)
	if current_scene==wilds and wilds.skill_alchemy_open():
		await take_level(wilds)
		await frames(4)
		await click(back)
	if current_scene==wilds:
		print("AI_UI_HOVER ",root.gui_get_hovered_control()," focus=",root.gui_get_focus_owner()," blocked=",wilds.world_controls_blocked()," leaving=",wilds._leaving)
		await snapshot("back_state")
	await wait_for_book()
	if failed: return
	check(book.archive.slots==expected and not book.link.net.is_busy(),"returned with same archive")

func original() -> void:
	await click(book.header.get_node("Original"))
	# Offline preference trials can leave an unsaved draft alongside the two
	# archived spells. Confirm explicitly as a player returning to the menu.
	if is_instance_valid(book) and is_instance_valid(book._leave) and book._leave.visible:
		await click(book._leave.get_ok_button())
	if not check(not menu.has_node("Spellbook") and menu.get_node("Actions/Start").is_visible_in_tree(),"back to original"): return
	await snapshot("50_original")
	await click(menu.get_node("Actions/SkillTest"))
	await frames(6)
	check(current_scene!=menu and is_instance_valid(current_scene) and not current_scene.has_node("InkRuntime") and current_scene.has_method("configure_quality_test"),"original skill test")
	if failed: return
	await snapshot("51_original_trainer")

# 两个入口在同一个菜单上，切回原始模式后必须仍能正常走完序章交接。
# 仅限迁移测试。若外部预置了上一候选的测试收藏，读入后还要核对文件摘要。
func greyford() -> void:
	if not check(args.has("--migration-test") and not profile and not model and not recording and not ack and not reload,"isolated offline village route"): return
	var path := ARCHIVE.TEST_PATH
	var prior := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	await launch_menu()
	if failed: return
	var slots: int = book.archive.slots.size()
	if prior and not check(slots>0 and not book.archive.locked,"previous archive can still be equipped"): return
	var old_book := weakref(book) as WeakRef
	await click(book.header.get_node("Original"))
	if not check(not old_book.get_ref() and menu.get_node("Actions/Start").is_visible_in_tree(),"book released and original menu restored"): return
	await snapshot("03_original")
	await click(menu.get_node("Actions/Start"))
	if not check(is_instance_valid(menu.prologue) and not menu.get_node("AlchemyModes").is_visible_in_tree(),"prologue owns input"): return
	if not check(menu.prologue.player.is_playing and menu.prologue.player.book.title == "P00｜终极秘药","opening storybook playing"): return
	await snapshot("04_prologue")
	tap(KEY_ESCAPE)
	await create_timer(0.30).timeout
	if not check(menu.prologue.modal=="pause","open visible pause menu"): return
	await click(menu.prologue.get_node("Modal/Pause/Skip"))
	if failed: return
	await create_timer(0.30).timeout
	if not check(menu.prologue.modal=="confirm","explicit skip confirmation"): return
	await snapshot("04_skip")
	await click(menu.prologue.get_node("Modal/Confirm/Accept"))
	if failed: return
	var end := Time.get_ticks_msec()+120000
	while Time.get_ticks_msec()<end and (not is_instance_valid(current_scene) or current_scene==menu or root.has_node("StoryBookHandoff")):
		await process_frame
	if not check(is_instance_valid(current_scene) and current_scene.scene_file_path=="res://scenes/levels/village_greyford.tscn" and current_scene.startup_complete,"original Greyford scene started"): return
	await frames(6)
	var town = current_scene
	if not check(not root.has_node("StoryBookHandoff") and not is_instance_valid(menu),"title and handoff released"): return
	check(not town.has_node("InkRuntime") and town.practice_yard.stage==null,"no generated skill runtime in village")
	check(town.village_view.world_view.scenery.riverside.targets.size()==3,"three village straw targets")
	var after := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	check(prior==after,"village never changes spellbook archive")
	if failed: return
	await snapshot("05_greyford")
	print("AI_GREYFORD checks=",checks," failures=",int(failed)," equipped=",slots," archive_unchanged=",prior==after)
	unload_current_scene()
	await frames(5)
	quit(int(failed))

func go() -> void:
	if not check(DisplayServer.get_name()!="headless","use a display for real popup sizes"): return
	if args.has("--ai-qa-greyford"):
		await greyford()
		return
	if not check(not model or (ack and NETWORK.valid_model("ollama",model)),"confirm local model QA"): return
	if not check(not recording or (ack and model and FileAccess.file_exists(recording)),"confirm local QA audio"): return
	if profile:
		var qa_root := OS.get_environment("AI_QA_USER_DIR")
		if not check(qa_root.length()>6 and qa_root.is_absolute_path() and OS.get_user_data_dir().begins_with(qa_root+"/") and not args.has("--migration-test"),"dedicated user data sandbox"): return
	elif not check(args.has("--migration-test"),"require --migration-test or dedicated profile sandbox"): return
	if not reload:
		var path := ARCHIVE.PATH if profile else ARCHIVE.TEST_PATH
		for suffix in ["",".tmp",".bak"]:
			if not check(not FileAccess.file_exists(path+suffix),"use a fresh QA directory"): return
	# 只在显式隔离目录内核对预先写入的旧版测试夹具。常规迁移测试不接触正式档。
	var original_file := ""
	var prior := ""
	if profile:
		original_file = OS.get_user_data_dir().path_join("progress.cfg")
		var fixture := ConfigFile.new()
		if not check(fixture.load(original_file)==OK and fixture.get_value("material_inventory","legacy_marker",0)==36,"isolated v1 marker"): return
		prior = FileAccess.get_sha256(original_file)
	await launch_menu()
	if failed: return
	if not reload:
		await configure()
		if failed: return
		await safeguards()
		if failed: return
		await preferences()
		if failed: return
		if not recording:
			await language()
		for i in (3 if recording else 2):
			if i==2:
				await language()
				if failed: return
			await generate_spell(i)
			if failed: return
			await try_spell(i)
			if failed: return
			await save_and_equip(i)
			if failed: return
	else:
		check(book.link._key.is_empty() and not book.link.net.is_busy(),"cold restart without provider")
		check(book.wish.text.is_empty() and book.current.id==book.archive.entries.back().id,"restored archive opens without example text")
		await click(book._info)
		await click(book._details.get_node("Reuse"))
		var reuse: Dictionary=book.choices()
		check(reuse.size()==10 and reuse.keys().all(func(k):return book.current.spec[k]==reuse[k]),"reuse stored controls")
		check(book.wish.text.is_empty() and not book.link.net.is_busy() and not book._details.visible,"new variant waits for a wish and consent")
		await snapshot("03_variant")
		if book.archive.entries.size()>1:
			await click(book._slot_buttons[0])
			await try_spell(0)
			if failed: return
	await review()
	if failed: return
	await explore()
	if failed: return
	if reload or not profile:
		await original()
	if failed: return
	var after := FileAccess.get_sha256(original_file) if profile and FileAccess.file_exists(original_file) else ""
	check(prior==after,"original save byte-for-byte unchanged")
	print("AI_UI_DONE checks=",checks," failures=",int(failed)," local_model=",not model.is_empty()," reload=",reload," prior_save=",not prior.is_empty()," save_unchanged=",prior==after)
	if current_scene:
		unload_current_scene()
	await frames(5)
	quit(int(failed))
