// glitch_effect.gdshader
// Faux bug d'affichage : l'image du pet se déchire en tranches, ses couleurs se séparent et des blocs se figent.
// Dessiné sur un carré posé devant le pet : lui seul peut déborder de sa silhouette.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, shadows_disabled, cull_disabled;

#include "res://Shaders/pet_effect.gdshaderinc"

varying vec2 place;          // position dans le carré, en unités de pet
varying flat vec2 on_screen; // une unité de pet, en part de l'écran
varying flat float rhythm;   // décale le temps : deux pets voisins ne se déchirent pas ensemble

void vertex() {
	// Le carré reste face à la caméra, même quand le pet tourne.
	float size = length(MODELVIEW_MATRIX[0].xyz);
	vec4 center = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	vec4 from = PROJECTION_MATRIX * center;
	vec4 to = PROJECTION_MATRIX * (center + vec4(vec2(size * pet_unit), 0.0, 0.0));
	on_screen = (to.xy / to.w - from.xy / from.w) * 0.5;
	place = VERTEX.xy / pet_unit;
	rhythm = random(floor(MODEL_MATRIX[3].xyz * 50.0)) * 100.0;
	POSITION = PROJECTION_MATRIX * (center + vec4(VERTEX.xy * size, 0.0, 0.0));
}

void fragment() {
	float tick = floor((TIME + rhythm) * 12.0);
	float storm = step(0.6, random(vec3(floor((TIME + rhythm) * 2.2), 0.0, 1.0)));

	// Tranches de hauteurs variées, projetées d'un coup sur le côté.
	float slice = floor((place.y + random(vec3(tick, 0.0, 2.0))) * mix(2.5, 6.0, random(vec3(tick, 0.0, 3.0))));
	float torn = step(mix(0.62, 0.35, storm), random(vec3(slice, tick, 4.0)));
	float shift = (random(vec3(slice, tick, 5.0)) - 0.5) * torn * mix(0.45, 1.2, storm);
	// Fines lignes qui tremblent.
	float line = floor(place.y * 28.0);
	shift += (random(vec3(line, tick, 6.0)) - 0.5) * step(0.86, random(vec3(line, tick, 7.0))) * 0.5;

	// Blocs figés, en gros pixels.
	vec2 block = floor(place * vec2(2.2, 3.6) + random(vec3(tick, 0.0, 8.0)));
	float frozen = step(mix(0.93, 0.82, storm), random(vec3(block, tick)));
	vec2 uv = SCREEN_UV + vec2(shift, 0.0) * on_screen;
	uv = mix(uv, (floor(uv / (on_screen * 0.16)) + 0.5) * on_screen * 0.16, frozen);

	// Rouge et bleu glissent chacun de leur côté.
	vec2 split = vec2(mix(0.05, 0.12, storm) * (0.6 + torn), 0.0) * on_screen;
	vec4 left = textureLod(screen, uv - split, 0.0);
	vec4 middle = textureLod(screen, uv, 0.0);
	vec4 right = textureLod(screen, uv + split, 0.0);
	vec3 color = vec3(left.r, middle.g, right.b);
	ALBEDO = mix(color, color.brg, frozen);
	ALPHA = max(max(left.a, middle.a), right.a);
}
