shader_type canvas_item;

// Filtro de los recuerdos: sepia con viñeta.
uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform vec3 tint : source_color = vec3(1.0, 0.84, 0.6);

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	float vignette = smoothstep(0.95, 0.35, distance(UV, vec2(0.5)));
	COLOR = vec4(mix(c, grey * tint * 1.2, 0.9) * mix(0.35, 1.0, vignette), 1.0);
}
