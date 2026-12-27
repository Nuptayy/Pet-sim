// cosmic_effect.gdshader
// Le pet devient une fenêtre sur l'espace : nébuleuse, étoiles qui scintillent et bords lumineux.
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

#include "res://Shaders/pet_effect.gdshaderinc"

const vec3 NIGHT = vec3(0.05, 0.03, 0.20);
const vec3 VIOLET = vec3(0.40, 0.14, 0.78);
const vec3 PINK = vec3(0.98, 0.32, 0.80);
const vec3 CYAN = vec3(0.30, 0.86, 1.0);

varying vec3 pet_position;

void vertex() {
	pet_position = get_pet_position(MODELVIEW_MATRIX, VERTEX);
}

// Étoiles posées au hasard dans une grille, chacune avec sa taille et son rythme.
float stars(vec2 p, float rarity) {
	vec2 cell = floor(p);
	float seed = random(vec3(cell, 1.0));
	vec2 away = fract(p) - 0.5 - (vec2(random(vec3(cell, 2.0)), random(vec3(cell, 3.0))) - 0.5) * 0.6;
	float size = mix(0.05, 0.13, random(vec3(cell, 4.0)));
	float twinkle = 0.55 + 0.45 * sin(TIME * mix(1.5, 5.0, seed) + seed * 40.0);
	float cross_shape = max(0.0, 1.0 - abs(away.x * away.y) * 900.0) * smoothstep(size * 3.2, 0.0, length(away)) * 0.7;
	return step(rarity, seed) * twinkle * (smoothstep(size, size * 0.35, length(away)) + cross_shape);
}

void fragment() {
	vec4 shown = textureLod(screen, SCREEN_UV, 0.0);
	vec3 base = to_color(shown.rgb, OUTPUT_IS_SRGB);
	float light = dot(base, vec3(0.3, 0.59, 0.11));

	// Le ciel reste fixe quand le pet bouge : on regarde à travers lui.
	vec3 sky = vec3(pet_position.xy * 0.75, TIME * 0.06);
	vec3 bend = vec3(clouds(sky + 5.0), clouds(sky + 11.0), 0.0);
	float gas = smoothstep(0.32, 0.72, clouds(sky * 1.4 + bend * 1.6));
	float glow = smoothstep(0.48, 0.78, clouds(sky * 1.1 + bend * 2.2 + 20.0));
	vec3 color = mix(NIGHT, VIOLET, gas);
	color = mix(color, PINK, glow * 0.85);
	color = mix(color, CYAN, smoothstep(0.55, 0.8, clouds(sky * 1.7 - bend + 40.0)) * 0.7);

	// Le relief et le visage du pet restent lisibles.
	color *= mix(0.30, 1.15, light);
	float points = stars(pet_position.xy * 3.0 + 0.3, 0.45) + 0.7 * stars(pet_position.xy * 6.5 + 4.0, 0.6);
	color += points * mix(0.25, 1.0, light);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	color += CYAN * edge * 0.75;
	ALBEDO = from_color(clamp(color, 0.0, 1.0), OUTPUT_IS_SRGB);
	ALPHA = shown.a;
}
