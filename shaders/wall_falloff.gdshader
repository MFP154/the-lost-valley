shader_type spatial;
// Wall brightness must fall off with height: a wall near a lamp post is bright at the
// foot and dark under the eaves. The stock wall material is triplanar, so an albedo
// gradient on it did nothing (triplanar ignores UVs and smears the gradient); this
// shader projects the same plaster texture by UV and darkens it with world height
// measured from the building's own base, so a house on a hill is not born dark.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float uv_scale = 1.1;
uniform float base_y = 0.0;
uniform float wall_h = 3.0;
uniform float top_dark = 0.30;

void fragment() {
	vec3 c = texture(albedo_tex, UV * uv_scale).rgb * tint;
	float wy = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	float t = clamp((wy - base_y) / max(wall_h, 0.5), 0.0, 1.0);
	float f = mix(1.0, top_dark, smoothstep(0.06, 1.0, t));
	ALBEDO = c * f;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
}
