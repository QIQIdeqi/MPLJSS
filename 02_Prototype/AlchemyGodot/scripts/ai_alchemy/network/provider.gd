extends Node
## 一次只发送一个已确认的请求。响应仍是外部数据，须由技能编译器校验后才能使用。
signal completed(value: String)
signal failed(message: String)

const WAV := preload("res://scripts/ai_alchemy/network/wav.gd")
const DEFAULT_OPENAI := "gpt-5.4-mini"
const DEFAULT_OLLAMA := "gemma4:e2b"
const OPENAI_AUDIO := "gpt-transcribe"
const MAX_BODY := 98304
const MAX_OUTPUT := 4096
const MAX_TRANSCRIPT := 240
const MAX_TOKENS := 2048
const BAD_REPLY := "服务返回格式不符，请检查模型或重试。"
const TRUNCATED := "模型未完成回答，请简化咒语或更换模型。"
const REFUSED := "模型拒绝了本次炼制，请换一种描述。"
const MODEL_CHARS := "abcdefghijklmnopqrstuvwxyz0123456789._-"

var _request: HTTPRequest

func is_busy() -> bool:
	return _request != null

func cancel() -> void:
	if _request != null:
		var previous := _request
		_request = null
		previous.cancel_request()
		previous.queue_free()

func _exit_tree() -> void:
	cancel()

func generate(service: String, model: String, key: String, instructions: String, input: String, schema: Dictionary) -> void:
	if not _ready_for_request(service, model, key):
		return
	if input.strip_edges().is_empty() or input.to_utf8_buffer().size() > 4096 \
			or instructions.is_empty() or instructions.length() > 8192 or schema.is_empty():
		failed.emit("请缩短或补充咒语，并检查生成规则。")
		return
	if (key.length() >= 8 and key in input) or _looks_like_key(input):
		failed.emit("咒语中疑似包含密钥，已阻止发送。")
		return
	var payload: Dictionary
	if service == "openai":
		payload = {
			"model":model, "store":false, "stream":false, "max_output_tokens":MAX_TOKENS,
			"instructions":instructions, "input":input,
			"text":{"format":{"type":"json_schema", "name":"alchemy_spell", "strict":true, "schema":schema}}
		}
	else:
		payload = {
			"model":model, "stream":false, "format":schema, "think":false,
			"messages":[{"role":"system", "content":instructions + "\nJSON Schema:\n" + JSON.stringify(schema,"",false)},
				{"role":"user", "content":input}],
			"options":{"temperature":0.35, "num_predict":MAX_TOKENS, "num_ctx":8192}
		}
	var body := JSON.stringify(payload,"",false).to_utf8_buffer()
	if body.size() > MAX_BODY:
		failed.emit("生成规则超出长度限制，未发送。")
		return
	_post(service, key, false, "application/json", body)

func transcribe(service: String, model: String, key: String, wav: PackedByteArray) -> void:
	var audio_model := OPENAI_AUDIO if service == "openai" else model
	if not _ready_for_request(service, audio_model, key):
		return
	var clean := WAV.sanitize(wav)
	if not clean.ok:
		failed.emit(clean.error)
		return
	var boundary := "MPLJSS-" + Crypto.new().generate_random_bytes(18).hex_encode()
	var body := ("--%s\r\nContent-Disposition: form-data; name=\"model\"\r\n\r\n%s\r\n" \
			% [boundary, audio_model]).to_ascii_buffer()
	body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"spell.wav\"\r\nContent-Type: audio/wav\r\n\r\n" \
			% boundary).to_ascii_buffer())
	body.append_array(clean.wav)
	body.append_array(("\r\n--%s--\r\n" % boundary).to_ascii_buffer())
	_post(service, key, true, "multipart/form-data; boundary=" + boundary, body)

static func valid_model(service: String, model: String) -> bool:
	if service not in ["openai", "ollama"] or model.is_empty() or model.length() > 96:
		return false
	var name_lower := model.to_lower()
	if name_lower.begins_with("sk-") or ".." in name_lower or (service == "ollama" and "cloud" in name_lower):
		return false
	var allowed := MODEL_CHARS + (":" if service == "ollama" else "")
	for c in name_lower:
		if c not in allowed:
			return false
	return true

static func _looks_like_key(value: String) -> bool:
	var pattern := RegEx.create_from_string("(?i)\\bsk-[a-z0-9_-]{16,}")
	return pattern.search(value) != null

func _ready_for_request(service: String, model: String, key: String) -> bool:
	if is_busy(): # Ignore repeated clicks while the original request owns the UI.
		return false
	if not is_inside_tree() or not valid_model(service, model):
		failed.emit("请检查服务和模型名。Ollama 只接受本机模型名。")
		return false
	if service == "openai":
		if key.length() < 8 or key.length() > 512:
			failed.emit("请先配置本次使用的 OpenAI API 密钥。")
			return false
		for c in key.to_lower():
			if c not in MODEL_CHARS:
				failed.emit("密钥格式不正确，请检查空格或换行。")
				return false
	return true

func _post(service: String, key: String, audio: bool, content_type: String, body: PackedByteArray) -> void:
	var headers := PackedStringArray(["Content-Type: " + content_type, "Accept: application/json"])
	var url: String
	if service == "openai":
		headers.append("Authorization: Bearer " + key)
		url = "https://api.openai.com/v1/" + ("audio/transcriptions" if audio else "responses")
	else:
		url = "http://127.0.0.1:11434/" + ("v1/audio/transcriptions" if audio else "api/chat")
	_request = HTTPRequest.new()
	_request.timeout = 90.0 if service == "openai" else 180.0
	_request.max_redirects = 0
	_request.body_size_limit = MAX_BODY
	_request.accept_gzip = false
	_request.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_request)
	var identity := _request.get_instance_id()
	_request.request_completed.connect(_receive.bind(identity, service, audio), CONNECT_ONE_SHOT)
	if _send(url, headers, body) != OK:
		cancel()
		failed.emit("未能发起请求，请检查连接后重试。")

