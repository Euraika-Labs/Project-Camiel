// A falling raindrop streak. Drops are hidden under a shelter roof, so it
// stays dry under the afdak. lesson_weather.gd fills the shelter list.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.86, 0.91, 0.98, 0.45);
// xyz: centre on the ground, w: half size; y of the roof is 1.75 m.
uniform vec4 shelters[4];
uniform int shelter_count = 0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	for (int i = 0; i < shelter_count; i++) {
		vec4 s = shelters[i];
		if (abs(world_position.x - s.x) < s.w && abs(world_position.z - s.z) < s.w && world_position.y < 1.75) {
			discard;
		}
	}
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
}
