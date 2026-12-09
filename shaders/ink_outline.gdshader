// Ink contour pass (inverted hull), used as next_pass of a paper_toon material.
// The hull is pushed out in screen space, so the line keeps a stable pixel width
// while the camera follows the player or the orthographic size changes.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, fog_disabled;

#include "res://shaders/paper_common.gdshaderinc"

// Contour colour; Night Ink Brown by default (never pure black).
uniform vec4 outline_color : source_color = vec4(0.2, 0.153, 0.137, 1.0);
// Contour width in pixels at the current viewport resolution.
uniform float outline_width_px : hint_range(0.0, 8.0) = 2.0;
// Must match the wobble settings of the parent paper_toon material.
uniform float wobble_amount : hint_range(0.0, 0.2) = 0.0;
uniform float wobble_frequency : hint_range(0.1, 20.0) = 3.0;

// Expands the hull along the screen-projected normal by outline_width_px pixels.
void vertex() {
	vec3 wobbled = VERTEX + paper_wobble_offset(VERTEX, wobble_amount, wobble_frequency);
	// clip: vertex position in clip space; w is 1 for the orthographic camera.
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(wobbled, 1.0));
	// screen_dir: direction of the vertex normal projected onto the screen.
	vec3 view_normal = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec2 screen_dir = (PROJECTION_MATRIX * vec4(view_normal, 0.0)).xy;
	float dir_len = length(screen_dir);
	if (dir_len > 0.0001) {
		screen_dir /= dir_len;
		// Clip space spans 2 units across the viewport, hence the factor 2.
		clip.xy += screen_dir * outline_width_px * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}

// Flat ink colour.
void fragment() {
	ALBEDO = outline_color.rgb;
}
