// Calm river surface: muted celadon with slow, broad light bands.
// Unshaded on purpose; the water reads as a flat painted plane, and the
// Environment fog lowers its contrast toward the far bank.
shader_type spatial;
render_mode unshaded, cull_back, specular_disabled;

#include "res://shaders/paper_common.gdshaderinc"

// Deep water tone (Celadon Gray-Green darkened toward ink).
uniform vec4 deep_color : source_color = vec4(0.333, 0.38, 0.36, 1.0);
// Light-band tone (Celadon Gray-Green).
uniform vec4 band_color : source_color = vec4(0.51, 0.584, 0.541, 1.0);
// Lantern reflection tone used in sparse warm streaks.
uniform vec4 glint_color : source_color = vec4(0.898, 0.667, 0.38, 1.0);
// Flow speed in metres per second along +Z (downstream).
uniform float flow_speed = 0.25;
// Fraction of the surface covered by light bands (0..1).
uniform float band_coverage : hint_range(0.0, 1.0) = 0.22;
// Amount of warm streaks (0 disables).
uniform float glint_strength : hint_range(0.0, 1.0) = 0.25;

// world_pos: world-space position of the water surface sample.
varying vec3 world_pos;

// Records world position for flow-aligned patterns.
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Paints flowing bands and sparse warm streaks.
void fragment() {
	// flow_pos: position scrolled downstream; stretched along the flow direction.
	vec3 flow_pos = vec3(world_pos.x * 0.9, TIME * 0.05, (world_pos.z - TIME * flow_speed) * 0.18);
	float band_noise = paper_noise3(flow_pos * 2.0);
	float band = smoothstep(1.0 - band_coverage, 1.0 - band_coverage + 0.04, band_noise);
	vec3 color = mix(deep_color.rgb, band_color.rgb, band * 0.6);
	float glint_noise = paper_noise3(flow_pos * vec3(6.0, 1.0, 1.5) + vec3(4.0));
	float glint = smoothstep(0.86, 0.9, glint_noise) * glint_strength;
	ALBEDO = mix(color, glint_color.rgb, glint);
}
