extends RefCounted

# One cue for the entire beat, regardless of how many targets or projectiles hit.
# Short, cached PCM tails leave room for each skill's normal impact and the HUD chime.
const RATE := 22050
const PITCH := {"star":154.0, "tide":233.0, "crystal":493.88, "aether":329.63}
static var clips := {}

static func play(field, recipe: Dictionary, action: String, stage := 0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(field) or not field.is_inside_tree():
		return
	if action == "domain_open" or (action == "boost" and stage != 0):
		return
	var prepare := action in ["relay_set","joint_set","windup"]
	var heavy := action in ["relay_hit","joint_hit","ultimate"]
	var family := str(recipe.family)
	var key := family+("_rise" if prepare else ("_impact" if heavy else "_touch"))
	var player := field.get_node_or_null("ResonanceChime") as AudioStreamPlayer
	if not player:
		player = AudioStreamPlayer.new()
		player.name = "ResonanceChime"
		player.bus = &"SFX"
		field.add_child(player)
	if action == "blend" and player.playing and player.get_playback_position()<0.095:
		return
	if not clips.has(key):
		clips[key] = _tone(family,prepare,heavy)
	player.stream = clips[key]
	player.pitch_scale = (0.88 if action == "ultimate" else 1.0) * (1.06 if stage % 2 else 1.0)
	player.volume_db = (-13.5 if heavy else -18.0) + (1.5 if recipe.get("strong",false) else 0.0)
	player.play()

static func _tone(family: String, rise: bool, impact: bool) -> AudioStreamWAV:
	var length := 0.32 if rise else (0.36 if impact else 0.19)
	var n := int(length*RATE)
	var freq := float(PITCH[family])
	var pcm := PackedByteArray()
	pcm.resize(2*n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 431
	var phase := 0.0
	var noise := 0.0
	for i in n:
		var t := float(i)/RATE
		var x := t/length
		var contour := 0.4+0.95*x*x if rise else 0.75+0.9*exp(-t*30.0)
		phase += TAU*freq*contour/RATE
		noise = lerpf(noise,rng.randf_range(-1.0,1.0),0.18)
		var value := sin(phase)*0.57
		match family:
			"star": value += noise*0.85 + 0.19*sin(phase*0.50)
			"tide": value += noise*0.48 + 0.25*sin(phase*1.48+1.2*sin(t*26.0))
			"crystal": value += 0.23*sin(phase*2.72)+0.12*sin(phase*4.1)
			"aether": value += 0.24*sin(phase*1.50)+0.15*sin(phase*0.5)
		if impact:
			value = value*0.71+0.40*sin(TAU*(64.0*t+2.3*(1.0-exp(-30.0*t))))
		var envelope := sin(PI*x)*x if rise else exp(-4.7*x)*smoothstep(0.0,0.004,t)
		var gain := envelope*(1.0-smoothstep(0.92,1.0,x))
		pcm.encode_s16(2*i,roundi(clampf(value*gain,-1.0,1.0)*30000.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = pcm
	return clip
