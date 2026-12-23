extends SceneTree
## 本测试只向本进程的临时回环端口发送合成样本，不访问真实模型、账号或录音设备。
const Provider := preload("res://scripts/ai_alchemy/network/provider.gd")
const Voice := preload("res://scripts/ai_alchemy/network/voice.gd")
const Wav := preload("res://scripts/ai_alchemy/network/wav.gd")
const SCHEMA := {
	"type":"object", "properties":{"name":{"type":"string"}},
	"required":["name"], "additionalProperties":false
}
const WISH := "连锁的冰晶"
const SCRIPT := "{\"name\":\"冰链\"}"
const DUMMY := "fixture.private"
const NOTE := "private note"
const MOCK := {"done":true, "done_reason":"stop", "message":{"role":"assistant", "content":SCRIPT}}

class Loopback extends Provider:
	var port := 0
	var target := ""
	var calls := 0
	var force_error := false
	var fixture_timeout := 2.0

	func _send(url: String, headers: PackedStringArray, body: PackedByteArray) -> Error:
		target = url
		calls += 1
		if force_error:
			return ERR_UNAVAILABLE
		_request.timeout = fixture_timeout
		return super._send("http://127.0.0.1:%d/test" % port, headers, body)

class FakeMic extends Voice.Microphone:
	var events := []
	var rate := 8000
	var permitted := true
	var chunk := PackedVector2Array()

	func available() -> bool:
		return true

	func activate(enabled: bool) -> Error:
		events.append(enabled)
		return ERR_UNAUTHORIZED if enabled and not permitted else OK

	func sample_rate() -> int:
		return rate

	func frames() -> PackedVector2Array:
		var out := chunk
		chunk = PackedVector2Array()
		return out

	func supply(value: float) -> void:
		chunk.resize(rate >> 1)
		chunk.fill(Vector2(value, value))

