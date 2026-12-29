extends SceneTree
const INTENT := preload("res://scripts/ai_alchemy/intent.gd")
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const C := preload("res://scripts/ai_alchemy/compiler.gd")
const MOCK := preload("res://scripts/ai_alchemy/practice.gd")
const BOOK := preload("res://scripts/ai_alchemy/archive.gd")
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
var checks := 0
var failed := 0

func check(valid: bool, why: String) -> void:
	checks += 1
	if not valid:
		if failed < 12:
			printerr(why)
		failed += 1

func _initialize() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	var opt := {"family":"star","cost":2,"shape":""}
	var named := INTENT.resolve("闪避后向最远的敌人射出贯穿光束，命中后再折返回来。",opt)
	check(named.options.shape=="beam" and opt.shape=="" and P.schema(named.options).properties.shape.enum==["beam"],"named form locks model schema")
	check(INTENT.named_form("等好一会再让花瓣法阵爆炸，把周围敌人拉向中心。")=="sigil","delayed blast")
	check(INTENT.named_form("延时法阵两秒后引爆")=="sigil","delay synonym")
	for vague in ["不要射线","绕身的飞弹","我喜欢光束或者药池","Without a missile",""]:
		check(INTENT.named_form(vague)=="","ambiguous request left to model")
	check(INTENT.resolve("发射光束",{"family":"tide","cost":2,"shape":"fan"}).options.shape=="fan","player preference takes priority")
	check(INTENT.resolve("羽毛结界",{"family":"aether","cost":2,"status":"push"}).has("error"),"named form conflict")
	check(INTENT.resolve("光束"+"x".repeat(500),opt).has("error"),"text bound before inference")
	var both := INTENT.resolve("在敌人脚下洒下燃烧药池，脉动三次。",opt)
	check(both.options.status=="burn" and both.options.shape=="field" and both.note.contains("灼烧"),"explicit fire pool means actual burn")
	check(P.schema(both.options).properties.status.enum==["burn"],"effect enforces schema")
	check(INTENT.resolve("凍結目標的射線",opt).options.status=="freeze","traditional dictation")
	for ambiguous in ["冻结后再减速","燃烧抗性","不要定身","解除灼烧"]:
		check(INTENT.resolve(ambiguous,opt).options.get("status","")=="","skip ambiguous status")
	var manual := INTENT.resolve("击退光束",{"family":"star","cost":1,"shape":"bolt","status":"burn"})
	check(manual.options.shape=="bolt" and manual.options.status=="burn" and manual.note.contains("手选"),"status preference wins")
	var before := JSON.stringify(CAT.SKILLS)
	var choice := {"family":"star","shape":"field","cost":2}
	var sample := MOCK.draft("向密集处砸下火池",choice,1)
	var raw := JSON.stringify(sample)
	check(C.from_text(raw,choice).has("spec"),"valid parse")
	for text: String in ["", "{}", "[]", "null", "[1,2]", "x".repeat(4097), "{".repeat(500),
		raw.replace("{",'{ "name":"a",'),raw.replace("{",'{ "path":"res://x",'), raw.replace("}",",}"),
		raw.replace("field","spawn"),raw.replace("field","[[1]]"),raw.replace("field","self"),raw.replace("field","GDScript")]:
		check(C.from_text(text,choice).has("error"),"untrusted content passed")
	for v in [null,true,"42",{},[],INF,-INF,NAN,1.1e9]:
		var bad := sample.duplicate()
		bad.power = v
		check(C.compile(bad).has("error"),"numeric rejection")
	for key: String in sample:
		var bad := sample.duplicate()
		bad.erase(key)
		check(C.compile(bad).has("error"),"field missing")
		bad[key]=[]
		check(C.compile(bad).has("error"),"type mismatch")
	for key: String in P.options():
		var bad := sample.duplicate()
		bad[key]="res://bad.gd"
		check(C.compile(bad).has("error"),"invalid enum")
	for text: String in ["","A".repeat(241),"永久无敌","删除存档","res://abc","执行脚本","无限循环","sk-proj-fake"]:
		check(not P.intent_error(text,choice).is_empty(),"unsafe prompt")
	for wish: String in ["召唤三只骷髅帮我战斗","召喚一隻狼","给我一个护盾","开两秒无敌","受到攻击时瞬移","时间倒流","每次施放都获得十个金币","summon a pet"]:
		check(P.intent_error(wish,choice).contains("无法炼制"),"unsupported mechanism "+wish)
	for wish: String in ["召唤一场火雨","不要护盾，想要治疗","不需要无敌，给我药池","不需要传送，只要击退","范围冻结敌人","我受伤后恢复少许生命"]:
		check(P.intent_error(wish,choice).is_empty(),"valid mechanism "+wish)
	for c: int in [0x061c,0x200f,0x202e,0xfeff,0x2066,0x2069,129]:
		check(not P.intent_error("隐"+String.chr(c)+"藏",choice).is_empty(),"hidden unicode")
	var rng := RandomNumberGenerator.new()
	rng.seed = 37219
	var valid := 0
	for i in 3600:
		var options := {"family":P.FAMILIES.keys()[i%4],"shape":P.SHAPES.keys()[i%10],"cost":1+i%3}
		var spec := MOCK.draft("在我身边开一朵花",options,i)
		for key: String in P.NUMBERS + P.INTEGERS:
			spec[key]=rng.randi_range(-500,500) if key in P.INTEGERS else rng.randf_range(-2,10)
		spec.power = 9999
		spec.status = P.EFFECTS.keys()[rng.randi()%P.EFFECTS.size()]
		spec.finish = P.FINISH.keys()[rng.randi()%P.FINISH.size()]
		var item := C.compile(spec,options)
		if item.has("error"):
			check(item.error.contains("过于复杂"),"wrong rejection")
			continue
		valid+=1
		var s: Dictionary = item.spec
		check(s.family==options.family and s.shape==options.shape and s.cost==options.cost,"user locks")
		check(s.cooldown>=3 and s.cooldown<=8 and s.targets<=5 and s.ticks<=6,"event caps")
		check(s.power>=0 and s.heal>=0 and item.used<=item.limit+0.0001,"power bound")
		check(item.program.actions<=C.MAX_ACTIONS and item.program.contacts<=C.MAX_CONTACTS,"complexity")
		var copy := C.compile(JSON.parse_string(JSON.stringify(s)))
		check(copy.get("id","")==item.id and copy.get("repairs",["error"]).is_empty(),"idempotent %s -> %s" % [s,copy])
	check(valid>3500,"too many unusable rolls")
	_examples_and_preferences()
	_explicit_instructions()
	_archive()
	_storage_limits()
	check(CAT.ids().size()==200 and before==JSON.stringify(CAT.SKILLS),"catalog unchanged")
	print("AI_COMPILER valid=%d checks=%d failures=%d" % [valid,checks,failed])
	quit(1 if failed else 0)

