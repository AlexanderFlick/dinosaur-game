shader_type canvas_item;

// Screen-edge tint: red when hurt, dark when stalking.
uniform float hurt = 0.0;
uniform float focus = 0.0;

void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.0, 0.85);
	float edge = smoothstep(0.28, 0.75, length(d));
	vec3 col = mix(vec3(0.0), vec3(0.55, 0.02, 0.01), clamp(hurt * 1.5, 0.0, 1.0));
	float a = edge * clamp(hurt * 0.85 + focus * 0.5, 0.0, 0.92);
	COLOR = vec4(col, a);
}
