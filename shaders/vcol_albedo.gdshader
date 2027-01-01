// One draw for every static prop that shares a surface response but has its own flat
// colour: the colour is baked into vertex colours, so the merged mesh draws exactly what
// the separate StandardMaterial3D meshes drew, with the same roughness and metallic.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float mat_metallic : hint_range(0.0, 1.0) = 0.0;
uniform float mat_roughness : hint_range(0.0, 1.0) = 1.0;
uniform vec3 mat_emission : source_color = vec3(0.0);
uniform float mat_emission_energy = 0.0;

varying vec3 vcol;

void vertex() {
	vcol = COLOR.rgb;
}

void fragment() {
	ALBEDO = vcol;
	METALLIC = mat_metallic;
	ROUGHNESS = mat_roughness;
	EMISSION = mat_emission * mat_emission_energy;
}
