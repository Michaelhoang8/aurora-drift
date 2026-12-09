shader_type canvas_item;
// Screen-space finish: chromatic aberration on impacts, a colour flash,
// vignette and a whisper of film grain.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float aberration = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float vignette = 0.55;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 off = (uv - 0.5) * aberration * 0.012;
	vec3 col;
	col.r = texture(screen_texture, uv + off).r;
	col.g = texture(screen_texture, uv).g;
	col.b = texture(screen_texture, uv - off).b;
	// soft bloom: add a blurred, thresholded copy from a lower mip
	// (no screen mipmaps on WebGL, so a cheap 8-tap ring blur instead)
	vec3 blur = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		blur += texture(screen_texture, uv + vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * 7.0).rgb;
	}
	blur /= 8.0;
	col += max(blur - 0.3, 0.0) * 0.8;
	col = mix(col, flash_color.rgb, flash_color.a);
	float d = length((uv - 0.5) * vec2(1.0, 0.8));
	col *= 1.0 - vignette * smoothstep(0.35, 0.9, d);
	col += (hash(uv * 900.0 + TIME) - 0.5) * 0.025;
	COLOR = vec4(col, 1.0);
}