func _archive() -> void:
	var book := BOOK.new()
	book._path = "user://ai_archive_test_%s.json" % Time.get_ticks_usec()
	book.open()
	for i in 7:
		var item := MOCK.draft("减速",{"family":"tide","cost":2,"shape":"bolt"},i)
		check(book.add(item,"practice").is_empty(),"archive add")
		check(not book.add(item,"practice").is_empty(),"duplicate rejected")
		check(book.toggle(book.entries[i].id).is_empty()==(i<5),"five slots")
	check(book.ink()==10 and book.loadout().size()==5,"ink accounting")
	var stale := BOOK.new()
	stale._path=book._path
	stale.open()
	check(stale.entries.size()==7 and stale.slots==book.slots,"roundtrip")
	check(book.remove(book.entries[2].id).is_empty() and book.slots.size()==4,"remove equipped")
	check(not stale.remove(stale.entries[0].id).is_empty(),"stale writer")
	_put(book._path, "invalid")
	book.open()
	check(book.entries.size()==7 and book.slots.size()==5 and not book.notice.is_empty(),"backup recovered")
	check(book.remove(book.entries[0].id).is_empty(),"heal broken save")
	var future := '{"version":999}'
	_put(book._path, future)
	book.open()
	check(book.locked and not book.add(MOCK.draft("x",{"family":"star","cost":1},0),"practice").is_empty(),"future protection")
	check(FileAccess.get_file_as_string(book._path)==future,"preserve future data")
	_put(book._path, "a".repeat(BOOK.MAX_FILE+1))
	_put(book._path+".bak","{}")
	book.open()
	check(book.locked,"oversized archive")
	for suffix: String in ["",".bak",".tmp",".recover"]:
		if FileAccess.file_exists(book._path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(book._path+suffix))

