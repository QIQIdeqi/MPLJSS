extends SceneTree
## 隔离 HTTP 传输后的真实书页状态。所有错误返回均为合成数据，不会连接任何服务。
const UI := preload("res://scripts/ai_alchemy/book/widgets.gd")
const PRACTICE := preload("res://scripts/ai_alchemy/practice.gd")
const A := preload("res://scripts/ai_alchemy/archive.gd")
var book
var link
var checks := 0
var failures := 0

class Fixture extends "res://scripts/ai_alchemy/network/provider.gd":
	var sends := 0
	var identity := 0
	func _send(_url: String, _headers: PackedStringArray, _body: PackedByteArray) -> Error:
		sends += 1
		identity = _request.get_instance_id()
		return OK
	func reply(data: String, result := HTTPRequest.RESULT_SUCCESS, status := 200, id := 0) -> void:
		_receive(result,status,[],data.to_utf8_buffer(),identity if id==0 else id,"ollama",false)

var transport := Fixture.new()

func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		transport.free()
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("AI_REQUEST_FAIL ",detail)

func ask() -> void:
	var count := transport.sends
	book._generate.pressed.emit()
	check(link._confirm.visible and transport.sends==count,"pending confirmation only")
	link._confirm.hide()
	link._confirm.confirmed.emit()
	link._confirm.confirmed.emit()
	check(transport.sends==count+1 and book._busy and not book.wish.editable and book._confirm.disabled,"once")
	check(book._info.disabled and book.wish.get_theme_color("font_readonly_color")==UI.FADED,"pending chant stays legible and recipe cannot change under an open dialog")
	link.ask("duplicate",book.choices(),0)
	check(not link._confirm.visible and transport.sends==count+1,"no overlap")

func envelope(value: String) -> String:
	return JSON.stringify({"done":true,"message":{"role":"assistant","content":value}})

func run() -> void:
	book = load("res://scenes/ai_alchemy/book.tscn").instantiate()
	book.archive._path = "user://ai_req_fixture_%d_%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	link=book.link
	link.net.free()
	link.net=transport
	root.add_child(book)
	current_scene=book
	await process_frame
	var baseline: String = book.current.id
	book.wish.text = "冰链跳三次"
	UI.choose(book.shape,"chain")
	UI.choose(book.effect,"freeze")
	book._select_family("tide")
	var response := envelope(JSON.stringify(PRACTICE.draft(book.wish.text,book.choices(),4)))
	for pair in [[401,"拒绝访问"],[429,"过多"],[404,"未找到"],[503,"暂不可用"]]:
		ask()
		transport.reply("{}",HTTPRequest.RESULT_SUCCESS,pair[0])
		check(not book._busy and book._status.text.contains(pair[1]) and book.current.id==baseline,"HTTP "+str(pair[0]))
	for pair in [[HTTPRequest.RESULT_CANT_CONNECT,"无法连接"],[HTTPRequest.RESULT_TIMEOUT,"超时"],[HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED,"过大"]]:
		ask()
		transport.reply("",pair[0])
		check(not book._busy and book._status.text.contains(pair[1]) and book.current.id==baseline,"transport "+pair[1])
	for refused in ["bad","{}",envelope('{"name":"无法炼制"}'),envelope('{"name":"失效","script":"run()"}'),envelope("x".repeat(4097))]:
		ask()
		transport.reply(refused)
		check(not book._busy and book.wish.editable and book.current.id==baseline and book.archive.entries.is_empty(),"invalid keeps history")
	ask()
	var stale := transport.identity
	book._generate.pressed.emit()
	check(not book._busy and not transport.is_busy() and link._job.is_empty(),"cancel")
	ask()
	transport.reply(response,HTTPRequest.RESULT_SUCCESS,200,stale)
	check(book._busy and book.current.id==baseline,"cancelled result ignored")
	transport.reply(response)
	check(not book._busy and book.current.id!=baseline and book.current.spec.shape=="chain" and not book._confirm.disabled,"retry succeeds")
	var first: String = book.current.id
	book._confirm.pressed.emit()
	book._equip.pressed.emit()
	check(book.archive.entries.size()==1 and book.archive.slots==[first],"explicit archive")
	ask()
	transport.reply(response)
	check(book.current.id==first and book._confirm.disabled and book.archive.entries.size()==1,"same result cannot duplicate")
	for i in 9:
		book._offline()
	check(book.candidates.size()==book.HISTORY and book.archive.entries.size()==1,"bounded candidate pages")
	var path: String = book.archive._path
	var saved := FileAccess.get_file_as_string(path)
	check(not saved.contains(book.wish.text) and not saved.contains(link.model),"no prompts or model names")
	ask()
	unload_current_scene()
	await process_frame
	await process_frame
	check(not is_instance_valid(transport),"no surviving request after closing")
	book = load("res://scenes/ai_alchemy/book.tscn").instantiate()
	book.archive._path = path
	root.add_child(book)
	current_scene=book
	await process_frame
	check(book.current.id==first and book.wish.text=="" and book.candidates.size()==1,"restore the last spell without an unrelated sample")
	check(book.family=="tide" and UI.pick(book.shape)=="" and book.extra.is_empty(),"reopened choices use previous family but leave new wishes free")
	book.wish.text="保留文字，换成金色。"
	book._show_details()
	book._details.get_node("Reuse").pressed.emit()
	var copied: Dictionary = book.choices()
	check(copied.size()==10 and copied.keys().all(func(k):return copied[k]==book.current.spec[k]),"reuse the ten player-controlled options")
	check(book.wish.text=="保留文字，换成金色。" and not book._details.visible and not book.link.net.is_busy(),"copy does not send, erase or recall a prompt")
	check(FileAccess.get_file_as_string(path)==saved,"copy does not write the archive")
	var example: Dictionary = book.current.spec.duplicate()
	example.merge({"shape":"bolt","aim":"elite"},true)
	check(not book.TEXT.motion(example).contains("优先优先"),"elite wording")
	book._choose_example()
	check(book.wish.text==book.EXAMPLES[0].wish and book.extra.is_empty() and book.current.source=="sample","first example after reopening clears previous locks")
	unload_current_scene()
	await process_frame
	await process_frame
	for suffix: String in ["",".tmp",".bak",".recover"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("AI_REQUEST_FLOW checks=%d failures=%d simulated_http=true"%[checks,failures])
	quit(1 if failures else 0)
