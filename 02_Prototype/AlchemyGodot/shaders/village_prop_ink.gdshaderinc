#include "res://shaders/painted_scenery_light.gdshaderinc"
uniform bool preserve_painted_lighting = false;

uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 texture_scale = vec2(1.0);
uniform vec2 texture_offset = vec2(0.0);
uniform int surface_kind;
uniform bool facet_front_faces_only = false;
uniform bool facet_screen_dither = false;
uniform float snow_cover : hint_range(0.0, 1.0);
#ifdef PAINTED_CARD_NO_INSTANCE
const float card_opacity = 1.0;
const float alpha_hash_scale = 1.0;
#else
instance uniform float card_opacity = 1.0;
instance uniform float alpha_hash_scale = 1.0;
#endif
// Generic scenery keeps opaque materials shared and only copies a material
// while fading, avoiding a GPU instance-uniform allocation for every plant.
uniform float material_card_opacity : hint_range(0.0, 1.0) = 1.0;

// --- 管线 B 主城 3D 正交分面建筑参数（surface_kind == 7）---
uniform float snow_slope_threshold : hint_range(0.0, 1.0) = 0.45;
// 对齐 hd_village_terrain.gd:37,168（UV = p * 0.85, floor(UV * 48.0) => 40.8 格/世界单位）
uniform float world_snow_grain_scale : hint_range(1.0, 128.0) = 40.8;
// 天窗局部遮罩：1) UV 矩形 (u_min, v_min, u_max, v_max)，z > x && w > y 时生效；
// 2) 可选灰度遮罩图（默认纯白=全允许覆雪，黑色=天窗/烟囱等豁免区）。
uniform vec4 skylight_uv_rect = vec4(0.0);
uniform sampler2D snow_mask_texture : hint_default_white, filter_nearest, repeat_disable;

// 半兰伯特暖木托底（对齐 hd_outdoor_rig 低环境光 0.45/0.20，暗部下限 >= 0.50）
uniform float shadow_floor : hint_range(0.50, 1.0) = 0.52;
uniform vec3 warm_wood_lift_color : source_color = vec3(0.96, 0.84, 0.70);
// 默认 0.0 严禁夜间自发光；仅在特殊阴雨暗场需极微弱手动托底时按需开启（上限锁死 0.04）
uniform float ambient_wood_floor : hint_range(0.0, 0.04) = 0.0;
uniform float receive_hard_shadow : hint_range(0.0, 1.0) = 0.35;

// 挑檐关硬投影后的 0.25 暖灰接触影（与 lane_d_true3d 暖灰接触影同色同 alpha）
// 必须同时配置局部高度带 eave_shadow_y_band (y_bottom, y_top) 与前檐范围 eave_shadow_xz_rect (x_min, x_max, z_min, z_max)，
// 避免无挑檐的侧墙/后山墙出现“黑腰带”。
uniform vec4 contact_shadow_color : source_color = vec4(0.18, 0.14, 0.11, 0.25);
uniform vec2 eave_shadow_y_band = vec2(0.0, 0.0);
uniform vec4 eave_shadow_xz_rect = vec4(0.0, 0.0, 0.0, 0.0);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_local_pos;

float edge(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	vec2 r = p - a;
	return (d.x * r.y - d.y * r.x) / length(d);
}

