shader_type canvas_item;
// Night sky over the Alberta prairie: stars, drifting aurora curtains,
// rolling hills and a pair of grain elevators on the horizon.

uniform float time_scale = 1.0;
uniform float energy : hint_range(0.0, 2.0) = 1.0;   // brightens with the flare meter
uniform vec2 resolution = vec2(640.0, 360.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

// one aurora curtain: a wavy band with fine vertical rays
float curtain(vec2 uv, float t, float y0, float freq, float seed) {
	float wave = y0 + 0.07 * sin(uv.x * freq + t * 0.35 + seed) + 0.05 * fbm(vec2(uv.x * 2.0 + seed, t * 0.12));
	float d = uv.y - wave;
	float body = smoothstep(0.0, 0.012, d) * exp(-d * 11.0) * step(0.0, d);
	float rays = pow(fbm(vec2(uv.x * 46.0 + seed * 3.0, t * 0.5)), 1.6) * 1.8;
	float top = smoothstep(-0.004, 0.0, d) * exp(-d * 40.0) * 0.6;  // bright lower edge
	return body * rays + top * rays;
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * time_scale;
	// sky gradient
	vec3 col = mix(vec3(0.035, 0.06, 0.13), vec3(0.008, 0.012, 0.03), pow(1.0 - uv.y, 1.4));
	// stars, twinkling
	vec2 sp = uv * vec2(1280.0, 720.0) / 3.0;
	float s = hash(floor(sp));
	float star = step(0.9965, s) * (0.6 + 0.4 * sin(t * 3.0 + s * 100.0));
	col += vec3(star) * smoothstep(0.85, 0.2, uv.y);
	// aurora: green core, teal and violet edges
	float a1 = curtain(uv, t, 0.16, 5.0, 0.0);
	float a2 = curtain(uv, t * 1.3, 0.27, 7.0, 4.1);
	float a3 = curtain(uv, t * 0.8, 0.10, 3.5, 9.7);
	vec3 green = vec3(0.25, 1.0, 0.55), teal = vec3(0.1, 0.75, 0.85), violet = vec3(0.6, 0.3, 1.0);
	vec3 aur = green * a1 * 0.9 + teal * a2 * 0.6 + violet * a3 * 0.55;
	col += aur * (0.4 + 0.3 * energy) * smoothstep(0.72, 0.18, uv.y);
	// horizon haze
	col += vec3(0.08, 0.16, 0.2) * exp(-abs(uv.y - 0.86) * 18.0) * 0.6;
	// prairie hills
		float hill = 0.885 - 0.018 * sin(uv.x * 6.0 + 1.3) - 0.01 * sin(uv.x * 17.0) - 0.006 * fbm(vec2(uv.x * 30.0, 0.0));
	// grain elevators (the prairie's skyline)
	float ge = 0.0;
	for (int k = 0; k < 2; k++) {
		float cx = k == 0 ? 0.78 : 0.835;
		float w = k == 0 ? 0.022 : 0.016;
		float h = k == 0 ? 0.13 : 0.10;
		float inside = step(abs(uv.x - cx), w) * step(hill - h, uv.y);
		float roof = step(abs(uv.x - cx), w * 0.55) * step(hill - h - 0.028, uv.y);
		ge = max(ge, max(inside, roof));
	}
	float ground = max(step(hill, uv.y), ge);
	vec3 land = mix(vec3(0.012, 0.018, 0.03), vec3(0.03, 0.05, 0.07), smoothstep(1.0, 0.86, uv.y));
	col = mix(col, land, ground);
	// faint aurora reflection on the land
	col += aur * 0.08 * ground * smoothstep(0.86, 1.0, uv.y);
	COLOR = vec4(col, 1.0);
}
