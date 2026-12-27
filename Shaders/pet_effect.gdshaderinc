// pet_effect.gdshaderinc
// Partie commune aux effets des types : où l'on est sur le pet, et ce qui est déjà affiché dessous.

// Remplis par PetVisuals.gd pour chaque mesh : le centre du pet et une unité de pet, dans le repère du mesh.
instance uniform vec3 pet_center = vec3(0.0);
instance uniform float pet_unit = 1.0;

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;

// Position depuis le centre du pet, face à la caméra. Tous les pets font 2,8 unités, à toutes les échelles.
vec3 get_pet_position(mat4 modelview, vec3 vertex) {
	return (modelview * vec4(vertex - pet_center, 0.0)).xyz / (length(modelview[0].xyz) * pet_unit);
}

// Les effets mélangent les couleurs telles qu'on les voit (sRGB), pas la lumière : sinon un pet blanc délave tout.
// on_screen : OUTPUT_IS_SRGB, vrai avec le rendu de secours (OpenGL), qui travaille déjà avec ces couleurs.
vec3 to_color(vec3 light, bool on_screen) {
	return on_screen ? light : mix(12.92 * light, 1.055 * pow(max(light, 0.0), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, light));
}

vec3 from_color(vec3 color, bool on_screen) {
	return on_screen ? color : mix(color / 12.92, pow((max(color, 0.0) + 0.055) / 1.055, vec3(2.4)), step(0.04045, color));
}

// Hasard entre 0 et 1 pour une case entière. En nombres entiers : le même résultat sur toutes les cartes graphiques.
float random(vec3 cell) {
	uvec3 v = uvec3(ivec3(cell) + 40000) * 1664525u + 1013904223u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z;
	return float(v.x & 0xffffu) / 65535.0;
}

// Bruit doux en 3D, entre 0 et 1.
float noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	const vec2 next = vec2(1.0, 0.0);
	vec4 low = vec4(random(cell), random(cell + next.xyy), random(cell + next.yxy), random(cell + next.xxy));
	vec4 high = vec4(random(cell + next.yyx), random(cell + next.xyx), random(cell + next.yxx), random(cell + next.xxx));
	vec4 layer = mix(low, high, f.z);
	return mix(mix(layer.x, layer.y, f.x), mix(layer.z, layer.w, f.x), f.y);
}

// Le même bruit, avec des détails de plus en plus fins.
float clouds(vec3 p) {
	return noise(p) * 0.5 + noise(p * 2.03 + 7.1) * 0.28 + noise(p * 4.1 + 3.7) * 0.15 + noise(p * 8.3 + 1.9) * 0.07;
}
