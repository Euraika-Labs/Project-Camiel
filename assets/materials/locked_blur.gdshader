// Soft blur and muted colour for the picture on a locked lesson card.
shader_type canvas_item;

uniform float radius = 7.0;

void fragment() {
	vec2 step_size = TEXTURE_PIXEL_SIZE * radius;
	vec4 total = vec4(0.0);
	float weight = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			float w = exp(-float(x * x + y * y) / 6.0);
			total += texture(TEXTURE, UV + vec2(float(x), float(y)) * step_size) * w;
			weight += w;
		}
	}
	vec4 blurred = total / weight;
	float grey = dot(blurred.rgb, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(blurred.rgb, vec3(grey), 0.5) * 0.92, blurred.a);
}
