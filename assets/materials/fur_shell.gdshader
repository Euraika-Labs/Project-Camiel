// One layer of Camiel's fur. fur_shells.gd draws the skin (layer 0) and then
// several shells, each a little further out; together they read as real hairs.
// The mesh colour carries the coat colour (rgb) and the fur length (alpha).
// camiel_coat.gd sets wetness and mud: wet fur turns dark, glossy and clumped,
// and mud climbs from the paws towards the belly.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// 0 is the skin under the hairs, 1 is the hair tips.
uniform float layer = 0.0;
// Longest hair, in metres, where the length map is 1.
uniform float fur_length = 0.032;
// Hairs per UV unit (the dog's UVs hold about 0.48 units per metre).
uniform float density = 780.0;
// How far the tips droop.
uniform float gravity = 0.010;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float mud : hint_range(0.0, 1.0) = 0.0;

const vec3 MUD_COLOR = vec3(0.44, 0.29, 0.15);

varying float hair_length;
varying float body_height;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	hair_length = COLOR.a;
	body_height = VERTEX.y;
	// Wet hair clings to the body and hangs down.
	float reach = layer * fur_length * COLOR.a * mix(1.0, 0.72, wetness);
	VERTEX += NORMAL * reach;
	VERTEX.y -= (gravity + 0.014 * wetness) * layer * layer * COLOR.a;
}

void fragment() {
	if (layer > 0.0) {
		vec2 grid = UV * density;
		vec2 cell = floor(grid);
		vec2 inside = fract(grid) - 0.5;
		float seed = hash(cell);
		vec2 jitter = vec2(hash(cell + 1.7), hash(cell + 4.3)) - 0.5;
		float distance_to_hair = length(inside - jitter * 0.45);
		// Hairs taper to a point; wet hairs are thinner (clumped together).
		float thickness = (1.0 - layer) * 0.62 * (0.65 + 0.35 * seed) * mix(1.0, 0.84, wetness);
		if (hair_length < 0.03 || distance_to_hair > thickness || seed < layer * 0.4) {
			discard;
		}
	}
	// Mud: below a ragged line that climbs from the paws as Camiel gets muddier.
	float edge = 0.06 + 0.44 * mud + (hash(floor(UV * 36.0)) - 0.5) * 0.09;
	float muddy = mud > 0.005 ? smoothstep(edge + 0.035, edge - 0.035, body_height) : 0.0;
	// Splotchy, clay-coloured mud that stays lighter than the wet coat.
	float splotch = hash(floor(UV * 60.0));
	muddy *= smoothstep(0.05, 0.4, splotch + 0.35 * mud);
	vec3 wet_coat = COLOR.rgb * mix(1.0, 0.62, wetness);
	vec3 mud_tone = MUD_COLOR * (0.75 + 0.4 * hash(floor(UV * 180.0))) * mix(1.0, 0.85, wetness);
	float shade = layer > 0.0 ? mix(0.8, 1.1, layer) : 0.85;
	ALBEDO = mix(wet_coat, mud_tone, muddy * 0.95) * shade;
	ROUGHNESS = mix(0.72, 0.45, wetness);
	SPECULAR = mix(0.3, 0.52, wetness);
}
