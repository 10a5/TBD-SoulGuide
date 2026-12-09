// Shared helpers for the Paper Theatre shaders.
// Included by paper_toon.gdshader and ink_outline.gdshader so that the
// "hand-shaped" vertex wobble is identical on a mesh and its outline hull.

// Returns a pseudo-random value in [0, 1) for a 3D lattice point.
// p: integer-valued lattice coordinate.
float paper_hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Smooth value noise in [0, 1].
// p: sample position; one lattice cell spans 1 unit.
float paper_noise3(vec3 p) {
	// cell: lattice cell origin; f: smoothstep-weighted position inside the cell.
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = paper_hash3(cell + vec3(0.0, 0.0, 0.0));
	float n100 = paper_hash3(cell + vec3(1.0, 0.0, 0.0));
	float n010 = paper_hash3(cell + vec3(0.0, 1.0, 0.0));
	float n110 = paper_hash3(cell + vec3(1.0, 1.0, 0.0));
	float n001 = paper_hash3(cell + vec3(0.0, 0.0, 1.0));
	float n101 = paper_hash3(cell + vec3(1.0, 0.0, 1.0));
	float n011 = paper_hash3(cell + vec3(0.0, 1.0, 1.0));
	float n111 = paper_hash3(cell + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

// Offset applied to a vertex to break perfect primitive geometry.
// The offset depends on position only, so vertices that share a position
// (hard-edged caps, UV seams) move together and the mesh never cracks.
// local_pos: object-space vertex position (metres).
// amount: maximum displacement in metres (0 disables the effect).
// frequency: wobble cells per metre; low values give broad, hand-shaped bumps.
vec3 paper_wobble_offset(vec3 local_pos, float amount, float frequency) {
	if (amount <= 0.0) {
		return vec3(0.0);
	}
	vec3 p = local_pos * frequency;
	// Three decorrelated noise samples, remapped from [0, 1] to [-1, 1].
	vec3 n = vec3(
		paper_noise3(p + vec3(3.1, 0.0, 0.0)),
		paper_noise3(p + vec3(0.0, 7.7, 0.0)),
		paper_noise3(p + vec3(0.0, 0.0, 12.9))
	) * 2.0 - 1.0;
	return n * amount;
}
