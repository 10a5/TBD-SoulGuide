// Translucent, paper-pigment shader for short combat marks and spirit trails.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/paper_common.gdshaderinc"

uniform vec4 pigment_color : source_color = vec4(0.91, 0.867, 0.78, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.8;
uniform float fibre_strength : hint_range(0.0, 0.1) = 0.025;

void fragment() {
	float fibre = paper_noise3(vec3(UV * 22.0, 0.0)) * 2.0 - 1.0;
	ALBEDO = pigment_color.rgb * (1.0 + fibre * fibre_strength);
	ALPHA = pigment_color.a * opacity;
}
