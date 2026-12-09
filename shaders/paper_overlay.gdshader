// Full-screen, very low-contrast paper fibre over the final image.
// Applied on a CanvasLayer ColorRect so it never breaks 3D silhouettes.
shader_type canvas_item;

#include "res://shaders/paper_common.gdshaderinc"

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
// Fibre contrast (fraction of brightness); keep below ~0.05.
uniform float fibre_strength : hint_range(0.0, 0.1) = 0.025;
// Fibre cells across the screen height.
uniform float fibre_scale = 220.0;

// Modulates the rendered image by a fixed, screen-aligned fibre pattern.
void fragment() {
	vec3 scene = texture(screen_texture, SCREEN_UV).rgb;
	// aspect-correct position so fibres are not stretched on wide screens.
	vec2 p = SCREEN_UV * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0) * fibre_scale;
	float fibre = paper_noise3(vec3(p.x, p.y * 0.3, 0.0)) * 0.7 + paper_noise3(vec3(p * 0.15, 3.0)) * 0.3;
	COLOR = vec4(scene * (1.0 + (fibre - 0.5) * 2.0 * fibre_strength), 1.0);
}
