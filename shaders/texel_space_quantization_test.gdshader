shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_disabled;

group_uniforms Surface;
uniform vec4 albedo : source_color = vec4(0.08, 0.58, 0.72, 1.0);
uniform vec2 uv1_scale = vec2(1.0);
uniform vec2 uv1_offset = vec2(0.0);
uniform vec2 texel_grid_size = vec2(28.0, 18.0);
uniform bool enable_block_noise = true;
uniform float pixel_block_strength : hint_range(0.0, 0.45, 0.01) = 0.14;
uniform float roughness : hint_range(0.0, 1.0) = 0.92;
group_uniforms;

group_uniforms SteppedLight;
uniform float light_bands : hint_range(2.0, 8.0, 1.0) = 3.0;
uniform float attenuation_power : hint_range(0.35, 3.0, 0.05) = 0.78;
uniform float band_bias : hint_range(-0.35, 0.35, 0.01) = 0.03;
uniform float band_contrast : hint_range(0.25, 2.5, 0.05) = 1.0;
group_uniforms;

void vertex() {
	UV = UV * uv1_scale + uv1_offset;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 screen_delta_from_grid(vec2 uv, vec2 tex_size) {
	vec2 texel_center = (floor(uv * tex_size) + 0.5) / tex_size;
	vec2 uv_delta = texel_center - uv;
	mat2 screen_to_uv = mat2(dFdx(uv), dFdy(uv));
	mat2 uv_to_screen = inverse(screen_to_uv);
	return uv_to_screen * uv_delta;
}

vec3 texel_snap(vec3 v, vec2 delta) {
	return v + dFdx(v) * delta.x + dFdy(v) * delta.y;
}

void fragment() {
	vec2 safe_grid = max(texel_grid_size, vec2(1.0));
	vec2 delta = screen_delta_from_grid(UV, safe_grid);
	vec2 cell = floor(UV * safe_grid);
	float cell_noise = hash21(cell);
	float noise_strength = enable_block_noise ? pixel_block_strength : 0.0;
	float block_tint = mix(1.0, mix(0.78, 1.12, cell_noise), noise_strength);

	LIGHT_VERTEX = texel_snap(VERTEX, delta);
	NORMAL = normalize(texel_snap(NORMAL, delta));

	ALBEDO = clamp(albedo.rgb * block_tint, vec3(0.0), vec3(1.0));
	ROUGHNESS = roughness;
}

void light() {
	float bands = max(light_bands, 2.0);
	float n_dot_l = max(dot(NORMAL, LIGHT), 0.0);
	float raw_intensity = clamp(pow(clamp(ATTENUATION, 0.0, 1.0), attenuation_power) * n_dot_l + band_bias, 0.0, 1.0);
	float stepped_intensity = floor(raw_intensity * bands) / max(bands - 1.0, 1.0);
	stepped_intensity = clamp(pow(stepped_intensity, band_contrast), 0.0, 1.0);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR / PI * stepped_intensity;
}
