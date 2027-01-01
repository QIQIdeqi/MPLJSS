extends RefCounted
## One visibility state per reprojected illustration. Register visual pieces
## only; collision and stable shadow proxies are independent of this effect.

const OCCLUDED_COVERAGE := 0.25
const HIDE_SPEED := 8.0
const RECOVER_SPEED := 4.5
const CLEAR_SECONDS := 0.18

var coverage := 1.0
var occluded_coverage := OCCLUDED_COVERAGE
var _clear_remaining := 0.0
var _pieces: Dictionary[GeometryInstance3D, Callable] = {}


func register_piece(piece: GeometryInstance3D, write_opacity := Callable()) -> void:
	if piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
			or _pieces.has(piece):
		return
	_pieces[piece] = write_opacity
	_apply(piece, write_opacity)


## Village sightlines can pass through gaps in branches, rails and eaves.
## Hide immediately, but require continuous clearance before restoring.
func update_sightline(blocked: bool, delta: float) -> void:
	if delta <= 0.0:
		return
	if blocked:
		_clear_remaining = CLEAR_SECONDS
	elif _clear_remaining > 0.0:
		var held := minf(delta, _clear_remaining)
		_clear_remaining -= held
		delta -= held
		if delta <= 0.0:
			return
	update(blocked, delta)


func update(blocked: bool, delta: float, snap := false) -> void:
	if snap:
		_clear_remaining = 0.0
	var target := occluded_coverage if blocked else 1.0
	var next := target if snap else move_toward(coverage, target, maxf(0.0, delta) * (
			HIDE_SPEED if blocked else RECOVER_SPEED))
	if next == coverage:
		return
	coverage = next
	for piece in _pieces:
		if is_instance_valid(piece):
			_apply(piece, _pieces[piece])


func _apply(piece: GeometryInstance3D, write_opacity: Callable) -> void:
	if write_opacity.is_valid():
		write_opacity.call(coverage)
	else:
		piece.set_instance_shader_parameter("card_opacity", coverage)
