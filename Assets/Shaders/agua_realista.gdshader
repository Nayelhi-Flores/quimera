shader_type canvas_item;
// Agua con reflejo de espejo: refleja lo que está justo encima de la superficie,
// deformado por el oleaje, y se oscurece con la profundidad.
// Se aplica a un ColorRect cuyo borde superior es la superficie del agua.
render_mode unshaded;

uniform sampler2D pantalla : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec4 color_superficie : source_color = vec4(0.30, 0.52, 0.62, 1.0);
uniform vec4 color_fondo : source_color = vec4(0.05, 0.14, 0.24, 1.0);
uniform vec4 ambiente : source_color = vec4(1.0); // lo actualiza la escena con la luz del momento
uniform float reflejo : hint_range(0.0, 1.0) = 0.7;
uniform float oleaje = 1.0;
uniform float opacidad : hint_range(0.0, 1.0) = 0.95;

varying vec2 mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float escala = abs(dFdy(mundo.y)); // unidades del juego por píxel de pantalla
	float bajo = UV.y / abs(dFdy(UV.y)); // píxeles de pantalla bajo la superficie
	float prof = floor(bajo * escala);
	vec2 p = floor(mundo); // al mismo tamaño de píxel que los sprites

	// Ondas que se ensanchan al acercarse al espectador
	float onda = sin(p.y * 0.62 - TIME * 2.1 + sin(p.x * 0.035 + TIME * 0.6) * 1.8);
	onda += 0.5 * sin(p.y * 0.23 + TIME * 1.3 + p.x * 0.05);
	float desvio = onda * (0.5 + prof * 0.05) * oleaje;

	float borde = 1.0 + sin(p.x * 0.08 + TIME * 1.6) + 0.6 * sin(p.x * 0.19 - TIME * 2.3);
	if (prof < borde) discard;

	vec2 espejo = vec2(SCREEN_UV.x + desvio / escala * SCREEN_PIXEL_SIZE.x,
			SCREEN_UV.y - (2.0 * bajo + onda * oleaje / escala) * SCREEN_PIXEL_SIZE.y);
	vec3 arriba = texture(pantalla, espejo).rgb * vec3(0.86, 0.96, 1.0);

	float hondo = smoothstep(0.0, 85.0, prof);
	vec3 agua = mix(color_superficie.rgb, color_fondo.rgb, hondo) * ambiente.rgb;
	vec3 color = mix(agua, arriba, reflejo * mix(1.0, 0.55, hondo));

	// Destellos alargados y espuma fina en la orilla
	float brillo = sin(p.x * 0.09 + sin(p.y * 0.8) * 3.0 + TIME * 0.9) * sin(p.y * 1.25 - TIME * 1.2 + p.x * 0.017);
	color += ambiente.rgb * 0.13 * step(0.9, brillo);
	color = mix(color, ambiente.rgb * vec3(0.8, 0.93, 0.97), 0.55 * step(prof, borde + 1.0));
	COLOR = vec4(color, opacidad);
}
