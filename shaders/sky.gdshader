shader_type canvas_item;
// Night sky: stars, drifting aurora curtains, a far mountain ridge
// and a spruce treeline on the horizon.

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
	// horizon haze, glowing behind the mountains
	col += vec3(0.08, 0.16, 0.22) * exp(-abs(uv.y - 0.80) * 14.0) * 0.75;
	// far mountain ridge: sharp peaks from ridged noise, faintly moonlit
	float pk = 1.0 - abs(noise(vec2(uv.x * 9.0, 2.0)) * 2.0 - 1.0);
	float ridge = 0.845 - 0.075 * pk * pk - 0.035 * fbm(vec2(uv.x * 4.0, 7.0));
	float far_land = step(ridge, uv.y);
	vec3 rock = mix(vec3(0.07, 0.11, 0.16), vec3(0.035, 0.055, 0.085), smoothstep(ridge, ridge + 0.05, uv.y));
	col = mix(col, rock + aur * 0.06, far_land);
	// spruce treeline in front: one narrow triangle per cell, heights varied by hash
	float base = 0.925 - 0.01 * sin(uv.x * 4.0 + 2.0);
	float cells = 52.0;
	float cell = floor(uv.x * cells);
	float u = fract(uv.x * cells) - 0.5;
	float h = 0.025 + 0.075 * hash(vec2(cell, 3.0)) * step(0.2, hash(vec2(cell, 9.0)));
	float tree = step(abs(u) * 2.2, 1.0) * step(base - h * (1.0 - min(abs(u) * 2.2, 1.0)), uv.y);
	float ground = max(step(base, uv.y), tree);
	vec3 land = vec3(0.006, 0.01, 0.018);
	col = mix(col, land, ground);
	// faint aurora reflection on the land
	col += aur * 0.08 * ground * smoothstep(0.86, 1.0, uv.y);
	COLOR = vec4(col, 1.0);
}
