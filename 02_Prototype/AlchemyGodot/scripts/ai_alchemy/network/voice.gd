extends Node
## 点击同意后才启用设备。停止只把 PCM 交给预览页，发送需另行确认。
signal recorded(wav: PackedByteArray)
signal failed(message: String)

const WAV := preload("res://scripts/ai_alchemy/network/wav.gd")
const MAX_SECONDS := WAV.MAX_SECONDS
const INPUT_SETTING := "audio/driver/enable_input"
const NO_INPUT := "录音失败，请检查系统麦克风权限和设备，或改用文字。"

# Godot 4.7's input stream is independent of the playback buses.
class Microphone:
	func available() -> bool:
		return AudioServer.get_driver_name() in ["WASAPI", "PulseAudio"]

	func activate(enabled: bool) -> Error:
		return AudioServer.set_input_device_active(enabled)

	func sample_rate() -> int:
		return roundi(AudioServer.get_input_mix_rate())

	func frames() -> PackedVector2Array:
		var count := AudioServer.get_input_frames_available()
		return AudioServer.get_input_frames(count) if count > 0 else PackedVector2Array()

static var _in_use := false
var _device := Microphone.new()
var _recording := false
var _was_enabled := false
var _start_ms := 0
var _rate := 0
var _pcm := PackedByteArray()
var _peak := 0.0

static func read_wav(path: String) -> Dictionary:
	return WAV.read_file(path)

static func duration(wav: PackedByteArray) -> float:
	# Both input routes deliver canonical 44-byte headers.
	if wav.size() < 44 or wav.decode_u32(28) == 0:
		return 0.0
	return float(wav.size() - 44) / wav.decode_u32(28)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func is_recording() -> bool:
	return _recording

func elapsed() -> float:
	return (Time.get_ticks_msec() - _start_ms) / 1000.0 if _recording else 0.0

func start_recording() -> void:
	if _recording:
		return
	if not is_inside_tree() or _in_use or not _device.available():
		failed.emit("当前无法打开麦克风，请导入 WAV 或改用文字。")
		return
	_in_use = true
	_recording = true
	_was_enabled = bool(ProjectSettings.get_setting(INPUT_SETTING, false))
	ProjectSettings.set_setting(INPUT_SETTING, true)
	# Even failed activation can leave AudioServer's active state set. Always pair with stop.
	if _device.activate(true) != OK:
		cancel()
		failed.emit(NO_INPUT)
		return
	_rate = _device.sample_rate()
	if _rate < 8000 or _rate > 48000:
		cancel()
		failed.emit("麦克风采样率需在 8–48 kHz 之间，可导入 WAV 或改用文字。")
		return
	_device.frames() # Discard any frames already waiting at the session boundary.
	_peak = 0.0
	_start_ms = Time.get_ticks_msec()
	set_process(true)

func _process(_delta: float) -> void:
	if not _recording:
		return
	if elapsed() >= MAX_SECONDS:
		stop_recording()
		return
	if _device.sample_rate() != _rate:
		cancel()
		failed.emit("录音设备已变化，本次录音已取消。")
		return
	_collect()
	if _pcm.size() >= MAX_SECONDS * _rate * 2:
		stop_recording()
	elif elapsed() >= 2.0 and _pcm.is_empty():
		cancel()
		failed.emit(NO_INPUT)

func _collect() -> void:
	var frames := _device.frames()
	var offset := _pcm.size()
	var count := mini(frames.size(), MAX_SECONDS * _rate - (offset >> 1))
	_pcm.resize(offset + 2 * count)
	for i in count:
		var mono := clampf((frames[i].x + frames[i].y) * 0.5, -1.0, 1.0)
		_peak = maxf(_peak, absf(mono))
		_pcm.encode_s16(offset + i * 2, roundi(mono * 32767.0))

func stop_recording() -> void:
	if not _recording:
		return
	if elapsed() < MAX_SECONDS:
		_collect()
	var samples := _pcm
	var rate := _rate
	var peak := _peak
	if _release() != OK:
		failed.emit("无法确认麦克风已关闭。请退出游戏并检查系统权限。")
	elif samples.size() < rate * 0.5 or peak < 0.002:
		failed.emit("没有听清，请靠近麦克风说话并检查录音权限，或改用文字。")
	else:
		recorded.emit(WAV.pack(samples, rate, 1))

func _release() -> Error:
	set_process(false)
	_recording = false
	var status := _device.activate(false)
	ProjectSettings.set_setting(INPUT_SETTING, _was_enabled)
	_in_use = false
	_pcm = PackedByteArray()
	return status

func cancel() -> void:
	if _recording:
		_release()

func _notification(what: int) -> void:
	if _recording and what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		cancel()
		failed.emit("游戏已切到后台，本次录音已丢弃。")

func _exit_tree() -> void:
	cancel()