func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _examples_and_preferences() -> void:
	var examples := preload("res://scripts/ai_alchemy/book/samples.gd").PAGES
	var restored: Array=[]
	for example in examples:
		var item := C.compile(example.raw)
		check(item.get("id","")==example.id,"recorded sample checksum "+example.id)
		if item.has("spec"):
			restored.append(item.spec)
	check(C.validated_loadout(restored).size()==4,"four playable recorded local outputs")
	var locked := {"family":"tide","shape":"chain","trigger":"dodge","status":"slow","cost":1,
		"aim":"weakest","finish":"echo","motif":"rune","palette":"dusk","trail":"helix"}
	var response := P.schema(locked)
	var supplied: Dictionary = examples[0].raw
	var corrected := C.compile(supplied,locked)
	check(not corrected.has("error"),"locked valid")
	for key: String in locked:
		check(response.properties[key].enum==[locked[key]],"single valued schema "+key)
		check(corrected.spec[key]==locked[key],"compiler owns choices "+key)
		check(MOCK.draft("药池",locked,1)[key]==locked[key],"practice respects preferences "+key)
		var invalid:=locked.duplicate()
		invalid[key]=[]
		check(not P.intent_error("咒语",invalid).is_empty(),"choice type "+key)
	var art:=P.options()
	for key: String in P.EXTRA:
		check(art[key]==P.names(key).keys(),"visible vocabulary matches schema "+key)
	for key: String in ["status","aim","finish","trigger"]:
		var prefs := {"family":"star","cost":3,"shape":""}
		prefs[key]=locked[key]
		var offered: Array=P.schema(prefs).properties.shape.enum
		prefs.shape="trail" if key=="trigger" else "ward"
		check(not P.intent_error("咒语",prefs).is_empty() and not prefs.shape in offered,"incompatible choice "+key)
	var malicious := locked.duplicate()
	malicious.trail="res://test.gd"
	check(C.compile(supplied,malicious).has("error"),"untrusted preference")
	for tier in [1,2,3]:
		for tenth in range(30,81):
			var raw:=supplied.duplicate()
			raw.merge({"family":"aether","power":99999,"heal":0,"trigger":"auto","aim":"nearest","cost":tier,
				"shape":"bolt","status":"none","finish":"none","targets":1,"ticks":1,"cooldown":tenth/10.0},true)
			var cast:=C.compile(raw)
			check(cast.used/cast.spec.cooldown<=C.BASE[tier]/6.0+0.0001,"cooldown dps bound")
			if tenth==30:
				check(cast.limit==10,"fast cast benchmark")
			if tenth>=60:
				check(cast.limit==C.BASE[tier],"slow cast ceiling")
	var clone: Dictionary=restored[0].duplicate()
	clone.family="crystal"
	clone.name="换个名字"
	clone.motif="rune"
	clone.seed=11
	check(C.validated_loadout([clone,restored[0]]).is_empty(),"no cosmetic duplicates")
	var heals: Array=[]
	for condition in ["hurt","dodge","crowd"]:
		var m: Dictionary=examples[3].raw.duplicate()
		m.heal=16
		m.trigger=condition
		heals.append(m)
	check(C.validated_loadout(heals).is_empty(),"aggregate heal budget")

