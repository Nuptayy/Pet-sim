// golden_effect.gdshader
// Dorure avec un reflet qui balaie le pet de haut en bas, et un autre, plus lent, sur le côté.
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

#include "res://Shaders/pet_effect.gdshaderinc"

const vec3 GOLD = vec3(0.905, 0.685, 0.0);
const vec3 GOLD_BRIGHT = vec3(1.0, 0.97, 0.55);

varying vec3 pet_position;

void vertex() {
	pet_position = get_pet_position(MODELVIEW_MATRIX, VERTEX);
}

void fragment() {
	vec4 shown = textureLod(screen, SCREEN_UV, 0.0);
	vec3 base = to_color(shown.rgb, OUTPUT_IS_SRGB);
	float sweep = pow(max(sin((0.5 - pet_position.y / 2.8) * 9.0 + TIME * 3.0), 0.0), 3.0);
	float side = pow(max(sin((0.5 + pet_position.x / 3.0) * 5.4 - TIME * 1.5), 0.0), 5.0) * 0.45;
	float shimmer = clamp(sweep + side, 0.0, 1.0);
	vec3 gold = mix(GOLD, GOLD_BRIGHT, shimmer);
	ALBEDO = from_color(mix(base, gold, 0.62 + shimmer * 0.22), OUTPUT_IS_SRGB);
	ALPHA = shown.a;
}
