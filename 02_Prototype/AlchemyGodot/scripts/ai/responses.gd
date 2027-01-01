extends RefCounted
## Single-attempt text transport. No URL, key, headers, tool spec or file path
## comes from the model. The caller supplies one in-memory credential.
const RECORDS := preload("res://scripts/ai/records.gd")
const MODEL := "gpt-5.4-mini"
const MODELS := [MODEL,"gpt-5.4-mini-2026-03-17"]
const HOST := "api.openai.com"
const REQUEST_PATH := "/v1/responses"
const MAX_BODY := 98304
const MAX_TEXT := 8192
const MAX_OUTPUT := 1024
const CONNECT_MS := 15000
const READ_MS := 90000
var _secret := ""
var _identity := ""

func _init(credential := "", connection_id := "") -> void:
	# connection_id is a non-secret ID belonging to the selected connection.
	# No implicit sharing across connections or processes when it is absent.
	if _header_safe(credential):
		_secret = credential
	var label: String = connection_id if not connection_id.is_empty() else Crypto.new().generate_random_bytes(16).hex_encode()
	_identity = RECORDS.encode([HOST,MODEL,label]).sha256_text()

# Cloud HTTP secrets arrive as opaque placeholders. Restrict the Bearer value
# to visible ASCII. Only the service behind the fixed HTTPS route authenticates it.
static func _header_safe(value: String) -> bool:
	return value.length() >= 12 and value.length() <= 1024 \
		and RegEx.create_from_string("^[!-~]+\\z").search(value) != null

func identity() -> String:
	return _identity

func ready() -> bool:
	return not _secret.is_empty()

func disconnect_key() -> void:
	_secret = ""
	_identity = ""

func _dial(client: HTTPClient) -> Error:
	var proxy := OS.get_environment("HTTPS_PROXY")
	var match_proxy := RegEx.create_from_string("^http://([a-zA-Z0-9.-]+):([0-9]{1,5})/?\\z").search(proxy)
	if match_proxy != null:
		var port := int(match_proxy.get_string(2))
		if port < 1 or port > 65535:
			return ERR_INVALID_PARAMETER
		client.set_https_proxy(match_proxy.get_string(1),port)
	var options := TLSOptions.client()
	var custom := OS.get_environment("SSL_CERT_FILE")
	if not custom.is_empty():
		var ca := X509Certificate.new()
		if not custom.is_absolute_path() or not FileAccess.file_exists(custom) or ca.load(custom) != OK:
			return ERR_UNCONFIGURED
		options = TLSOptions.client(ca)
	return client.connect_to_host(HOST,443,options)

func _headers() -> PackedStringArray:
	return PackedStringArray(["Authorization: Bearer " + _secret,"Content-Type: application/json","Accept: application/json","Accept-Encoding: identity"])

func _body(task: Dictionary) -> PackedByteArray:
	if not task.get("input") is String or not task.get("instructions") is String or not task.get("schema") is Dictionary \
			or not task.get("name") is String or task.input.is_empty() or task.instructions.is_empty() or task.schema.is_empty():
		return PackedByteArray()
	var payload := {"model":MODEL,"store":false,"stream":false,"max_output_tokens":MAX_OUTPUT,
		"reasoning":{"effort":"low"},"instructions":task.instructions,"input":task.input,
		"text":{"format":{"type":"json_schema","strict":true,"name":task.name,"schema":task.schema}}}
	var data := JSON.stringify(payload,"",false)
	if data.length()>32768 or (not _secret.is_empty() and data.contains(_secret)):
		return PackedByteArray()
	return data.to_utf8_buffer()

func _connect(client: HTTPClient, tree: SceneTree) -> bool:
	if _dial(client) != OK:
		return false
	var until := Time.get_ticks_msec() + CONNECT_MS
	while Time.get_ticks_msec() < until:
		if client.poll() != OK:
			break
		match client.get_status():
			HTTPClient.STATUS_CONNECTED:
				return true
			HTTPClient.STATUS_RESOLVING,HTTPClient.STATUS_CONNECTING:
				await tree.process_frame
			_:
				break
	client.close()
	return false

func exchange(tree: SceneTree, task: Dictionary, before_send: Callable) -> Dictionary:
	if not ready():
		return {"state":"unconfigured"}
	var body := _body(task)
	if body.is_empty():
		return {"state":"invalid_request"}
	var client := HTTPClient.new()
	if not await _connect(client,tree):
		return {"state":"unsent"}
	if not ready() or not before_send.is_valid() or not before_send.call():
		client.close()
		return {"state":"cancelled"}
	# No await, application callback or automatic retry below this boundary.
	if client.request_raw(HTTPClient.METHOD_POST,REQUEST_PATH,_headers(),body) != OK:
		client.close()
		return {"state":"unknown"}
	var reply := await _receive(client,tree)
	client.close()
	return reply

