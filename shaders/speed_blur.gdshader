shader_type canvas_item;

// Drawn over the whole view (under the HUD) while the player sprints: the middle of the
// screen stays sharp and the edges smear outwards from it, more the faster you go, with
// the corners a little darker. See RaptorPlayer._update_speed_fx.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
// 0 = off, 1 = a full sprint at the default setting.
uniform float amount = 0.0;

void fragment() {
	// Just below the middle: that is where the ground rushes from.
	vec2 from_centre = SCREEN_UV - vec2(0.5, 0.54);
	float edge = smoothstep(0.16, 0.6, length(from_centre * vec2(1.0, 1.2)));
	float reach = amount * edge * 0.05;
	// A different start for each pixel hides the steps between the eight samples.
	float jitter = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 col = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		col += texture(screen, SCREEN_UV - from_centre * reach * (float(i) + jitter) / 8.0).rgb;
	}
	col /= 8.0;
	col *= 1.0 - amount * edge * edge * 0.2;
	COLOR = vec4(col, 1.0);
}
