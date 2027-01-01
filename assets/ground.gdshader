shader_type spatial;
// Valley floor: grass and dirt broken up by two noise fields, plus rock on the
// steep parts. One flat green everywhere was the single biggest reason the
// ground read as a placeholder.

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float uv_scale = 0.11;
uniform sampler2D clay_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 clay_tint : source_color = vec3(0.60, 0.52, 0.40);
uniform vec3 grass_tint : source_color = vec3(0.42, 0.52, 0.30);
uniform vec3 dirt_tint : source_color = vec3(0.52, 0.44, 0.33);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	vec2 p = world_pos.xz * uv_scale;
	vec4 g = texture(grass_tex, p);
	vec4 d = texture(dirt_tex, p * 0.75 + vec2(11.3, 7.1));
	vec4 r = texture(rock_tex, p * 1.6);
	vec4 c = texture(clay_tex, p * 0.42 + vec2(31.7, 5.9));

	// broad patches of bare earth, then finer mottling on top
	float broad = value_noise(p * 0.55) * 0.6 + value_noise(p * 1.9) * 0.4;
	float dirt_mask = smoothstep(0.68, 0.94, broad) * 0.32;
	// steep ground shows rock instead of grass
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	// rock used to start at an 87-degree face, so a steep hillside stayed smooth grass
	// and, lit head-on at 100 m, read as a pale sheet of paper. Rock now starts at ~57 deg.
	float rock_mask = smoothstep(0.45, 0.80, slope);
	// an independent clay field, at a different scale and offset from the dirt one, so
	// the two never line up and the floor reads as several soils rather than one
	float clay_n = value_noise(p * 0.31 + vec2(17.0, 29.0)) * 0.65
		+ value_noise(p * 1.15 + vec2(5.0, 3.0)) * 0.35;
	float clay_mask = smoothstep(0.56, 0.82, clay_n) * 0.55;

	// tint by luminance so the floor keeps the colour we want instead of whatever
	// hue the source photos happened to have
	float gl = dot(g.rgb, vec3(0.33, 0.34, 0.33));
	float dl = dot(d.rgb, vec3(0.33, 0.34, 0.33));
	vec3 col = mix(vec3(gl) * grass_tint, vec3(dl) * dirt_tint, dirt_mask);
	float cl = dot(c.rgb, vec3(0.33, 0.34, 0.33));
	col = mix(col, vec3(cl) * clay_tint, clay_mask * (1.0 - rock_mask));
	float rl = dot(r.rgb, vec3(0.33, 0.34, 0.33));
	col = mix(col, vec3(rl) * vec3(0.46, 0.43, 0.38), rock_mask * 0.85);
	// a little extra grit so close-up ground is not a smooth sheet
	float grain = value_noise(world_pos.xz * 3.7) * 0.10 - 0.05;
	// a slow mottle over tens of metres, so a big hillside face is not one flat colour
	float broad2 = value_noise(world_pos.xz * 0.045);
	col *= 0.90 + broad2 * 0.20;
	col *= 1.0 + grain;

	ALBEDO = col;
	ROUGHNESS = 0.94;
	SPECULAR = 0.12;
	NORMAL_MAP = texture(grass_nor, p).rgb;
	NORMAL_MAP_DEPTH = 0.45;
}