func _storage_limits() -> void:
	var shelf := BOOK.new()
	shelf._path = "user://ai_shelf_test_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	shelf.open()
	var options := {"family":"star","shape":"bolt","cost":3}
	for i in BOOK.MAX_ENTRIES+1:
		var raw := MOCK.draft("三枚飞弹",options,i)
		raw.seed = i
		raw.name = "炎雀%d"%i
		raw.power = 20.0+i%12
		var issue := shelf.add(raw,"practice")
		check((issue=="")==(i<BOOK.MAX_ENTRIES),"48 entry limit")
		if i<4:
			var toggle := shelf.toggle(shelf.entries.back().id)
			check((toggle=="")==(i<3),"10 ink limit")
	shelf.open()
	check(shelf.entries.size()==BOOK.MAX_ENTRIES and shelf.slots.size()==3 and shelf.ink()==9,"full shelf roundtrip")
	var rows := shelf.entries.duplicate(true)
	var good := shelf._encode(rows,shelf.slots)
	check(good.to_utf8_buffer().size()<BOOK.MAX_FILE,"bounded archive")
	check(not good.contains("三枚飞弹") and not good.contains("api_key") and not good.contains("model"),"no wish or configuration")
	# 即使摘要正确，未知指令、重复槽、伪造 ID 等也必须逐项复核。
	var invalid := [
		shelf._encode(rows,[rows[0].id,rows[0].id]),
		shelf._encode(rows,["ink_invalid"]),
		shelf._encode(rows,[rows[0].id,rows[1].id,rows[2].id,rows[3].id]),
		shelf._encode([rows[0],rows[0]],[]),
		shelf._encode([{"spec":{},"id":null,"source":"practice"}],[]),
		shelf._encode([{"spec":rows[0].spec,"id":rows[0].id,"source":"plugin"}],[])
	]
	var forged: Dictionary = rows[0].duplicate(true)
	forged.id = "ink_other"
	invalid.append(shelf._encode([forged],[]))
	forged.spec.power = 90000.0
	forged.id = C.identifier(forged.spec)
	invalid.append(shelf._encode([forged],[]))
	forged.spec.script = "res://missing.gd"
	invalid.append(shelf._encode([forged],[]))
	for payload: String in invalid:
		_put(shelf._path,payload)
		check(shelf._read(shelf._path).is_empty(),"untrusted archive rejected")
	_put(shelf._path+".bak","{}")
	_put(shelf._path+".tmp",good)
	shelf.open()
	check(shelf.entries.size()==48 and shelf.ink()==9 and not shelf.notice.is_empty(),"interrupted first save")
	check(shelf.remove(shelf.entries[0].id).is_empty(),"recover into verified primary")
	shelf.open()
	check(shelf.entries.size()==47 and shelf.ink()==6 and shelf.notice.is_empty(),"recovery persisted")
	for suffix: String in ["",".bak",".tmp",".recover"]:
		if FileAccess.file_exists(shelf._path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(shelf._path+suffix))