float panel(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d) {
	return smoothstep(-0.006, 0.009, min(min(edge(p, a, b), edge(p, b, c)),
		min(edge(p, c, d), edge(p, d, a))));
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float effective_opacity = card_opacity * material_card_opacity;
	if (facet_front_faces_only && !FRONT_FACING) { discard; }
	vec2 sample_uv = UV * texture_scale + texture_offset;
	vec4 base = texture(albedo_texture, sample_uv) * tint;
	if (surface_kind != 5) {
		if (base.a < 0.46) { discard; }
		if (facet_screen_dither) {
			const int bayer[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
			ivec2 pixel = ivec2(FRAGCOORD.xy) & ivec2(3);
			if ((float(bayer[pixel.x + 4 * pixel.y]) + 0.5) / 16.0 >= effective_opacity) { discard; }
			ALPHA = 1.0;
		} else {
			ALPHA = clamp(effective_opacity, 0.0, 1.0);
		}
		ALPHA_HASH_SCALE = max(alpha_hash_scale, 0.05);
	}

	// 注：cull_disabled 下 Godot 4 Forward+ 已自动为 !FRONT_FACING 翻转内置 NORMAL，
	// 此处仅对自定义 varying v_world_normal 做翻转，严禁再手动翻转 NORMAL 以免双翻反相。
	vec3 wn = normalize(v_world_normal) * (FRONT_FACING ? 1.0 : -1.0);

	float mask = 1.0;
	if (surface_kind == 0) { // Oak foliage, leaving trunk and roots exposed.
		mask = (1.0 - smoothstep(0.47, 0.69, UV.y))
			* smoothstep(-0.055, 0.045, base.g - base.r);
	} else if (surface_kind == 1) { // Alchemy cottage.
		mask = panel(UV, vec2(0.30, 0.05), vec2(0.73, 0.18), vec2(0.55, 0.60), vec2(0.07, 0.44));
		mask *= 1.0 - panel(UV, vec2(0.60, 0.0), vec2(0.73, 0.0), vec2(0.73, 0.18), vec2(0.60, 0.18));
		mask *= 1.0 - panel(UV, vec2(0.30, 0.35), vec2(0.44, 0.37), vec2(0.44, 0.52), vec2(0.30, 0.48));
	} else if (surface_kind == 2) { // Warehouse.
		mask = panel(UV, vec2(0.35, 0.15), vec2(0.73, 0.0), vec2(1.0, 0.44), vec2(0.68, 0.60));
	} else if (surface_kind == 3) { // Workshop.
		mask = panel(UV, vec2(0.25, 0.27), vec2(0.68, 0.10), vec2(0.96, 0.38), vec2(0.56, 0.56));
		mask *= 1.0 - panel(UV, vec2(0.58, 0.0), vec2(0.74, 0.0), vec2(0.74, 0.20), vec2(0.58, 0.18));
	} else if (surface_kind == 4) { // Thatched houses.
		mask = panel(UV, vec2(0.23, 0.08), vec2(0.80, 0.24), vec2(0.58, 0.61), vec2(0.04, 0.47));
		mask *= 1.0 - panel(UV, vec2(0.68, 0.06), vec2(0.83, 0.06), vec2(0.83, 0.27), vec2(0.68, 0.21));
	} else if (surface_kind == 6) { // Well canopy.
		mask = panel(UV, vec2(0.19, 0.14), vec2(0.75, 0.0), vec2(0.96, 0.25), vec2(0.37, 0.39));
	} else if (surface_kind == 9) { // Roof painted into the building card; mask uses the original art coordinates.
		mask = texture(snow_mask_texture, sample_uv).r;
	} else if (surface_kind == 7) { // Pipeline B 3D orthogonal-atlas buildings.
		// 严格由 world_normal.y > 0.45 驱动坡面覆雪，天然豁免垂直立面、挂牌及挑檐底面。
		mask = smoothstep(snow_slope_threshold, snow_slope_threshold + 0.13, wn.y);
		mask *= texture(snow_mask_texture, sample_uv).r;
		if (skylight_uv_rect.z > skylight_uv_rect.x && skylight_uv_rect.w > skylight_uv_rect.y) {
			float in_u = smoothstep(skylight_uv_rect.x - 0.004, skylight_uv_rect.x + 0.004, sample_uv.x)
				* (1.0 - smoothstep(skylight_uv_rect.z - 0.004, skylight_uv_rect.z + 0.004, sample_uv.x));
			float in_v = smoothstep(skylight_uv_rect.y - 0.004, skylight_uv_rect.y + 0.004, sample_uv.y)
				* (1.0 - smoothstep(skylight_uv_rect.w - 0.004, skylight_uv_rect.w + 0.004, sample_uv.y));
			mask *= 1.0 - in_u * in_v;
		}
	}

	float luma = dot(base.rgb, vec3(0.30, 0.59, 0.11));
	vec2 cell = (surface_kind == 7)
		? floor(v_world_pos.xz * world_snow_grain_scale)
		: floor(UV * 105.0);
	float grain = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float drift = 0.36 * luma + 0.15 * grain;
	float coverage = snow_cover * smoothstep(0.22, 0.95, snow_cover + drift) * mask;
	float relief = clamp(luma * 1.35 + grain * 0.14, 0.0, 1.0);
	vec3 frost = mix(vec3(0.49, 0.61, 0.71), vec3(0.93, 0.97, 1.0), relief);
	float snow_mix = coverage * (0.85 + 0.15 * relief);
	vec3 surface_albedo = mix(base.rgb, frost, snow_mix);

	if (surface_kind == 7) {
		// 檐下立面 0.25 暖灰接触影：必须同时满足 y 高度带与局部 xz 前檐投影区，严防侧墙/后山墙出现黑腰带
		if (eave_shadow_y_band.y > eave_shadow_y_band.x
				&& eave_shadow_xz_rect.y > eave_shadow_xz_rect.x
				&& eave_shadow_xz_rect.w > eave_shadow_xz_rect.z
				&& wn.y <= snow_slope_threshold) {
			float band_y = smoothstep(eave_shadow_y_band.x, eave_shadow_y_band.y, v_local_pos.y)
				* (1.0 - smoothstep(eave_shadow_y_band.y, eave_shadow_y_band.y + 0.08, v_local_pos.y));
			float band_x = smoothstep(eave_shadow_xz_rect.x - 0.04, eave_shadow_xz_rect.x + 0.04, v_local_pos.x)
				* (1.0 - smoothstep(eave_shadow_xz_rect.y - 0.04, eave_shadow_xz_rect.y + 0.04, v_local_pos.x));
			float band_z = smoothstep(eave_shadow_xz_rect.z - 0.04, eave_shadow_xz_rect.z + 0.04, v_local_pos.z)
				* (1.0 - smoothstep(eave_shadow_xz_rect.w - 0.04, eave_shadow_xz_rect.w + 0.04, v_local_pos.z));
			float eave_mask = band_y * band_x * band_z;
			surface_albedo = mix(surface_albedo, contact_shadow_color.rgb, clamp(eave_mask * contact_shadow_color.a, 0.0, 0.35));
		}
		if (ambient_wood_floor > 0.001) {
			EMISSION = surface_albedo * warm_wood_lift_color * ambient_wood_floor * max(0.0, 1.0 - coverage);
		}
	}

	ALBEDO = surface_albedo;
	ROUGHNESS = 0.94;
	if (preserve_painted_lighting) {
		SPECULAR = 0.0;
	}
}

void light() {
	if (preserve_painted_lighting && !LIGHT_IS_DIRECTIONAL) {
		float front_face = clamp((dot(NORMAL, LIGHT) + 0.10) / 1.10, 0.0, 1.0);
		DIFFUSE_LIGHT += painted_local_light(LIGHT_COLOR, front_face, ATTENUATION, DIFFUSE_LIGHT);
	} else if (surface_kind == 7) {
		if (LIGHT_IS_DIRECTIONAL) {
			float half_lambert = dot(NORMAL, LIGHT) * 0.5 + 0.5;
			float soft_atten = mix(1.0, ATTENUATION, receive_hard_shadow);
			float lit_floor = max(shadow_floor, 0.50);
			float lit = mix(lit_floor, 1.0, half_lambert * soft_atten);
			vec3 warm_shade = mix(warm_wood_lift_color, vec3(1.0), half_lambert * soft_atten);
			DIFFUSE_LIGHT += lit * warm_shade * LIGHT_COLOR / PI;
		} else {
			// 局部点光源（路灯）用轻度包络 + 距离衰减，防止背墙透光与多灯叠加过曝
			float local_wrap = clamp((dot(NORMAL, LIGHT) + 0.15) / 1.15, 0.0, 1.0);
			DIFFUSE_LIGHT += local_wrap * ATTENUATION * LIGHT_COLOR / PI;
		}
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
