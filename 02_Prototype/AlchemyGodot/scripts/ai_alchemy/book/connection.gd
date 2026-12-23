extends Node
## 应用层只持有当前书页的口令。每次有外发的动作都经独立、可取消的确认。
signal result_ready(text: String, service: String, choice: Dictionary)
signal transcript_ready(text: String)
signal notice(text: String)
signal pending(active: bool)
signal changed
const UI := preload("res://scripts/ai_alchemy/book/widgets.gd")
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const INTENT := preload("res://scripts/ai_alchemy/intent.gd")
const NET := preload("res://scripts/ai_alchemy/network/provider.gd")
const VOICE := preload("res://scripts/ai_alchemy/network/voice.gd")
const F := UI.F
var net := NET.new()
var voice := VOICE.new()
var service := "ollama"
var model := NET.DEFAULT_OLLAMA
var _key := ""
var _config: Window
var _source: OptionButton
var _model: LineEdit
var _secret: LineEdit
var _about: Label
var _ok: Button
var _record_win: Window
var _record: Button
var _file: Button
var _wave_info: Label
var _send: Button
var _chooser: FileDialog
var _wav := PackedByteArray()
var _confirm: ConfirmationDialog
var _job := {}
var _active := false

func _ready() -> void:
	name = "Connection"
	add_child(net)
	add_child(voice)
	net.completed.connect(_received)
	net.failed.connect(_error)
	voice.failed.connect(_record_error)
	voice.recorded.connect(_recorded)
	_confirm = ConfirmationDialog.new()
	_confirm.name = "Consent"
	_confirm.exclusive = true
	_confirm.cancel_button_text = "取消"
	_confirm.confirmed.connect(_submit)
	_confirm.canceled.connect(_decline)
	add_child(_confirm)
	F.attach_dialog(_confirm)
	set_process(false)

func _exit_tree() -> void:
	net.cancel()
	voice.cancel()
	_key = ""
	_wav = PackedByteArray()
	_job.clear()

func _line(win: Window, caption: String, y: int, height := 34, font_size := 17) -> Label:
	var lbl := UI.label(win,"Text%d"%y,caption,Rect2(24,y,510,height),font_size,F.PAPER)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl

func _edit(id: String, rect: Rect2) -> LineEdit:
	var l := LineEdit.new()
	l.max_length = 96
	l.add_theme_font_size_override("font_size",17)
	l.add_theme_stylebox_override("normal",F.plate(F.DEEP,F.LINE,12))
	l.add_theme_stylebox_override("focus",F.plate(F.DEEP,F.HONEY,12))
	l.add_theme_color_override("font_color",F.PAPER)
	l.add_theme_color_override("caret_color",F.MINT)
	UI.place(_config,l,id,rect)
	return l

func settings() -> void:
	if _active:
		return
	if not _config:
		_config = UI.modal(self,"Configuration","连接魔法书",Vector2i(560,414))
		_line(_config,"推理服务",16)
		_source = UI.option(_config,"Service","",Rect2(150,16,383,36),{"ollama":"本机 Ollama","openai":"OpenAI API · 按用量计费"},false)
		_source.item_selected.connect(func(_i: int): _update_fields())
		_line(_config,"模型名称",65)
		_model = _edit("Model",Rect2(150,65,383,36))
		_line(_config,"API 密钥",115)
		_secret = _edit("Secret",Rect2(150,115,383,36))
		_secret.secret = true
		_secret.context_menu_enabled = false
		_secret.max_length = 512
		_secret.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
		_about = _line(_config,"",158,174,16)
		UI.button(_config,"Dismiss","取消",Rect2(24,349,144,42),_config.hide,F.INK,F.PAPER)
		_ok = UI.button(_config,"Apply","本次使用",Rect2(184,349,349,42),_apply,UI.TEAL,F.PAPER)
		_config.visibility_changed.connect(func():
			if not _config.visible:
				_secret.text = "")
	UI.choose(_source,service)
	_update_fields()
	_config.popup_centered()
	_model.grab_focus()

