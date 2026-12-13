extends RefCounted
## One visibility state per reprojected illustration. Register visual pieces
## only; collision and stable shadow proxies are independent of this effect.

const OCCLUDED_COVERAGE := 0.25
const HIDE_SPEED := 8.0
const RECOVER_SPEED := 4.5

var coverage := 1.0
var occluded_coverage := OCCLUDED_COVERAGE
var _pieces: Dictionary[GeometryInstance3D, Callable] = {}


func register_piece(piece: GeometryInstance3D, write_opacity := Callable()) -> void:
	if piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
			or _pieces.has(piece):
		return
	_pieces[piece] = write_opacity
	_apply(piece, write_opacity)


func update(blocked: bool, delta: float, snap := false) -> void:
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
