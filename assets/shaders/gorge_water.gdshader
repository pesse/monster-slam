shader_type spatial;
// Fließendes Wasser einer Schlucht längs z (Cutscene-Kulissen), Strömung nach +z.
// Ohne Schlüsselbilder: läuft über TIME.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 deep : source_color = vec3(0.05, 0.3, 0.4);
uniform vec3 shallow : source_color = vec3(0.16, 0.52, 0.58);
uniform vec3 foam : source_color = vec3(0.86, 0.96, 0.98);
// Strömung (m/s) und halbe Breite bis zur Felswand (m).
uniform float speed = 1.3;
uniform float bank = 4.75;

varying vec3 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float height(vec2 p) {
	float broad = texture(noise, (p - vec2(0.0, TIME * speed)) * vec2(0.10, 0.045)).r;
	float fine = texture(noise, (p - vec2(TIME * 0.25, TIME * speed * 1.6)) * vec2(0.21, 0.13)).r;
	return broad * 0.6 + fine * 0.4;
}

void fragment() {
	vec2 p = spot.xz;
	// In der Ferne ruhiger, sonst flimmert es.
	float near = exp(-length(spot - CAMERA_POSITION_WORLD) * 0.035);
	float h = height(p);
	vec2 slope = vec2(height(p + vec2(0.12, 0.0)) - h, height(p + vec2(0.0, 0.12)) - h);
	vec3 up = normalize(vec3(-slope.x * 2.6 * near, 1.0, -slope.y * 2.6 * near));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	float streak = texture(noise, (p - vec2(sin(p.y * 0.5 + TIME * 0.4) * 0.25, TIME * speed)) * vec2(0.32, 0.05)).r;
	float lines = smoothstep(0.62, 0.7, streak) * (1.0 - smoothstep(0.74, 0.84, streak)) * 0.28;
	float edge = smoothstep(1.0, 0.1, bank - abs(p.x) + (h - 0.5) * 2.2);
	float white = clamp(lines * near + edge * 0.6, 0.0, 1.0);
	ALBEDO = mix(mix(deep, shallow, smoothstep(0.3, 0.7, h)), foam, white);
	ROUGHNESS = mix(0.16, 0.7, white);
}