func _send(url: String, headers: PackedStringArray, body: PackedByteArray) -> Error:
	return _request.request_raw(url, headers, HTTPClient.METHOD_POST, body)

func _receive(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray,
		identity: int, service: String, audio: bool) -> void:
	# A queued completion from a cancelled HTTPRequest must never affect its successor.
	if _request == null or identity != _request.get_instance_id():
		return
	_request.queue_free()
	_request = null
	var error := _transport_error(service, result, status)
	if not error.is_empty():
		failed.emit(error)
		return
	if not _valid_utf8(body):
		failed.emit(BAD_REPLY)
		return
	var decoded := body.get_string_from_utf8()
	var parser := JSON.new()
	if "\\u0000" in decoded or parser.parse(decoded) != OK \
			or not parser.data is Dictionary or parser.data.get("error") != null:
		failed.emit(BAD_REPLY)
		return
	var reply: Dictionary = parser.data
	var value: Variant
	if audio:
		value = reply.get("text")
	elif service == "ollama":
		var message = reply.get("message")
		if not is_same(reply.get("done"), true) or not is_same(reply.get("done_reason", "stop"), "stop"):
			failed.emit(TRUNCATED)
			return
		if message is Dictionary and is_same(message.get("role"), "assistant") and not message.has("tool_calls"):
			value = message.get("content")
	else:
		if not is_same(reply.get("status"), "completed"):
			failed.emit(TRUNCATED)
			return
		var answer := _openai_text(reply.get("output"))
		if answer.has("error"):
			failed.emit(answer.error)
			return
		value = answer.text
	if not value is String or value.strip_edges().is_empty() or _looks_like_key(value):
		failed.emit("未识别到语音，请重新录制或改用文字。" if audio else BAD_REPLY)
		return
	if value.to_utf8_buffer().size() > MAX_OUTPUT or (audio and value.length() > MAX_TRANSCRIPT):
		failed.emit("回答过长，请缩短录音或咒语。")
		return
	if audio:
		value = value.replace("\r"," ").replace("\n"," ").replace("\t"," ")
		for i in value.length():
			var c: int = value.unicode_at(i)
			if c < 32 or (c >= 127 and c <= 159) or c in [0x061c,0x200b,0x200e,0x200f,0xfeff,0xfffd] \
					or (c >= 0x202a and c <= 0x202e) or (c >= 0x2066 and c <= 0x2069):
				failed.emit("转写包含不可显示的字符，请重新录制或改用文字。")
				return
	completed.emit(value.strip_edges())

static func _valid_utf8(body: PackedByteArray) -> bool:
	# Godot logs every bad byte during conversion. Reject malformed input before decoding.
	if body.size() > MAX_BODY:
		return false
	var pos := 0
	while pos < body.size():
		var lead := body[pos]
		pos += 1
		if lead < 0x80:
			if lead < 0x20 and lead not in [9,10,13]:
				return false
			continue
		if lead < 0xc2 or lead > 0xf4:
			return false
		var count := 1 if lead < 0xe0 else (2 if lead < 0xf0 else 3)
		if pos + count > body.size():
			return false
		var first := body[pos]
		if (lead == 0xe0 and first < 0xa0) or (lead == 0xed and first >= 0xa0) \
				or (lead == 0xf0 and first < 0x90) or (lead == 0xf4 and first > 0x8f):
			return false
		for i in count:
			if body[pos + i] < 0x80 or body[pos + i] > 0xbf:
				return false
		pos += count
	return true

static func _openai_text(output: Variant) -> Dictionary:
	if not output is Array:
		return {"error":BAD_REPLY}
	var text := ""
	for item in output:
		if not item is Dictionary:
			return {"error":BAD_REPLY}
		if is_same(item.get("type"), "reasoning"):
			continue
		if not is_same(item.get("type"), "message") or not is_same(item.get("role"), "assistant") \
				or not is_same(item.get("status", "completed"), "completed") or not item.get("content") is Array:
			return {"error":BAD_REPLY}
		for part in item.content:
			if part is Dictionary and is_same(part.get("type"), "refusal"):
				return {"error":REFUSED}
			if not part is Dictionary or not is_same(part.get("type"), "output_text") or not part.get("text") is String \
					or not text.is_empty():
				return {"error":BAD_REPLY}
			text = part.text
	return {"text":text}

static func _transport_error(service: String, result: int, status: int) -> String:
	# Return fixed copy only. Never display a transport's error body, prompt or credentials.
	if result == HTTPRequest.RESULT_TIMEOUT:
		return "等待超时。可手动重试，已发出的请求可能仍会计费。"
	if result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
		return "服务返回的数据过大，已停止接收。"
	if result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED or (status >= 300 and status < 400):
		return "已拒绝服务重定向，请检查连接。"
	if result != HTTPRequest.RESULT_SUCCESS:
		return "无法连接本机 Ollama，请检查服务是否启动。" if service == "ollama" else "无法连接 OpenAI，请检查网络或证书。"
	match status:
		200: return ""
		400, 422: return "服务不支持本次请求，请检查模型是否支持结构化输出或语音。"
		401, 403: return "服务拒绝访问，请检查密钥与模型权限。"
		404: return "未找到模型或接口，请核对模型名称和服务版本。"
		413: return "服务拒绝接收过大的数据，请缩短录音或咒语。"
		429: return "请求过多或额度不足，请检查用量并稍后重试。"
	return "服务暂不可用（HTTP %d），请稍后重试。" % status
