// Soft layered mist card: a horizontal quad with drifting, low-alpha haze.
// Kept sparse and transparent so it frames depth without hiding gameplay.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/paper_common.gdshaderinc"

// Haze tint (Dusk Smoke Violet or Celadon Gray-Green).
uniform vec4 mist_color : source_color = vec4(0.506, 0.443, 0.478, 1.0);
// Peak opacity of the haze (keep low).
uniform float max_alpha : hint_range(0.0, 1.0) = 0.35;
// Drift speed in noise cells per second.
uniform float drift_speed = 0.04;
// Noise cells across the card; low values give broad, soft shapes.
uniform float noise_scale = 2.5;

// Fades the card toward its edges and modulates it with drifting noise.
void fragment() {
	// edge: 1 at the card centre, 0 at the border (soft rounded falloff).
	vec2 centered = UV * 2.0 - 1.0;
	float edge = 1.0 - smoothstep(0.35, 1.0, length(centered));
	vec3 p = vec3(UV * noise_scale + vec2(TIME * drift_speed, TIME * drift_speed * 0.4), TIME * 0.02);
	float haze = paper_noise3(p) * 0.65 + paper_noise3(p * 2.1 + 5.0) * 0.35;
	haze = smoothstep(0.35, 0.8, haze);
	ALBEDO = mist_color.rgb;
	ALPHA = haze * edge * max_alpha;
}
