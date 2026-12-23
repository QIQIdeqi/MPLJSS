extends SceneTree
## 独立选择性实测，只接受显式授权的本机 Ollama。没有外部模型或账号回退。
## 无音频、无个人输入、无存档。先验证固定的自然语言，再将实际返回技能投入五靶战斗。
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const C := preload("res://scripts/ai_alchemy/compiler.gd")
const INTENT := preload("res://scripts/ai_alchemy/intent.gd")
const NETWORK := preload("res://scripts/ai_alchemy/network/provider.gd")
const TRIAL := "res://scenes/ai_alchemy/trial.tscn"
const TASKS := [
	["crystal",2,"让三枚冰蓝水晶碎片绕着自己旋转两秒。击退遇到的敌人。","orbit","push"],
	["star",3,"在怪物最密集处洒下燃烧药池，脉动三次再爆裂，留下螺旋星芒。","field","burn"],
	["tide",2,"让蓝色的冰链像闪电那样在周围敌人间跳跃三次，冻结最先接触的两个目标。","chain","freeze"],
	["aether",2,"受伤后在我脚下展开羽毛结界，分四次恢复生命。","ward","none"],
	["star",2,"跑动时一路留下灼烧脚印，在敌人追我时伤害他们。","trail","burn"],
	["crystal",2,"闪避后向最远的敌人射出贯穿光束，命中后再折返回来。","beam","none"],
	["aether",3,"等好一会再让花瓣法阵爆炸，把周围敌人拉向中心。","sigil","pull"],
]
var net: NETWORK
var model := ""
var index := 0
var choice := {}
var generated := 0
var matched := 0
var executed := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--ai-qa-ollama="):
			model = arg.trim_prefix("--ai-qa-ollama=")
	if "--migration-test" not in args or "--ai-qa-model-confirm" not in args or not NETWORK.valid_model("ollama",model):
		printerr("需要隔离测试参数、本地模型名和明确的本机推理许可。")
		quit(2)
		return
	start.call_deferred()

func start() -> void:
	net = NETWORK.new()
	root.add_child(net)
	net.completed.connect(accept_reply)
	net.failed.connect(decline)
	request_next()

func request_next() -> void:
	if index >= TASKS.size():
		print("AI_MODEL_BENCH tasks=",index," generated=",generated," matched_constraints=",matched," executed=",executed)
		quit(0 if executed==index and matched==index else 1)
		return
	var row: Array = TASKS[index]
	var intent := INTENT.resolve(row[2],{"family":row[0],"cost":row[1],"shape":"","trigger":"","status":""})
	if intent.has("error"):
		decline(intent.error)
		return
	choice = intent.options
	net.generate("ollama",model,"",P.INSTRUCTIONS,P.prompt(row[2],choice,index+1),P.schema(choice))

func decline(reason: String) -> void:
	printerr("AI_MODEL_REJECT ",index," ",reason)
	index += 1
	request_next.call_deferred()

func accept_reply(text: String) -> void:
	var compiled := C.from_text(text,choice)
	if compiled.has("error"):
		decline(compiled.error)
		return
	generated += 1
	var s: Dictionary = compiled.spec
	var row: Array = TASKS[index]
	var requested: Dictionary = [
		{"shape":"orbit"},{"ticks":3,"finish":"burst","aim":"cluster"},{"ticks":3},
		{"ticks":4,"trigger":"hurt"},{"trigger":"moving"},
		{"trigger":"dodge","aim":"farthest","finish":"return"},{"status":"pull"}
	][index]
	if s.shape == row[3] and s.status == row[4] and requested.keys().all(func(k): return s[k]==requested[k]):
		matched += 1
	var stage = load(TRIAL).instantiate()
	if not stage.prepare_ink([s],{}):
		stage.free()
		decline("无法转入试放")
		return
	root.add_child(stage)
	current_scene = stage
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.arrange(5)
	for frame in 500:
		stage.advance_combat_skills(1.0/60.0,false)
		if stage.ink.stats.casts and stage.ink.active.is_empty():
			break
	var stats: Dictionary = stage.ink.stats
	var ok: bool = stats.casts==1 and stage.ink.active.is_empty() and stats.sound>0 \
			and stats.hits<=compiled.program.receipts and stats.damage<=compiled.program.max_damage+0.001 \
			and compiled.used <= compiled.limit+0.0001 and C.compile(s).id==compiled.id
	ok = ok and (stats.healing>0 if s.shape=="ward" else stats.damage>0)
	if ok:
		executed += 1
	print("AI_MODEL_CASE ",JSON.stringify({"i":index,"id":compiled.id,"ok":ok,"shape":s.shape,"status":s.status,
		"trigger":s.trigger,"aim":s.aim,"finish":s.finish,"required":requested,"targets":s.targets,"ticks":s.ticks,"motif":s.motif,
		"trail":s.trail,"used":compiled.used,"limit":compiled.limit,"repairs":compiled.repairs,"stats":stats}))
	stage.clear_combat_effects()
	unload_current_scene()
	await process_frame
	await process_frame
	index += 1
	request_next.call_deferred()