func _explicit_instructions() -> void:
	var base := {"family":"tide","cost":2}
	var examples := preload("res://scripts/ai_alchemy/book/samples.gd").PAGES
	for pair: Array in [
		["受伤后在我脚下展开羽毛结界，分四次恢复生命。",{"shape":"ward","trigger":"hurt","ticks":4}],
		["受伤时发动，以羽毛为纹，分四次治疗。",{"trigger":"hurt","ticks":4}],
		["在最密集的地方洒下燃烧药池，三次脉动后爆裂。",{"shape":"field","aim":"cluster","status":"burn","ticks":3,"finish":"burst"}],
		["冰链在三个目标间跳跃冻结敌人",{"shape":"chain","targets":3,"status":"freeze"}],
		["冰链跳跃3次，冻结最先接触的两个目标。",{"shape":"chain","ticks":3,"status":"freeze"}],
		["闪避后向最远的敌人射出光束，命中后再折返回来。",{"shape":"beam","aim":"farthest","trigger":"dodge","finish":"return"}],
		["连续三发追踪弹，锁定两名敌人。",{"shape":"bolt","ticks":3,"targets":2}],
		["连续三发追踪弹，锁定一个目标。",{"shape":"bolt","ticks":3,"targets":1}],
		["燃烧药池脉动 6 次，最多 5 个目标",{"shape":"field","ticks":6,"targets":5}],
		["在兩個目標之間跳躍，連續三次",{"targets":2,"ticks":3}]
	]:
		var detected:=INTENT.resolve(pair[0],base)
		check(detected.has("options"),"resolvable "+pair[0])
		if not detected.has("options"): continue
		var choice: Dictionary=detected.options
		var schema: Dictionary=P.schema(choice)
		var prompt: Dictionary=JSON.parse_string(P.prompt(pair[0],choice,1))
		var proposed: Dictionary=examples[0].raw.duplicate()
		proposed.ticks=2
		proposed.targets=4
		proposed.finish="echo"
		if not choice.has("shape"): proposed.shape="field"
		var made:=C.compile(proposed,choice)
		check(made.has("spec"),"repair contradictory response "+pair[0]+" "+str(made.get("error","")))
		for key: String in pair[1]:
			var requested: Variant=pair[1][key]
			check(choice.get(key)==requested,"read explicit "+key+" "+pair[0])
			check(schema.properties[key].enum==[requested],"schema lock "+key)
			check(prompt.get(key)==requested,"prompt lock "+key)
			if made.has("spec"): check(made.spec[key]==requested,"compiler lock "+key)
		if pair[0].contains("最先接触"):
			check(not choice.has("targets"),"status count not a total target cap")
	for wish: String in ["药池脉动7次","追踪弹连续5次","连锁跳跃两次并命中四个目标","攻击1000名敌人","分零次治疗","光束分两段","药池脉动十次"]:
		check(INTENT.resolve(wish,base).has("error"),"unavailable quantity "+wish)
	for wish: String in ["每三次攻击发动","不要分四次治疗","脉动两次或三次脉动","治疗三到四次","药池脉动3~5次","三枚冰晶环绕我","4点伤害，2秒持续","冻结两个目标"]:
		var query:=INTENT.resolve(wish,base)
		check(not query.has("error") and not query.options.has("ticks") and not query.options.has("targets"),"ambiguous quantity "+wish)
	for value in [false,[],0,"3",1.2,999]:
		var invalid:=base.duplicate()
		invalid.ticks=value
		check(C.compile(examples[0].raw,invalid).has("error"),"forged tick lock")
	var locked := base.merged({"shape":"ward","trigger":"dodge","cost":1})
	var intent := INTENT.resolve("受伤时展开羽毛结界，分四次治疗",locked)
	check(intent.options.trigger=="dodge" and intent.options.ticks==4 and intent.note.contains("闪避后"),"manual timing wins")

	# 复现首次桌面包中模型把四次治疗写成两次、整招总治疗 4 的情况。
	var old: Dictionary=examples[3].raw.duplicate()
	old.merge({"shape":"ward","cost":2,"ticks":2,"heal":4,"trigger":"hurt"},true)
	var archived:=C.compile(old)
	check(archived.spec.heal==4 and archived.spec.ticks==2,"do not rebalance previously archived spells")
	for tier in [1,2,3]:
		var opts: Dictionary=INTENT.resolve("受伤后展开羽毛结界，分四次恢复生命。",{"family":"aether","cost":tier}).options
		var fresh:=C.compile(old,opts)
		check(fresh.spec.heal==6+2*tier and fresh.spec.ticks==4,"new ward floor per tier "+str(tier))
		check(fresh.used<=fresh.limit and C.compile(fresh.spec).id==fresh.id,"stable recalibration "+str(tier))
		check("治疗 4→"+str(float(fresh.spec.heal)) in fresh.repairs,"visible ward adjustment "+str(tier))
