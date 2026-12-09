// Soft warm-ink contact shadow under a character (horizontal quad).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Shadow tint; Night Ink Brown so the ground darkens warmly, never to black.
uniform vec4 shadow_color : source_color = vec4(0.2, 0.153, 0.137, 1.0);
// Opacity at the centre of the shadow.
uniform float max_alpha : hint_range(0.0, 1.0) = 0.45;

// Radial falloff with a slightly firm core, like a painted ink pool.
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = shadow_color.rgb;
	ALPHA = (1.0 - smoothstep(0.45, 1.0, r)) * max_alpha;
}
