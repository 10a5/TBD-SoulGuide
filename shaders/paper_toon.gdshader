// Paper Theatre surface shader.
// - Three toon light bands (shadow / mid / lit) with matte, specular-free shading.
//   Shadow colour comes from the warm ambient light set in the Environment,
//   so dark areas lean toward Night Ink Brown instead of neutral black.
// - Position-based vertex wobble so primitive meshes read as hand-shaped.
// - Low-contrast paper grain and broad world-space tonal patches.
// - Optional warm rim light and emission (lantern paper).
shader_type spatial;
render_mode cull_back, depth_draw_opaque, specular_disabled;

#include "res://shaders/paper_common.gdshaderinc"

// Base surface colour (sRGB).
uniform vec4 base_color : source_color = vec4(0.91, 0.867, 0.78, 1.0);
// Light level (0..1, after shadowing) where the shadow band becomes the mid band.
uniform float band_low : hint_range(0.0, 1.0) = 0.12;
// Light level where the mid band becomes the fully lit band.
uniform float band_high : hint_range(0.0, 1.0) = 0.55;
// Brightness of the mid band as a fraction of the full light.
uniform float mid_band_strength : hint_range(0.0, 1.0) = 0.55;
// Half-width of the soft step between bands; small values keep crisp toon edges.
uniform float band_softness : hint_range(0.0, 0.2) = 0.03;

// Restrained warm rim light used to separate figures from dark backgrounds.
uniform vec4 rim_color : source_color = vec4(0.898, 0.667, 0.38, 1.0);
// Rim intensity added as emission; 0 disables the rim.
uniform float rim_strength : hint_range(0.0, 2.0) = 0.0;
// Fresnel threshold of the rim; higher values give a thinner rim.
uniform float rim_threshold : hint_range(0.0, 1.0) = 0.72;

// Maximum hand-made vertex displacement in metres.
uniform float wobble_amount : hint_range(0.0, 0.2) = 0.0;
// Wobble cells per metre.
uniform float wobble_frequency : hint_range(0.1, 20.0) = 3.0;

// Paper fibre contrast; keep subtle (< 0.1) so silhouettes stay clean.
uniform float grain_strength : hint_range(0.0, 0.3) = 0.04;
// Paper fibre cells per metre in object space.
uniform float grain_scale : hint_range(1.0, 200.0) = 24.0;

// Secondary colour blended in broad world-space patches (stone, plaster).
uniform vec4 variation_color : source_color = vec4(0.91, 0.867, 0.78, 1.0);
// Maximum blend toward variation_color.
uniform float variation_strength : hint_range(0.0, 1.0) = 0.0;
// Patch cells per metre in world XZ; low values give calm, large patches.
uniform float variation_scale : hint_range(0.01, 5.0) = 0.35;

// Self-illumination for lantern paper and other small light sources.
uniform vec4 emission_color : source_color = vec4(0.898, 0.667, 0.38, 1.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 0.0;

// local_pos: object-space vertex position before wobble (stable grain on moving meshes).
// world_pos: world-space vertex position (stable tonal patches across modules).
varying vec3 local_pos;
varying vec3 world_pos;

// Displaces vertices for the hand-made look and records positions for fragment().
void vertex() {
	local_pos = VERTEX;
	VERTEX += paper_wobble_offset(VERTEX, wobble_amount, wobble_frequency);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Builds the matte albedo (base + patches + grain), rim light and emission.
void fragment() {
	// patch: 0..1 broad world-space blend weight toward variation_color.
	float patch = paper_noise3(vec3(world_pos.x, 0.0, world_pos.z) * variation_scale);
	patch = smoothstep(0.35, 0.75, patch) * variation_strength;
	vec3 albedo = mix(base_color.rgb, variation_color.rgb, patch);

	// grain: fibre noise remapped to [-1, 1]; stretched on one axis like paper fibre.
	float grain = paper_noise3(local_pos * vec3(grain_scale, grain_scale * 0.35, grain_scale)) * 2.0 - 1.0;
	albedo *= 1.0 + grain * grain_strength;

	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;

	// fresnel: 0 when the surface faces the camera, 1 at grazing silhouettes.
	float fresnel = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(rim_threshold, rim_threshold + 0.06, fresnel) * rim_strength;
	EMISSION = rim_color.rgb * rim + emission_color.rgb * emission_energy;
}

// Quantises each light's contribution into toon bands.
void light() {
	// lit: Lambert term multiplied by attenuation (shadow map and range falloff).
	float lit = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float mid = smoothstep(band_low - band_softness, band_low + band_softness, lit);
	float full = smoothstep(band_high - band_softness, band_high + band_softness, lit);
	// band: 0 (shadow), mid_band_strength (mid) or 1 (lit).
	float band = mid * mid_band_strength + full * (1.0 - mid_band_strength);
	DIFFUSE_LIGHT += LIGHT_COLOR * band / PI;
}
