shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;
#define HD2D_TRANSLUCENT
uniform float card_opacity : hint_range(0.0, 1.0) = 1.0;
#include "res://shaders/hd2d/voxel.gdshaderinc"