func _update_fields() -> void:
	var selected: String = UI.pick(_source)
	var local := selected == "ollama"
	_model.text = model if selected == service else (NET.DEFAULT_OLLAMA if local else NET.DEFAULT_OPENAI)
	_secret.editable = not local
	_secret.text = ""
	_secret.placeholder_text = "无需密钥" if local else ("留空沿用本次口令" if not _key.is_empty() else "粘贴个人 API 密钥")
	_about.text = ("将咒语仅发送至本机 127.0.0.1:11434。请先启动 Ollama 并安装本地模型。可设置 OLLAMA_NO_CLOUD=1 禁用云端。\n\n可用 gemma4:e2b 生成和听写，或选择支持结构化输出的文本模型。仅有文本模型时，可使用系统听写。" if local else
		"需要个人 OpenAI API 密钥和可用额度。仅用于你确认的请求，发往 api.openai.com。生成与转写分别计费。\n\n密钥只在当前书页临时使用，进入战场或离开书页即清除。不会读取聊天账号或登录会话。")
	_about.add_theme_color_override("font_color",F.PAPER)

func _apply() -> void:
	var selected: String = UI.pick(_source)
	var chosen := _model.text.strip_edges()
	if not NET.valid_model(selected,chosen):
		_about.text = "模型名称无效。请用字母、数字、点、短横线或下划线。本机模型可带冒号标签。"
		_about.add_theme_color_override("font_color",F.HONEY)
		return
	var key := _secret.text.strip_edges()
	if selected == "openai" and key.is_empty() and _key.is_empty():
		_about.text = "请填入本次使用的个人 API 密钥。"
		return
	_key = "" if selected == "ollama" else (key if not key.is_empty() else _key)
	model = chosen
	service = selected
	_config.hide()
	changed.emit()
	notice.emit("已选择 %s · %s。尚未发送请求。" % [P.SOURCES[service],model])

func available() -> bool:
	if service == "openai" and _key.is_empty():
		settings()
		notice.emit("云端请求需重新输入个人 API 密钥。")
		return false
	return not _active

func ask(text: String, choice: Dictionary, variation: int) -> void:
	if not available() or _confirm.visible:
		return
	var intent := INTENT.resolve(text,choice)
	if intent.has("error"):
		notice.emit(intent.error)
		return
	_job = {"type":"spell","text":text,"choice":intent.options,"variation":variation}
	var destination := "本机 Ollama（仅限本地模型）" if service=="ollama" else "OpenAI API（按用量计费）"
	_confirm.title = "确认炼制"
	_confirm.dialog_text = "将发送咒语、所选条件与配方规范至%s。\n模型  %s\n不发送存档、收藏或音频。结果需确认后才归档。" % [destination,model.left(40)]
	if not intent.note.is_empty():
		_confirm.dialog_text+="\n"+intent.note
	_confirm.ok_button_text = "确认发送并炼制"
	F.prepare_dialog(_confirm)
	_confirm.popup_centered()

func _decline() -> void:
	_job.clear()
	notice.emit("已取消，未发送请求。")

func _submit() -> void:
	if _job.is_empty() or _active:
		return
	_active = true
	pending.emit(true)
	if _job.type == "audio":
		notice.emit("正在转写。完成后可继续修改咒语。")
		net.transcribe(service,model,_key,_wav)
		_wav = PackedByteArray()
	else:
		notice.emit("魔法书正在构思。可随时取消，原候选会保留。")
		net.generate(service,model,_key,P.INSTRUCTIONS,P.prompt(_job.text,_job.choice,_job.variation),P.schema(_job.choice))

func cancel() -> void:
	net.cancel()
	_job.clear()
	_active = false
	_wav = PackedByteArray()
	pending.emit(false)
	notice.emit("已停止等待，保留原候选。已发送的云端请求仍可能计费。" if service=="openai" else "已取消请求，保留原候选。")

