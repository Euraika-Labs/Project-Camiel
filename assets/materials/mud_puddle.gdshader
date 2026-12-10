// A muddy puddle: brown, glossy, with rain rings rippling on top and a soft,
// irregular edge.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec3 mud_color : source_color = vec3(0.30, 0.20, 0.11);
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float angle = atan(p.y, p.x);
	float wobble = 0.82 + 0.12 * noise(vec2(angle * 2.0 + seed, seed)) + 0.06 * sin(angle * 3.0 + seed);
	float r = length(p) / wobble;
	if (r > 1.0) {
		discard;
	}
	// Rain rings: a few expanding circles per cell.
	vec2 rp = UV * 7.0;
	vec2 cell = floor(rp);
	float phase = fract(TIME * 0.9 + hash(cell + seed));
	float ring = length(fract(rp) - 0.5 - (vec2(hash(cell), hash(cell + 3.1)) - 0.5) * 0.4);
	float wave = smoothstep(0.03, 0.0, abs(ring - phase * 0.45)) * (1.0 - phase);
	// Water on top of the mud mirrors the grey sky, most at a glancing angle.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 mud_tone = mud_color * (0.7 + 0.25 * noise(UV * 9.0 + seed)) * mix(1.0, 0.8, smoothstep(0.6, 1.0, r));
	ALBEDO = mix(mud_tone, vec3(0.62, 0.66, 0.7), clamp(fresnel * 0.75 + wave * 0.5, 0.0, 0.85));
	NORMAL_MAP = vec3(0.5 + wave * 0.35, 0.5 + wave * 0.35, 1.0);
	ROUGHNESS = 0.12;
	SPECULAR = 0.8;
	ALPHA = smoothstep(1.0, 0.86, r);
}
