// rainbow_effect.gdshader
// Bandes arc-en-ciel qui descendent le long du pet, par-dessus sa couleur.
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

#include "res://Shaders/pet_effect.gdshaderinc"

varying vec3 pet_position;

void vertex() {
	pet_position = get_pet_position(MODELVIEW_MATRIX, VERTEX);
}

void fragment() {
	vec4 shown = textureLod(screen, SCREEN_UV, 0.0);
	vec3 base = to_color(shown.rgb, OUTPUT_IS_SRGB);
	float hue = TIME * 0.3 + pet_position.y * 0.3 + pet_position.x * 0.1;
	vec3 rainbow = clamp(abs(fract(vec3(hue) + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	float strength = 0.56 + 0.04 * sin(TIME * 5.0);
	ALBEDO = from_color(mix(base, rainbow, strength), OUTPUT_IS_SRGB);
	ALPHA = shown.a;
}
