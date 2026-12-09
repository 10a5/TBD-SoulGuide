shader_type canvas_item;

uniform float blur_radius_px : hint_range(0.0, 8.0) = 0.0;


void fragment() {
	vec2 sample_offset = TEXTURE_PIXEL_SIZE * blur_radius_px;
	vec4 blurred_color = texture(TEXTURE, UV) * 0.4;
	vec2 positive_x = clamp(UV + vec2(sample_offset.x, 0.0), vec2(0.0), vec2(1.0));
	vec2 negative_x = clamp(UV - vec2(sample_offset.x, 0.0), vec2(0.0), vec2(1.0));
	vec2 positive_y = clamp(UV + vec2(0.0, sample_offset.y), vec2(0.0), vec2(1.0));
	vec2 negative_y = clamp(UV - vec2(0.0, sample_offset.y), vec2(0.0), vec2(1.0));
	vec2 positive_diagonal = clamp(UV + sample_offset, vec2(0.0), vec2(1.0));
	vec2 negative_diagonal = clamp(UV - sample_offset, vec2(0.0), vec2(1.0));
	vec2 mixed_diagonal_a = clamp(
		UV + vec2(sample_offset.x, -sample_offset.y), vec2(0.0), vec2(1.0)
	);
	vec2 mixed_diagonal_b = clamp(
		UV + vec2(-sample_offset.x, sample_offset.y), vec2(0.0), vec2(1.0)
	);
	blurred_color += texture(TEXTURE, positive_x) * 0.1;
	blurred_color += texture(TEXTURE, negative_x) * 0.1;
	blurred_color += texture(TEXTURE, positive_y) * 0.1;
	blurred_color += texture(TEXTURE, negative_y) * 0.1;
	blurred_color += texture(TEXTURE, positive_diagonal) * 0.05;
	blurred_color += texture(TEXTURE, negative_diagonal) * 0.05;
	blurred_color += texture(TEXTURE, mixed_diagonal_a) * 0.05;
	blurred_color += texture(TEXTURE, mixed_diagonal_b) * 0.05;
	COLOR = blurred_color * COLOR;
}