func _receive(client: HTTPClient, tree: SceneTree) -> Dictionary:
	var until := Time.get_ticks_msec() + READ_MS
	var code := -1
	var length := -1
	var chunked := false
	var bytes := PackedByteArray()
	while Time.get_ticks_msec() < until:
		if client.poll() != OK:
			break
		if code == -1 and client.has_response():
			code = client.get_response_code()
			length = client.get_response_body_length()
			chunked = client.is_response_chunked()
			var headers := client.get_response_headers_as_dictionary()
			if code == 429:
				var delay := 30
				for key: String in headers:
					if key.to_lower() == "retry-after" and str(headers[key]).is_valid_int():
						delay = clampi(int(headers[key]),1,600)
				return {"state":"limited","delay":delay}
			if code != 200:
				return {"state":"unknown" if code >= 500 or code in [408,409] else "rejected","http":code}
			if length > MAX_BODY or length == 0 or (length < 0 and not chunked):
				return {"state":"unknown"}
		match client.get_status():
			HTTPClient.STATUS_REQUESTING:
				await tree.process_frame
			HTTPClient.STATUS_BODY:
				var part := client.read_response_body_chunk()
				if part.size() + bytes.size() > MAX_BODY:
					return {"state":"unknown"}
				bytes.append_array(part)
				# HTTPClient has verified framing here. A second poll can lose
				# this state when the peer closes just after its final chunk.
				if client.get_status() == HTTPClient.STATUS_CONNECTED:
					if code == 200 and (chunked or bytes.size() == length):
						return decode(bytes)
					return {"state":"unknown"}
				if part.is_empty():
					await tree.process_frame
			HTTPClient.STATUS_CONNECTED:
				if code == 200 and not bytes.is_empty() and (chunked or bytes.size() == length):
					return decode(bytes)
				break
			_:
				break
	return {"state":"unknown"}

static func _json(text: String) -> Variant:
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data

static func _number(n: Variant) -> bool:
	return (n is int or n is float) and is_finite(n) and n >= 0 and n <= 1000000 and n == floorf(n)

# Only compact, bounded counters are legal in a recovered fee receipt.
# Unknown usage is distinct from a confirmed pair of zero counts.
static func valid_usage(value: Variant) -> bool:
	return value is Dictionary and (value.is_empty() or (value.size()==2 and _number(value.get("input")) \
		and _number(value.get("output")) and _number(value.input+value.output)))

static func decode(bytes: PackedByteArray) -> Dictionary:
	var bad := {"state":"unknown"}
	if bytes.is_empty() or bytes.size() > MAX_BODY:
		return bad
	var text := bytes.get_string_from_utf8()
	if text.to_utf8_buffer() != bytes:
		return bad
	var reply: Variant = _json(text)
	if not reply is Dictionary or reply.get("object") != "response" or reply.get("model") not in MODELS \
			or not reply.get("id") is String or RegEx.create_from_string("^resp_[a-zA-Z0-9_-]{4,128}\\z").search(reply.id) == null:
		return bad
	# Receipt metadata is kept even for an unusable confirmed return.
	var receipt := {"state":"invalid","response":reply.id.sha256_text(),"model":reply.model,"usage":{}}
	var u: Variant = reply.get("usage")
	if u is Dictionary and _number(u.get("input_tokens")) and _number(u.get("output_tokens")) and _number(u.get("total_tokens")) \
			and u.input_tokens+u.output_tokens == u.total_tokens:
		receipt.usage = {"input":int(u.input_tokens),"output":int(u.output_tokens)}
	if reply.get("status") != "completed" or reply.get("error") != null or reply.get("incomplete_details") != null \
			or not reply.get("output") is Array or reply.output.size() > 3:
		return receipt
	var value := ""
	for item in reply.output:
		if not item is Dictionary:
			return receipt
		if item.get("type") == "reasoning":
			continue
		if item.get("type") != "message" or item.get("status") != "completed" or item.get("role") != "assistant" \
				or not item.get("content") is Array or item.content.size() != 1 or not value.is_empty():
			return receipt
		var content: Variant = item.content[0]
		if not content is Dictionary or content.get("type") != "output_text" or not content.get("text") is String \
				or content.text.is_empty() or content.text.to_utf8_buffer().size() > MAX_TEXT:
			return receipt
		value = content.text
	var parsed: Variant = _json(value)
	if parsed is Dictionary:
		receipt.state = "returned"
		receipt.output = parsed
	return receipt