var client := Loopback.new()
var server := TCPServer.new()
var failures := 0
var checks := 0
var results := []
var errors := []
var recordings := []
var wire_header := ""
var wire_data := PackedByteArray()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_microphone()
	_test_wav()
	if server.listen(0, "127.0.0.1") != OK:
		push_error("Loopback fixture could not start")
		quit(1)
		return
	client.port = server.get_local_port()
	root.add_child(client)
	client.completed.connect(func(value: String): results.append(value))
	client.failed.connect(func(message: String): errors.append(message))
	_rejected()
	await _malformed_envelopes()
	await _requests()
	await _negative()
	await _cancel_and_retry()
	_request()
	client.free()
	await process_frame
	check(results.is_empty() and errors.is_empty(), "leaving the book cancels in-flight work")
	server.stop()
	print("AI_NETWORK checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func _test_microphone() -> void:
	var v := Voice.new()
	var fake := FakeMic.new()
	v._device = fake
	v.recorded.connect(func(wav: PackedByteArray): recordings.append(wav))
	v.failed.connect(func(message: String): errors.append(message))
	var before: bool = ProjectSettings.get_setting(Voice.INPUT_SETTING)
	root.add_child(v)
	check(fake.events.is_empty() and not v.is_recording(), "no mic until explicit start")
	v.start_recording()
	check(ProjectSettings.get_setting(Voice.INPUT_SETTING) and v.is_recording(), "mic switch on demand")
	fake.supply(0.5)
	v._process(0.1)
	v.stop_recording()
	check(fake.events == [true,false] and recordings.size() == 1 and errors.is_empty(), "stop returns PCM exactly once")
	check(Voice.duration(recordings[0]) == 0.5 and recordings[0].decode_s16(44) == 16384, "mono sample and duration")
	check(ProjectSettings.get_setting(Voice.INPUT_SETTING) == before, "restore project setting on stop")
	v.start_recording()
	fake.supply(0.0)
	v.stop_recording()
	check(errors.size() == 1 and not v.is_recording() and recordings.size() == 1, "silence blocked")
	v.start_recording()
	fake.supply(0.5)
	v._process(0.1)
	v.cancel()
	check(errors.size() == 1 and recordings.size() == 1 and not v.is_recording(), "cancel is silent")
	v.start_recording()
	v.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(errors.size() == 2 and not v.is_recording() and recordings.size() == 1, "background discards voice")
	fake.permitted = false
	v.start_recording()
	check(errors.size() == 3 and not v.is_recording() and not fake.events.back(), "permission denied releases input")
	fake.permitted = true
	v.start_recording()
	fake.supply(0.5)
	v._process(0.1)
	v._start_ms -= Voice.MAX_SECONDS * 1000
	v._process(0.1)
	check(recordings.size() == 2 and not v.is_recording(), "time limit ends recording and awaits confirmation")
	v.start_recording()
	var second := Voice.new()
	second._device = FakeMic.new()
	root.add_child(second)
	second.start_recording()
	check(not second.is_recording() and v.is_recording(), "one recorder owns the input")
	second.free()
	fake.rate = 96000
	v._process(0.1)
	check(not v.is_recording() and errors.size() == 4, "device change aborts capture")
	v.start_recording()
	check(not v.is_recording() and errors.size() == 5, "unsupported rate aborts startup")
	fake.rate = 8000
	v.start_recording()
	v._start_ms -= 2100
	v._process(0.1)
	check(errors.size() == 6 and not v.is_recording(), "stalled device releases input")
	v.start_recording()
	v.free()
	check(not fake.events.back() and ProjectSettings.get_setting(Voice.INPUT_SETTING) == before, "exit tree releases mic")
	errors.clear()

func _metadata() -> PackedByteArray:
	var clip: PackedByteArray = recordings[0].duplicate()
	clip.append_array("LIST".to_ascii_buffer())
	var note := NOTE.to_ascii_buffer()
	var offset := clip.size()
	clip.resize(offset + 4)
	clip.encode_u32(offset, note.size())
	clip.append_array(note)
	clip.encode_u32(4, clip.size() - 8)
	return clip

func _test_wav() -> void:
	var clip := _metadata()
	check(Wav.sanitize(clip).wav == recordings[0], "ancillary metadata removed")
	for cut in [0, 5, 20, 43, 44, clip.size() - 1]:
		check(not Wav.sanitize(clip.slice(0, cut)).ok, "short read rejected %d" % cut)
	for offset in [0, 4, 8, 12, 16, 20, 22, 24, 28, 32, 34, 36, 40]:
		var bad := clip.duplicate()
		bad.encode_u32(offset, 0xffffffff)
		check(not Wav.sanitize(bad).ok, "malformed WAV field %d" % offset)
	var samples := PackedByteArray()
	samples.resize(12 * 48000 * 4)
	samples.encode_s16(0, 6000)
	check(Wav.sanitize(Wav.pack(samples,48000,2)).ok, "maximum stereo length accepted")
	samples.resize(samples.size()+4)
	check(not Wav.sanitize(Wav.pack(samples,48000,2)).ok, "first extra stereo frame rejected")
	samples.resize(Wav.MAX_BYTES + 1)
	check(not Wav.sanitize(samples).ok, "over budget file")
	check(not Voice.read_wav("res://project.godot").ok and not Voice.read_wav("//example/sample.wav").ok, "reject nonlocal paths")
	samples.resize(16000)
	samples.fill(0)
	check(not Wav.sanitize(Wav.pack(samples,8000,1)).ok, "reject silent upload")
	var temp := ProjectSettings.globalize_path("user://test-" + str(Time.get_ticks_usec()) + ".wav")
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file != null:
		file.store_buffer(clip)
		file.close()
		check(Voice.read_wav(temp).wav == recordings[0], "file picker path returns only PCM")
		DirAccess.remove_absolute(temp)
	else:
		check(false,"test profile must be writable")

func _request(service := "ollama") -> void:
	results.clear()
	errors.clear()
	var model := Provider.DEFAULT_OLLAMA if service == "ollama" else Provider.DEFAULT_OPENAI
	client.generate(service, model, DUMMY, "只返回技能 JSON", WISH, SCHEMA)

func _rejected() -> void:
	for bad in ["https://example", "../model", "my-cloud:v1", "MODEL:CLOUD", "xyz\nbad", "a".repeat(97), ""]:
		client.generate("ollama",bad,"","rule",WISH,SCHEMA)
	client.generate("unknown","x",DUMMY,"rule",WISH,SCHEMA)
	client.generate("openai","x","","rule",WISH,SCHEMA)
	client.generate("openai","x","header\r\nbad","rule",WISH,SCHEMA)
	client.generate("openai","x",DUMMY,"rule","a".repeat(4097),SCHEMA)
	client.generate("openai","x",DUMMY,"rule",DUMMY,SCHEMA)
	client.transcribe("openai","x",DUMMY,PackedByteArray())
	check(errors.size() == 13 and not client.is_busy() and client.calls == 0, "local validation blocks invalid calls")
	client.force_error = true
	_request()
	check(errors.size() == 1 and not client.is_busy(), "failed start releases request")
	client.force_error = false

func _malformed_envelopes() -> void:
	# Invalid dynamic types must not throw or strand the workbench in "busy".
	for invalid in [1, true, false, null, {}, [], -1.5]:
		for reply in [{"status":invalid}, {"status":"completed", "output":[{"type":invalid}]},
				{"status":"completed", "output":[{"type":"message","role":invalid}]},
				{"status":"completed", "output":[{"type":"message","role":"assistant","content":[{"type":invalid}]}]},
				{"done":invalid}, {"done":true,"done_reason":invalid}, {"done":true,"message":{"role":invalid}},
				{"text":invalid}]:
			var service := "ollama" if reply.has("done") else "openai"
			_probe(JSON.stringify(reply).to_utf8_buffer(), service, reply.has("text"))
		await process_frame
	for invalid in ["", "a".repeat(Provider.MAX_TRANSCRIPT+1), "隐藏\u202e字符"]:
		_probe(JSON.stringify({"text":invalid}).to_utf8_buffer(), "ollama", true)
	_probe("{\"text\":\"abc\\u0000def\"}".to_utf8_buffer(), "openai", true)
	for bytes in [[0], [0x80], [0xc0, 0x80], [0xe0, 0x80, 0x80], [0xed, 0xa0, 0x80],
			[0xf0, 0x80, 0x80, 0x80], [0xf4, 0x90, 0x80, 0x80], [0xf5], [0xc2], [0xe1, 0x28, 0x80]]:
		_probe(PackedByteArray(bytes), "openai", false)
	check(Provider._valid_utf8("Å 冰 𠮷".to_utf8_buffer()), "valid UTF-8 including supplementary characters")
	_probe("[".repeat(2000).to_utf8_buffer(), "openai", false)

func _probe(body: PackedByteArray, service: String, audio: bool) -> void:
	results.clear()
	errors.clear()
	client._request = HTTPRequest.new()
	client.add_child(client._request)
	client._receive(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), body,
			client._request.get_instance_id(), service, audio)
	check(results.is_empty() and errors.size() == 1 and not client.is_busy(), "malformed envelope refused once")

