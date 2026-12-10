// Camiel's white paws (and chin): they get muddy first and darken when wet.
shader_type spatial;

uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float mud : hint_range(0.0, 1.0) = 0.0;

const vec3 MUD_COLOR = vec3(0.44, 0.29, 0.15);

varying float body_height;

void vertex() {
	body_height = VERTEX.y;
}

void fragment() {
	float edge = 0.06 + 0.44 * mud;
	float muddy = mud > 0.005 ? smoothstep(edge + 0.03, edge - 0.03, body_height) : 0.0;
	vec3 color = mix(COLOR.rgb * mix(1.0, 0.75, wetness), MUD_COLOR, muddy * 0.95);
	ALBEDO = color;
	ROUGHNESS = mix(0.55, 0.4, wetness);
	SPECULAR = mix(0.35, 0.5, wetness);
}
