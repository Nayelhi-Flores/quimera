shader_type canvas_item;
// Deja cualquier sprite en tonos de piedra.
uniform vec3 oscuro : source_color = vec3(0.30, 0.33, 0.34);
uniform vec3 claro : source_color = vec3(0.74, 0.77, 0.73);

void fragment() {
	float luz = dot(COLOR.rgb, vec3(0.35, 0.45, 0.2));
	COLOR.rgb = mix(oscuro, claro, clamp(luz * 2.0, 0.0, 1.0));
}
