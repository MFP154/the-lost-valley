shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// The river bed is carved by the terrain height function, deepest at river_x and
// flat at half_width. Shading by distance from the centreline gives a real
// shallow-to-deep gradient without relying on a depth texture.
uniform float river_x = 0.0;
uniform float half_width = 7.5;
uniform vec3 shallow_color : source_color = vec3(0.38, 0.47, 0.42);
uniform vec3 deep_color : source_color = vec3(0.04, 0.11, 0.14);
uniform float ripple_speed = 0.30;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = abs(world_pos.x - river_x);
	float t = clamp(1.0 - d / half_width, 0.0, 1.0);
	t = pow(t, 1.4);

	vec2 p = world_pos.xz;
	float ripple = sin(p.x * 1.9 + TIME * ripple_speed) * cos(p.y * 1.4 - TIME * ripple_speed * 0.7);
	float ripple2 = sin(p.y * 3.1 + TIME * ripple_speed * 1.4);

	ALBEDO = mix(shallow_color, deep_color, t) + ripple * 0.010;
	ALPHA = mix(0.30, 0.97, t);
	ROUGHNESS = clamp(0.06 + ripple2 * 0.01, 0.02, 0.2);
	METALLIC = 0.12;
	SPECULAR = 0.7;
}
