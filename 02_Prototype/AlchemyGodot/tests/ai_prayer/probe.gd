extends SceneTree
## No key, no generation. Confirm that the production HTTPS path can reach
## the OpenAI API before anyone supplies an ephemeral credential.
const PROVIDER := preload("res://scripts/ai/responses.gd")

func _initialize() -> void:
	if not "--probe-official" in OS.get_cmdline_user_args() or not OS.has_feature("editor"):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var provider := PROVIDER.new()
	var client := HTTPClient.new()
	var connected := await provider._connect(client,self)
	if not connected:
		print("OPENAI_PROBE tls=false")
		quit(1)
		return
	var sent := client.request_raw(HTTPClient.METHOD_GET,"/v1/models",PackedStringArray(["Accept: application/json"]),PackedByteArray())
	var state := {}
	if sent == OK:
		state = await provider._receive(client,self)
	client.close()
	print("OPENAI_PROBE tls=true http=",state.get("http",0)," no_credential=true generations=0")
	quit(0 if state.get("http")==401 else 1)
