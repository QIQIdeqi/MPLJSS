extends Node
## In-process HTTP fixture, exclusively on IPv4 loopback, never given an API
## credential. Exercises the same request_raw, receive and decode code paths.
const PROVIDER := preload("res://scripts/ai/responses.gd")
const F := preload("res://tests/ai_prayer/fixture.gd")
var server := TCPServer.new()
var peers := []
var requests := []
var errors := []
var mode := "ok"
var hold := false
var peak := 0
var serial := ""
var last_id := ""

class Local extends PROVIDER:
	var port := -1
	var offline := false
	var dials := 0
	func _init(port_number: int, alias: String) -> void:
		super("",alias)
		port = port_number
	func ready() -> bool:
		return not identity().is_empty() and OS.has_feature("editor") and ("--migration-test" in OS.get_cmdline_user_args() or "--prayer-isolated" in OS.get_cmdline_user_args())
	func _dial(client: HTTPClient) -> Error:
		dials += 1
		return ERR_CANT_CONNECT if offline else client.connect_to_host("127.0.0.1",port)
	func _headers() -> PackedStringArray:
		return PackedStringArray(["Content-Type: application/json","Accept: application/json"])

func open() -> bool:
	process_mode = Node.PROCESS_MODE_ALWAYS
	serial = Crypto.new().generate_random_bytes(8).hex_encode()
	return OS.has_feature("editor") and ("--migration-test" in OS.get_cmdline_user_args() or "--prayer-isolated" in OS.get_cmdline_user_args()) and server.listen(0,"127.0.0.1")==OK

func transport(alias := "private-slot") -> Local:
	return Local.new(server.get_local_port(),alias)

func _exit_tree() -> void:
	for peer in peers:
		peer.client.disconnect_from_host()
	server.stop()

func _process(_delta: float) -> void:
	while server.is_connection_available():
		var conn := server.take_connection()
		peers.append({"client":conn,"bytes":PackedByteArray(),"ready":false})
	for peer in peers.duplicate():
		var client: StreamPeerTCP = peer.client
		client.poll()
		if client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			peers.erase(peer)
			continue
		if not peer.ready:
			var n := client.get_available_bytes()
			if n <= 0:
				continue
			peer.bytes.append_array(client.get_data(n)[1])
			var size: int = peer.bytes.size()
			var position: int = -1
			for i in range(3,size):
				if peer.bytes[i]==10 and peer.bytes[i-1]==13 and peer.bytes[i-2]==10 and peer.bytes[i-3]==13:
					position=i+1
					break
			if position < 0:
				continue
			var header: String = peer.bytes.slice(0,position).get_string_from_ascii().to_lower()
			var length := 0
			for line in header.split("\r\n"):
				if line.begins_with("content-length:"):
					length = int(line.get_slice(":",1).strip_edges())
			if size < position+length:
				continue
			if not header.begins_with("post /v1/responses http/") or "authorization:" in header:
				errors.append("request headers")
			var request: Dictionary = JSON.parse_string(peer.bytes.slice(position).get_string_from_utf8())
			var facts: Dictionary = JSON.parse_string(request.input)
			if request.model != PROVIDER.MODEL or request.stream or request.store or not request.text.format.strict \
					or request.text.format.schema.additionalProperties or facts.size()!=4 or facts.has("trade_table") or request.text.format.name!="prayer_v2" or request.has("tools"):
				errors.append("strict format")
			peer.facts = facts
			peer.ready = true
			peer.mode = mode
			requests.append(facts.wish)
			peer.number = requests.size()
			peak = maxi(peak,peers.filter(func(j): return j.ready).size())
		if peer.ready and not hold:
			_reply(peer)
			peers.erase(peer)

func _reply(peer: Dictionary) -> void:
	var client: StreamPeerTCP = peer.client
	var behavior: String = peer.mode
	if behavior == "drop":
		client.disconnect_from_host()
		return
	var code: int = {"redirect":307,"rejected":400,"limited":429,"server":502}.get(behavior,200)
	var id := "resp_"+serial+"_"+str(peer.number)
	if behavior == "duplicate":
		id = last_id
	last_id = id
	var gap: String = {"unsupported":"effect","balance":"balance"}.get(behavior,"none")
	var plan := {"possible":gap=="none","gap":gap}
	for i in peer.facts.bottles.size():
		var key := "b%d"%i
		var d := F.DESIGN.duplicate()
		d.name = ["凝霞","凝霜","垂露引星"][i]
		if "far" in peer.facts.bottles[key].options.aim:
			d.aim = "far"
		if "reach" in peer.facts.bottles[key].options.focus:
			d.focus = "reach"
		if behavior == "kinetic":
			d.contact = "push_slow"
			d.charge = "held"
		if behavior == "recovery":
			d.name = "还露"
			d.aim = "native"
			d.when = "ready"
			d.focus = "native"
			d.contact = "push_heal"
		if behavior == "price":
			d.degree = 2
		if behavior == "malicious":
			d.script = "disallowed"
		plan[key] = d if plan.possible else null
	var output := {"type":"message","role":"assistant","status":"completed",
		"content":[{"type":"output_text","text":JSON.stringify(plan)}]}
	var envelope := {"id":id,"object":"response","model":PROVIDER.MODELS[1],"status":"completed","error":null,
		"usage":{"input_tokens":620,"output_tokens":79,"total_tokens":699},
		"output":[{"type":"reasoning"},output]}
	match behavior:
		"incomplete": envelope.status = "incomplete"
		"refused": output.content[0] = {"type":"refusal"}
		"tool": envelope.output.append({"type":"function_call"})
		"double": envelope.output.append(output)
		"model": envelope.model = "unexpected"
	var body := JSON.stringify(envelope).to_utf8_buffer()
	if behavior == "garbled":
		body = "{".to_ascii_buffer()
	if behavior == "large":
		body = "a".repeat(PROVIDER.MAX_BODY+1).to_ascii_buffer()
	var headers := "HTTP/1.1 %d Test\r\nContent-Type: application/json\r\nConnection: keep-alive\r\n" % code
	if behavior in ["complete_close","chunked_close"]:
		headers = headers.replace("keep-alive","close")
	if behavior == "limited":
		headers += "Retry-After: 1\r\n"
	if behavior == "redirect":
		headers += "Location: http://127.0.0.1:%d/forbidden\r\n" % server.get_local_port()
	var data := PackedByteArray()
	if behavior in ["chunked","chunked_close","chunked_cut"]:
		data = (headers+"Transfer-Encoding: chunked\r\n\r\n%x\r\n"%body.size()).to_ascii_buffer()
		data.append_array(body)
		data.append_array(("\r\n" if behavior=="chunked_cut" else "\r\n0\r\n\r\n").to_ascii_buffer())
	else:
		data = (headers+"Content-Length: %d\r\n\r\n"%body.size()).to_ascii_buffer()
		data.append_array(body.slice(0,15) if behavior=="cut" else body)
	client.put_data(data)
	if behavior in ["cut","complete_close","chunked_close","chunked_cut"]:
		client.disconnect_from_host()
	else:
		# Keep the socket alive until HTTPClient verifies the body framing.
		_release_when_done(client)

func _release_when_done(client: StreamPeerTCP) -> void:
	for i in 120:
		client.poll()
		if client.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
			return
		await get_tree().process_frame
	client.disconnect_from_host()
