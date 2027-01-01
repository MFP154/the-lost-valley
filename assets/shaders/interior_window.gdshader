// Interior mapping: each window reads as a real room behind the glass with no interior
// geometry. The fragment casts a ray from the camera into a virtual box behind the pane
// and shades the hit point, so the room parallaxes correctly as the player walks past.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform float room_depth = 1.6;
uniform float win_half = 0.54;
uniform vec3 room_floor : source_color = vec3(0.05, 0.045, 0.04);
uniform vec3 room_wall : source_color = vec3(0.15, 0.13, 0.11);
uniform vec3 room_back : source_color = vec3(0.30, 0.25, 0.18);
uniform vec3 glass_tint : source_color = vec3(0.16, 0.20, 0.26);
uniform float glass_mix = 0.30;
// 0 by day, 1 at night: the warm room behind the glass only shows after dark
uniform float night_mix = 0.0;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 n = normalize(ln);
	vec3 d = normalize(lp - cam);
	float denom = max(dot(d, -n), 0.10);
	float t = room_depth / denom;
	vec3 hit = lp + d * t;
	vec2 uv = (abs(n.x) > 0.5) ? vec2(hit.z, hit.y) : vec2(hit.x, hit.y);
	uv = uv / (2.0 * win_half) + 0.5;
	// room shell: floor and ceiling darker than the walls
	vec3 col = mix(room_floor, room_wall, smoothstep(0.06, 0.34, uv.y));
	col *= mix(1.0, 0.45, smoothstep(0.72, 1.0, uv.y));
	// a lit opening deeper in the room: reads as a doorway, not a flat panel
	vec2 q = abs(uv - vec2(0.44, 0.30)) - vec2(0.15, 0.24);
	float lit = 1.0 - smoothstep(0.0, 0.04, max(q.x, q.y));
	col = mix(col, room_back, lit * 0.85);
	// the further the ray travels into the room, the less light reaches it
	col *= clamp(1.0 - (t - room_depth) * 0.10, 0.40, 1.0);
	float facing = clamp(dot(d, -n), 0.0, 1.0);
	float fres = pow(1.0 - facing, 2.0);
	vec3 sheen = mix(glass_tint, glass_tint * 2.1, fres);
	ALBEDO = mix(col, sheen, clamp(glass_mix * (0.22 + 0.55 * fres), 0.0, 1.0));
	ROUGHNESS = 0.18;
	METALLIC = 0.30;
	SPECULAR = 0.55;
	// at night the lit opening glows and the room reads as lived-in. Which windows are
	// lit is decided per window from its own world position, so a street is not uniform
	float seed = fract(sin(dot(MODEL_MATRIX[3].xyz, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float lit_house = step(0.34, seed);
	float warm = 0.25 + lit * 1.25 + smoothstep(0.45, 0.95, uv.y) * 0.35;
	EMISSION = vec3(1.0, 0.70, 0.36) * (night_mix * lit_house * warm * 1.5);
}