func _requests() -> void:
	_request()
	check(client.target == "http://127.0.0.1:11434/api/chat", "fixed Ollama route")
	check(client._request.max_redirects == 0 and client._request.body_size_limit == Provider.MAX_BODY, "HTTP protections")
	await _serve(MOCK)
	var payload = JSON.parse_string(wire_data.get_string_from_utf8())
	check(results == [SCRIPT] and errors.is_empty(), "Ollama completed")
	check("authorization" not in wire_header.to_lower() and DUMMY not in wire_data.get_string_from_utf8(), "local call contains no key")
	check(payload.format == SCHEMA and not payload.stream and not payload.think and payload.messages[1].content == WISH, "Ollama schema and wish")
	_request("openai")
	check(client.target == "https://api.openai.com/v1/responses", "fixed OpenAI route")
	await _serve({"status":"completed", "output":[{"type":"reasoning"},
		{"type":"message","role":"assistant","content":[{"type":"output_text","text":SCRIPT}]}]})
	payload = JSON.parse_string(wire_data.get_string_from_utf8())
	check("Bearer " + DUMMY in wire_header and DUMMY not in wire_data.get_string_from_utf8(), "key only in authorization")
	check(payload.text.format.schema == SCHEMA and payload.text.format.strict and not payload.store \
		and payload.input == WISH and not payload.has("tools"), "OpenAI strict Responses schema")
	check(results == [SCRIPT] and errors.is_empty(), "OpenAI extracts assistant message")
	for service in ["openai","ollama"]:
		results.clear()
		client.transcribe(service,Provider.DEFAULT_OLLAMA,DUMMY,_metadata())
		var dest := "https://api.openai.com" if service == "openai" else "http://127.0.0.1:11434"
		check(client.target == dest + "/v1/audio/transcriptions", "fixed transcription route " + service)
		await _serve({"text":WISH})
		var form := wire_data.get_string_from_ascii()
		var speech_model := Provider.OPENAI_AUDIO if service == "openai" else Provider.DEFAULT_OLLAMA
		check("multipart/form-data; boundary=" in wire_header and speech_model in form and "spell.wav" in form \
			and NOTE not in form and (DUMMY in wire_header) == (service == "openai"), "private multipart " + service)
		var start := form.find("RIFF")
		var end := start + (recordings[0] as PackedByteArray).size()
		check(start >= 0 and wire_data.slice(start, end) == recordings[0] and wire_data.slice(end).get_string_from_ascii().begins_with("\r\n--"), "exact canonical WAV bytes")
		check(results == [WISH] and errors.is_empty(), "transcription " + service)