func _received(text: String) -> void:
	var job := _job
	_job = {}
	_active = false
	pending.emit(false)
	if job.get("type") == "audio":
		transcript_ready.emit(text)
	elif job.get("type") == "spell":
		result_ready.emit(text,service,job.choice)

func _error(reason: String) -> void:
	_job.clear()
	_active = false
	pending.emit(false)
	notice.emit(reason)

func speech() -> void:
	if not available():
		return
	if not _record_win:
		_record_win = UI.modal(self,"Dictation","语音咒语",Vector2i(560,355))
		_line(_record_win,"点击「同意并录音」后才会打开麦克风，最长 12 秒。停止后可取消，确认转写才会发送音频。也可导入 PCM 16 位 WAV。",12,82)
		_record = UI.button(_record_win,"Record","同意并录音",Rect2(24,106,246,42),_toggle_record,UI.TEAL,F.PAPER)
		_file = UI.button(_record_win,"ChooseWave","选择 WAV",Rect2(285,106,249,42),_choose_wave,F.INK,F.PAPER)
		_wave_info = _line(_record_win,"",155,116,16)
		_wave_info.add_theme_color_override("font_color",F.MINT)
		UI.button(_record_win,"Discard","取消并清除",Rect2(24,285,188,42),_record_win.hide,F.INK,F.PAPER)
		_send = UI.button(_record_win,"SendWave","确认发送并转写",Rect2(228,285,306,42),_send_wave,UI.TEAL,F.PAPER)
		_record_win.visibility_changed.connect(_stop_if_hidden)
		_chooser = FileDialog.new()
		_chooser.name = "WavFile"
		_chooser.title = "选择 12 秒以内的 WAV"
		_chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_chooser.access = FileDialog.ACCESS_FILESYSTEM
		_chooser.add_filter("*.wav","PCM WAV")
		_chooser.file_selected.connect(_selected_wave)
		_record_win.add_child(_chooser)
	_record.text = "同意并录音"
	_file.disabled = false
	_send.disabled = true
	_wave_info.text = "当前使用 %s。若模型不支持语音，可在文字框内使用系统听写，或直接键入。" % _stt_label()
	_record_win.popup_centered()

func _stt_label() -> String:
	return "本机 Ollama · " + model if service=="ollama" else "OpenAI · " + NET.OPENAI_AUDIO + "（按用量计费）"

func _stop_if_hidden() -> void:
	if not _record_win.visible:
		voice.cancel()
		_wav = PackedByteArray()
		set_process(false)

func _toggle_record() -> void:
	if voice.is_recording():
		voice.stop_recording()
		return
	_wav = PackedByteArray()
	_send.disabled = true
	voice.start_recording()
	if voice.is_recording():
		_record.text = "停止录音"
		_file.disabled = true
		set_process(true)

func _process(_delta: float) -> void:
	if voice.is_recording():
		_wave_info.text = "正在录音  %.1f / 12 秒\n失去窗口焦点会取消。尚未发送音频。" % voice.elapsed()

func _choose_wave() -> void:
	_chooser.popup_centered_ratio(0.68)

func _selected_wave(path: String) -> void:
	var data := VOICE.read_wav(path)
	if not data.ok:
		_record_error(data.error)
	else:
		_recorded(data.wav)

func _record_error(message: String) -> void:
	set_process(false)
	_wav = PackedByteArray()
	_wave_info.text = message
	_file.disabled = false
	_send.disabled = true
	_record.text = "同意并录音"

func _recorded(wav: PackedByteArray) -> void:
	set_process(false)
	_wav = wav
	_record.text = "重新录音"
	_file.disabled = false
	_send.disabled = false
	_wave_info.text = "音频 %.1f 秒。将发送至%s。\n转写会替换输入框文字，仍需手动确认炼制。" % [VOICE.duration(wav),_stt_label()]

func _send_wave() -> void:
	if _active or _wav.is_empty():
		return
	var selected := _wav
	_record_win.hide()
	_wav = selected
	_job = {"type":"audio"}
	_submit()