func _negative() -> void:
	for code in [400,401,403,404,413,429,503]:
		_request("openai")
		await _serve({"error":DUMMY},code)
		check(errors.size() == 1 and results.is_empty() and DUMMY not in errors[0], "safe HTTP failure %d" % code)
	for invalid in [{"status":"incomplete"}, {"status":"completed", "output":[1]}, {"status":"completed","output":[
			{"type":"message","role":"assistant","content":[{"type":"refusal","refusal":DUMMY}]}]},
			"not JSON", "x".repeat(Provider.MAX_BODY+1)]:
		_request("openai")
		await _serve(invalid)
		check(results.is_empty() and errors.size() == 1 and DUMMY not in errors[0], "unusable response")
	for invalid in [{"done":false}, {"done":true,"message":{"role":"tool","content":SCRIPT}},
			{"done":true,"message":{"role":"assistant","content":"a".repeat(Provider.MAX_OUTPUT+1)}}]:
		_request()
		await _serve(invalid)
		check(results.is_empty() and errors.size() == 1, "invalid local responses never compile")
	_request("openai")
	await _serve({},302)
	check(results.is_empty() and errors.size() == 1 and "重定向" in errors[0] and not server.is_connection_available(), "no redirects")
	_request()
	await _serve({},-2)
	check(results.is_empty() and errors.size() == 1 and "Ollama" in errors[0], "interrupted local connection")
	client.fixture_timeout = 0.15
	_request()
	await _serve({},0)
	check(errors.size() == 1 and "超时" in errors[0] and not client.is_busy(), "timeout releases request")
	client.fixture_timeout = 2.0

func _cancel_and_retry() -> void:
	_request()
	var calls := client.calls
	var previous := client._request.get_instance_id()
	_request("openai")
	check(calls == client.calls and client.is_busy(), "double click cannot charge twice")
	await _serve({},-1)
	check(not client.is_busy() and errors.is_empty() and results.is_empty(), "cancel no callback")
	_request()
	client._receive(0,401,PackedStringArray(),PackedByteArray(),previous,"openai",false)
	check(client.is_busy() and errors.is_empty(), "stale callback ignored")
	await _serve(MOCK)
	check(results == [SCRIPT] and errors.is_empty() and not client.is_busy(), "manual retry succeeds")

func _serve(reply: Variant, status := 200) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	var socket: StreamPeerTCP
	var buffer := PackedByteArray()
	var want := -1
	var cut := -1
	wire_header = ""
	wire_data.clear()
	while Time.get_ticks_msec() < deadline and client.is_busy():
		await process_frame
		if socket == null:
			if not server.is_connection_available():
				continue
			socket = server.take_connection()
		socket.poll()
		var n := socket.get_available_bytes()
		if n <= 0:
			continue
		buffer.append_array(socket.get_data(n)[1])
		if cut == -1:
			var ascii := buffer.get_string_from_ascii()
			cut = ascii.find("\r\n\r\n")
			if cut == -1:
				continue
			cut += 4
			wire_header = ascii.left(cut)
			for line in wire_header.to_lower().split("\r\n"):
				if line.begins_with("content-length:"):
					want = int(line.get_slice(":",1).strip_edges())
		if want >= 0 and buffer.size() >= cut + want:
			wire_data = buffer.slice(cut, cut + want)
			break
	check(want > 0 and wire_data.size() == want, "fixture received complete HTTP POST")
	if status == -2:
		socket.disconnect_from_host()
	elif status < 0:
		client.cancel()
	elif status > 0 and socket != null:
		var content: String = reply if reply is String else JSON.stringify(reply)
		var bytes := content.to_utf8_buffer()
		var header := "HTTP/1.1 %d Test\r\nContent-Type: application/json\r\nContent-Length: %d\r\n" % [status,bytes.size()]
		if status == 302:
			header += "Location: http://127.0.0.1:%d/redirect\r\n" % client.port
		var response := (header + "Connection: close\r\n\r\n").to_ascii_buffer()
		response.append_array(bytes)
		socket.put_data(response)
	while client.is_busy() and Time.get_ticks_msec() < deadline:
		await process_frame
	if socket != null:
		socket.disconnect_from_host()
	check(not client.is_busy(), "fixture delivered result before deadline")
